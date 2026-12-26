#!/bin/sh
# Pre-flight module: resolve the active slot and target partition, then prove
# the block device really persists writes (catching silent UFS write-protect
# while Android is booted) before anything is modified.

detect_slot() {
    _slot=$(getprop ro.boot.slot_suffix 2>/dev/null)
    [ -z "$_slot" ] && _slot=$(grep -o 'androidboot.slot_suffix=[^ ]*' /proc/cmdline 2>/dev/null | cut -d= -f2)
    [ -z "$_slot" ] && _slot=$(grep -o 'androidboot.slot_suffix = "[^"]*"' /proc/bootconfig 2>/dev/null | cut -d'"' -f2)
    if [ -z "$_slot" ]; then
        _raw=$(getprop ro.boot.slot 2>/dev/null)
        [ -z "$_raw" ] && _raw=$(grep -o 'androidboot.slot=[^ ]*' /proc/cmdline 2>/dev/null | cut -d= -f2)
        [ -n "$_raw" ] && [ "$_raw" != "normal" ] && _slot="_$_raw"
    fi
    [ "$_slot" = "normal" ] && _slot=""
    printf '%s' "$_slot"
}

resolve_target_block() {
    _slot="$1"
    for _p in $BLOCK_SEARCH_PATHS; do
        if [ -e "$_p/$TARGET_PARTITION$_slot" ]; then
            printf '%s' "$_p/$TARGET_PARTITION$_slot"; return 0
        elif [ -e "$_p/$TARGET_PARTITION" ]; then
            printf '%s' "$_p/$TARGET_PARTITION"; return 0
        fi
    done
}

# Safe 4 KiB write-probe in the unused padding between the AVB vbmeta blob and
# the 64-byte footer. Writes a marker, flushes/drops caches, reads back, and
# always restores the original page.
SBMARK_HEX=53425754     # "SBWT"

probe_page_offset() {   # <partition size> -> 4096-aligned offset in padding
    _psz="$1"
    [ $(( _psz % 64 )) -eq 0 ] || return 1
    dd if="$BOOT_BLOCK" of=.pf bs=64 skip=$(( _psz / 64 - 1 )) count=1 2>/dev/null || return 1
    if [ "$(hex4_at .pf 0)" != "$AVBF_HEX" ]; then rm -f .pf; return 1; fi
    slice .pf .pfo 20 8
    slice .pf .pfs 28 8
    _off=$(be64_read .pfo) || { rm -f .pf .pfo .pfs; return 1; }
    _sz=$(be64_read .pfs)  || { rm -f .pf .pfo .pfs; return 1; }
    rm -f .pf .pfo .pfs
    _probe=$(( (_psz - 8192) / 4096 * 4096 ))
    [ "$_probe" -ge $(( _off + _sz + 4096 )) ] || return 1
    printf '%s' "$_probe"
}

partition_takes_writes() {  # <probe offset> -> 0 if a write truly lands
    _p="$1"; _seek=$(( _p / 4096 ))
    PROBE_WHY=""
    _orig4="$(hex4_at "$BOOT_BLOCK" "$_p")"
    if ! sb_dd if="$BOOT_BLOCK" of=.ppage bs=4096 skip="$_seek" count=1; then
        PROBE_WHY="$(dd_why)"
        return 1
    fi

    printf 'SBWT' > .pmark
    _rc=0
    if ! sb_dd if=.pmark of="$BOOT_BLOCK" bs=4096 seek="$_seek" count=1 conv=notrunc; then
        PROBE_WHY="$(dd_why)"
        _rc=1
    fi
    sync
    blockdev --flushbufs "$BOOT_BLOCK" 2>/dev/null || true
    ( echo 3 > /proc/sys/vm/drop_caches ) 2>/dev/null || true
    if [ "$(hex4_at "$BOOT_BLOCK" "$_p")" != "$SBMARK_HEX" ]; then
        [ -n "$PROBE_WHY" ] || PROBE_WHY="partition is write-protected"
        _rc=1
    fi

    sb_dd if=.ppage of="$BOOT_BLOCK" bs=4096 seek="$_seek" count=1 conv=notrunc || true
    sync
    blockdev --flushbufs "$BOOT_BLOCK" 2>/dev/null || true
    ( echo 3 > /proc/sys/vm/drop_caches ) 2>/dev/null || true
    if [ "$(hex4_at "$BOOT_BLOCK" "$_p")" != "$_orig4" ]; then
        rm -f .ppage .pmark
        ui_abort "Write probe could not restore $TARGET_PARTITION$SLOT."
    fi
    rm -f .ppage .pmark
    return $_rc
}

preflight() {
    BOOTMODE=false
    if [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ] ||
       [ "$(getprop dev.bootcomplete 2>/dev/null)" = "1" ]; then
        BOOTMODE=true
    elif ps -A 2>/dev/null | grep -q "[z]ygote" || ps 2>/dev/null | grep -q "[z]ygote"; then
        BOOTMODE=true
    fi

    SLOT=$(detect_slot)
    BOOT_BLOCK=$(resolve_target_block "$SLOT")
    [ -n "$BOOT_BLOCK" ] && [ -e "$BOOT_BLOCK" ] ||
        ui_abort "Partition ${TARGET_PARTITION}${SLOT} not found."

    blockdev --setrw "$BOOT_BLOCK" 2>/dev/null || true
    _blocked=false
    _why=""
    [ "$(blockdev --getro "$BOOT_BLOCK" 2>/dev/null)" = "1" ] && _blocked=true

    if [ "$_blocked" = "false" ]; then
        _psz="$(blockdev --getsize64 "$BOOT_BLOCK" 2>/dev/null)"
        case "$_psz" in ''|*[!0-9]*) _psz="" ;; esac
        _probe=""
        [ -n "$_psz" ] && _probe="$(probe_page_offset "$_psz")"

        if [ -n "$_probe" ]; then
            if ! partition_takes_writes "$_probe"; then
                _blocked=true
                _why="$PROBE_WHY"
            fi
        else
            if ! (sb_dd if="$BOOT_BLOCK" of=.wtest bs=512 count=1 &&
                  sb_dd if=.wtest of="$BOOT_BLOCK" bs=512 count=1 conv=notrunc); then
                _blocked=true
                _why="$(dd_why)"
            fi
            rm -f .wtest 2>/dev/null
        fi
    fi

    if [ "$_blocked" = "true" ]; then
        ui_error "Write access blocked (${_why:-partition is read-only})"
        if [ "$BOOTMODE" = "true" ]; then
            ui_abort "Please flash this zip from recovery."
        else
            ui_abort "Target partition is not writable."
        fi
    fi

    ui_success "Write access granted (${TARGET_PARTITION}${SLOT})"
}

preflight
export BEFORE_FLASH_LOADED=1
