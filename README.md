# herdr-app-nix

Nix flake building [herdr-app](https://github.com/herdrdev/herdr-app) from source.

This flake owns packaging and checks for `herdr-app` only. `herdr` and `herdr-core` (`hc`) come from `nixpkgs`, and per-host selections live in `pl-badwater`.

## Outputs

Supported systems: `x86_64-linux`, `aarch64-linux`, `aarch64-darwin`.

| Output | Purpose |
| --- | --- |
| `overlays.default`, `overlays.herdr-app` | Adds `pkgs.herdr-app` |
| `packages.<system>.herdr-app` (default) | Builds `herdr-app` from pinned release source with vendored `libghostty-vt` |
| `checks.<system>.updater-contract` | Offline unit check for stable tag selection and hash parsing |
| `checks.<linux-system>.herdr-app`, `wrapper-runtime` | Builds the binary and checks CLI output, desktop entry, icon, licenses, and `HERDR_APP_NO_UPDATE=1` |

Source builds compile without `HERDR_APP_RELEASE=1`, which disables self-updates in upstream code. The wrapper also exports `HERDR_APP_NO_UPDATE=1` and supplies Vulkan, Wayland, X11, `libxkbcommon`, `fontconfig`, and `freetype` loaders on Linux while relying on the host GPU driver.

`herdr-app` requires `hc` (`pkgs.herdr-core`) on `PATH` at runtime.

## Consumer setup

```nix
{
  inputs.herdr-app-nix = {
    url = "github:bovf/herdr-app-nix/main";
    inputs.nixpkgs.follows = "nixpkgs";
  };
}
```

Add `inputs.herdr-app-nix.overlays.default` to your nixpkgs overlays, then install `pkgs.herdr-app` alongside `pkgs.herdr-core`. On Apple Silicon macOS you can also use the official `herdr-app` Homebrew cask if you want a signed `.app` bundle in `/Applications`.

## Updating and checking

```bash
export NIX_CONFIG="${NIX_CONFIG-}"$'\nmax-jobs = 1\ncores = 3'
nix run .#fmt -- --check
nix run .#update
nix flake check --no-write-lock-file --builders '' -L
nix flake check --no-write-lock-file --all-systems --no-build
```

`nix run .#update` refreshes `nixpkgs`, selects the highest stable `vX.Y.Z` tag on `herdrdev/herdr-app`, recalculates `hash`, `zigDepsHash`, and `cargoHash` in `packages/pin.json`, formats Nix files, and runs `nix flake check`.

## Mirrors and license

Private GitLab (`origin`) is canonical. Protected `main` pushes mirror source only to `https://github.com/bovf/herdr-app-nix` and `https://codeberg.org/bovfbovf/herdr-app-nix` via `.gitlab-ci.yml`.

Packaging files are MIT licensed ([LICENSE](LICENSE)). `herdr-app` is Apache-2.0 licensed, and bundled `libghostty-vt` and third-party notices are installed under `share/licenses/herdr-app/`.
