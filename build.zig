const std = @import("std");

/// The wgpu-native release every prebuilt archive in `build.zig.zon` comes from.
pub const wgpu_native_version = "v29.0.1.1";

pub fn build(b: *std.Build) !void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const prebuilt = Prebuilt.forTarget(target.result) orelse {
        std.log.err(
            \\zwgpu: no prebuilt wgpu-native {s} archive for target '{s}'.
            \\Supported targets: x86_64-windows-gnu, x86_64-windows-msvc, aarch64-windows-msvc,
            \\                   x86_64-linux, aarch64-linux, x86_64-macos, aarch64-macos.
        , .{ wgpu_native_version, try target.result.zigTriple(b.allocator) });
        return error.UnsupportedTarget;
    };

    // Lazy dependency: only the archive matching the build target is ever fetched.
    const wgpu = try b.dependencyLazy(prebuilt.dependency, .{});

    // translate-c the headers shipped INSIDE the archive so the Zig surface always
    // matches the linked library. `include/wgpu.h` only includes them (plus an MSVC
    // <stdint.h> fix-up for translate-c; see the comment in that file).
    const translate = b.addTranslateC(.{
        .root_source_file = b.path("include/wgpu.h"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    translate.addIncludePath(wgpu.path("include"));

    // Exposed as the package's root module: consumers do `dep.module("root")`.
    const module = translate.addModule("root");
    module.addObjectFile(wgpu.path(b.fmt("lib/{s}", .{prebuilt.static_lib})));
    linkSystemLibraries(module, target.result);

    // Smoke test (`zig build test`): create an instance, request an adapter, print it.
    const smoke_module = b.createModule(.{
        .root_source_file = b.path("src/smoke_test.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "wgpu", .module = module }},
    });
    const smoke = b.addTest(.{ .name = "zwgpu-smoke", .root_module = smoke_module });
    const run_smoke = b.addRunArtifact(smoke);
    // Cross-compiling: still build + link the test (verifies the platform link set),
    // just don't fail because the host cannot execute the foreign binary.
    run_smoke.skip_foreign_checks = true;
    run_smoke.failing_to_execute_foreign_is_an_error = false;
    const test_step = b.step("test", "Build and run the wgpu-native smoke test");
    if (msvc_debug_link_bug(target.result, optimize)) {
        std.log.warn("{s}", .{msvc_debug_link_bug_msg});
        test_step.dependOn(&b.addFail(msvc_debug_link_bug_msg).step);
    } else {
        test_step.dependOn(&run_smoke.step);
    }

    // Default step (`zig build`): compile the translated binding + smoke test for the
    // target as an object, without linking, so it works when cross-compiling from a
    // host that has no target SDK (Zig validates macOS frameworks eagerly). The
    // check module imports the bare translation: no library, no system libs.
    const check_module = b.createModule(.{
        .root_source_file = b.path("src/smoke_test.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "wgpu", .module = translate.createModule() }},
    });
    const check = b.addTest(.{ .name = "zwgpu-check", .root_module = check_module, .emit_object = true });
    b.getInstallStep().dependOn(&check.step);
}

/// Zig 0.17.0-dev.1963: in Debug the compiler builds compiler-rt with the self-hosted
/// x86_64 backend (even when the executable itself uses `-fllvm`), and lld-link then
/// rejects its weak `__udivti3`/`__umodti3`/`__divti3`/`__modti3`/`__extenddftf2` as
/// duplicates of the (also weak) Rust compiler_builtins inside wgpu_native.lib because
/// the Rust archive is scanned first. Release modes build compiler-rt with LLVM and link
/// cleanly (verified with ReleaseSafe and ReleaseFast); so does x86_64-windows-gnu.
fn msvc_debug_link_bug(t: std.Target, optimize: std.builtin.Optimize) bool {
    return t.os.tag == .windows and t.abi == .msvc and optimize == .debug;
}
const msvc_debug_link_bug_msg =
    "zwgpu: Debug builds cannot link wgpu_native.lib on *-windows-msvc with this Zig " ++
    "(compiler-rt's weak 128-bit helpers are reported as duplicates of Rust's); " ++
    "use -Doptimize=ReleaseSafe/ReleaseFast/ReleaseSmall or the *-windows-gnu target.";

/// Which `build.zig.zon` dependency (wgpu-native release archive) serves a target,
/// and the static library file name inside its `lib/` directory.
const Prebuilt = struct {
    dependency: []const u8,
    static_lib: []const u8,

    fn forTarget(t: std.Target) ?Prebuilt {
        return switch (t.os.tag) {
            .windows => switch (t.cpu.arch) {
                .x86_64 => switch (t.abi) {
                    .gnu => .{ .dependency = "wgpu_windows_x86_64_gnu", .static_lib = "libwgpu_native.a" },
                    .msvc => .{ .dependency = "wgpu_windows_x86_64_msvc", .static_lib = "wgpu_native.lib" },
                    else => null,
                },
                .aarch64 => switch (t.abi) {
                    .msvc => .{ .dependency = "wgpu_windows_aarch64_msvc", .static_lib = "wgpu_native.lib" },
                    else => null,
                },
                else => null,
            },
            .linux => switch (t.cpu.arch) {
                .x86_64 => .{ .dependency = "wgpu_linux_x86_64", .static_lib = "libwgpu_native.a" },
                .aarch64 => .{ .dependency = "wgpu_linux_aarch64", .static_lib = "libwgpu_native.a" },
                else => null,
            },
            .macos => switch (t.cpu.arch) {
                .x86_64 => .{ .dependency = "wgpu_macos_x86_64", .static_lib = "libwgpu_native.a" },
                .aarch64 => .{ .dependency = "wgpu_macos_aarch64", .static_lib = "libwgpu_native.a" },
                else => null,
            },
            else => null,
        };
    }
};

/// The platform libraries the static wgpu-native archive needs at link time.
fn linkSystemLibraries(m: *std.Build.Module, t: std.Target) void {
    // Plain OS libraries: never go through pkg-config.
    const os_lib: std.Build.Module.LinkSystemLibraryOptions = .{ .use_pkg_config = .no };
    switch (t.os.tag) {
        .windows => {
            // Verified by linking with NO system libraries and reading the undefined
            // symbols: the Rust build embeds raw-dylib import stubs for d3d12/dxgi/
            // d3dcompiler/opengl32/bcrypt/ntdll/propsys/..., so only Rust std's classic
            // imports remain: Winsock (ws2_32) and GetUserProfileDirectoryW (userenv).
            for ([_][]const u8{ "ws2_32", "userenv" }) |lib| m.linkSystemLibrary(lib, os_lib);
            // The MinGW build unwinds through libgcc's `_Unwind_*` / `_GCC_specific_handler`;
            // Zig's bundled libunwind provides them.
            if (t.abi == .gnu) m.linkSystemLibrary("unwind", os_lib);
        },
        .linux => {
            for ([_][]const u8{ "m", "dl", "pthread" }) |lib| m.linkSystemLibrary(lib, os_lib);
            // Verified by cross-linking: the only symbols libc does not cover are the
            // `_Unwind_*` family (Rust panics/backtraces); Zig's bundled libunwind
            // provides them, so no libgcc_s / libstdc++ from the host is needed.
            m.linkSystemLibrary("unwind", os_lib);
        },
        .macos => for ([_][]const u8{
            "Metal", "QuartzCore", "CoreFoundation", "Foundation", "IOKit", "IOSurface",
        }) |framework| m.linkFramework(framework, .{}),
        else => unreachable, // filtered by Prebuilt.forTarget
    }
}
