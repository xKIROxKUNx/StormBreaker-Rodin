// SPDX-License-Identifier: GPL-2.0-only
/*
 * Linux kernel LZ4HC compression backed directly by verbatim upstream LZ4HC
 * v1.11.1 in a single translation unit.
 *
 * Uses LZ4_STREAMHC_EXTSIZE (pre-allocated in wrkmem via LZ4HC_MEM_COMPRESS)
 * for levels >= 10, and enables LZ4HC_HEAPMODE=1 backed by kvmalloc(GFP_NOFS)
 * as a safe fallback so LZ4HC_compress_optimal never places a 64 KiB array on
 * the kernel stack.
 */

#ifdef __GENKSYMS__

#include <linux/export.h>
#include <linux/lz4.h>

EXPORT_SYMBOL(LZ4_compress_HC);
EXPORT_SYMBOL(LZ4_resetStreamHC);
EXPORT_SYMBOL(LZ4_loadDictHC);
EXPORT_SYMBOL(LZ4_compress_HC_continue);
EXPORT_SYMBOL(LZ4_saveDictHC);

#else /* !__GENKSYMS__ */

#include <linux/build_bug.h>
#include <linux/compiler.h>
#include <linux/mm.h>
#include <linux/slab.h>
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
 * Pre-include upstream lz4.h under LZ4_FREESTANDING=1, then re-enable
 * LZ4HC_HEAPMODE with kernel allocators so optimal-parser fallback uses
 * kvmalloc instead of a 64 KiB stack frame.
 */
#include "upstream/lz4.h"

#undef LZ4HC_HEAPMODE
#define LZ4HC_HEAPMODE 1
#undef LZ4_STATIC_LINKING_ONLY_DISABLE_MEMORY_ALLOCATION
#define LZ4_USER_MEMORY_FUNCTIONS 1

#define LZ4_malloc __lz4hc_up_malloc
#define LZ4_calloc __lz4hc_up_calloc
#define LZ4_free   __lz4hc_up_free

static __maybe_unused void *__lz4hc_up_malloc(size_t s)
{
	return kvmalloc(s, GFP_NOFS);
}

static __maybe_unused void *__lz4hc_up_calloc(size_t n, size_t s)
{
	return kvcalloc(n, s, GFP_NOFS);
}

static __maybe_unused void __lz4hc_up_free(void *p)
{
	kvfree(p);
}

#define LZ4_compress_HC          __up_LZ4_compress_HC
#define LZ4_resetStreamHC        __up_LZ4_resetStreamHC
#define LZ4_loadDictHC           __up_LZ4_loadDictHC
#define LZ4_compress_HC_continue __up_LZ4_compress_HC_continue
#define LZ4_saveDictHC           __up_LZ4_saveDictHC

#include "upstream/lz4hc.c"

#undef LZ4_compress_HC
#undef LZ4_resetStreamHC
#undef LZ4_loadDictHC
#undef LZ4_compress_HC_continue
#undef LZ4_saveDictHC

#undef KB
#undef MB
#undef GB
#undef MIN
#undef MAX
#include <linux/export.h>
#include <linux/module.h>

/* Provided locally because lz4hc.c includes lz4.c with LZ4_COMMONDEFS_ONLY. */
static int LZ4_compressBound(int isize)
{
	return LZ4_COMPRESSBOUND(isize);
}

int LZ4_compress_HC(const char *src, char *dst, int srcSize, int dstCapacity,
		    int compressionLevel, void *wrkmem)
{
	LZ4_streamHC_t *ctx;

	BUILD_BUG_ON(sizeof(LZ4_streamHC_t) != 262200);
	BUILD_BUG_ON(LZ4_STREAMHC_EXTSIZE != 327784);

	ctx = LZ4_initStreamHC(wrkmem, LZ4_STREAMHC_EXTSIZE);
	if (unlikely(!ctx))
		return 0;

	return LZ4_compress_HC_extStateHC_fastReset(ctx, src, dst, srcSize,
						    dstCapacity,
						    compressionLevel);
}
EXPORT_SYMBOL(LZ4_compress_HC);

void LZ4_resetStreamHC(LZ4_streamHC_t *LZ4_streamHCPtr, int compressionLevel)
{
	__up_LZ4_resetStreamHC(LZ4_streamHCPtr, compressionLevel);
}
EXPORT_SYMBOL(LZ4_resetStreamHC);

int LZ4_loadDictHC(LZ4_streamHC_t *LZ4_streamHCPtr, const char *dictionary,
		   int dictSize)
{
	return __up_LZ4_loadDictHC(LZ4_streamHCPtr, dictionary, dictSize);
}
EXPORT_SYMBOL(LZ4_loadDictHC);

int LZ4_compress_HC_continue(LZ4_streamHC_t *LZ4_streamHCPtr,
			     const char *source, char *dest, int inputSize,
			     int maxOutputSize)
{
	return __up_LZ4_compress_HC_continue(LZ4_streamHCPtr, source, dest,
					     inputSize, maxOutputSize);
}
EXPORT_SYMBOL(LZ4_compress_HC_continue);

int LZ4_saveDictHC(LZ4_streamHC_t *LZ4_streamHCPtr, char *safeBuffer,
		   int dictSize)
{
	return __up_LZ4_saveDictHC(LZ4_streamHCPtr, safeBuffer, dictSize);
}
EXPORT_SYMBOL(LZ4_saveDictHC);

MODULE_LICENSE("Dual BSD/GPL");
MODULE_DESCRIPTION("LZ4 HC compressor (upstream v1.11.1)");

#endif /* !__GENKSYMS__ */
