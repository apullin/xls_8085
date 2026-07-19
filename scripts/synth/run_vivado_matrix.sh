#!/usr/bin/env bash
set -euo pipefail

usage() {
    echo "usage: $0 [comma-separated-cores] [comma-separated-periods-ns] [part]" >&2
    exit 2
}

[[ $# -le 3 ]] || usage
core_csv=${1:-i8085,n8085,m8085}
period_csv=${2:-4.0}
part=${3:-xck26-sfvc784-2LV-c}

IFS=',' read -r -a cores <<< "$core_csv"
IFS=',' read -r -a periods <<< "$period_csv"
for core in "${cores[@]}"; do
    case "$core" in
        i8085|n8085|m8085) ;;
        *) usage ;;
    esac
done
for period in "${periods[@]}"; do
    [[ $period =~ ^[0-9]+([.][0-9]+)?$ ]] || usage
done

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
for core in "${cores[@]}"; do
    for period in "${periods[@]}"; do
        "$script_dir/run_vivado_remote.sh" "$core" "$period" "$part"
    done
done

"$script_dir/collect_results.sh" build/synth/vivado
