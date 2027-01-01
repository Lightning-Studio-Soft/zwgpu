#!/usr/bin/env bash
# native/compare.sh <folder with our archives> [folder for upstream's]: what is different between our archives of
# wgpu-native and upstream's of the same version. It fails where a program built on upstream's could not use ours: a
# function that is gone, something new that the system has to have, a newer glibc, a changed header, a library of quite
# another size. Needs binutils, for
# the Windows libraries binutils-mingw-w64-x86-64, and unzip.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=native/versions.sh
. "$here/versions.sh"
ours="$(cd "$1" && pwd)"; theirs="${2:-$(mktemp -d)}"; mkdir -p "$theirs"; theirs="$(cd "$theirs" && pwd)"
for t in nm objdump x86_64-w64-mingw32-nm x86_64-w64-mingw32-objdump unzip; do command -v "$t" > /dev/null || { echo "native/compare.sh needs $t" >&2; exit 2; }; done
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
bad=0
fail() { echo "- **$***"; bad=1; }

# same <what> <file of theirs> <file of ours>: two sorted lists.
same() {
    if cmp -s "$2" "$3"; then echo "- $1: the same $(wc -l < "$2")"; return; fi
    fail "$1: $(comm -23 "$2" "$3" | wc -l) gone, $(comm -13 "$2" "$3" | wc -l) new"
    comm -23 "$2" "$3" | sed -n 1,20p | sed 's/^/    - gone: /'; comm -13 "$2" "$3" | sed -n 1,20p | sed 's/^/    - new: /'
}
# What a static library needs from outside: asked for in it, and defined nowhere in it.
needs() { "$1" "$2" 2> /dev/null | awk 'NF == 2 && ($1 == "U") {print $2}' | LC_ALL=C sort -u > "$work/u"
    "$1" --defined-only "$2" 2> /dev/null | awk 'NF == 3 {print $3}' | LC_ALL=C sort -u > "$work/d"; LC_ALL=C comm -23 "$work/u" "$work/d"; }
# The functions of the C API it defines. (Rust's own names carry a hash that differs from build to build.)
api() { "$1" --defined-only --extern-only "$2" 2> /dev/null | awk 'NF == 3 && $2 == "T" && $3 ~ /^wgpu[A-Z]/ {print $3}' | LC_ALL=C sort -u; }

for name in linux-x86_64 windows-x86_64-gnu; do
    zip="wgpu-$name-release.zip"; [ -f "$ours/$zip" ] || continue
    sum="UPSTREAM_SHA256_${name//-/_}"
    [ -f "$theirs/$zip" ] || curl -fsSL --retry 5 "$UPSTREAM/$zip" -o "$theirs/$zip"
    echo "${!sum}  $theirs/$zip" | sha256sum -c --quiet -
    for side in ours theirs; do mkdir -p "$work/$name/$side"; unzip -q "${!side}/$zip" -d "$work/$name/$side"; done
    o="$work/$name/ours" t="$work/$name/theirs"
    echo "## $name"; echo
    echo "| file | upstream | ours |"; echo "|---|---|---|"
    { (cd "$t" && find . -type f); (cd "$o" && find . -type f); } | sed 's/^\.\///' | LC_ALL=C sort -u | while read -r f; do
        size() { if [ -f "$1" ]; then wc -c < "$1" | tr -d ' '; else echo none; fi; }
        echo "| $f | $(size "$t/$f") | $(size "$o/$f") |"; done
    echo
    (cd "$t" && find . -type f) | while read -r f; do [ -f "$o/$f" ] || echo "$f"; done > "$work/gone"
    # The same code in about as many bytes: a backend that is missing would show here.
    for f in "$t"/lib/*; do a=$(wc -c < "$f") b=$(wc -c < "$o/lib/${f##*/}" 2> /dev/null || echo 0)
        [ $(( (b > a ? b - a : a - b) * 50 )) -le "$a" ] || fail "lib/${f##*/} has $b bytes, upstream's $a: more than 2 % apart"; done
    [ ! -s "$work/gone" ] || fail "files that are gone: $(tr '\n' ' ' < "$work/gone")"
    for f in include/webgpu/webgpu.h include/webgpu/wgpu.h wgpu-native-meta/webgpu.yml wgpu-native-meta/wgpu-native-git-tag; do
        # Upstream's Windows checkout ends its lines the Windows way.
        if cmp -s <(tr -d '\r' < "$t/$f") <(tr -d '\r' < "$o/$f"); then echo "- $f: the same"; else fail "$f differs"; fi; done

    nm=nm dump=objdump lib=libwgpu_native.a
    [ "$name" = linux-x86_64 ] || { nm=x86_64-w64-mingw32-nm dump=x86_64-w64-mingw32-objdump; }
    for side in ours theirs; do api "$nm" "$work/$name/$side/lib/$lib" > "$work/$side.api"; needs "$nm" "$work/$name/$side/lib/$lib" > "$work/$side.needs"; done
    same "functions of the static library" "$work/theirs.api" "$work/ours.api"
    same "names the static library needs from the system" "$work/theirs.needs" "$work/ours.needs"
    if [ "$name" = linux-x86_64 ]; then
        for side in ours theirs; do so="$work/$name/$side/lib/libwgpu_native.so"
            nm -D --defined-only "$so" | awk '{print $NF}' | LC_ALL=C sort -u > "$work/$side.api"
            nm -D --undefined-only "$so" | awk '{print $NF}' | LC_ALL=C sort -u > "$work/$side.needs"
            objdump -p "$so" | awk '$1 == "NEEDED" {print $2}' | LC_ALL=C sort -u > "$work/$side.libs"
            grep -o 'GLIBC_[0-9.]*' "$work/$side.needs" | sort -u -V | tail -1 > "$work/$side.glibc"; done
        same "functions of the shared library" "$work/theirs.api" "$work/ours.api"
        same "names the shared library needs from the system" "$work/theirs.needs" "$work/ours.needs"
        same "libraries it needs" "$work/theirs.libs" "$work/ours.libs"
        t_c="$(cat "$work/theirs.glibc")" o_c="$(cat "$work/ours.glibc")"
        echo "- newest glibc that the shared library asks for: upstream ${t_c#GLIBC_}, ours ${o_c#GLIBC_}"
        [ "$(printf '%s\n' "$t_c" "$o_c" | sort -V | tail -1)" = "$t_c" ] || fail "that is newer than upstream's"
    else
        for side in ours theirs; do dll="$work/$name/$side/lib/wgpu_native.dll"
            "$dump" -p "$dll" | awk '/\[Ordinal\/Name Pointer\] Table/ {on=1; next} on && /^\t\[/ {print $NF} on && NF == 0 {on=0}' | LC_ALL=C sort -u > "$work/$side.api"
            "$dump" -p "$dll" | awk '/DLL Name:/ {d=tolower($3)} /^\t[0-9a-f]+ / && d {print d, $NF}' | LC_ALL=C sort -u > "$work/$side.needs"; done
        same "functions of the DLL" "$work/theirs.api" "$work/ours.api"
        same "functions it takes from Windows" "$work/theirs.needs" "$work/ours.needs"
    fi
    echo "- compiler: upstream $(grep -a -o -m1 'rustc version [0-9.]*' "$t/lib/$lib" | sed -n 1p), ours $(grep -a -o -m1 'rustc version [0-9.]*' "$o/lib/$lib" | sed -n 1p)"
    echo "- SHA-256 of our archive: \`$(sha256sum "$ours/$zip" | cut -c1-64)\`"; echo
done
exit $bad
