#!/usr/bin/env bash
# native/build.sh linux-x86_64|windows-x86_64-gnu <folder>: builds the archive of wgpu-native for that target from the
# sources `prepare.sh` put into <folder>, by upstream's own `make package`, and leaves it in <folder>/out/. The Linux one
# needs Docker. The Windows one runs on Windows, in Git Bash, with MinGW-w64, LLVM and 7-Zip, as GitHub's runners have.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ $# = 2 ] || { echo "usage: native/build.sh linux-x86_64|windows-x86_64-gnu <folder>" >&2; exit 2; }
# shellcheck source=native/versions.sh
. "$here/versions.sh"
name="$1"; cd "$2"; rm -rf out && mkdir out
export WGPU_NATIVE_VERSION ARCHIVE_NAME="wgpu-$name"
archive="$ARCHIVE_NAME-release.zip"

case "$name" in
linux-x86_64)
    export TARGET=x86_64-unknown-linux-gnu LINUX_RUST RUSTUP_VERSION RUSTUP_SHA256
    # Built beside the folder that is passed in, so the container's files of root stay in it.
    docker run --rm -v "$PWD:/src:ro" -v "$PWD/out:/out" -w /tmp \
        -e TARGET -e ARCHIVE_NAME -e WGPU_NATIVE_VERSION -e LINUX_RUST -e RUSTUP_VERSION -e RUSTUP_SHA256 \
        "$LINUX_IMAGE" bash -euo pipefail -c '
            cp -r /src/wgpu-native /src/wgpu-hal .
            curl -fsSLO --retry 5 "https://static.rust-lang.org/rustup/archive/$RUSTUP_VERSION/x86_64-unknown-linux-gnu/rustup-init"
            echo "$RUSTUP_SHA256  rustup-init" | sha256sum -c -
            chmod +x rustup-init && ./rustup-init -y --no-modify-path --profile minimal --default-toolchain "$LINUX_RUST"
            export PATH="/root/.cargo/bin:$PATH" RUSTUP_TOOLCHAIN="$LINUX_RUST"
            dnf install -q -y clang-devel zip
            git config --global --add safe.directory "*"
            rustc -vV; clang --version | sed -n 1p; ldd --version | sed -n 1p
            cd wgpu-native && make package EXTRA_BUILD_ARGS="--target $TARGET --locked"
            cp "dist/$ARCHIVE_NAME-release.zip" /out/'
    ;;
windows-x86_64-gnu)
    export TARGET=x86_64-pc-windows-gnu RUSTUP_TOOLCHAIN="$WINDOWS_RUST"
    rustup toolchain install "$WINDOWS_RUST" --profile minimal --no-self-update --target "$TARGET"
    rustc -vV; x86_64-w64-mingw32-gcc --version | sed -n 1p
    (cd wgpu-native && make package EXTRA_BUILD_ARGS="--target $TARGET --locked")
    cp "wgpu-native/dist/$archive" out/
    ;;
*) echo "no build for $name" >&2; exit 2 ;;
esac

# What upstream's archives don't have: the licences, and what is different in this one.
mkdir -p notes/wgpu-native-meta
cp wgpu-native/LICENSE.MIT wgpu-native/LICENSE.APACHE "$here/CHANGED.txt" notes/wgpu-native-meta/
cp wgpu-hal/LICENSE.MIT notes/wgpu-native-meta/LICENSE.wgpu-hal.MIT
if [ "$name" = linux-x86_64 ]; then
    sudo -n chown "$(id -u):$(id -g)" "out/$archive" 2> /dev/null || true
    (cd notes && zip -q -r "../out/$archive" wgpu-native-meta)
else
    (cd notes && 7z a -tzip "../out/$archive" wgpu-native-meta > /dev/null)
fi
ls -l out
