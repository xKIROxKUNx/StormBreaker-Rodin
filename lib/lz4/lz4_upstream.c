// SPDX-License-Identifier: GPL-2.0-only
/*
 * Kernel freestanding compilation unit for verbatim upstream LZ4 (v1.11.1).
 *
 * Exposes only private __lz4_up_* entry points so the public kernel API and
 * android15-8 KMI exports remain cleanly isolated in lz4_compress.c and
 * lz4_decompress.c.
 */

#include <linux/build_bug.h>
#include <linux/compiler.h>
#include <linux/string.h>
#include <linux/types.h>

#include "lz4_upstream_internal.h"

#define LZ4_FREESTANDING 1
#define LZ4_DISABLE_DEPRECATE_WARNINGS 1
#define LZ4_STATIC_LINKING_ONLY
#define LZ4_PUBLISH_STATIC_FUNCTIONS 1
#define LZ4LIB_VISIBILITY static __maybe_unused
#define LZ4_FORCE_INLINE   static __always_inline
#define LZ4_FORCE_NOINLINE static noinline

#define LZ4_memcpy(dst, src, size) __builtin_memcpy((dst), (src), (size))
#define LZ4_memmove(dst, src, size) __builtin_memmove((dst), (src), (size))
#define LZ4_memset(dst, val, size) __builtin_memset((dst), (val), (size))

#include "upstream/lz4.c"

/* Keep version string in .rodata for build QA verification. */
const char __used __lz4_upstream_version[] = "LZ4-" LZ4_VERSION_STRING;

int __lz4_up_compress_fast_extState(void *state, const char *src, char *dst,
				    int srcSize, int dstCapacity,
				    int acceleration)
{
	BUILD_BUG_ON(sizeof(LZ4_stream_t) != 16416);
	return LZ4_compress_fast_extState(state, src, dst, srcSize,
					  dstCapacity, acceleration);
}

int __lz4_up_compress_destSize_extState(void *state, const char *src, char *dst,
					int *srcSizePtr, int targetDstSize,
					int acceleration)
{
	return LZ4_compress_destSize_extState(state, src, dst, srcSizePtr,
					      targetDstSize, acceleration);
}

void __lz4_up_resetStream(void *streamPtr, size_t size)
{
	LZ4_initStream(streamPtr, size);
}

int __lz4_up_loadDict(void *streamPtr, const char *dictionary, int dictSize)
{
	return LZ4_loadDict((LZ4_stream_t *)streamPtr, dictionary, dictSize);
}

int __lz4_up_saveDict(void *streamPtr, char *safeBuffer, int dictSize)
{
	return LZ4_saveDict((LZ4_stream_t *)streamPtr, safeBuffer, dictSize);
}

int __lz4_up_compress_fast_continue(void *streamPtr, const char *src, char *dst,
				    int srcSize, int maxDstSize,
				    int acceleration)
{
	return LZ4_compress_fast_continue((LZ4_stream_t *)streamPtr, src, dst,
					  srcSize, maxDstSize, acceleration);
}

int __lz4_up_decompress_safe(const char *src, char *dst, int compressedSize,
			     int dstCapacity)
{
	BUILD_BUG_ON(sizeof(LZ4_streamDecode_t) != 32);
	return LZ4_decompress_safe(src, dst, compressedSize, dstCapacity);
}

int __lz4_up_decompress_safe_partial(const char *src, char *dst,
				     int compressedSize, int targetOutputSize,
				     int dstCapacity)
{
	return LZ4_decompress_safe_partial(src, dst, compressedSize,
					   targetOutputSize, dstCapacity);
}

int __lz4_up_decompress_fast(const char *src, char *dst, int originalSize)
{
	return LZ4_decompress_fast(src, dst, originalSize);
}

int __lz4_up_setStreamDecode(void *streamDecode, const char *dictionary,
			     int dictSize)
{
	return LZ4_setStreamDecode((LZ4_streamDecode_t *)streamDecode,
				   dictionary, dictSize);
}

int __lz4_up_decompress_safe_continue(void *streamDecode, const char *src,
				      char *dst, int compressedSize,
				      int dstCapacity)
{
	return LZ4_decompress_safe_continue((LZ4_streamDecode_t *)streamDecode,
					    src, dst, compressedSize,
					    dstCapacity);
}

int __lz4_up_decompress_fast_continue(void *streamDecode, const char *src,
				      char *dst, int originalSize)
{
	return LZ4_decompress_fast_continue((LZ4_streamDecode_t *)streamDecode,
					    src, dst, originalSize);
}

int __lz4_up_decompress_safe_usingDict(const char *src, char *dst,
				       int compressedSize, int dstCapacity,
				       const char *dictStart, int dictSize)
{
	return LZ4_decompress_safe_usingDict(src, dst, compressedSize,
					     dstCapacity, dictStart, dictSize);
}

int __lz4_up_decompress_fast_usingDict(const char *src, char *dst,
				       int originalSize, const char *dictStart,
				       int dictSize)
{
	return LZ4_decompress_fast_usingDict(src, dst, originalSize,
					     dictStart, dictSize);
}
