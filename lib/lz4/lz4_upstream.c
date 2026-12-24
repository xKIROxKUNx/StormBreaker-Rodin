// SPDX-License-Identifier: GPL-2.0-only
/*
 * Linux kernel LZ4 compression & decompression backed directly by verbatim
 * upstream LZ4 v1.11.1 in a single translation unit.
 *
 * Exporting the kernel API directly from the upstream TU eliminates all
 * cross-TU wrapper hops and extra PAC frames under CONFIG_LTO_NONE=y, while
 * keeping android15-8 KMI symbol CRCs 100% identical via __GENKSYMS__.
 */

#ifdef __GENKSYMS__

#include <linux/export.h>
#include <linux/lz4.h>

#if IS_ENABLED(CONFIG_LZ4_COMPRESS)
EXPORT_SYMBOL(LZ4_compress_fast);
EXPORT_SYMBOL(LZ4_compress_default);
EXPORT_SYMBOL(LZ4_compress_destSize);
EXPORT_SYMBOL(LZ4_loadDict);
EXPORT_SYMBOL(LZ4_saveDict);
EXPORT_SYMBOL(LZ4_compress_fast_continue);
#endif

#if IS_ENABLED(CONFIG_LZ4_DECOMPRESS)
EXPORT_SYMBOL(LZ4_decompress_safe);
EXPORT_SYMBOL(LZ4_decompress_safe_partial);
EXPORT_SYMBOL(LZ4_decompress_fast);
EXPORT_SYMBOL(LZ4_setStreamDecode);
EXPORT_SYMBOL(LZ4_decompress_safe_continue);
EXPORT_SYMBOL(LZ4_decompress_fast_continue);
EXPORT_SYMBOL(LZ4_decompress_safe_usingDict);
EXPORT_SYMBOL(LZ4_decompress_fast_usingDict);
#endif

#else /* !__GENKSYMS__ */

#include <linux/build_bug.h>
#include <linux/compiler.h>
#include <linux/string.h>
#include <linux/types.h>

#define LZ4_FREESTANDING 1
#define LZ4_DISABLE_DEPRECATE_WARNINGS 1
#define LZ4_STATIC_LINKING_ONLY
#define LZ4_PUBLISH_STATIC_FUNCTIONS 1
#define LZ4LIB_VISIBILITY  static __maybe_unused
#define LZ4_FORCE_INLINE   static __always_inline
#define LZ4_FORCE_NOINLINE static noinline

#define LZ4_memcpy(dst, src, size)  __builtin_memcpy((dst), (src), (size))
#define LZ4_memmove(dst, src, size) __builtin_memmove((dst), (src), (size))
#define LZ4_memset(dst, val, size)  __builtin_memset((dst), (val), (size))

/*
 * Namespace upstream symbols that share names with the exported Linux kernel
 * API so the kernel entry points can live in this same TU with zero wrapper
 * overhead.
 */
#define LZ4_compress_fast             __up_LZ4_compress_fast
#define LZ4_compress_default          __up_LZ4_compress_default
#define LZ4_compress_destSize         __up_LZ4_compress_destSize
#define LZ4_resetStream               __up_LZ4_resetStream
#define LZ4_loadDict                  __up_LZ4_loadDict
#define LZ4_saveDict                  __up_LZ4_saveDict
#define LZ4_compress_fast_continue    __up_LZ4_compress_fast_continue
#define LZ4_decompress_safe           __up_LZ4_decompress_safe
#define LZ4_decompress_safe_partial   __up_LZ4_decompress_safe_partial
#define LZ4_decompress_fast           __up_LZ4_decompress_fast
#define LZ4_setStreamDecode           __up_LZ4_setStreamDecode
#define LZ4_decompress_safe_continue  __up_LZ4_decompress_safe_continue
#define LZ4_decompress_fast_continue  __up_LZ4_decompress_fast_continue
#define LZ4_decompress_safe_usingDict __up_LZ4_decompress_safe_usingDict
#define LZ4_decompress_fast_usingDict __up_LZ4_decompress_fast_usingDict

#include "upstream/lz4.c"

#undef LZ4_compress_fast
#undef LZ4_compress_default
#undef LZ4_compress_destSize
#undef LZ4_resetStream
#undef LZ4_loadDict
#undef LZ4_saveDict
#undef LZ4_compress_fast_continue
#undef LZ4_decompress_safe
#undef LZ4_decompress_safe_partial
#undef LZ4_decompress_fast
#undef LZ4_setStreamDecode
#undef LZ4_decompress_safe_continue
#undef LZ4_decompress_fast_continue
#undef LZ4_decompress_safe_usingDict
#undef LZ4_decompress_fast_usingDict

#undef KB
#undef MB
#undef GB
#undef MIN
#undef MAX
#include <linux/export.h>
#include <linux/module.h>

/* Keep version string in .rodata for build QA verification. */
const char __used __lz4_upstream_version[] = "LZ4-" LZ4_VERSION_STRING;

#if IS_ENABLED(CONFIG_LZ4_COMPRESS)

int LZ4_compress_fast(const char *source, char *dest, int inputSize,
		      int maxOutputSize, int acceleration, void *wrkmem)
{
	LZ4_stream_t *const s = LZ4_initStream(wrkmem, sizeof(LZ4_stream_t));

	BUILD_BUG_ON(sizeof(LZ4_stream_t) != 16416);
	if (unlikely(!s))
		return 0;

	acceleration = LZ4_clampAcceleration(acceleration);
	if (maxOutputSize >= LZ4_COMPRESSBOUND(inputSize))
		return LZ4_compress_fastReset_generic(&s->internal_donotuse,
						      source, dest, inputSize,
						      0, notLimited,
						      acceleration);
	return LZ4_compress_fastReset_generic(&s->internal_donotuse,
					      source, dest, inputSize,
					      maxOutputSize, limitedOutput,
					      acceleration);
}
EXPORT_SYMBOL(LZ4_compress_fast);

int LZ4_compress_default(const char *source, char *dest, int inputSize,
			 int maxOutputSize, void *wrkmem)
{
	LZ4_stream_t *const s = LZ4_initStream(wrkmem, sizeof(LZ4_stream_t));

	if (unlikely(!s))
		return 0;

	if (maxOutputSize >= LZ4_COMPRESSBOUND(inputSize))
		return LZ4_compress_fastReset_generic(&s->internal_donotuse,
						      source, dest, inputSize,
						      0, notLimited,
						      LZ4_ACCELERATION_DEFAULT);
	return LZ4_compress_fastReset_generic(&s->internal_donotuse,
					      source, dest, inputSize,
					      maxOutputSize, limitedOutput,
					      LZ4_ACCELERATION_DEFAULT);
}
EXPORT_SYMBOL(LZ4_compress_default);

int LZ4_compress_destSize(const char *source, char *dest, int *sourceSizePtr,
			  int targetDestSize, void *wrkmem)
{
	return LZ4_compress_destSize_extState(wrkmem, source, dest,
					      sourceSizePtr, targetDestSize,
					      LZ4_ACCELERATION_DEFAULT);
}
EXPORT_SYMBOL(LZ4_compress_destSize);

void LZ4_resetStream(LZ4_stream_t *LZ4_stream)
{
	LZ4_initStream(LZ4_stream, sizeof(*LZ4_stream));
}

int LZ4_loadDict(LZ4_stream_t *LZ4_dict, const char *dictionary, int dictSize)
{
	return __up_LZ4_loadDict(LZ4_dict, dictionary, dictSize);
}
EXPORT_SYMBOL(LZ4_loadDict);

int LZ4_saveDict(LZ4_stream_t *LZ4_dict, char *safeBuffer, int dictSize)
{
	return __up_LZ4_saveDict(LZ4_dict, safeBuffer, dictSize);
}
EXPORT_SYMBOL(LZ4_saveDict);

int LZ4_compress_fast_continue(LZ4_stream_t *LZ4_stream, const char *source,
			       char *dest, int inputSize, int maxOutputSize,
			       int acceleration)
{
	return __up_LZ4_compress_fast_continue(LZ4_stream, source, dest,
					       inputSize, maxOutputSize,
					       acceleration);
}
EXPORT_SYMBOL(LZ4_compress_fast_continue);

#endif /* CONFIG_LZ4_COMPRESS */

#if IS_ENABLED(CONFIG_LZ4_DECOMPRESS)

int LZ4_decompress_safe(const char *source, char *dest, int compressedSize,
			int maxDecompressedSize)
{
	BUILD_BUG_ON(sizeof(LZ4_streamDecode_t) != 32);
	return LZ4_decompress_generic(source, dest, compressedSize,
				      maxDecompressedSize, decode_full_block,
				      noDict, (BYTE *)dest, NULL, 0);
}
EXPORT_SYMBOL(LZ4_decompress_safe);

int LZ4_decompress_safe_partial(const char *src, char *dst, int compressedSize,
				int targetOutputSize, int dstCapacity)
{
	dstCapacity = MIN(targetOutputSize, dstCapacity);
	return LZ4_decompress_generic(src, dst, compressedSize, dstCapacity,
				      partial_decode, noDict, (BYTE *)dst,
				      NULL, 0);
}
EXPORT_SYMBOL(LZ4_decompress_safe_partial);

int LZ4_decompress_fast(const char *source, char *dest, int originalSize)
{
	return LZ4_decompress_unsafe_generic((const BYTE *)source, (BYTE *)dest,
					     originalSize, 0, NULL, 0);
}
EXPORT_SYMBOL(LZ4_decompress_fast);

int LZ4_setStreamDecode(LZ4_streamDecode_t *LZ4_streamDecode,
			const char *dictionary, int dictSize)
{
	return __up_LZ4_setStreamDecode(LZ4_streamDecode, dictionary, dictSize);
}
EXPORT_SYMBOL(LZ4_setStreamDecode);

int LZ4_decompress_safe_continue(LZ4_streamDecode_t *LZ4_streamDecode,
				 const char *source, char *dest,
				 int compressedSize, int maxOutputSize)
{
	return __up_LZ4_decompress_safe_continue(LZ4_streamDecode, source, dest,
						 compressedSize, maxOutputSize);
}
EXPORT_SYMBOL(LZ4_decompress_safe_continue);

int LZ4_decompress_fast_continue(LZ4_streamDecode_t *LZ4_streamDecode,
				 const char *source, char *dest,
				 int originalSize)
{
	return __up_LZ4_decompress_fast_continue(LZ4_streamDecode, source, dest,
						 originalSize);
}
EXPORT_SYMBOL(LZ4_decompress_fast_continue);

int LZ4_decompress_safe_usingDict(const char *source, char *dest,
				  int compressedSize, int maxOutputSize,
				  const char *dictStart, int dictSize)
{
	return __up_LZ4_decompress_safe_usingDict(source, dest, compressedSize,
						  maxOutputSize, dictStart,
						  dictSize);
}
EXPORT_SYMBOL(LZ4_decompress_safe_usingDict);

int LZ4_decompress_fast_usingDict(const char *source, char *dest,
				  int originalSize, const char *dictStart,
				  int dictSize)
{
	return __up_LZ4_decompress_fast_usingDict(source, dest, originalSize,
						  dictStart, dictSize);
}
EXPORT_SYMBOL(LZ4_decompress_fast_usingDict);

#endif /* CONFIG_LZ4_DECOMPRESS */

MODULE_LICENSE("Dual BSD/GPL");
MODULE_DESCRIPTION("LZ4 compressor/decompressor (upstream v1.11.1)");

#endif /* !__GENKSYMS__ */
