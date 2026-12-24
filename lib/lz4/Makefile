# SPDX-License-Identifier: GPL-2.0-only
ccflags-y += -O3 -I$(srctree)/$(src)/shims

# Upstream verbatim sources retain deprecated compatibility stubs without
# prototypes in lz4.h/lz4hc.h; keep warnings clean on these two TUs only.
CFLAGS_lz4_upstream.o += -Wno-missing-prototypes
CFLAGS_lz4hc_upstream.o += -Wno-missing-prototypes

ifneq ($(filter y m,$(CONFIG_LZ4_COMPRESS) $(CONFIG_LZ4_DECOMPRESS)),)
obj-$(if $(filter y,$(CONFIG_LZ4_COMPRESS) $(CONFIG_LZ4_DECOMPRESS)),y,m) += lz4_upstream.o
endif
obj-$(CONFIG_LZ4HC_COMPRESS) += lz4hc_upstream.o
