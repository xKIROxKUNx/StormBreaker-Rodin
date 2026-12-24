/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _LZ4_UPSTREAM_INTERNAL_H
#define _LZ4_UPSTREAM_INTERNAL_H

#include <linux/types.h>

/* Extended HC workspace size (LZ4_STREAMHC_EXTSIZE in upstream v1.11.1) */
#define LZ4_UP_STREAMHC_EXTSIZE 327784

/* Compression entry points (implemented in lz4_upstream.c) */
int __lz4_up_compress_fast_extState(void *state, const char *src, char *dst,
				    int srcSize, int dstCapacity,
				    int acceleration);
int __lz4_up_compress_destSize_extState(void *state, const char *src, char *dst,
					int *srcSizePtr, int targetDstSize,
					int acceleration);
void __lz4_up_resetStream(void *streamPtr, size_t size);
int __lz4_up_loadDict(void *streamPtr, const char *dictionary, int dictSize);
int __lz4_up_saveDict(void *streamPtr, char *safeBuffer, int dictSize);
int __lz4_up_compress_fast_continue(void *streamPtr, const char *src, char *dst,
				    int srcSize, int maxDstSize,
				    int acceleration);

/* Decompression entry points (implemented in lz4_upstream.c) */
int __lz4_up_decompress_safe(const char *src, char *dst, int compressedSize,
			     int dstCapacity);
int __lz4_up_decompress_safe_partial(const char *src, char *dst,
				     int compressedSize, int targetOutputSize,
				     int dstCapacity);
int __lz4_up_decompress_fast(const char *src, char *dst, int originalSize);
int __lz4_up_setStreamDecode(void *streamDecode, const char *dictionary,
			     int dictSize);
int __lz4_up_decompress_safe_continue(void *streamDecode, const char *src,
				      char *dst, int compressedSize,
				      int dstCapacity);
int __lz4_up_decompress_fast_continue(void *streamDecode, const char *src,
				      char *dst, int originalSize);
int __lz4_up_decompress_safe_usingDict(const char *src, char *dst,
				       int compressedSize, int dstCapacity,
				       const char *dictStart, int dictSize);
int __lz4_up_decompress_fast_usingDict(const char *src, char *dst,
				       int originalSize, const char *dictStart,
				       int dictSize);

/* HC compression entry points (implemented in lz4hc_upstream.c) */
int __lz4hc_up_compress_HC(void *wrkmem, const char *src, char *dst,
			   int srcSize, int dstCapacity, int compressionLevel);
void __lz4hc_up_resetStreamHC(void *streamHCPtr, int compressionLevel);
int __lz4hc_up_loadDictHC(void *streamHCPtr, const char *dictionary,
			  int dictSize);
int __lz4hc_up_compress_HC_continue(void *streamHCPtr, const char *src,
				    char *dst, int srcSize, int maxDstSize);
int __lz4hc_up_saveDictHC(void *streamHCPtr, char *safeBuffer, int maxDictSize);

#endif /* _LZ4_UPSTREAM_INTERNAL_H */
