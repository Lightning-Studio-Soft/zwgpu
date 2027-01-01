# shellcheck shell=bash disable=SC2034
# What our wgpu-native is built from, and with what: the same as upstream's own archives of this version. Their
# libraries name their compiler, and upstream's two are not the same one.
WGPU_NATIVE_VERSION=v29.0.1.1
WGPU_NATIVE_COMMIT=6aed50955d934ac36049ba8d002034841633ae02
WGPU_HAL_VERSION=29.0.3
# Linux: in a container of AlmaLinux 8, whose glibc is 2.28, as it was on the day of upstream's release.
LINUX_RUST=1.93.1
LINUX_IMAGE=quay.io/pypa/manylinux_2_28_x86_64:2026.06.21-2@sha256:a694e7d81cdc90b1a3f4e8207d95d63a226df973dbd681a3b31599e90dd9436d
RUSTUP_VERSION=1.28.2
RUSTUP_SHA256=20a06e644b0d9bd2fbdbfd52d42540bdde820ea7df86e92e533c073da0cdd43c
WINDOWS_RUST=1.91.1
# Upstream's archives, to compare ours with.
UPSTREAM=https://github.com/gfx-rs/wgpu-native/releases/download/v29.0.1.1
UPSTREAM_SHA256_linux_x86_64=95a4d90c071005a98d03eab348beaa6b07e16eb00d1dcdb9f8348f75eb97ec5a
UPSTREAM_SHA256_windows_x86_64_gnu=d471e3614733c1d4ddd61bfd19868356477d0d37bf531bf8c6cb64a7f579bd2a
