#!/usr/bin/env bash
set -euo pipefail

usage() {
    echo "usage: $0 <ice40|ecp5> [comma-separated-seeds] [target-mhz]" >&2
    exit 2
}

[[ $# -ge 1 && $# -le 3 ]] || usage
arch=$1
seed_csv=${2:-1,2,3,4,5}
target_mhz=${3:-}
case "$arch" in
    ice40|ecp5) ;;
    *) usage ;;
esac

IFS=',' read -r -a seeds <<< "$seed_csv"
for seed in "${seeds[@]}"; do
    [[ $seed =~ ^[0-9]+$ ]] || usage
done

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
for core in i8085 n8085 m8085; do
    for seed in "${seeds[@]}"; do
        if [[ -n $target_mhz ]]; then
            "$script_dir/run_nextpnr.sh" "$arch" "$core" "$seed" "$target_mhz"
        else
            "$script_dir/run_nextpnr.sh" "$arch" "$core" "$seed"
        fi
    done
done

"$script_dir/collect_results.sh" "${SYNTH_BUILD:-build/synth/multitarget}/$arch"
