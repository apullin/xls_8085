#!/usr/bin/env bash
set -euo pipefail

usage() {
    echo "usage: $0 <ice40|ecp5> <i8085|n8085|m8085> [seed] [target-mhz]" >&2
    exit 2
}

[[ $# -ge 2 && $# -le 4 ]] || usage

arch=$1
core=$2
seed=${3:-1}

case "$arch" in
    ice40) default_target_mhz=50 ;;
    ecp5)  default_target_mhz=100 ;;
    *) usage ;;
esac
target_mhz=${4:-$default_target_mhz}
[[ $seed =~ ^[0-9]+$ ]] || usage
[[ $target_mhz =~ ^[0-9]+([.][0-9]+)?$ ]] || usage

case "$core" in
    i8085)
        top=i8085_synth_top
        sources=(
            i8085/i8085_cpu.v
            i8085/i8085_core_parity_opt.v
            i8085/i8085_decode.v
            i8085/i8085_synth_top.v
        )
        ;;
    n8085)
        top=n8085_synth_top
        sources=(
            n8085/n8085_cpu.v
            n8085/n8085_alu.v
            n8085/n8085_decode.v
            n8085/n8085_synth_top.v
        )
        ;;
    m8085)
        top=m8085_synth_top
        sources=(
            m8085/m8085_cpu.v
            m8085/m8085_alu.v
            m8085/m8085_decode.v
            i8085/i8085_core_parity_opt.v
            i8085/i8085_decode.v
            m8085/m8085_synth_top.v
        )
        ;;
    *) usage ;;
esac

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd "$script_dir/../.." && pwd)
cd "$repo_root"

YOSYS=${YOSYS:-yosys}
NEXTPNR_ICE40=${NEXTPNR_ICE40:-nextpnr-ice40}
NEXTPNR_ECP5=${NEXTPNR_ECP5:-nextpnr-ecp5}
JQ=${JQ:-jq}

safe_target=${target_mhz//./p}
out_dir=${SYNTH_BUILD:-build/synth/multitarget}/$arch/$core/seed-$seed/target-${safe_target}mhz
mkdir -p "$out_dir"

case "$arch" in
    ice40)
        pnr_tool=$NEXTPNR_ICE40
        part=up5k-sg48
        ;;
    ecp5)
        pnr_tool=$NEXTPNR_ECP5
        ecp5_device=${ECP5_DEVICE:-25k}
        ecp5_package=${ECP5_PACKAGE:-CABGA381}
        ecp5_speed=${ECP5_SPEED:-6}
        case "$ecp5_device" in
            12k|25k|45k|85k) ;;
            *) echo "unsupported ECP5 device '$ecp5_device'" >&2; exit 2 ;;
        esac
        part=ecp5-${ecp5_device}-${ecp5_package}-speed${ecp5_speed}
        ;;
esac

rtl_hash=$(git hash-object "${sources[@]}" | git -C "$repo_root" hash-object --stdin)
{
    printf 'ARCH\t%s\n' "$arch"
    printf 'CORE\t%s\n' "$core"
    printf 'TOP\t%s\n' "$top"
    printf 'PART\t%s\n' "$part"
    printf 'SEED\t%s\n' "$seed"
    printf 'TARGET_MHZ\t%s\n' "$target_mhz"
    printf 'SOURCE\t%s\n' "${sources[@]}"
    printf 'SOURCE_HASH\t'
    git hash-object "${sources[@]}" | tr '\n' ' '
    printf '\n'
    printf 'RTL_HASH\t%s\n' "$rtl_hash"
    "$YOSYS" -V 2>&1
    "$pnr_tool" --version 2>&1
} > "$out_dir/manifest.txt"

source_list=${sources[*]}
case "$arch" in
    ice40)
        "$YOSYS" -q -p \
            "read_verilog -sv $source_list; synth_ice40 -top $top -json $out_dir/synth.json" \
            2>&1 | tee "$out_dir/synth.log"
        "$NEXTPNR_ICE40" \
            --up5k --package sg48 \
            --json "$out_dir/synth.json" \
            --seed "$seed" \
            --freq "$target_mhz" \
            --timing-allow-fail \
            --asc "$out_dir/design.asc" \
            --report "$out_dir/report.json" \
            2>&1 | tee "$out_dir/pnr.log"
        area_kind=ICESTORM_LC
        area_used=$($JQ -r '.utilization.ICESTORM_LC.used' "$out_dir/report.json")
        ff_used=NA
        ;;
    ecp5)
        "$YOSYS" -q -p \
            "read_verilog -sv $source_list; synth_ecp5 -top $top -json $out_dir/synth.json" \
            2>&1 | tee "$out_dir/synth.log"
        "$NEXTPNR_ECP5" \
            --"$ecp5_device" --package "$ecp5_package" --speed "$ecp5_speed" \
            --json "$out_dir/synth.json" \
            --seed "$seed" \
            --freq "$target_mhz" \
            --timing-allow-fail \
            --lpf-allow-unconstrained \
            --textcfg "$out_dir/design.config" \
            --report "$out_dir/report.json" \
            2>&1 | tee "$out_dir/pnr.log"
        area_kind=TRELLIS_COMB
        area_used=$($JQ -r '.utilization.TRELLIS_COMB.used' "$out_dir/report.json")
        ff_used=$($JQ -r '.utilization.TRELLIS_FF.used' "$out_dir/report.json")
        ;;
esac

fmax_mhz=$($JQ -r '[.fmax[]?.achieved] | max // empty' "$out_dir/report.json")
[[ $area_used =~ ^[0-9]+$ ]] || {
    echo "invalid or missing area in $out_dir/report.json" >&2
    exit 1
}
[[ $fmax_mhz =~ ^[0-9]+([.][0-9]+)?$ ]] || {
    echo "invalid or missing Fmax in $out_dir/report.json" >&2
    exit 1
}
git_rev=$(git rev-parse --short HEAD 2>/dev/null || echo unknown)
if [[ -n $(git status --porcelain --untracked-files=normal 2>/dev/null) ]]; then
    git_rev=${git_rev}-dirty
fi

{
    printf 'ARCH\t%s\n' "$arch"
    printf 'CORE\t%s\n' "$core"
    printf 'PART\t%s\n' "$part"
    printf 'GIT_REV\t%s\n' "$git_rev"
    printf 'RTL_HASH\t%s\n' "$rtl_hash"
    printf 'SEED\t%s\n' "$seed"
    printf 'TARGET_MHZ\t%s\n' "$target_mhz"
    printf 'FMAX_MHZ\t%s\n' "$fmax_mhz"
    printf 'AREA_KIND\t%s\n' "$area_kind"
    printf 'AREA_USED\t%s\n' "$area_used"
    printf 'FF_USED\t%s\n' "$ff_used"
} | tee "$out_dir/summary.tsv"
