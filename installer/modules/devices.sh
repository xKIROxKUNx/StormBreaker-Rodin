#!/bin/sh
# Compatibility gate.
#
# On a GKI kernel the device codename is informational only (warns if untested).
# What decides compatibility is:
#   1. the KMI generation required by vendor modules, and
#   2. the kernel page size expected by userspace.
# Either mismatch is fatal and aborts before anything is written.

kmi_of() {  # extract "androidNN-M" from a version string
    printf '%s' "$1" | grep -o 'android[0-9][0-9]*-[0-9][0-9]*' 2>/dev/null | head -n1
}

detect_codename() {
    for _prop in ro.product.device ro.build.product ro.product.vendor.device ro.product.name; do
        _dev=$(getprop "$_prop" 2>/dev/null)
        [ -n "$_dev" ] && { printf '%s' "$_dev"; return 0; }
    done
    [ -f /proc/device-tree/model ] && tr -d '\000' < /proc/device-tree/model 2>/dev/null
}

kmi_from_modules() {
    for _dir in /vendor/lib/modules /odm/lib/modules /vendor_dlkm/lib/modules; do
        [ -d "$_dir" ] || continue
        for _ko in "$_dir"/*.ko; do
            [ -f "$_ko" ] || continue
            _vm=$(grep -a -o 'vermagic=[^ ]*' "$_ko" 2>/dev/null | head -n1)
            _k=$(kmi_of "$_vm")
            [ -n "$_k" ] && { printf '%s' "$_k"; return 0; }
        done
    done
    return 1
}

detect_kmi() {
    _k=$(kmi_from_modules) && { printf '%s' "$_k"; return 0; }

    # In recovery /vendor is often unmounted and uname may already be ours.
    for _m in /vendor /vendor_dlkm; do
        [ -d "$_m" ] && (mount -o ro "$_m" 2>/dev/null || mount "$_m" 2>/dev/null || true)
    done
    _k=$(kmi_from_modules) && { printf '%s' "$_k"; return 0; }

    kmi_of "$(uname -r 2>/dev/null)"
}

detect_page_size_kb() {
    _kb=$(grep -m1 '^KernelPageSize:' /proc/self/smaps 2>/dev/null | tr -dc '0-9')
    if [ -z "$_kb" ]; then
        _b=$(getconf PAGE_SIZE 2>/dev/null || getconf PAGESIZE 2>/dev/null)
        case "$_b" in ''|*[!0-9]*) _b="" ;; esac
        [ -n "$_b" ] && _kb=$(( _b / 1024 ))
    fi
    printf '%s' "$_kb"
}

check_compatibility() {
    # --- KMI: fatal ---
    if [ -n "$REQUIRE_KMI" ]; then
        _kmi=$(detect_kmi)
        if [ -n "$_kmi" ] && [ "$_kmi" != "$REQUIRE_KMI" ]; then
            ui_abort "Device incompatible (needs KMI $_kmi, kernel is $REQUIRE_KMI)"
        fi
    fi

    # --- page size: fatal ---
    if [ -n "$REQUIRE_PAGE_SIZE_KB" ]; then
        _ps=$(detect_page_size_kb)
        if [ -n "$_ps" ] && [ "$_ps" != "$REQUIRE_PAGE_SIZE_KB" ]; then
            ui_abort "Device incompatible (needs ${_ps}k pages, kernel is ${REQUIRE_PAGE_SIZE_KB}k)"
        fi
    fi

    # --- codename: informational ---
    _dev=$(detect_codename)
    if [ -n "$_dev" ]; then
        _match=""
        for _d in $SUPPORTED_DEVICES; do
            case "$_dev" in *"$_d"*) _match="$_d"; break ;; esac
        done
        if [ -z "$_match" ]; then
            ui_warn "Untested device ($_dev), KMI check passed"
        fi
        ui_success "Device compatible ($_dev)"
    else
        ui_success "Device compatible"
    fi
}

check_compatibility
export DEVICES_LOADED=1
