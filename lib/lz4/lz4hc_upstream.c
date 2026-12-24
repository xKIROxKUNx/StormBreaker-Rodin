// SPDX-License-Identifier: GPL-2.0-only
/*
 * Kernel freestanding compilation unit for verbatim upstream LZ4HC (v1.11.1).
 *
 * Uses LZ4_STREAMHC_EXTSIZE (pre-allocated in wrkmem via LZ4HC_MEM_COMPRESS)
 * for levels >= 10, and enables LZ4HC_HEAPMODE=1 backed by kvmalloc(GFP_NOFS)
 * as a safe fallback so LZ4HC_compress_optimal never places a 64 KiB array on
 * the kernel stack.
 */

#include <linux/build_bug.h>
#include <linux/compiler.h>
#include <linux/mm.h>
#include <linux/slab.h>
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

#include "upstream/lz4hc.c"

/* Provided locally because lz4hc.c includes lz4.c with LZ4_COMMONDEFS_ONLY. */
static int LZ4_compressBound(int isize)
{
	return LZ4_COMPRESSBOUND(isize);
}

int __lz4hc_up_compress_HC(void *wrkmem, const char *src, char *dst,
			   int srcSize, int dstCapacity, int compressionLevel)
{
	LZ4_streamHC_t *ctx;

	BUILD_BUG_ON(sizeof(LZ4_streamHC_t) != 262200);
	BUILD_BUG_ON(LZ4_STREAMHC_EXTSIZE != LZ4_UP_STREAMHC_EXTSIZE);

	ctx = LZ4_initStreamHC(wrkmem, LZ4_STREAMHC_EXTSIZE);
	if (!ctx)
		return 0;

	return LZ4_compress_HC_extStateHC_fastReset(ctx, src, dst, srcSize,
						    dstCapacity,
						    compressionLevel);
}

void __lz4hc_up_resetStreamHC(void *streamHCPtr, int compressionLevel)
{
	LZ4_resetStreamHC((LZ4_streamHC_t *)streamHCPtr, compressionLevel);
}

int __lz4hc_up_loadDictHC(void *streamHCPtr, const char *dictionary,
			  int dictSize)
{
	return LZ4_loadDictHC((LZ4_streamHC_t *)streamHCPtr, dictionary,
			      dictSize);
}

int __lz4hc_up_compress_HC_continue(void *streamHCPtr, const char *src,
				    char *dst, int srcSize, int maxDstSize)
{
	return LZ4_compress_HC_continue((LZ4_streamHC_t *)streamHCPtr, src,
					dst, srcSize, maxDstSize);
}

int __lz4hc_up_saveDictHC(void *streamHCPtr, char *safeBuffer, int maxDictSize)
{
	return LZ4_saveDictHC((LZ4_streamHC_t *)streamHCPtr, safeBuffer,
			      maxDictSize);
}
