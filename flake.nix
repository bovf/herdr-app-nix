{
  description = "Nix flake packaging herdr-app (Herdr desktop application)";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";
  };

  outputs = {
    self,
    nixpkgs,
    ...
  }: let
    systems = [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
    ];
    forAllSystems = f: nixpkgs.lib.genAttrs systems f;
    appsLib = import ./nix/apps {inherit nixpkgs;};
    shellsLib = import ./nix/shells;

    herdrAppOverlay = final: _prev: {
      herdr-app = final.callPackage ./packages/herdr-app.nix {};
    };
  in {
    overlays = {
      default = herdrAppOverlay;
      herdr-app = herdrAppOverlay;
    };

    packages = forAllSystems (system: let
      pkgs = import nixpkgs {
        inherit system;
        overlays = [self.overlays.default];
      };
    in {
      inherit (pkgs) herdr-app;
      default = pkgs.herdr-app;
    });

    checks = forAllSystems (system: let
      pkgs = import nixpkgs {
        inherit system;
        overlays = [self.overlays.default];
      };
    in
      {
        updater-contract =
          pkgs.runCommand "herdr-app-updater-contract" {
            nativeBuildInputs = [pkgs.python3];
          } ''
            python3 ${./nix/apps/update-pin.py} --self-test
            touch "$out"
          '';
      }
      // nixpkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        herdr-app = pkgs.herdr-app;

        wrapper-runtime =
          pkgs.runCommand "herdr-app-wrapper-runtime" {
            nativeBuildInputs = [pkgs.herdr-app pkgs.python3];
          } ''
            export HOME="$TMPDIR/home"
            mkdir -p "$HOME"
            herdr-app --version | grep -Fq "${pkgs.herdr-app.version}"
            herdr-app commands >/dev/null
            test -f "${pkgs.herdr-app}/share/applications/herdr-app.desktop"
            test -f "${pkgs.herdr-app}/share/icons/hicolor/scalable/apps/herdr-app.svg"
            test -f "${pkgs.herdr-app}/share/licenses/herdr-app/LICENSE"
            test -f "${pkgs.herdr-app}/share/licenses/herdr-app/THIRD-PARTY-NOTICES"
            grep -Fq 'HERDR_APP_NO_UPDATE' "${pkgs.herdr-app}/bin/herdr-app"
            touch "$out"
          '';
      });

    apps = forAllSystems appsLib.mkApps;

    devShells = forAllSystems (system: let
      pkgs = nixpkgs.legacyPackages.${system};
      fmtApp = (appsLib.mkApps system).fmt;
    in
      shellsLib {inherit pkgs fmtApp;});
  };
}
