#!/usr/bin/env bash
set -euo pipefail

usage() {
    echo "usage: $0 <i8085|n8085|m8085> [period-ns] [part]" >&2
    exit 2
}

[[ $# -ge 1 && $# -le 3 ]] || usage

core=$1
period=${2:-4.0}
part=${3:-xck26-sfvc784-2LV-c}
case "$core" in
    i8085|n8085|m8085) ;;
    *) usage ;;
esac
[[ $period =~ ^[0-9]+([.][0-9]+)?$ ]] || usage
[[ $part =~ ^[A-Za-z0-9._-]+$ ]] || usage

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd "$script_dir/../.." && pwd)
remote=${VIVADO_REMOTE:-pullin@peri}
remote_dir=${VIVADO_REMOTE_DIR:-/tmp/cpu8085-vivado-${USER:-run}}
safe_part=${part//-/_}
safe_period=${period//./p}
remote_out=build/synth/vivado/$safe_part/$core/period_${safe_period}ns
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
    "mkdir -p '$remote_dir/$remote_out' && \
     source \"\$HOME/Xilinx/2025.2.1/Vivado/settings64.sh\" && \
     cd '$remote_dir' && \
     vivado -mode batch -nolog -nojournal \
       -source scripts/synth/vivado_ooc.tcl \
       -tclargs '$core' '$period' '$part' '$git_rev' '$rtl_hash' \
       > '$remote_dir/$remote_out/vivado.log' 2>&1"; then
    # shellcheck disable=SC2029
    ssh "$remote" "tail -80 '$remote_dir/$remote_out/vivado.log'" || true
    exit 1
fi

# shellcheck disable=SC2029
ssh "$remote" \
    "grep '^VIVADO_OOC_RESULT ' '$remote_dir/$remote_out/vivado.log' || \
     tail -20 '$remote_dir/$remote_out/vivado.log'"

mkdir -p "$repo_root/build/synth/vivado"
rsync -a \
    "$remote:$remote_dir/build/synth/vivado/" \
    "$repo_root/build/synth/vivado/"
