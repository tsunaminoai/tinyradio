# TinyRadio

A simple software-defined radio (SDR) receiver with a terminal UI, built in Zig.

## What it does

TinyRadio turns your RTL-SDR dongle into an AM/FM radio with a text-based interface. It's not pretty, it's not optimal, its probably not even acturate, but it makes music come out of the air.

![TinyRadio TUI](image.png)

## Requirements

- [Zig](https://ziglang.org/download/) 0.17.1
- RTL-SDR dongle and drivers (`librtlsdr`)
- PulseAudio or PipeWire with its PulseAudio interface (Linux). The app must run in a session where `XDG_RUNTIME_DIR` is set, so it can reach your audio server.

The Nix flake provides all of these except the dongle and the audio server.

### Running TinyRadio

## With Nix

```bash
nix run github:tsunaminoai/tinyradio
```

For development, enter the dev shell with `nix develop`, or let direnv load it from `.envrc`. The shell has Zig 0.17, zls, watchexec, perf, the rtl-sdr tools, and the Tracy GUI, and it sets `LD_LIBRARY_PATH` so the app can load `librtlsdr` and `libpulse`.

## With Zig

```bash
zig build -Doptimize=ReleaseFast run
```

Outside the dev shell, `librtlsdr` and `libpulse-simple` must be on the library path. The app loads them at runtime.

### Running tests

```bash
zig build test
```

The tests don't need the dongle. The hardware-dependent radio test is commented out in `src/radio.zig`. `nix flake check` runs the tests in a sandboxed build, and checks that the vendored Tracy client matches the Tracy GUI in nixpkgs.

To rerun the tests on every save:

```bash
watchexec -c --exts zig -- zig build test
```

### Benchmark

```bash
zig build bench -Doptimize=ReleaseFast
```

This runs the tuner and the FM stereo demodulator on a synthetic 5-second signal at 1.2 MS/s, with no dongle needed. It times the zigradio tuner and our tuner in `src/tuner.zig`, and prints the median over five runs for each.

### Memory soak

```bash
zig build soak -Doptimize=ReleaseFast -Dsoak_minutes=120 -Dsoak_alloc=c
```

This runs the app's FM stereo and RDS chain on a synthetic signal, many times faster than real time, and prints the resident memory once per simulated minute. Use it to check for slow memory growth without leaving the radio on for hours. `-Dsoak_alloc=debug` runs it on `std.heap.DebugAllocator` instead of libc malloc.

### Tracing with Tracy

The code has [Tracy](https://github.com/wolfpld/tracy) zones through [ztracy](https://github.com/zig-gamedev/ztracy). They compile to no-ops unless you build with `-Denable_ztracy=true`. In a Tracy build, the app also marks one frame per UI refresh and reports every allocation to Tracy's memory view.

Start the GUI, then the app, and connect from the GUI:

```bash
nix run .#tracy &
zig build run -Doptimize=ReleaseFast -Denable_ztracy=true
```

For the benchmark, set `TRACY_NO_EXIT=1` so it waits for the GUI to collect the data before exiting:

```bash
TRACY_NO_EXIT=1 zig build bench -Doptimize=ReleaseFast -Denable_ztracy=true
```

The Tracy GUI only connects to a client of the same release. The client is vendored under `vendor/ztracy/libs/tracy` from the same source nixpkgs builds its GUI from (currently 0.13.1). The ztracy wrapper in `vendor/ztracy` is patched for that release's C API and for Zig 0.17. If a nixpkgs update moves Tracy to a new release, `nix flake check` fails and says how to update the vendored client.

### Profiling

`perf.sh` builds a ReleaseFast binary and records it with `perf`. It needs `sudo` for `perf`'s call graphs. The app itself runs as your user, because PulseAudio rejects root clients. Press **Q** to stop the app, and the report opens when perf finishes. Run it from a terminal, not with output redirected to a file, so `sudo` can prompt for your password.

```bash
./perf.sh
```

If the app exits with an error, `perf.sh` skips the report and removes the profile.

## Controls

- **↑/↓** - Tune frequency
- **B** - Switch AM/FM bands  
- **M** - Mute/unmute
- **-/+** or **←/→** - Volume down/up
- **1-6** - Load presets
- **Q** or **Ctrl+C** - Quit

## Dependencies

This project is powered by the excellent [zigradio](https://github.com/vsergeev/zigradio) library by vsergeev, which does all the heavy SDR lifting. Massive credit to that project for making software-defined radio flow graphs in Zig!

## License

[MIT License](LICENSE) - see the code, hack it, break it, fix it, share it.

## Note

This is a quick-and-dirty radio app. If you're new to Zig, this might be a fun project to explore, but don't expect production quality. It's more of a "look, SDR works in Zig!" proof of concept.
