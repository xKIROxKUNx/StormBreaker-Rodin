#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0
#
# StormBreaker-OSS build & packaging script — Kleaf/Bazel MGKI 6.6 for POCO X7 Pro (rodin / MT6899).
#
# Produces (in ../dist/, symlinked from workspace Dist/):
#   StormBreaker-OSS-<ver>[-<variant>].zip       Modular flasher zip (recovery / flasher apps)
#   StormBreaker-OSS-<ver>[-<variant>]-boot.img  Optional fastboot image (with --bootimg + stock boot)

set -Eeuo pipefail

KERNEL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
TREE_ROOT="$(cd "$KERNEL_DIR/.." && pwd -P)"
cd "$TREE_ROOT"

# ---------------------------------------------------------------- defaults ---
OUT_DIR="${OUT_DIR:-$TREE_ROOT/out}"
DIST_DIR="${DIST_DIR:-$TREE_ROOT/dist}"
FRAGMENTS=()
DEFAULT_FRAGMENT="arch/arm64/configs/stormbreaker.fragment"
STOCK_BOOT="${STOCK_BOOT:-$DIST_DIR/boot-stock.img}"
DEFAULT_MODULES_DIR="$(cd "$TREE_ROOT/.." && pwd -P)/OSS kernel/Dev/prebuilt-oss-ref/modules"
MODULES_DIR="${MODULES_DIR:-$DEFAULT_MODULES_DIR}"

LTO_MODE="none"
JOBS="8"
VARIANT=""
BUILD_FULL=0
PACKAGE_ONLY=0
DO_ALL=0
KEEP_DIST=0
DO_ZIP=1
DO_BOOTIMG=0
DO_CRC_CHECK=1
ZIP_FALLBACK=0

usage() {
	cat <<EOF
Usage: $0 [options]

  --lto=MODE         Kleaf LTO mode: none (default, matches OSS ROM modules), thin, full, default
  --jobs=N           Parallel Bazel & Kleaf make jobs (default: $JOBS)
  --full             Also build all external MTK modules + DTB/DTBO/UAPI dist
  --variant=NAME     Suffix appended to artifact names, version and banner
  --fragment=PATH    Config fragment relative to kernel-6.6 (repeatable;
                     default: $DEFAULT_FRAGMENT)
  --all              Empty dist/ once, then build every variant in VARIANTS_ALL
  --package-only     Skip Bazel build, verify and repackage existing build output
  --keep-dist        Do not empty dist/ before packaging
  --no-zip           Skip modular installer zip generation
  --bootimg          Also repack boot.img from --stock-boot (requires boot-stock.img)
  --stock-boot=PATH  Stock boot.img template for --bootimg (default: \$STOCK_BOOT)
  --modules-dir=PATH Reference OSS .ko directory for KMI CRC check
                     (default: $DEFAULT_MODULES_DIR)
  --no-crc-check     Skip check-kmi-crcs.py verification
  -h, --help         Show this help
EOF
}

for arg in "$@"; do
	case "$arg" in
	--lto=*)         LTO_MODE="${arg#*=}" ;;
	--jobs=*)        JOBS="${arg#*=}" ;;
	--full)          BUILD_FULL=1 ;;
	--variant=*)     VARIANT="${arg#*=}" ;;
	--fragment=*)    FRAGMENTS+=("${arg#*=}") ;;
	--all)           DO_ALL=1 ;;
	--package-only)  PACKAGE_ONLY=1 ;;
	--keep-dist)     KEEP_DIST=1 ;;
	--no-zip)        DO_ZIP=0 ;;
	--bootimg)       DO_BOOTIMG=1 ;;
	--stock-boot=*)  STOCK_BOOT="${arg#*=}"; DO_BOOTIMG=1 ;;
	--modules-dir=*) MODULES_DIR="${arg#*=}" ;;
	--no-crc-check)  DO_CRC_CHECK=0 ;;
	-h|--help)       usage; exit 0 ;;
	*) echo "unknown option: $arg" >&2; usage >&2; exit 2 ;;
	esac
done

case "$LTO_MODE" in
	thin|none|full|default) ;;
	*) echo "invalid --lto value: $LTO_MODE (use thin, none, full, or default)" >&2; exit 2 ;;
esac

(( ${#FRAGMENTS[@]} )) || FRAGMENTS=("$DEFAULT_FRAGMENT")

# Variants shipped by this repository:  name | --variant suffix | extra fragment
VARIANTS_ALL=(
	"clean||"
)

# ------------------------------------------------------------------ output ---
BOLD=$'\033[1m'; RED=$'\033[31m'; GRN=$'\033[32m'; YEL=$'\033[33m'; RST=$'\033[0m'
step() { printf '%s==> %s%s\n' "$BOLD" "$*" "$RST"; }
warn() { printf '%s!!  %s%s\n' "$YEL" "$*" "$RST" >&2; }
die()  { printf '%sXX  %s%s\n' "$RED" "$*" "$RST" >&2; exit 1; }
ok()   { printf '%s ok %s%s\n' "$GRN" "$*" "$RST"; }

BUILD_START="$(date +%s)"
trap 'die "failed at line $LINENO"' ERR

# Local-only variants (e.g. a rooted build) can be added outside git here.
[[ -r "$KERNEL_DIR/local/variants.local" ]] && . "$KERNEL_DIR/local/variants.local"

# -------------------------------------------------------------------- dist ---
DIST_KEEP=( "boot-stock.img" "OrangeFox-*.img" )

clean_dist() {
	mkdir -p "$DIST_DIR"
	local f base pat keep removed=0
	for f in "$DIST_DIR"/*; do
		[[ -e "$f" ]] || continue
		base="$(basename "$f")"
		keep=0
		for pat in "${DIST_KEEP[@]}"; do
			# shellcheck disable=SC2053
			[[ "$base" == $pat ]] && { keep=1; break; }
		done
		if (( keep )); then
			printf '    keeping %s\n' "$base"
		else
			rm -rf "$f"
			removed=$(( removed + 1 ))
		fi
	done
	ok "dist/ cleaned ($removed removed)"
}

# ------------------------------------------------------------ all variants ---
if (( DO_ALL )); then
	step "Building every variant into a clean dist/"
	clean_dist
	fwd=( "--lto=$LTO_MODE" "--jobs=$JOBS" "--keep-dist" "--modules-dir=$MODULES_DIR" )
	(( BUILD_FULL ))   && fwd+=( --full )
	(( PACKAGE_ONLY )) && fwd+=( --package-only )
	(( DO_ZIP ))       || fwd+=( --no-zip )
	(( DO_CRC_CHECK )) || fwd+=( --no-crc-check )
	(( DO_BOOTIMG ))   && fwd+=( "--stock-boot=$STOCK_BOOT" )
	for spec in "${VARIANTS_ALL[@]}"; do
		IFS='|' read -r v_name v_variant v_frag <<<"$spec"
		printf '\n'
		step "variant: $v_name"
		args=( "${fwd[@]}" "--fragment=$DEFAULT_FRAGMENT" )
		[[ -n "$v_frag" ]]    && args+=( "--fragment=$v_frag" )
		[[ -n "$v_variant" ]] && args+=( "--variant=$v_variant" )
		"$0" "${args[@]}" || die "variant $v_name failed"
	done
	printf '\n'
	step "All variants built in $(( ($(date +%s) - BUILD_START) / 60 ))m $(( ($(date +%s) - BUILD_START) % 60 ))s"
	ls -lh "$DIST_DIR"
	exit 0
fi

if (( ! KEEP_DIST )); then
	step "Clearing dist/"
	clean_dist
fi

# ------------------------------------------------------------ dependencies ---
step "Checking host & tree dependencies"
[[ -x "$TREE_ROOT/tools/bazel" ]] || die "Kleaf tools/bazel not found in $TREE_ROOT"
[[ -d "$TREE_ROOT/kernel_device_modules-6.6" ]] || die "kernel_device_modules-6.6 not found in $TREE_ROOT"
for t in python3 strings sed awk find; do
	command -v "$t" >/dev/null || die "missing required tool: $t"
done
if (( DO_ZIP )) && ! command -v zip >/dev/null; then
	ZIP_FALLBACK=1
fi
if (( DO_BOOTIMG )); then
	command -v mkbootimg      >/dev/null || die "missing mkbootimg"
	command -v unpack_bootimg >/dev/null || die "missing unpack_bootimg"
fi
ok "ready (tree: $TREE_ROOT)"

# ------------------------------------------------------- fragment handling ---
resolve_fragment_rel() {
	local p="$1"
	if [[ "$p" = /* ]]; then
		realpath --relative-to="$KERNEL_DIR" "$p"
	else
		printf '%s' "$p"
	fi
}

ACTIVE_FRAGMENT_LABEL=""
if (( ! PACKAGE_ONLY )); then
	resolved_frags=()
	for f in "${FRAGMENTS[@]}"; do
		rel="$(resolve_fragment_rel "$f")"
		[[ -f "$KERNEL_DIR/$rel" ]] || die "fragment not found: $KERNEL_DIR/$rel"
		resolved_frags+=("$rel")
	done

	if (( ${#resolved_frags[@]} == 1 )); then
		ACTIVE_FRAGMENT_LABEL="//kernel-6.6:${resolved_frags[0]}"
	else
		mkdir -p "$KERNEL_DIR/local"
		merged="$KERNEL_DIR/local/merged-active.fragment"
		: > "$merged"
		for rel in "${resolved_frags[@]}"; do
			printf '# --- merged from %s ---\n' "$rel" >> "$merged"
			cat "$KERNEL_DIR/$rel" >> "$merged"
			printf '\n' >> "$merged"
		done
		ACTIVE_FRAGMENT_LABEL="//kernel-6.6:local/merged-active.fragment"
	fi
	ok "defconfig fragment: $ACTIVE_FRAGMENT_LABEL"
fi

# ------------------------------------------------------------- Kleaf build ---
if (( ! PACKAGE_ONLY )); then
	mkdir -p "$OUT_DIR"
	export OUT_DIR
	export DEVICE_MODULES_DIR="kernel_device_modules-6.6"
	export BUILD_CONFIG="build.config"
	export KLEAF_MAKE_JOBS="$JOBS"

	# Inherit official MGK Kleaf environment (DEFCONFIG_OVERLAYS, JDK11 PATH, etc.)
	# Upstream _setup_env.sh / build.config.* reference unset variables.
	set +u
	# shellcheck disable=SC1091
	source "$TREE_ROOT/${DEVICE_MODULES_DIR}/kernel/kleaf/_setup_env.sh"
	set -u

	BAZEL_STARTUP=(
		"--output_user_root=${OUT_DIR}"
		"--output_base=${OUT_DIR}/bazel/output_user_root/output_base"
	)
	BAZEL_COMMON=(
		"--jobs=${JOBS}"
		"--local_resources=memory=HOST_RAM*.75"
		"--experimental_writable_outputs"
		"--noenable_bzlmod"
		"--config=stamp"
		"--nogzip_is_pigz"
		"--nokmi_symbol_list_violations_check"
		"--//build/bazel_mgk_rules:kernel_version=6.6"
		"--lto=${LTO_MODE}"
		"--defconfig_fragment=${ACTIVE_FRAGMENT_LABEL}"
	)

	if (( BUILD_FULL )); then
		step "Building FULL MGKI target (kernel + external modules + dist) with --lto=$LTO_MODE --jobs=$JOBS"
		"$TREE_ROOT/tools/bazel" "${BAZEL_STARTUP[@]}" build "${BAZEL_COMMON[@]}" \
			//kernel_device_modules-6.6:mgk_64_k66_customer_modules_install.user
		"$TREE_ROOT/tools/bazel" "${BAZEL_STARTUP[@]}" run "${BAZEL_COMMON[@]}" \
			//kernel_device_modules-6.6:mgk_64_k66_customer_dist.user -- --dist_dir="${OUT_DIR}/dist"
	else
		step "Building MGKI kernel target (mgk_64_k66_kernel_aarch64.user) with --lto=$LTO_MODE --jobs=$JOBS"
		"$TREE_ROOT/tools/bazel" "${BAZEL_STARTUP[@]}" build "${BAZEL_COMMON[@]}" \
			//kernel_device_modules-6.6:mgk_64_k66_kernel_aarch64.user
	fi
else
	step "Package-only: reusing existing build in bazel-bin"
fi

# -------------------------------------------------------- locate artifacts ---
KERNEL_BIN_DIR="$TREE_ROOT/bazel-bin/kernel_device_modules-6.6/mgk_64_k66_kernel_aarch64.user"
[[ -f "$KERNEL_BIN_DIR/Image" ]] || die "Image not found in $KERNEL_BIN_DIR — run without --package-only first"
[[ -f "$KERNEL_BIN_DIR/Module.symvers" ]] || die "Module.symvers not found in $KERNEL_BIN_DIR"

for img in Image Image.lz4 Image.gz; do
	if [[ -f "$KERNEL_BIN_DIR/$img" ]]; then
		printf '    %-12s %s\n' "$img" "$(du -h "$KERNEL_BIN_DIR/$img" | cut -f1)"
	fi
done

# ------------------------------------------------------- binary & config QA ---
step "Verifying built Image (ikconfig, root symbols, KMI CRCs)"
TMP_CFG="$(mktemp)"
trap 'rm -f "$TMP_CFG"; die "failed at line $LINENO"' ERR
"$KERNEL_DIR/scripts/extract-ikconfig" "$KERNEL_BIN_DIR/Image" > "$TMP_CFG" \
	|| die "failed to extract ikconfig from Image"

LINUX_VER_LINE="$(strings -a "$KERNEL_BIN_DIR/Image" | grep -m1 '^Linux version ' || true)"
KERNEL_RELEASE="$(printf '%s' "$LINUX_VER_LINE" | awk '{print $3}')"
[[ -n "$KERNEL_RELEASE" ]] || die "could not read Linux version from Image"
ok "kernel release: $KERNEL_RELEASE"

BASE_VERSION="$(make -s -C "$KERNEL_DIR" kernelversion 2>/dev/null || true)"
[[ -n "$BASE_VERSION" ]] || BASE_VERSION="${KERNEL_RELEASE%%-*}"

if [[ "$LTO_MODE" == "thin" ]]; then
	grep -q '^CONFIG_LTO_CLANG_THIN=y' "$TMP_CFG" \
		|| die "--lto=thin was requested but CONFIG_LTO_CLANG_THIN is not enabled in Image"
	ok "CONFIG_LTO_CLANG_THIN=y"
elif [[ "$LTO_MODE" == "none" ]]; then
	grep -q '^CONFIG_LTO_NONE=y' "$TMP_CFG" \
		|| die "--lto=none was requested but CONFIG_LTO_NONE is not enabled in Image"
	ok "CONFIG_LTO_NONE=y"
fi

grep -q '^CONFIG_MODVERSIONS=y' "$TMP_CFG" \
	|| die "CONFIG_MODVERSIONS is not enabled — OSS ROM modules will fail to load"
ok "CONFIG_MODVERSIONS=y"

grep -q '^# CONFIG_MODULE_SIG_PROTECT is not set' "$TMP_CFG" \
	|| die "CONFIG_MODULE_SIG_PROTECT is still enabled — OSS ROM modules will be rejected"
ok "MODULE_SIG_PROTECT disabled"

KSU_SYMS="$(strings -a "$KERNEL_BIN_DIR/Image" | grep -c 'ksu_' || true)"
if grep -q '^CONFIG_KSU=y' "$TMP_CFG"; then
	(( KSU_SYMS > 0 )) || die "CONFIG_KSU=y but Image carries no ksu_ symbols"
	ok "root: present ($KSU_SYMS ksu_ strings in Image)"
else
	(( KSU_SYMS == 0 )) || die "root is off in .config but Image carries $KSU_SYMS ksu_ strings"
	ok "root: none (0 ksu_ strings in Image)"
fi

if grep -q '^CONFIG_TCP_CONG_BBR3=y' "$TMP_CFG"; then
	BBR3_SYMS="$(strings -a "$KERNEL_BIN_DIR/Image" | grep -c 'bbr3' || true)"
	(( BBR3_SYMS > 0 )) || die "CONFIG_TCP_CONG_BBR3=y but Image carries no bbr3 strings"
	ok "congestion control: BBRv3 present ($BBR3_SYMS bbr3 strings)"
fi

if grep -q '^CONFIG_ZSTD_COMPRESS=y' "$TMP_CFG"; then
	ZSTD_157="$(strings -a "$KERNEL_BIN_DIR/Image" | grep -cx '1\.5\.7' || true)"
	(( ZSTD_157 > 0 )) || die "CONFIG_ZSTD_COMPRESS=y but Zstd 1.5.7 version string missing in Image"
	ok "compression: Zstd 1.5.7 present"
fi

if grep -q '^CONFIG_LZ4_DECOMPRESS=y' "$TMP_CFG"; then
	LZ4_111="$(strings -a "$KERNEL_BIN_DIR/Image" | grep -cx 'LZ4-1\.11\.1' || true)"
	(( LZ4_111 > 0 )) || die "CONFIG_LZ4_DECOMPRESS=y but LZ4-1.11.1 version string missing in Image"
	ok "compression: LZ4 1.11.1 present"
fi

for sym in CONFIG_SCHED_BORE CONFIG_CPU_FREQ_GOV_REFLEX CONFIG_STORMBREAKER_CPUFREQ_REASSERT \
           CONFIG_STORMBREAKER_CPUFREQ_GUARD CONFIG_MQ_IOSCHED_ADIOS \
           CONFIG_STORMBREAKER_IOSCHED_REASSERT CONFIG_DEFAULT_FQ_CODEL; do
	if grep -q "^${sym}=y" "$TMP_CFG"; then
		ok "${sym}=y"
	fi
done

if (( DO_CRC_CHECK )); then
	if [[ -d "$MODULES_DIR" ]]; then
		python3 "$KERNEL_DIR/tools/stormbreaker/check-kmi-crcs.py" \
			"$KERNEL_BIN_DIR/Module.symvers" "$MODULES_DIR" \
			|| die "KMI CRC check failed against $MODULES_DIR"
		ok "KMI CRC check passed against $(find "$MODULES_DIR" -name '*.ko' | wc -l) reference OSS modules"
	else
		warn "reference modules dir not found ($MODULES_DIR) — skipping KMI CRC check"
	fi
fi

rm -f "$TMP_CFG"
trap 'die "failed at line $LINENO"' ERR

# --------------------------------------------------------------------- zip ---
NAME="StormBreaker-OSS-${BASE_VERSION}"
[[ -n "$VARIANT" ]] && NAME="${NAME}-${VARIANT}"
mkdir -p "$DIST_DIR"

make_zip() {
	rm -f "$2"
	if (( ZIP_FALLBACK )); then
		warn "zip(1) not installed, using python3 zipfile"
		python3 - "$1" "$2" <<-'PYZIP'
			import os, sys, zipfile
			stage, out = sys.argv[1], sys.argv[2]
			with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
			    for root, dirs, files in os.walk(stage):
			        for f in sorted(files):
			            full = os.path.join(root, f)
			            rel = os.path.relpath(full, stage)
			            if rel.startswith('.'):
			                continue
			            z.write(full, rel)
		PYZIP
	else
		( cd "$1" && zip -r9 -q "$2" . -x '.*' )
	fi
}

if (( DO_ZIP )); then
	step "Packaging modular installer zip"
	src="$KERNEL_DIR/installer"
	[[ -d "$src" ]] || die "installer/ directory missing"

	payload="$(sed -n 's/^KERNEL_PAYLOADS="\([^" ]*\).*/\1/p' "$src/config.sh" | head -n1)"
	[[ -n "$payload" ]] || payload="Image"
	[[ -f "$KERNEL_BIN_DIR/$payload" ]] \
		|| die "config.sh asks for $payload, which this build did not produce"
	printf '    payload: %s (%s)\n' "$payload" "$(du -h "$KERNEL_BIN_DIR/$payload" | cut -f1)"

	stage="$(mktemp -d)"
	cp -a "$src/." "$stage/"
	rm -f "$stage"/Image "$stage"/Image.gz "$stage"/Image.lz4
	rm -f "$stage"/.[!.]* 2>/dev/null || true
	cp "$KERNEL_BIN_DIR/$payload" "$stage/$payload"

	lto_label="LTO=none"
	case "$LTO_MODE" in
		thin)    lto_label="ThinLTO" ;;
		full)    lto_label="FullLTO" ;;
		none)    lto_label="LTO=none" ;;
		default) lto_label="LTO=default" ;;
	esac
	sed -i "s|@PLATFORM@|${BASE_VERSION}|g; s|@LTO@|${lto_label}|g" "$stage/banner.txt"

	printf '%s\n%s\n' "$KERNEL_RELEASE${VARIANT:+ ($VARIANT)}" \
		"$(date '+%Y-%m-%d %H:%M')" > "$stage/version"

	if [[ -n "$VARIANT" ]]; then
		sed -i "s/^\(  Features: .*\)$/\1 | $VARIANT/" "$stage/banner.txt"
		sed -i "s/^kernel\.string=\(.*\)$/kernel.string=\1-$VARIANT/" "$stage/anykernel.sh"
	fi

	chmod 755 "$stage"/*.sh "$stage/tools"/* "$stage/modules"/*.sh \
		"$stage/META-INF/com/google/android/update-binary"
	[[ -d "$stage/extras" ]] && chmod 755 "$stage/extras" || true

	for f in "$stage"/*.sh "$stage/modules"/*.sh "$stage/extras"/*.sh \
	         "$stage/META-INF/com/google/android/update-binary"; do
		[[ -f "$f" ]] || continue
		sh -n "$f" || die "syntax error in $(basename "$f")"
	done
	ok "shell syntax checked"

	zip_path="$DIST_DIR/${NAME}.zip"
	make_zip "$stage" "$zip_path"
	rm -rf "$stage"
	ok "$zip_path ($(du -h "$zip_path" | cut -f1))"
fi

# ---------------------------------------------------------------- boot.img ---
if (( DO_BOOTIMG )); then
	step "Repacking boot.img from stock template"
	if [[ ! -f "$STOCK_BOOT" ]]; then
		warn "stock boot.img not found: $STOCK_BOOT — skipping boot.img"
	else
		work="$(mktemp -d)"
		stock_argstr="$(unpack_bootimg --boot_img "$STOCK_BOOT" \
			--out "$work/unpacked" --format=mkbootimg)"
		eval "stock_args=($stock_argstr)"
		filtered=(); skip=0
		for a in "${stock_args[@]}"; do
			if (( skip )); then skip=0; continue; fi
			case "$a" in
			--kernel|--ramdisk|--out|--output|-o) skip=1; continue ;;
			esac
			filtered+=("$a")
		done
		boot_path="$DIST_DIR/${NAME}-boot.img"
		mkbootimg "${filtered[@]}" \
			--kernel "$KERNEL_BIN_DIR/Image.lz4" \
			--output "$boot_path" \
			|| die "mkbootimg failed"
		"$KERNEL_DIR/tools/stormbreaker/graft-avb-footer.py" \
			"$boot_path" "$STOCK_BOOT" "$boot_path.avb" \
			|| die "grafting the stock AVB vbmeta failed"
		mv -f "$boot_path.avb" "$boot_path"
		rm -rf "$work"
		ok "$boot_path ($(du -h "$boot_path" | cut -f1))"
	fi
fi

# ------------------------------------------------------------------ report ---
BUILD_END="$(date +%s)"
D=$(( BUILD_END - BUILD_START ))
step "Done in $(( D / 60 ))m $(( D % 60 ))s"
ls -lh "$DIST_DIR" | tail -n +2 | awk '{printf "    %-52s %s\n", $9, $5}'
