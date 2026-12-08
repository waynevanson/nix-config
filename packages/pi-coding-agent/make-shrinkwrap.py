#!/usr/bin/env python3
"""Generate an npm-shrinkwrap.json for the published pi-coding-agent package.

The published tarball no longer ships a lockfile. Instead upstream generates a
dedicated install lock (``packages/coding-agent/install-lock/package-lock.json``)
that pins the exact runtime dependency tree for a given release. That lock is
rooted at an installer package that depends on ``@earendil-works/pi-coding-agent``
itself, so we rewrite its root entry to be the coding-agent package and drop the
self-referential node_modules entry.

Usage: make-shrinkwrap.py <install-lock.json> <package.json> <output.json>
"""

import json
import sys
from pathlib import Path

SELF = "@earendil-works/pi-coding-agent"

# The install lock omits integrity for the internal workspace packages (they are
# generated from the monorepo rather than downloaded). Supply the registry
# hashes so `npm ci` can fetch them reproducibly.
# NOTE: refresh these for every version bump (they are the npm dist.integrity
# values for the matching @earendil-works/* tarballs).
WORKSPACE_INTEGRITY = {
    "@earendil-works/pi-agent-core": "sha512-IPhSF+FRO3aM8A2ClvPeCI69Ysdws9LjZGPSlE6ynn4wFpuovaxT2ANZtELUffpAUn6eOrBT9YOioLiW73I0OQ==",
    "@earendil-works/pi-ai": "sha512-piJgd8RcoF4AmGB2wHXdefCa7ERua9bgnTZTTJNaEfgiTt8Q3mAcvVWSavEk43/S9WG58lK8O36RTJty6EFUDw==",
    "@earendil-works/pi-codemode": "sha512-J7r96VwJZQfVwhLBGh/1aKbBVLsXluwM7ae/3Bx0FYOATq/dzydPcUGa8Fcev5Ew3foquddudSCGAWAQZkw6JA==",
    "@earendil-works/pi-mcp": "sha512-s3vK0TvxuKoK5oWuQhui7XDjn9KA6CYJ1UVZXHMFrj6wISRZAJFnLfHMt7nVZIHbMeflspSOii/sbI2pa1M1yA==",
    "@earendil-works/pi-schema": "sha512-RMqRvlbCUIhTDBd9Jlqpyr2Yn07cDncq0CGGeworZP3Ic/MvEspEnK6zbu+KtCzIO5jfVJ3JJqDFICUXOi7QYg==",
    "@earendil-works/pi-telemetry": "sha512-jqDSA1DXSS7zBdXQGZENjqbs9aG0ph4uqjuCzcYqPmYBUJiAontFUvjTH44MCb4TdHrf4JsjAg+v5Jh6MSDTjA==",
    "@earendil-works/pi-tui": "sha512-e3h1m8G9t3D7YlbqjqrukVurH6aAuzzSepNbyP6b8xsyvxEUNe4IKLbxXKMd5g6nHhwbvgZmp8LeKdFZVan6gw==",
}

ROOT_FIELDS = (
    "license",
    "dependencies",
    "optionalDependencies",
    "peerDependencies",
    "peerDependenciesMeta",
    "bin",
    "engines",
    "os",
    "cpu",
    "libc",
    "overrides",
)


def sorted_object(obj: dict) -> dict:
    return {k: obj[k] for k in sorted(obj)}


def main() -> None:
    install_lock_path, package_json_path, output_path = map(Path, sys.argv[1:4])

    lock = json.loads(install_lock_path.read_text())
    package = json.loads(package_json_path.read_text())
    packages = lock["packages"]

    # Dev dependencies are not part of the install lock, so drop them from the
    # manifest as well; otherwise `npm ci` tries to reconcile them.
    package.pop("devDependencies", None)
    package_json_path.write_text(json.dumps(package, indent="\t") + "\n")

    root = {"name": package["name"], "version": package["version"]}
    for field in ROOT_FIELDS:
        if field in package:
            root[field] = package[field]

    internal = {f"node_modules/{name}": integrity for name, integrity in WORKSPACE_INTEGRITY.items()}

    rewritten = {"": root}
    for path, entry in packages.items():
        if path == "":
            continue
        # The coding-agent itself is the source package, not a dependency.
        if path == f"node_modules/{SELF}":
            continue
        entry.pop("dev", None)
        entry.pop("devOptional", None)
        entry.pop("extraneous", None)
        entry.pop("link", None)
        if path in internal:
            entry.setdefault("integrity", internal[path])
        rewritten[path] = entry

    shrinkwrap = {
        "name": package["name"],
        "version": package["version"],
        "lockfileVersion": 3,
        "requires": True,
        "packages": sorted_object(rewritten),
    }
    output_path.write_text(json.dumps(shrinkwrap, indent="\t") + "\n")


if __name__ == "__main__":
    main()
