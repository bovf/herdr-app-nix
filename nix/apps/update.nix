{nixpkgs}: {
  mkUpdateApp = system: let
    pkgs = nixpkgs.legacyPackages.${system};
    update = pkgs.writeShellApplication {
      name = "update";
      runtimeInputs = with pkgs; [git nix python3];
      text = ''
        nix flake update nixpkgs
        python3 ${./update-pin.py} "$@"
        nix run .#fmt
        nix flake check --no-write-lock-file --builders "" -L
      '';
    };
  in {
    type = "app";
    program = nixpkgs.lib.getExe update;
  };
}
