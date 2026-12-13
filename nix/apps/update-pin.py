#!/usr/bin/env python3
"""Resolve the latest stable v* tag for herdrdev/herdr-app and refresh pin.json hashes."""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

TAG_RE = re.compile(r"^v(\d+)\.(\d+)\.(\d+)$")
FAKE_HASH = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
GOT_RE = re.compile(r"got:\s+(sha256-[A-Za-z0-9+/=]+)")


def select_latest_stable_tag(tags: list[tuple[str, str]]) -> tuple[str, str]:
    """Return (version, rev) for the highest semver vX.Y.Z tag."""
    candidates: list[tuple[tuple[int, int, int], str, str]] = []
    for tag, rev in tags:
        m = TAG_RE.match(tag)
        if m:
            key = (int(m.group(1)), int(m.group(2)), int(m.group(3)))
            candidates.append((key, f"{key[0]}.{key[1]}.{key[2]}", rev))
    if not candidates:
        raise RuntimeError("No stable vX.Y.Z tags found for herdrdev/herdr-app")
    candidates.sort(key=lambda item: item[0])
    _, version, rev = candidates[-1]
    return version, rev


def fetch_tags() -> list[tuple[str, str]]:
    out = subprocess.check_output(
        ["git", "ls-remote", "--tags", "--refs", "https://github.com/herdrdev/herdr-app.git"],
        text=True,
    )
    tags: list[tuple[str, str]] = []
    for line in out.splitlines():
        parts = line.split("\t", 1)
        if len(parts) == 2 and parts[1].startswith("refs/tags/"):
            tags.append((parts[1].removeprefix("refs/tags/"), parts[0]))
    return tags


def extract_got_hash(output: str) -> str:
    m = GOT_RE.search(output)
    if not m:
        raise RuntimeError(f"Expected Nix fixed-output hash mismatch, got:\n{output[-1200:]}")
    return m.group(1)


def probe_fod_hash(repo_root: Path, attr: str) -> str:
    res = subprocess.run(
        ["nix", "build", "--no-link", "--no-write-lock-file", "--builders", "", attr],
        cwd=repo_root,
        capture_output=True,
        text=True,
    )
    if res.returncode == 0:
        raise RuntimeError(f"Expected hash mismatch for {attr}, but build succeeded")
    return extract_got_hash(res.stderr + "\n" + res.stdout)


def self_test() -> None:
    version, rev = select_latest_stable_tag([
        ("v0.1.9", "aaa"),
        ("v0.1.21", "bbb"),
        ("v0.1.22-rc1", "ccc"),
        ("preview-2026-12-12", "ddd"),
        ("v0.1.4", "eee"),
    ])
    assert (version, rev) == ("0.1.21", "bbb"), (version, rev)
    sample = "error: hash mismatch\n  specified: sha256-AAA=\n  got:    sha256-abc123+XYZ=\n"
    assert extract_got_hash(sample) == "sha256-abc123+XYZ="
    print("PASS update-pin.py self-test")


def main() -> int:
    if "--self-test" in sys.argv:
        self_test()
        return 0

    repo_root = Path.cwd()
    pin_path = repo_root / "packages" / "pin.json"
    pin = json.loads(pin_path.read_text())

    version, rev = select_latest_stable_tag(fetch_tags())
    if pin.get("version") == version and pin.get("rev") == rev and "--force" not in sys.argv:
        print(f"herdr-app is already pinned at v{version} ({rev[:12]}).")
        return 0

    print(f"Updating herdr-app: v{pin.get('version')} -> v{version} ({rev[:12]})")
    pin["version"] = version
    pin["rev"] = rev
    pin["hash"] = FAKE_HASH
    pin["zigDepsHash"] = FAKE_HASH
    pin["cargoHash"] = FAKE_HASH
    pin_path.write_text(json.dumps(pin, indent=2) + "\n")

    system = subprocess.check_output(
        ["nix", "eval", "--impure", "--raw", "--expr", "builtins.currentSystem"],
        text=True,
    ).strip()

    pin["hash"] = probe_fod_hash(repo_root, f".#packages.{system}.herdr-app.src")
    pin_path.write_text(json.dumps(pin, indent=2) + "\n")
    print(f"  src hash:     {pin['hash']}")

    pin["zigDepsHash"] = probe_fod_hash(repo_root, f".#packages.{system}.herdr-app.zigDeps")
    pin_path.write_text(json.dumps(pin, indent=2) + "\n")
    print(f"  zigDepsHash:  {pin['zigDepsHash']}")

    pin["cargoHash"] = probe_fod_hash(repo_root, f".#packages.{system}.herdr-app.cargoDeps")
    pin_path.write_text(json.dumps(pin, indent=2) + "\n")
    print(f"  cargoHash:    {pin['cargoHash']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
