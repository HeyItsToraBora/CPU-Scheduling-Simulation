#!/bin/bash
# Runs every scenario in tests/ with each tie-breaking algorithm (RR, SJF, SRTF)
# and saves the output in tests/output/.
#
# Usage: ./run_tests.sh [quantum] [priority_convention]
#   quantum             : RR time quantum                 (default 2)
#   priority_convention : 1 = smaller number is higher    (default 1)
#                         2 = larger number is higher

quantum=${1:-2}
convention=${2:-1}
dir=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$dir/tests/output"

for scenario in "$dir"/tests/scenario*.txt; do
    name=$(basename "$scenario" .txt)
    for tie in 1 2 3; do
        case $tie in
            1) algo="RR_q$quantum"; settings="$convention\n1\n$quantum\n" ;;
            2) algo="SJF";          settings="$convention\n2\n" ;;
            3) algo="SRTF";         settings="$convention\n3\n" ;;
        esac
        out="$dir/tests/output/${name}_${algo}.txt"
        { cat "$scenario"; printf "$settings"; } | bash "$dir/scheduler.sh" > "$out"
        echo "==================== $name  [$algo] ===================="
        sed -n '/RESULTS/,$p' "$out"
        echo
    done
done
echo "Full outputs saved in tests/output/"
