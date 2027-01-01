## [0.2.1] - 2027-01-01

### 🐛 Bug Fixes

- A graphics card that is busy for more than a second no longer ends the program: on x86_64 Windows (gnu) and x86_64
  Linux `wgpuSurfaceGetCurrentTexture` says `Timeout`, and the program asks again. These two are now our own builds of
  wgpu-native v29.0.1.1 with wgpu's two later repairs put onto it, made on GitHub from the upstream tag
  (`native/README.md`). The functions, the headers and the oldest glibc (2.28) are the same as upstream's. The other
  five archives are still upstream's.

## [0.2.0] - 2026-09-02

### 🚀 Features

- Prebuilt wgpu-native v29.0.1.1 per target, Zig master build
  - Windows (x86_64 gnu + msvc, aarch64 msvc), Linux (x86_64, aarch64) and macOS
    (x86_64, aarch64) release archives are lazy dependencies: only the one matching the
    build target is fetched. No `/usr/local` install, no `gcc_s`/`stdc++`.
  - The headers inside the fetched archive are translated (so the Zig surface always
    matches the linked library) and the static library is linked with the platform
    libraries it actually needs, verified by linking: Windows `ws2_32` + `userenv`
    (+ Zig's libunwind on gnu); Linux `m`, `dl`, `pthread` + Zig's libunwind; macOS
    frameworks Metal, QuartzCore, CoreFoundation, Foundation, IOKit, IOSurface.
  - `zig build test` runs a smoke test (creates an instance, requests an adapter with
    `WGPUCallbackMode_AllowProcessEvents`, prints the adapter); `zig build` compiles the
    binding for the target without linking, so it cross-compiles without a target SDK.
  - Requires Zig 0.17.0-dev.1963+e00c6c439 or newer (`dependencyLazy`,
    `std.builtin.Optimize` literals, project-local `zig-pkg/`).

### ⚠️ Known limitations

- `*-windows-msvc` Debug builds fail to link: this Zig builds compiler-rt with the
  self-hosted backend and lld-link reports its weak `__udivti3`/`__umodti3`/`__divti3`/
  `__modti3`/`__extenddftf2` as duplicates of Rust's compiler_builtins in
  `wgpu_native.lib`. Use a release optimize mode (verified) or the `*-windows-gnu` target.
- v29 headers: `WGPUBufferUsageFlags` is gone, use `WGPUBufferUsage`.

## [0.1.0] - 2026-05-03

### 🐛 Bug Fixes

- Set min zig version to 0.17.0 and add tag task

### 💼 Other

- Wgpu-native translate-c Zig package
