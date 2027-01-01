#!/usr/bin/env bash
# native/prepare.sh <folder>: puts the sources that our wgpu-native is built from into <folder>, each checked:
# wgpu-native/ (upstream's tag) and wgpu-hal/ (the crate its Cargo.lock names), with the two patches of this folder.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ $# = 1 ] || { echo "usage: native/prepare.sh <folder>" >&2; exit 2; }
# shellcheck source=native/versions.sh
. "$here/versions.sh"
sha256() { if command -v sha256sum > /dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -c1-64; }

mkdir -p "$1" && cd "$1"
rm -rf wgpu-native wgpu-hal
# The tag names the archive (`git describe`), the commit says that it is still the one we looked at.
git -c core.autocrlf=false -c advice.detachedHead=false clone -q --depth 1 -b "$WGPU_NATIVE_VERSION" \
    -c core.autocrlf=false https://github.com/gfx-rs/wgpu-native.git wgpu-native
got="$(git -C wgpu-native rev-parse HEAD)"
[ "$got" = "$WGPU_NATIVE_COMMIT" ] || { echo "wgpu-native $WGPU_NATIVE_VERSION is $got, not $WGPU_NATIVE_COMMIT" >&2; exit 1; }
git -C wgpu-native -c core.autocrlf=false submodule --quiet update --init --depth 1 ffi/webgpu-headers

crate="wgpu-hal-$WGPU_HAL_VERSION"
curl -fsSL --retry 5 "https://static.crates.io/crates/wgpu-hal/$crate.crate" -o "$crate.crate"
want="$(sed -n '/^name = "wgpu-hal"/,/^$/s/^checksum = "\(.*\)"/\1/p' wgpu-native/Cargo.lock)"
got="$(sha256 "$crate.crate")"
[ -n "$want" ] && [ "$got" = "$want" ] || { echo "$crate is $got, upstream's Cargo.lock names $want" >&2; exit 1; }
tar -xzf "$crate.crate" && mv "$crate" wgpu-hal && rm "$crate.crate"

# No fuzz: a patch that no longer fits to the line is for a person to look at.
patch -d wgpu-hal -p1 --fuzz=0 --no-backup-if-mismatch < "$here/wgpu-hal-$WGPU_HAL_VERSION.patch"
patch -d wgpu-native -p1 --fuzz=0 --no-backup-if-mismatch < "$here/wgpu-native-$WGPU_NATIVE_VERSION.patch"
echo "the sources are in $(pwd)"
