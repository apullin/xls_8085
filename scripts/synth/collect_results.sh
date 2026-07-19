#!/usr/bin/env bash
set -euo pipefail

root=${1:-build/synth}

printf 'arch\tcore\tpart\tgit_rev\tseed\ttarget\tfmax_mhz\tarea_kind\tarea_used\tff_used\tsummary\n'
while IFS= read -r summary; do
    awk -F '\t' -v path="$summary" '
        { value[$1] = $2 }
        END {
            part = value["PART"]
            if (part == "") part = "-"
            seed = value["SEED"]
            if (seed == "") seed = "-"
            target = value["TARGET_MHZ"]
            if (target == "") target = value["TARGET_PERIOD_NS"] "ns"
            area_kind = value["AREA_KIND"]
            area_used = value["AREA_USED"]
            ff_used = value["FF_USED"]
            if (area_kind == "" && value["LUT4"] != "") area_kind = "LUT4"
            if (area_kind == "") area_kind = "CLB_LUTS"
            if (area_used == "") area_used = value["LUT4"]
            if (area_used == "") area_used = value["CLB_LUTS"]
            if (ff_used == "") ff_used = value["REGISTERS"]
            if (ff_used == "") ff_used = value["CLB_REGISTERS"]
            printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n",
                value["ARCH"], value["CORE"], part, value["GIT_REV"], seed,
                target, value["FMAX_MHZ"], area_kind, area_used, ff_used, path
        }
    ' "$summary"
done < <(find "$root" -type f -name summary.tsv | sort)
