{
  lib,
  stdenv,
  fetchFromGitHub,
  zig_0_17,
  rtl-sdr,
  libpulseaudio,
}:
let
  zig = zig_0_17;

  # zigradio dlopen()s these at runtime, so they never appear as DT_NEEDED
  # entries. They are added to the binary's RUNPATH in postFixup instead.
  runtimeLibs = [
    rtl-sdr
    libpulseaudio
  ];
in
stdenv.mkDerivation (finalAttrs: {
  pname = "tinyradio";
  version = "0.1.1";
  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "tsunaminoai";
    repo = "tinyradio";
    tag = "v${finalAttrs.version}";
    # Fill in once the v0.1.1 tag exists upstream.
    hash = lib.fakeHash;
  };

  zigDeps = zig.fetchDeps {
    inherit (finalAttrs) src pname version;
    fetchAll = true;
    hash = "sha256-BkiCj0Pog8XEhLShlzaBtIbD+2LHRHcimu1cj00amyg=";
  };

  postConfigure = ''
    ln -s ${finalAttrs.zigDeps} "$ZIG_GLOBAL_CACHE_DIR/p"
  '';

  nativeBuildInputs = [ zig ];

  # Unit tests need neither the dongle nor an audio server.
  doCheck = true;

  # Runs after patchShrinkRpath, which would otherwise drop these entries
  # because nothing in the binary's DT_NEEDED list comes from them.
  postFixup = ''
    patchelf --add-rpath "${lib.makeLibraryPath runtimeLibs}" "$out/bin/tinyradio"
  '';

  meta = {
    description = "Terminal AM/FM radio receiver for RTL-SDR dongles";
    longDescription = ''
      TinyRadio turns an RTL-SDR dongle into an AM and FM stereo radio with a
      text-based interface, built on the zigradio flow-graph library. It shows
      signal and pilot levels, a spectrum, and decoded RDS station names, and
      plays audio through PulseAudio or PipeWire's PulseAudio interface.
    '';
    homepage = "https://github.com/tsunaminoai/tinyradio";
    license = lib.licenses.mit;
    maintainers = [ ];
    mainProgram = "tinyradio";
    # PulseAudio output and librtlsdr; zigradio has no other audio sinks wired in.
    platforms = lib.platforms.linux;
  };
})
