# Jellium Desktop, an unofficial Jellyfin client (CEF + mpv), built from
# upstream's repo.
#
# Upstream drives its build through `cargo xtask`, which downloads CEF and
# reads git metadata at build time; neither works in the sandbox. This does
# what xtask does on Linux directly instead (src/xtask/src/build.rs there):
# a plain cargo build of the jellium-desktop binary with
#   - CEF_PATH: a CEF binary distribution in download-cef's layout,
#   - CEF_RESOURCES_DIR: baked into the binary, where CEF finds its .pak
#     files and locales at run time,
#   - JFN_EXTRA_RPATH: rpath for libcef.so,
#   - libmpv and libavcodec from pkg-config (the system libmpv; the patched
#     mpv submodule is only built on macOS and Windows).
#
# The source is the flake input `jellium` (see default.nix), so `nix flake
# update` moves it along with everything else. Crates come from its
# Cargo.lock, which needs no hash. The one manual step: when upstream moves to
# a new CEF release, evaluation stops with a message saying so; update
# cefVersion and friends then (from https://cef-builds.spotifycdn.com/index.json,
# the linux64 "minimal" archive, and its hash).
{
  lib,
  rustPlatform,
  # A flake input (flake = false): a store path with rev, shortRev and
  # lastModifiedDate.
  src,
  cef-binary,
  mpv-unwrapped,
  ffmpeg-full,
  aws-lc,
  pkg-config,
  patchelf,
  libxkbcommon,
  libxcb,
  wayland,
  libGL,
  libgbm,
  libx11,
  vulkan-loader,
}:
let
  # Upstream has no releases: the workspace version (0.1.0-dev) plus the
  # date of the commit.
  baseVersion = lib.head (
    lib.splitString "-" (lib.importTOML "${src}/src/Cargo.toml").workspace.package.version
  );
  date = builtins.substring 0 8 src.lastModifiedDate;
  version = "${baseVersion}-unstable-${builtins.substring 0 4 date}-${builtins.substring 4 2 date}-${builtins.substring 6 2 date}";

  # The CEF release the `cef` crate was generated from ("158.1.1+158.0.7").
  lockedCefVersion = lib.last (
    lib.splitString "+"
      (lib.findFirst (
        p: p.name == "cef"
      ) (throw "no `cef` crate in Cargo.lock") (lib.importTOML "${src}/src/Cargo.lock").package).version
  );

  # Must match the `cef` crate's CEF version ("158.1.1+158.0.7" → 158.0.7):
  # cef-dll-sys refuses a newer CEF, and the C API is only checked against
  # the one it was generated from.
  cefVersion = "158.0.7";
  cefGitRevision = "8900448";
  cefChromiumVersion = "158.0.8127.108";

  checkedCefVersion =
    if lockedCefVersion == cefVersion then
      cefVersion
    else
      throw ''
        jellium-desktop: upstream now builds against CEF ${lockedCefVersion}, the package pins
        ${cefVersion}. Update cefVersion, cefGitRevision, cefChromiumVersion and the archive
        hash in modules/features/software/jellium/_package.nix.
      '';

  # Same ffmpeg as the mpv module (modules/features/software/mpv), so this
  # reuses that libmpv build instead of compiling a second one. jellium
  # builds its device profile from libmpv's decoder list, and the libavcodec
  # it links for that has to be the one libmpv uses.
  mpv = mpv-unwrapped.override {
    ffmpeg = ffmpeg-full;
    waylandSupport = true;
  };

  cef =
    (cef-binary.override {
      version = checkedCefVersion;
      gitRevision = cefGitRevision;
      chromiumVersion = cefChromiumVersion;
      srcHashes.x86_64-linux = "sha256-wwANHEBdCD7MhgeQihwhGh6gacIIoSneMtH99GI4EIU=";
    }).overrideAttrs
      (old: {
        # nixpkgs' installPhase is written for CEF 151 and patches ANGLE's
        # libEGL.so and libGLESv2.so, which CEF 158 no longer ships (libcef
        # loads the system libGL instead, already in the rpath nixpkgs gives
        # it). Drop those two lines and keep the rest, rpath list included.
        installPhase = lib.concatStringsSep "\n" (
          lib.filter (line: !(lib.hasInfix "/libEGL.so" line || lib.hasInfix "/libGLESv2.so" line)) (
            lib.splitString "\n" old.installPhase
          )
        );

        # cef-dll-sys wants download-cef's layout: Release/ and Resources/
        # merged into one directory, include/ inside it, and an archive.json
        # naming the CEF version. Build it in place under Release/ (kept as
        # the directory name: stripDebugList points there).
        postInstall = (old.postInstall or "") + ''
          mv "$out"/Resources/* "$out/Release/"
          rmdir "$out/Resources"
          ln -s ../include "$out/Release/include"
          cat > "$out/Release/archive.json" <<'EOF'
          {"type":"minimal","name":"cef_binary_${cefVersion}+g${cefGitRevision}+chromium-${cefChromiumVersion}_linux64_minimal","sha1":""}
          EOF
        '';
      });
  cefDir = "${cef}/Release";

  # Opened with dlopen, so neither the linker nor patchelf sees them.
  dlopenLibs = [
    libGL # libEGL.so.1 (gpu_paint, dmabuf probe, wgpu)
    libgbm # libgbm.so.1 (dmabuf probe)
    libx11 # libX11.so.6 (gpu_paint, dmabuf probe)
    vulkan-loader # libvulkan.so.1 (wgpu)
    wayland # libwayland-egl / -cursor (wgpu)
  ];
in
rustPlatform.buildRustPackage {
  pname = "jellium-desktop";
  inherit version src;

  # The cargo workspace lives in src/.
  cargoRoot = "src";
  buildAndTestSubdir = "src";
  cargoLock = {
    lockFile = "${src}/src/Cargo.lock";
    # iced and two of its crates come from git, pinned to exact commits in
    # Cargo.lock: fetched with builtins.fetchGit, which needs no hash then.
    allowBuiltinFetchGit = true;
  };

  cargoBuildFlags = [
    "--package"
    "jfn-rust"
    "--bin"
    "jellium-desktop"
  ];

  nativeBuildInputs = [
    pkg-config
    patchelf
    rustPlatform.bindgenHook # libclang for the mpv/libavcodec bindings
  ];

  buildInputs = [
    # aws-lc-sys comes in through cef-dll-sys's CEF downloader (download-cef
    # -> ureq -> rustls), unused here, and nixpkgs' cargo setup hook sets
    # AWS_LC_SYS_USE_SYSTEM=1, so it needs the system library.
    aws-lc
    mpv
    ffmpeg-full
    libxkbcommon
    libxcb
    wayland
  ];

  env = {
    CEF_PATH = cefDir;
    CEF_RESOURCES_DIR = cefDir;
    JFN_EXTRA_RPATH = cefDir;
    # Shown as the version (0.1.0-dev+<hash>); xtask reads it from git.
    JFN_GIT_HASH = src.shortRev;
    JFN_GIT_DIRTY = "0";
  };

  # The tests expect xtask's staged build/ tree and a display.
  doCheck = false;

  postInstall = ''
    # cef-dll-sys copies CEF's runtime files next to the binary in cargo's
    # target dir, and the install hook takes every executable and .so from
    # there: libcef.so and friends land in lib/ and chrome-sandbox in bin/.
    # The binary loads CEF from the cef store path (rpath above), so these
    # copies are dead weight (~490 MB).
    rm -r "$out/lib" "$out/bin/chrome-sandbox"

    install -Dm644 resources/linux/net.nullsum.JelliumDesktop.desktop \
      "$out/share/applications/net.nullsum.JelliumDesktop.desktop"
    install -Dm644 resources/linux/net.nullsum.JelliumDesktop.svg \
      "$out/share/icons/hicolor/scalable/apps/net.nullsum.JelliumDesktop.svg"
  '';

  # After fixup's --shrink-rpath, which would drop directories nothing links
  # against. Added to the rpath rather than through a wrapper: the binary
  # re-executes itself (/proc/self/exe) as CEF's subprocess. --force-rpath
  # keeps DT_RPATH, which the binary is linked with (--disable-new-dtags) so
  # libcef.so's own dependencies resolve through it too.
  postFixup = ''
    patchelf --force-rpath --add-rpath "${lib.makeLibraryPath dlopenLibs}" \
      "$out/bin/jellium-desktop"
  '';

  passthru = { inherit cef mpv; };

  meta = {
    description = "Unofficial Jellyfin desktop client built on CEF and mpv";
    homepage = "https://github.com/andrewrabert/jellium-desktop";
    license = lib.licenses.gpl2Only;
    mainProgram = "jellium-desktop";
    platforms = [ "x86_64-linux" ];
  };
}
