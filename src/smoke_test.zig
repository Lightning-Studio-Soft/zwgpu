//! Smoke test for the zwgpu binding: links the prebuilt wgpu-native static library,
//! creates an instance, requests an adapter the way the consumers do
//! (`WGPUCallbackMode_AllowProcessEvents` + a `wgpuInstanceProcessEvents` loop)
//! and prints what it found.
const std = @import("std");
const wgpu = @import("wgpu");

test "wgpu-native: library version and instance creation" {
    const v = wgpu.wgpuGetVersion();
    std.debug.print("wgpu-native {d}.{d}.{d}.{d}\n", .{ v >> 24 & 0xff, v >> 16 & 0xff, v >> 8 & 0xff, v & 0xff });

    const instance = wgpu.wgpuCreateInstance(null);
    try std.testing.expect(instance != null);
    wgpu.wgpuInstanceRelease(instance);
}

test "wgpu-native: request an adapter and print it" {
    const instance = wgpu.wgpuCreateInstance(null);
    try std.testing.expect(instance != null);
    defer wgpu.wgpuInstanceRelease(instance);

    var result: AdapterResult = .{};
    _ = wgpu.wgpuInstanceRequestAdapter(instance, &.{
        .powerPreference = wgpu.WGPUPowerPreference_HighPerformance,
        .backendType = wgpu.WGPUBackendType_Undefined,
    }, .{
        .mode = wgpu.WGPUCallbackMode_AllowProcessEvents,
        .callback = &onAdapter,
        .userdata1 = @ptrCast(&result),
    });
    while (!result.done) wgpu.wgpuInstanceProcessEvents(instance);

    if (result.status != wgpu.WGPURequestAdapterStatus_Success or result.adapter == null) {
        std.debug.print("no adapter available (status {d}: {s}); instance creation succeeded\n", .{ result.status, result.message() });
        return error.SkipZigTest;
    }
    defer wgpu.wgpuAdapterRelease(result.adapter);

    var info: wgpu.WGPUAdapterInfo = .{};
    try std.testing.expect(wgpu.wgpuAdapterGetInfo(result.adapter, &info) == wgpu.WGPUStatus_Success);
    defer wgpu.wgpuAdapterInfoFreeMembers(info);

    std.debug.print("adapter: \"{s}\" vendor=\"{s}\" backend={s} type={s} vendorID=0x{x} deviceID=0x{x}\n", .{
        view(info.device),
        view(info.vendor),
        backendName(info.backendType),
        adapterTypeName(info.adapterType),
        info.vendorID,
        info.deviceID,
    });
    try std.testing.expect(info.backendType != wgpu.WGPUBackendType_Undefined);
}

const AdapterResult = struct {
    done: bool = false,
    status: wgpu.WGPURequestAdapterStatus = 0,
    adapter: wgpu.WGPUAdapter = null,
    message_buf: [256]u8 = undefined,
    message_len: usize = 0,

    fn message(r: *const AdapterResult) []const u8 {
        return r.message_buf[0..r.message_len];
    }
};

fn onAdapter(
    status: wgpu.WGPURequestAdapterStatus,
    adapter: wgpu.WGPUAdapter,
    msg: wgpu.WGPUStringView,
    userdata1: ?*anyopaque,
    userdata2: ?*anyopaque,
) callconv(.c) void {
    _ = userdata2;
    const result: *AdapterResult = @ptrCast(@alignCast(userdata1));
    result.status = status;
    result.adapter = adapter;
    const text = view(msg);
    result.message_len = @min(text.len, result.message_buf.len);
    @memcpy(result.message_buf[0..result.message_len], text[0..result.message_len]);
    result.done = true;
}

/// A `WGPUStringView` as a Zig slice (`WGPU_STRLEN` means NUL-terminated).
fn view(sv: wgpu.WGPUStringView) []const u8 {
    if (sv.data == null) return "";
    if (sv.length == wgpu.WGPU_STRLEN) return std.mem.span(@as([*:0]const u8, @ptrCast(sv.data)));
    return sv.data[0..sv.length];
}

fn backendName(t: wgpu.WGPUBackendType) []const u8 {
    return switch (t) {
        wgpu.WGPUBackendType_Null => "Null",
        wgpu.WGPUBackendType_WebGPU => "WebGPU",
        wgpu.WGPUBackendType_D3D11 => "D3D11",
        wgpu.WGPUBackendType_D3D12 => "D3D12",
        wgpu.WGPUBackendType_Metal => "Metal",
        wgpu.WGPUBackendType_Vulkan => "Vulkan",
        wgpu.WGPUBackendType_OpenGL => "OpenGL",
        wgpu.WGPUBackendType_OpenGLES => "OpenGLES",
        else => "Undefined",
    };
}

fn adapterTypeName(t: wgpu.WGPUAdapterType) []const u8 {
    return switch (t) {
        wgpu.WGPUAdapterType_DiscreteGPU => "DiscreteGPU",
        wgpu.WGPUAdapterType_IntegratedGPU => "IntegratedGPU",
        wgpu.WGPUAdapterType_CPU => "CPU",
        else => "Unknown",
    };
}
