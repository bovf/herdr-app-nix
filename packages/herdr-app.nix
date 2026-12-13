{
  lib,
  stdenv,
  rustPlatform,
  fetchFromGitHub,
  zig_0_16,
  clang,
  pkg-config,
  makeBinaryWrapper,
  copyDesktopItems,
  makeDesktopItem,
  versionCheckHook,
  zstd,
  # Linux build and runtime dependencies (GPUI + Vulkan + Wayland/X11)
  libxcb,
  libxkbcommon,
  wayland,
  vulkan-loader,
  fontconfig,
  freetype,
  libGL,
  libx11,
  libxcursor,
  libxi,
  libxrandr,
  # Darwin build tools
  cctools,
  xcbuild,
}: let
  pin = builtins.fromJSON (builtins.readFile ./pin.json);

  linuxRuntimeLibs = [
    vulkan-loader
    wayland
    libxkbcommon
    libxcb
    fontconfig
    freetype
    libGL
    libx11
    libxcursor
    libxi
    libxrandr
  ];
in
  rustPlatform.buildRustPackage (finalAttrs: {
    pname = "herdr-app";
    inherit (pin) version;

    __structuredAttrs = true;

    src = fetchFromGitHub {
      owner = "herdrdev";
      repo = "herdr-app";
      inherit (pin) rev hash;
      fetchSubmodules = true;
    };

    inherit (pin) cargoHash;

    # Zig 0.16 dependencies for vendored Ghostty libghostty-vt.
    zigDeps = zig_0_16.fetchDeps {
      inherit (finalAttrs) pname version;
      src = "${finalAttrs.src}/vendor/ghostty";
      fetchAll = true;
      hash = pin.zigDepsHash;
    };

    nativeBuildInputs =
      [
        clang
        pkg-config
        rustPlatform.bindgenHook
        makeBinaryWrapper
      ]
      ++ lib.optionals stdenv.hostPlatform.isLinux [
        copyDesktopItems
      ]
      ++ lib.optionals stdenv.hostPlatform.isDarwin [
        cctools
        xcbuild
      ];

    buildInputs =
      [zstd]
      ++ lib.optionals stdenv.hostPlatform.isLinux [
        libxcb
        libxkbcommon
        wayland
        vulkan-loader
        fontconfig
        freetype
        libx11
        libxcursor
        libxi
        libxrandr
      ];

    env = {
      ZIG = lib.getExe zig_0_16;
    };

    postPatch =
      lib.optionalString stdenv.hostPlatform.isLinux ''
        substituteInPlace vendor/ghostty/src/build/GhosttyLibVt.zig \
          --replace-fail 'lib.bundle_compiler_rt = true;' 'lib.bundle_compiler_rt = false;' \
          --replace-fail 'lib.bundle_ubsan_rt = true;' 'lib.bundle_ubsan_rt = false;'
      ''
      + lib.optionalString stdenv.hostPlatform.isDarwin ''
        substituteInPlace vendor/ghostty/pkg/apple-sdk/native_link.zig \
          --replace-fail '"/usr/bin/xcrun"' '"xcrun"'
        substituteInPlace vendor/ghostty/src/build/GhosttyLibVt.zig \
          --replace-fail '"/bin/ln"' '"ln"'
        substituteInPlace vendor/ghostty/src/build/LibtoolStep.zig \
          --replace-fail '/bin/cp ' 'cp ' \
          --replace-fail '/usr/bin/ranlib ' 'ranlib '
      '';

    preBuild = ''
      export ZIG_GLOBAL_CACHE_DIR=$(mktemp -d)
      cp -rL ${finalAttrs.zigDeps} "$ZIG_GLOBAL_CACHE_DIR/p"
      chmod -R u+w "$ZIG_GLOBAL_CACHE_DIR/p"
    '';

    # Upstream tests require a GPU/windowing harness; verify installed CLI
    # and wrapped runtime libraries via installCheckPhase and flake checks.
    doCheck = false;

    desktopItems = lib.optionals stdenv.hostPlatform.isLinux [
      (makeDesktopItem {
        name = "herdr-app";
        desktopName = "Herdr";
        comment = "Terminals and coding agents that keep running";
        exec = "herdr-app";
        icon = "herdr-app";
        terminal = false;
        categories = ["Development"];
        startupWMClass = "herdr-app";
      })
    ];

    postInstall =
      ''
        install -Dm644 LICENSE THIRD-PARTY-NOTICES -t "$out/share/licenses/herdr-app"
      ''
      + lib.optionalString stdenv.hostPlatform.isLinux ''
        install -Dm644 assets/icons/herdr-ui-icon-clean.svg \
          "$out/share/icons/hicolor/scalable/apps/herdr-app.svg"
        wrapProgram "$out/bin/herdr-app" \
          --set HERDR_APP_NO_UPDATE 1 \
          --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath linuxRuntimeLibs}
      ''
      + lib.optionalString stdenv.hostPlatform.isDarwin ''
        wrapProgram "$out/bin/herdr-app" \
          --set HERDR_APP_NO_UPDATE 1
      '';

    nativeInstallCheckInputs = [versionCheckHook];
    doInstallCheck = true;

    meta = {
      description = "Native GPUI desktop app for Herdr terminals and coding agents";
      homepage = "https://github.com/herdrdev/herdr-app";
      changelog = "https://github.com/herdrdev/herdr-app/releases/tag/v${finalAttrs.version}";
      license = with lib.licenses; [
        asl20
        mit
      ];
      mainProgram = "herdr-app";
      platforms = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
    };
  })
