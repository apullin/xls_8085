#!/usr/bin/env bash
set -euo pipefail

usage() {
    echo "usage: $0 <i8085|n8085|m8085> [period-ns] [noretime|retime] [core|interface]" >&2
    exit 2
}

[[ $# -ge 1 && $# -le 4 ]] || usage
core=$1
period=${2:-4.0}
retiming=${3:-noretime}
interface_mode=${4:-core}
case "$core" in i8085|n8085|m8085) ;; *) usage ;; esac
[[ $period =~ ^[0-9]+([.][0-9]+)?$ ]] || usage
case "$retiming" in noretime|retime) ;; *) usage ;; esac
case "$interface_mode" in core|interface) ;; *) usage ;; esac

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd "$script_dir/../.." && pwd)
remote=${RADIANT_REMOTE:-pullin@peri}
remote_dir=${RADIANT_REMOTE_DIR:-/tmp/cpu8085-radiant-${USER:-run}}
radiantc=${RADIANTC:-/home/pullin/lscc/radiant/2026.1/bin/lin64/radiantc}
part=${RADIANT_PART:-LIFCL-40-7BG400I}
performance=${RADIANT_PERFORMANCE:-7_High-Performance_1.0V}
safe_part=${part//-/_}
safe_period=${period//./p}
relative_out=build/synth/radiant/$safe_part/$core/period_${safe_period}ns/$retiming/$interface_mode
remote_log=build/synth/radiant/logs/${safe_part}_${core}_${safe_period}ns_${retiming}_${interface_mode}.log

git_rev=$(git -C "$repo_root" rev-parse --short HEAD 2>/dev/null || echo unknown)
if [[ -n $(git -C "$repo_root" status --porcelain --untracked-files=normal 2>/dev/null) ]]; then
    git_rev=${git_rev}-dirty
fi
case "$core" in
    i8085) rtl_sources=(i8085/i8085_cpu.v i8085/i8085_core_parity_opt.v i8085/i8085_decode.v i8085/i8085_synth_top.v) ;;
    n8085) rtl_sources=(n8085/n8085_cpu.v n8085/n8085_alu.v n8085/n8085_decode.v n8085/n8085_synth_top.v) ;;
    m8085) rtl_sources=(m8085/m8085_cpu.v m8085/m8085_alu.v m8085/m8085_decode.v i8085/i8085_core_parity_opt.v i8085/i8085_decode.v m8085/m8085_synth_top.v) ;;
esac
rtl_hash=$(git -C "$repo_root" hash-object "${rtl_sources[@]}" | git -C "$repo_root" hash-object --stdin)

rsync -a --delete \
    --exclude .git \
    --exclude build \
    "$repo_root/" "$remote:$remote_dir/"

# shellcheck disable=SC2029 # Values are locally validated and intentionally expanded.
if ! ssh "$remote" \
    "mkdir -p '$remote_dir/build/synth/radiant/logs' && \
     cd '$remote_dir' && \
     '$radiantc' scripts/synth/radiant_ooc.tcl \
       '$core' '$period' '$retiming' '$interface_mode' '$part' '$performance' \
       > '$remote_dir/$remote_log' 2>&1"; then
    # shellcheck disable=SC2029
    ssh "$remote" "tail -80 '$remote_dir/$remote_log'" || true
    exit 1
fi

# shellcheck disable=SC2029
ssh "$remote" "grep '^RADIANT_OOC_COMPLETE ' '$remote_dir/$remote_log'"

mkdir -p "$repo_root/build/synth/radiant"
rsync -a \
    "$remote:$remote_dir/build/synth/radiant/" \
    "$repo_root/build/synth/radiant/"

impl_dir=$repo_root/$relative_out/impl
prefix=${core}_nexus_impl
twr=$impl_dir/$prefix.twr
mrp=$impl_dir/$prefix.mrp
par=$impl_dir/$prefix.par

fmax_mhz=$(awk '/Actual \(all paths\)/ { for (i = 1; i <= NF; i++) if ($i == "MHz") { print $(i-1); exit } }' "$twr")
lut4=$(awk '/Number of LUT4s:/ { print $4; exit }' "$mrp")
registers=$(awk '/Number of SLICE[[:space:]]+registers:/ { print $5; exit }' "$mrp")
slices=$(awk '/^[[:space:]]+SLICE[[:space:]]+[0-9]+\// { split($2, value, "/"); print value[1]; exit }' "$par")
tool_version=$(awk '/^Lattice Timing Report/ { print $NF; exit }' "$twr")

for value in "$fmax_mhz" "$lut4" "$registers" "$slices"; do
    [[ $value =~ ^[0-9]+([.][0-9]+)?$ ]] || {
        echo "failed to parse routed Radiant result in $relative_out" >&2
        exit 1
    }
done
grep -Eq 'Hold at .*Timing Errors: 0 endpoints' "$twr" || {
    echo "Radiant result has hold violations: $relative_out" >&2
    exit 1
}

summary=$repo_root/$relative_out/summary.tsv
{
    printf 'ARCH\tradiant\n'
    printf 'CORE\t%s\n' "$core"
    printf 'PART\t%s\n' "$part"
    printf 'PERFORMANCE\t%s\n' "$performance"
    printf 'TOOL_VERSION\t%s\n' "$tool_version"
    printf 'GIT_REV\t%s\n' "$git_rev"
    printf 'RTL_HASH\t%s\n' "$rtl_hash"
    printf 'FEATURE_PROFILE\tbenchmark-no-interrupts\n'
    printf 'INTERFACE_MODE\t%s\n' "$interface_mode"
    printf 'RETIMING\t%s\n' "$retiming"
    printf 'TARGET_PERIOD_NS\t%s\n' "$period"
    printf 'FMAX_MHZ\t%s\n' "$fmax_mhz"
    printf 'LUT4\t%s\n' "$lut4"
    printf 'REGISTERS\t%s\n' "$registers"
    printf 'SLICES\t%s\n' "$slices"
    if [[ $retiming == retime ]]; then
        printf 'EQUIVALENCE_STATUS\tunverified-after-retiming\n'
    else
        printf 'EQUIVALENCE_STATUS\trtl-netlist-not-checked\n'
    fi
} | tee "$summary"
