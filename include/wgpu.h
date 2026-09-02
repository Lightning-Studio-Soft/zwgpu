/*
 * zwgpu root header for translate-c.
 *
 * Only the headers shipped inside the fetched wgpu-native release archive are
 * translated (build.zig adds the archive's include/ directory); this file declares
 * nothing of its own.
 *
 * It exists to work around one translate-c limitation on the *-windows-msvc
 * targets: MSVC's <stdint.h> spells its limits with Microsoft-only integer
 * suffixes (127i8, 0xffffffffui32, 0xffffffffffffffffui64, ...) which translate-c
 * rejects, and webgpu.h defines WGPU_STRLEN, WGPU_WHOLE_SIZE, WGPU_WHOLE_MAP_SIZE,
 * WGPU_DEPTH_SLICE_UNDEFINED, WGPU_LIMIT_U32_UNDEFINED, WGPU_LIMIT_U64_UNDEFINED,
 * ... in terms of SIZE_MAX / UINT32_MAX / UINT64_MAX. Translated macros reference
 * each other by name, so redefining the base limits with portable literals repairs
 * every dependent constant. The GNU/Linux/macOS headers need nothing.
 */
#include <webgpu/webgpu.h>
#include <webgpu/wgpu.h>

#if defined(_MSC_VER)
#undef INT8_MIN
#undef INT16_MIN
#undef INT32_MIN
#undef INT64_MIN
#undef INT8_MAX
#undef INT16_MAX
#undef INT32_MAX
#undef INT64_MAX
#undef UINT8_MAX
#undef UINT16_MAX
#undef UINT32_MAX
#undef UINT64_MAX
#undef SIZE_MAX
#define INT8_MIN (-127 - 1)
#define INT16_MIN (-32767 - 1)
#define INT32_MIN (-2147483647 - 1)
#define INT64_MIN (-9223372036854775807LL - 1)
#define INT8_MAX 127
#define INT16_MAX 32767
#define INT32_MAX 2147483647
#define INT64_MAX 9223372036854775807LL
#define UINT8_MAX 0xff
#define UINT16_MAX 0xffff
#define UINT32_MAX 0xffffffffU
#define UINT64_MAX 0xffffffffffffffffULL
#if defined(_WIN64)
#define SIZE_MAX UINT64_MAX
#else
#define SIZE_MAX UINT32_MAX
#endif
#endif /* _MSC_VER */
