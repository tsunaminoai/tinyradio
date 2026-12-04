{
  lib,
  stdenv,
  fetchFromGitHub,
  zig_0_17,
  rtl-sdr,
  libpulseaudio,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "tinyradio";
  version = "0.3.0";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "tsunaminoai";
    repo = "tinyradio";
    tag = "v${finalAttrs.version}";
    hash = "sha256-VFUjyb+vE+AJHcrZfeQMM01nwDb/BcKHJz7WLgCDKMo=";
  };

  zigDeps = zig_0_17.fetchDeps {
    inherit (finalAttrs) src pname version;
    fetchAll = true;
    hash = "sha256-BkiCj0Pog8XEhLShlzaBtIbD+2LHRHcimu1cj00amyg=";
  };

  nativeBuildInputs = [ zig_0_17.hook ];

  # The Zig package manager reads its dependencies from the global cache.
  # Point it at the pre-fetched dependencies so the build needs no network.
  postConfigure = ''
    ln -s ${finalAttrs.zigDeps} "$ZIG_GLOBAL_CACHE_DIR/p"
  '';

  # zigradio dlopen()s these at runtime, so they never appear as DT_NEEDED
  # entries. They are added to RUNPATH in postFixup, which runs after the
  # shrink-rpath step that would otherwise drop them.
  postFixup = ''
    patchelf --add-rpath "${
      lib.makeLibraryPath [
        rtl-sdr
        libpulseaudio
      ]
    }" "$out/bin/tinyradio"
  '';

  # Unit tests need neither the dongle nor an audio server.
  doCheck = true;

  meta = {
    description = "Terminal AM/FM radio receiver for RTL-SDR dongles";
    longDescription = ''
      TinyRadio turns an RTL-SDR dongle into an AM and FM stereo radio with a
      text-based interface, built on the zigradio flow-graph library. It shows
      signal and pilot levels, a spectrum, and decoded RDS station names, and
      plays audio through PulseAudio or PipeWire's PulseAudio interface.
    '';
    homepage = "https://github.com/tsunaminoai/tinyradio";
    changelog = "https://github.com/tsunaminoai/tinyradio/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    maintainers = [ ];
    mainProgram = "tinyradio";
    platforms = lib.platforms.linux;
  };
})
