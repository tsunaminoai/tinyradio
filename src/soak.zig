//! Memory soak test for the FM stereo receive chain.
//!
//! Runs the same flowgraph the app builds for FM stereo (tuner, power meter,
//! spectrum, stereo demodulator, RDS, and gain blocks) on a synthetic signal,
//! as fast as the CPU allows, and prints the resident set size once per
//! simulated minute. One hour of signal takes a couple of minutes, so slow
//! growth shows up without leaving the radio on all afternoon.
//!
//! Build and run with: zig build soak -Doptimize=ReleaseFast -Dsoak_minutes=60 -Dsoak_alloc=c
//! `debug` uses std.heap.DebugAllocator, as main.zig did. `c` uses libc malloc.

const std = @import("std");
const radio = @import("radio");
const TunerBlock = @import("tuner.zig").TunerBlock;
const WBFMStereoDemodulatorBlock = @import("stereo.zig").WBFMStereoDemodulatorBlock;
const Spectrum = @import("spectrum.zig").Spectrum;
const RdsSink = @import("rds_rx.zig").RdsSink;
const GainBlock = @import("radio.zig").GainBlock;

const Complex = std.math.Complex(f32);

const sample_rate: f64 = 1.2e6; // same as the RTL-SDR setup in radio.zig
const report_every: usize = @intFromFloat(sample_rate * 60);

/// FM-modulated tone source that ends after `total` samples, and prints the
/// process RSS each simulated minute.
const FmSource = struct {
    block: radio.Block,
    remaining: usize,
    produced: usize = 0,
    next_report: usize = 0,
    phase: f64 = 0,
    t: f64 = 0,

    fn init(total: usize) FmSource {
        return .{ .block = radio.Block.init(@This()), .remaining = total };
    }

    pub fn setRate(_: *FmSource, _: f64) !f64 {
        return sample_rate;
    }

    pub fn process(self: *FmSource, z: []Complex) !radio.ProcessResult {
        const n = @min(z.len, self.remaining);
        const dt = 1.0 / sample_rate;
        for (z[0..n]) |*s| {
            // 1 kHz audio plus a 19 kHz pilot, at 75 kHz deviation.
            const audio = 0.9 * @sin(2 * std.math.pi * 1e3 * self.t) + 0.1 * @sin(2 * std.math.pi * 19e3 * self.t);
            self.phase += 2 * std.math.pi * 75e3 * audio * dt;
            s.* = .{ .re = @floatCast(@cos(self.phase)), .im = @floatCast(@sin(self.phase)) };
            self.t += dt;
        }
        self.phase = @mod(self.phase, 2 * std.math.pi);
        self.remaining -= n;
        self.produced += n;
        if (self.produced >= self.next_report) {
            std.debug.print("minute {d:>4}  rss {d:>8} kB\n", .{ self.produced / report_every, rssKb() });
            self.next_report += report_every;
        }

        var result = radio.ProcessResult.init(&[0]usize{}, &[1]usize{n});
        result.eos = self.remaining == 0;
        return result;
    }
};

fn rssKb() usize {
    var buf: [256]u8 = undefined;
    const fd = std.posix.openat(std.posix.AT.FDCWD, "/proc/self/statm", .{}, 0) catch return 0;
    defer _ = std.c.close(fd);
    const len = std.posix.read(fd, &buf) catch return 0;
    var it = std.mem.tokenizeScalar(u8, buf[0..len], ' ');
    _ = it.next();
    const pages = std.fmt.parseInt(usize, it.next() orelse return 0, 10) catch return 0;
    return pages * (std.heap.pageSize() / 1024);
}

/// Sink that drops everything it receives.
fn Discard(comptime T: type) type {
    return struct {
        const Self = @This();
        block: radio.Block,

        fn init() Self {
            return .{ .block = radio.Block.init(@This()) };
        }

        pub fn process(_: *Self, x: []const T) !radio.ProcessResult {
            return radio.ProcessResult.init(&[1]usize{x.len}, &[0]usize{});
        }
    };
}

fn run(allocator: std.mem.Allocator, io: std.Io, minutes: usize) !void {
    var src = FmSource.init(minutes * report_every);
    var tuner = TunerBlock(64, 4).init(0, 200e3);
    var power = radio.blocks.PowerMeterBlock(Complex).init(50, .{ .power_tau = 0.05 });
    var spectrum = Spectrum.init();
    var demod = WBFMStereoDemodulatorBlock.init(.{});
    var rds = RdsSink.init(allocator, 300e3);
    var left_gain = GainBlock.init(0.5);
    var right_gain = GainBlock.init(0.5);
    var left = Discard(f32).init();
    var right = Discard(f32).init();

    var fg = radio.Flowgraph.init(allocator, io, .{});
    defer fg.deinit();
    try fg.connect(&src.block, &tuner.block);
    try fg.connectPort(&tuner.block, "out1", &power.block, "in1");
    try fg.connectPort(&tuner.block, "out1", &spectrum.block, "in1");
    try fg.connectPort(&tuner.block, "out1", &demod.block, "in1");
    try fg.connectPort(&tuner.block, "out1", &rds.block, "in1");
    try fg.connectPort(&demod.block, "out1", &left_gain.block, "in1");
    try fg.connectPort(&demod.block, "out2", &right_gain.block, "in1");
    try fg.connectPort(&left_gain.block, "out1", &left.block, "in1");
    try fg.connectPort(&right_gain.block, "out1", &right.block, "in1");
    _ = try fg.run();
    std.debug.print("done      rss {d:>8} kB\n", .{rssKb()});
}

pub fn main(init: std.process.Init) !void {
    var args = std.process.Args.Iterator.init(init.minimal.args);
    _ = args.skip();
    const minutes = if (args.next()) |a| try std.fmt.parseInt(usize, a, 10) else 60;
    const which = args.next() orelse "debug";

    if (std.mem.eql(u8, which, "c")) {
        try run(std.heap.c_allocator, init.io, minutes);
    } else {
        var gpa = std.heap.DebugAllocator(.{}){};
        defer _ = gpa.deinit();
        try run(gpa.allocator(), init.io, minutes);
    }
}
