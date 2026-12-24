// SPDX-License-Identifier: GPL-2.0-only
/*
 * Linux kernel LZ4 compression wrapper backed by vendored upstream LZ4 v1.11.1.
 */

#include <linux/export.h>
#include <linux/kernel.h>
#include <linux/lz4.h>
#include <linux/module.h>

#include "lz4_upstream_internal.h"

int LZ4_compress_fast(const char *source, char *dest, int inputSize,
		      int maxOutputSize, int acceleration, void *wrkmem)
{
	return __lz4_up_compress_fast_extState(wrkmem, source, dest, inputSize,
					       maxOutputSize, acceleration);
}
EXPORT_SYMBOL(LZ4_compress_fast);

int LZ4_compress_default(const char *source, char *dest, int inputSize,
			 int maxOutputSize, void *wrkmem)
{
	return __lz4_up_compress_fast_extState(wrkmem, source, dest, inputSize,
					       maxOutputSize,
					       LZ4_ACCELERATION_DEFAULT);
}
EXPORT_SYMBOL(LZ4_compress_default);

int LZ4_compress_destSize(const char *source, char *dest, int *sourceSizePtr,
			  int targetDestSize, void *wrkmem)
{
	return __lz4_up_compress_destSize_extState(wrkmem, source, dest,
						   sourceSizePtr,
						   targetDestSize,
						   LZ4_ACCELERATION_DEFAULT);
}
EXPORT_SYMBOL(LZ4_compress_destSize);

void LZ4_resetStream(LZ4_stream_t *LZ4_stream)
{
	__lz4_up_resetStream(LZ4_stream, sizeof(*LZ4_stream));
}

int LZ4_loadDict(LZ4_stream_t *LZ4_dict, const char *dictionary, int dictSize)
{
	return __lz4_up_loadDict(LZ4_dict, dictionary, dictSize);
}
EXPORT_SYMBOL(LZ4_loadDict);

int LZ4_saveDict(LZ4_stream_t *LZ4_dict, char *safeBuffer, int dictSize)
{
	return __lz4_up_saveDict(LZ4_dict, safeBuffer, dictSize);
}
EXPORT_SYMBOL(LZ4_saveDict);

int LZ4_compress_fast_continue(LZ4_stream_t *LZ4_stream, const char *source,
			       char *dest, int inputSize, int maxOutputSize,
			       int acceleration)
{
	return __lz4_up_compress_fast_continue(LZ4_stream, source, dest,
					       inputSize, maxOutputSize,
					       acceleration);
}
EXPORT_SYMBOL(LZ4_compress_fast_continue);

MODULE_LICENSE("Dual BSD/GPL");
MODULE_DESCRIPTION("LZ4 compressor (upstream v1.11.1)");
