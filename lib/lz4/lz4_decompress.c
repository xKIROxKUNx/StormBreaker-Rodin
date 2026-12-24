// SPDX-License-Identifier: GPL-2.0-only
/*
 * Preboot inclusion shim for lib/decompress_unlz4.c (when STATIC is defined).
 * Normal kernel builds compile lib/lz4/lz4_upstream.c directly.
 */

#ifdef STATIC
#include <linux/compiler.h>
#include <linux/limits.h>
#include <linux/stddef.h>
#include <linux/types.h>

#define LZ4_FREESTANDING 1
#define LZ4_STATIC_LINKING_ONLY_DISABLE_MEMORY_ALLOCATION 1
#define LZ4_DISABLE_DEPRECATE_WARNINGS 1
#define LZ4_STATIC_LINKING_ONLY
#define LZ4LIB_VISIBILITY  static __maybe_unused
#define LZ4_FORCE_INLINE   static __always_inline
#define LZ4_FORCE_NOINLINE static noinline

#define LZ4_memcpy(dst, src, size)  __builtin_memcpy((dst), (src), (size))
#define LZ4_memmove(dst, src, size) __builtin_memmove((dst), (src), (size))
#define LZ4_memset(dst, val, size)  __builtin_memset((dst), (val), (size))

#include "upstream/lz4.c"
#endif
