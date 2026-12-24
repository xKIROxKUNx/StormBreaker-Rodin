// SPDX-License-Identifier: GPL-2.0-only
/*
 * Linux kernel LZ4HC compression wrapper backed by vendored upstream LZ4 v1.11.1.
 */

#include <linux/export.h>
#include <linux/kernel.h>
#include <linux/lz4.h>
#include <linux/module.h>

#include "lz4_upstream_internal.h"

int LZ4_compress_HC(const char *src, char *dst, int srcSize, int dstCapacity,
		    int compressionLevel, void *wrkmem)
{
	return __lz4hc_up_compress_HC(wrkmem, src, dst, srcSize, dstCapacity,
				      compressionLevel);
}
EXPORT_SYMBOL(LZ4_compress_HC);

void LZ4_resetStreamHC(LZ4_streamHC_t *LZ4_streamHCPtr, int compressionLevel)
{
	__lz4hc_up_resetStreamHC(LZ4_streamHCPtr, compressionLevel);
}
EXPORT_SYMBOL(LZ4_resetStreamHC);

int LZ4_loadDictHC(LZ4_streamHC_t *LZ4_streamHCPtr, const char *dictionary,
		   int dictSize)
{
	return __lz4hc_up_loadDictHC(LZ4_streamHCPtr, dictionary, dictSize);
}
EXPORT_SYMBOL(LZ4_loadDictHC);

int LZ4_compress_HC_continue(LZ4_streamHC_t *LZ4_streamHCPtr,
			     const char *source, char *dest, int inputSize,
			     int maxOutputSize)
{
	return __lz4hc_up_compress_HC_continue(LZ4_streamHCPtr, source, dest,
					       inputSize, maxOutputSize);
}
EXPORT_SYMBOL(LZ4_compress_HC_continue);

int LZ4_saveDictHC(LZ4_streamHC_t *LZ4_streamHCPtr, char *safeBuffer,
		   int dictSize)
{
	return __lz4hc_up_saveDictHC(LZ4_streamHCPtr, safeBuffer, dictSize);
}
EXPORT_SYMBOL(LZ4_saveDictHC);

MODULE_LICENSE("Dual BSD/GPL");
MODULE_DESCRIPTION("LZ4 HC compressor (upstream v1.11.1)");
