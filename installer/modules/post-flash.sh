#!/bin/sh
# Post-flash module: byte-for-byte readback verification after cache drop,
# then final status message.

verify_payload() {
    [ -f boot-new.img ] || ui_abort "Verification failed: repacked image missing."

    _size="${PAYLOAD_SIZE:-$(wc -c < boot-new.img 2>/dev/null)}"
    case "$_size" in ''|*[!0-9]*) ui_abort "Verification failed: invalid payload size." ;; esac
    _mb=$(( _size / 1048576 + 1 ))

    sync
    ( echo 3 > /proc/sys/vm/drop_caches ) 2>/dev/null || true
    blockdev --flushbufs "$BOOT_BLOCK" 2>/dev/null || true

    head -c "$_size" boot-new.img > .expected 2>/dev/null
    if dd if="$BOOT_BLOCK" bs=1M count="$_mb" 2>/dev/null |
       head -c "$_size" | cmp -s - .expected; then
        rm -f .expected 2>/dev/null
    else
        rm -f .expected 2>/dev/null
        avb_restore_and_die "Verification failed: written data does not match. Please flash from recovery."
    fi
}

report() {
    ui_success "Flashed successfully"
    ui_print " "
    ui_print "Welcome to your daily driver kernel!"
}

verify_payload
report
export POST_FLASH_LOADED=1
