#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
#
# Modular kernel flasher engine.
#
# Layout:
#   config.sh      project-specific identity, target partition, KMI/page-size gate
#   version        kernel release string (generated at package time)
#   modules/       lifecycle hooks: ui, devices, before-flash, post-flash
#   extras/        optional drop-in add-ons, run after a verified install
#
# No `set -e`: aborts are explicit so every failure reports a clear reason and
# cleans up (or restores the original partition) before exiting.

CWD="$(cd "$(dirname "$0")" && pwd)"
cd "$CWD" || exit 1

[ -d "$CWD/tools" ] && export PATH="$CWD/tools:$PATH"

# ==============================================================================
# 1. CONFIGURATION
# ==============================================================================
[ -f "$CWD/config.sh" ] && . "$CWD/config.sh"

KERNEL_NAME="${KERNEL_NAME:-kernel}"
KERNEL_STRING="${KERNEL_STRING:-$KERNEL_NAME}"
TARGET_PARTITION="${TARGET_PARTITION:-boot}"
BLOCK_SEARCH_PATHS="${BLOCK_SEARCH_PATHS:-/dev/block/mapper /dev/block/by-name /dev/block/bootdevice/by-name /dev/block/platform/*/by-name}"
KERNEL_PAYLOADS="${KERNEL_PAYLOADS:-Image.lz4 Image.gz Image}"

# ==============================================================================
# 2. FALLBACK UI (replaced by modules/ui.sh when present)
# ==============================================================================
OUTFD="${OUTFD:-${2:-1}}"

type ui_print >/dev/null 2>&1 || ui_print() {
    while [ $# -gt 0 ]; do
        if [ -n "$OUTFD" ] && [ -e "/proc/self/fd/$OUTFD" ]; then
            printf "ui_print %s\nui_print\n" "$1" >> "/proc/self/fd/$OUTFD" 2>/dev/null ||
                printf "ui_print %s\n" "$1"
        else
            printf "ui_print %s\n" "$1"
        fi
        shift
    done
}
type ui_msg     >/dev/null 2>&1 || ui_msg()     { ui_print "$1"; }
type ui_warn    >/dev/null 2>&1 || ui_warn()    { ui_print "[WARN] $1"; }
type ui_error   >/dev/null 2>&1 || ui_error()   { ui_print "[ERROR] $1"; }
type ui_success >/dev/null 2>&1 || ui_success() { ui_print "[OK] $1"; }
type ui_abort   >/dev/null 2>&1 || ui_abort()   { ui_error "$1"; ui_print "Installation aborted."; sb_cleanup; exit 1; }

# ==============================================================================
# 3. CLEANUP & PARTITION I/O HELPERS
# ==============================================================================
sb_cleanup() {
    rm -rf boot.img boot-new.img kernel ramdisk dtb split_img second extra recovery_dtbo \
           .expected .peek .peek4 .nfoot .nfo .avbf .avbo .avbs .avbf-new .vbmeta \
           .fh .ft .fo .chk .chko .dderr .wtest .hx .le4 \
           .pf .pfo .pfs .ppage .pmark 2>/dev/null

    case "$SB_TEMP_ROOT" in
        /*stormbreaker_installer|/*stormbreaker_installer/*|"$AKHOME")
            [ -n "$SB_TEMP_ROOT" ] && [ -d "$SB_TEMP_ROOT" ] && {
                cd / 2>/dev/null
                rm -rf "$SB_TEMP_ROOT" 2>/dev/null
            }
            ;;
    esac
}

# Prefer bundled busybox dd so flag handling is identical in recovery & Android.
DD="dd"
if [ -x "./tools/busybox" ] && ./tools/busybox dd if=/dev/null of=/dev/null count=0 2>/dev/null; then
    DD="$CWD/tools/busybox dd"
fi
DD_ERR=".dderr"

sb_dd() {
    rm -f "$DD_ERR"
    $DD "$@" 2>"$DD_ERR"
}

dd_why() {
    [ -s "$DD_ERR" ] || { printf 'no error output'; return; }
    tr '\n' ' ' < "$DD_ERR" | cut -c1-120
}

# ==============================================================================
# 4. MODULE LOADER & BINARY / AVB HELPERS
# ==============================================================================
load_module() {
    [ -f "$1" ] || return 1
    if ! sh -n "$1" 2>/dev/null; then
        ui_warn "Skipped broken module: $(basename "$1")"
        return 1
    fi
    . "$1"
}

# 32-bit-safe big-endian 64-bit read/write (Android mksh shifts modulo 32).
be64_read() {
    _hi=0; _lo=0; _n=0
    for _b in $(od -An -v -tu1 "$1" 2>/dev/null); do
        _n=$(( _n + 1 ))
        if [ "$_n" -le 4 ]; then _hi=$(( (_hi << 8) | _b ))
        else                     _lo=$(( (_lo << 8) | _b )); fi
    done
    [ "$_n" -eq 8 ] || return 1
    [ "$_hi" -eq 0 ] && [ "$_lo" -ge 0 ] || return 1
    printf '%s' "$_lo"
}

be64_write() {
    _n="$1"; _esc='\0000\0000\0000\0000'; _i=3
    while [ "$_i" -ge 0 ]; do
        _esc="$_esc\\0$(printf '%03o' $(( (_n >> (_i * 8)) & 255 )))"
        _i=$(( _i - 1 ))
    done
    printf '%b' "$_esc"
}

slice() {
    dd if="$1" of="$2" bs=1 skip="$3" count="$4" 2>/dev/null
}

hexn() {
    slice "$1" .hx "$2" "$3"
    od -An -v -tx1 .hx 2>/dev/null | tr -d ' \n'
    rm -f .hx
}

hex4_at() {
    dd if="$1" of=.peek bs=512 skip=$(( $2 / 512 )) count=1 2>/dev/null || return 1
    slice .peek .peek4 0 4
    od -An -v -tx1 .peek4 2>/dev/null | tr -d ' \n'
    rm -f .peek .peek4
}

le32_at() {
    _f="$1"; _o="$2"
    slice "$_f" .le4 "$_o" 4
    set -- $(od -An -v -tu1 .le4 2>/dev/null)
    rm -f .le4
    if [ $# -eq 4 ]; then
        printf '%s' $(( ($4 << 24) | ($3 << 16) | ($2 << 8) | $1 ))
    else
        printf '0'
    fi
}

kernel_magic() {
    _img="$1"
    _hv=$(le32_at "$_img" 40)
    case "$_hv" in
        3|4) _ps=4096 ;;
        *)   _ps=$(le32_at "$_img" 36) ;;
    esac
    case "$_ps" in ''|0|*[!0-9]*) _ps=2048 ;; esac
    hex4_at "$_img" "$_ps"
}

AVBF_HEX=41564266   # "AVBf"
AVB0_HEX=41564230   # "AVB0"

# ==============================================================================
# 5. LIFECYCLE: UI, COMPATIBILITY, PRE-FLIGHT
# ==============================================================================
load_module "modules/ui.sh"
type show_banner >/dev/null 2>&1 && show_banner

load_module "modules/devices.sh"
load_module "modules/before-flash.sh"

# Fallback block resolution when before-flash.sh is absent.
if [ -z "$BOOT_BLOCK" ] || [ ! -e "$BOOT_BLOCK" ]; then
    SLOT="${SLOT:-$(getprop ro.boot.slot_suffix 2>/dev/null)}"
    [ -z "$SLOT" ] && SLOT=$(grep -o 'androidboot.slot_suffix=[^ ]*' /proc/cmdline 2>/dev/null | cut -d= -f2)
    [ -z "$SLOT" ] && SLOT=$(grep -o 'androidboot.slot_suffix = "[^"]*"' /proc/bootconfig 2>/dev/null | cut -d'"' -f2)
    for p in $BLOCK_SEARCH_PATHS; do
        if [ -e "$p/$TARGET_PARTITION$SLOT" ]; then
            BOOT_BLOCK="$p/$TARGET_PARTITION$SLOT"; break
        elif [ -e "$p/$TARGET_PARTITION" ]; then
            BOOT_BLOCK="$p/$TARGET_PARTITION"; break
        fi
    done
fi
[ -n "$BOOT_BLOCK" ] && [ -e "$BOOT_BLOCK" ] ||
    ui_abort "Target partition (${TARGET_PARTITION}${SLOT}) not found."

# ==============================================================================
# 6. CORE: DUMP, SWAP KERNEL, REPACK, WRITE, AVB VERIFY
# ==============================================================================
ui_print "Flashing now..."

# 6.1 Locate magiskboot and kernel payload
MAGISKBOOT=""
for mb in "./tools/magiskboot" "/sbin/magiskboot" "/system/bin/magiskboot" "/data/adb/magisk/magiskboot"; do
    if [ -x "$mb" ] || [ -f "$mb" ]; then
        chmod +x "$mb" 2>/dev/null || true
        MAGISKBOOT="$mb"; break
    fi
done
[ -n "$MAGISKBOOT" ] || ui_abort "magiskboot not found."

KERNEL_PAYLOAD=""
for k in $KERNEL_PAYLOADS; do
    [ -f "$k" ] && { KERNEL_PAYLOAD="$k"; break; }
done
[ -n "$KERNEL_PAYLOAD" ] || ui_abort "Kernel image missing from package."

# 6.2 Dump live boot partition (repack template + rollback backup)
rm -rf boot.img boot-new.img ramdisk kernel split_img 2>/dev/null
dd if="$BOOT_BLOCK" of=boot.img bs=4096 2>/dev/null ||
    ui_abort "Failed to read boot partition."

# 6.3 Unpack, replace kernel, repack, and confirm compression format matches
$MAGISKBOOT unpack boot.img >/dev/null 2>&1 || ui_abort "Failed to unpack boot image."
cp -f "$KERNEL_PAYLOAD" kernel || ui_abort "Failed to stage kernel payload."
$MAGISKBOOT repack boot.img boot-new.img >/dev/null 2>&1 || ui_abort "Failed to repack boot image."
[ -f boot-new.img ] || ui_abort "Repack produced no output image."

_kmagic_old=$(kernel_magic boot.img)
_kmagic_new=$(kernel_magic boot-new.img)
if [ -n "$_kmagic_old" ] && [ "$_kmagic_old" != "$_kmagic_new" ]; then
    ui_abort "Kernel compression format mismatch ($_kmagic_old vs $_kmagic_new). Nothing was written."
fi

# 6.4 Inspect partition size and device-signed AVB tail
PART_SIZE="$(blockdev --getsize64 "$BOOT_BLOCK" 2>/dev/null)"
case "$PART_SIZE" in
    ''|*[!0-9]*) PART_SIZE="$(wc -c < boot.img 2>/dev/null)" ;;
esac
case "$PART_SIZE" in
    ''|*[!0-9]*) ui_abort "Could not determine boot partition size." ;;
esac

NEW_FILE_SIZE="$(wc -c < boot-new.img)"
IMG_SZ="$NEW_FILE_SIZE"
if [ "$NEW_FILE_SIZE" -gt 64 ] && [ $(( NEW_FILE_SIZE % 64 )) -eq 0 ]; then
    dd if=boot-new.img of=.nfoot bs=64 skip=$(( NEW_FILE_SIZE / 64 - 1 )) count=1 2>/dev/null
    if [ "$(hex4_at .nfoot 0)" = "$AVBF_HEX" ]; then
        slice .nfoot .nfo 12 8
        _cand="$(be64_read .nfo)"
        if [ -n "$_cand" ] && [ "$_cand" -gt 0 ] && [ "$_cand" -lt "$NEW_FILE_SIZE" ]; then
            IMG_SZ="$_cand"
        fi
    fi
    rm -f .nfoot .nfo
fi

AVB_OK=0
if [ $(( PART_SIZE % 64 )) -eq 0 ]; then
    dd if=boot.img of=.avbf bs=64 skip=$(( PART_SIZE / 64 - 1 )) count=1 2>/dev/null
    if [ "$(hex4_at .avbf 0)" = "$AVBF_HEX" ]; then
        slice .avbf .avbo 20 8
        slice .avbf .avbs 28 8
        OLD_OFF="$(be64_read .avbo)"
        VB_SZ="$(be64_read .avbs)"
        if [ "$OLD_OFF" -gt 0 ] && [ "$VB_SZ" -gt 0 ] && \
           [ $(( OLD_OFF % 512 )) -eq 0 ] && [ "$OLD_OFF" -lt "$PART_SIZE" ] && \
           [ "$(hex4_at boot.img "$OLD_OFF")" = "$AVB0_HEX" ]; then
            dd if=boot.img of=.vbmeta bs=512 skip=$(( OLD_OFF / 512 )) \
               count=$(( (VB_SZ + 511) / 512 )) 2>/dev/null
            AVB_OK=1
        else
            ui_warn "AVB footer found but vbmeta blob missing; skipping AVB graft."
        fi
    fi
fi

if [ "$AVB_OK" = "1" ]; then
    NEED=$(( IMG_SZ + VB_SZ ))
    [ "$NEED" -le $(( PART_SIZE - 64 )) ] || \
        ui_abort "New boot image exceeds partition size. Nothing was written."
    [ $(( IMG_SZ % 512 )) -eq 0 ] || \
        ui_abort "Repacked boot image is not 512-byte aligned. Nothing was written."
else
    [ "$IMG_SZ" -le "$PART_SIZE" ] || \
        ui_abort "New boot image exceeds partition size. Nothing was written."
fi

# 6.5 Write boot image, grafted vbmeta blob, and updated AVB footer
avb_restore_and_die() {
    ui_error "$1"
    ui_print "Restoring original boot partition..."
    if sb_dd if=boot.img of="$BOOT_BLOCK" bs=4096 conv=notrunc; then
        sync
        blockdev --flushbufs "$BOOT_BLOCK" 2>/dev/null || true
        ui_success "Original boot partition restored."
    else
        ui_error "Restore failed: $(dd_why)"
        ui_error "Do NOT reboot! Reflash boot via fastboot first."
    fi
    ui_abort "Flash failed."
}

blockdev --setrw "$BOOT_BLOCK" 2>/dev/null || true

if ! sb_dd if=boot-new.img of="$BOOT_BLOCK" bs=512 count=$(( IMG_SZ / 512 )) conv=notrunc; then
    avb_restore_and_die "Failed writing boot image: $(dd_why)"
fi

if [ "$AVB_OK" = "1" ]; then
    if ! sb_dd if=.vbmeta of="$BOOT_BLOCK" bs=512 seek=$(( IMG_SZ / 512 )) conv=notrunc; then
        avb_restore_and_die "Failed writing AVB vbmeta: $(dd_why)"
    fi

    slice .avbf .fh 0 12
    slice .avbf .ft 28 36
    be64_write "$IMG_SZ" > .fo
    cat .fh .fo .fo .ft > .avbf-new
    if [ "$(wc -c < .avbf-new)" != "64" ]; then
        avb_restore_and_die "Internal error building AVB footer."
    fi
    _want="00000000$(printf '%08x' "$IMG_SZ")"
    if [ "$(hexn .avbf-new 12 8)" != "$_want" ] || [ "$(hexn .avbf-new 20 8)" != "$_want" ]; then
        avb_restore_and_die "Internal error encoding AVB footer offsets."
    fi
    if ! sb_dd if=.avbf-new of="$BOOT_BLOCK" bs=64 seek=$(( PART_SIZE / 64 - 1 )) \
            count=1 conv=notrunc; then
        avb_restore_and_die "Failed writing AVB footer: $(dd_why)"
    fi
fi

sync

# 6.6 Read back AVB chain to prove footer + vbmeta landed coherently
if [ "$AVB_OK" = "1" ]; then
    blockdev --flushbufs "$BOOT_BLOCK" 2>/dev/null || true
    ( echo 3 > /proc/sys/vm/drop_caches ) 2>/dev/null || true

    dd if="$BOOT_BLOCK" of=.chk bs=64 skip=$(( PART_SIZE / 64 - 1 )) count=1 2>/dev/null
    if [ "$(hex4_at .chk 0)" != "$AVBF_HEX" ]; then
        avb_restore_and_die "AVB check failed: missing footer after write."
    fi
    slice .chk .chko 20 8
    CHK_OFF="$(be64_read .chko)"
    if [ "$CHK_OFF" != "$IMG_SZ" ]; then
        avb_restore_and_die "AVB check failed: footer offset mismatch."
    fi
    if [ "$(hex4_at "$BOOT_BLOCK" "$CHK_OFF")" != "$AVB0_HEX" ]; then
        avb_restore_and_die "AVB check failed: missing vbmeta after write."
    fi
    rm -f .chk .chko
fi

rm -f .avbf .avbo .avbs .avbf-new .vbmeta .fh .ft .fo .peek .peek4
PAYLOAD_SIZE="$IMG_SZ"
export PAYLOAD_SIZE

# ==============================================================================
# 7. LIFECYCLE: POST-FLASH VERIFICATION & EXTRAS
# ==============================================================================
if ! load_module "modules/post-flash.sh"; then
    sync
    blockdev --flushbufs "$BOOT_BLOCK" 2>/dev/null || true
    ui_success "Flashed successfully"
    ui_print " "
    ui_print "Welcome to your daily driver kernel!"
fi

if [ -d extras ]; then
    for addon in extras/*.sh; do
        [ -f "$addon" ] || continue
        load_module "$addon" || ui_warn "Add-on $(basename "$addon") failed; install unaffected."
    done
fi

sb_cleanup
exit 0
