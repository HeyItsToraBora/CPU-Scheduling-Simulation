#!/bin/bash
# =====================================================================
#  CPU Scheduling Simulation  -  OS Final Project
#  Alexandria University - SIM - Operating Systems
#
#  Algorithm : Priority Scheduling.
#              Processes with the SAME priority are ordered by a
#              tie-breaking algorithm chosen by the user:
#                1) RR   (Round Robin, user-defined quantum q)
#                2) SJF  (non-preemptive)
#                3) SRTF (preemptive)
#
#  Nothing is hard-coded: the number of processes, every process
#  attribute, the priority convention, the tie-breaking algorithm
#  and the quantum are all entered by the user.
#
#  Usage:
#     ./scheduler.sh                 (interactive)
#     ./scheduler.sh < input.txt     (answers read from a file)
# =====================================================================

# ----------------------------- Data ----------------------------------
# One array per process attribute; index i = i-th process entered.
declare -a PID        # Process ID
declare -a AT         # Arrival Time
declare -a BT         # Burst Time
declare -a PR         # Priority
declare -a REM        # Remaining burst time (used during simulation)
declare -a CT         # Completion Time
declare -a TAT        # Turnaround Time = CT - AT
declare -a WT         # Waiting Time    = TAT - BT

# Gantt chart segments (consecutive units of the same process are merged)
declare -a G_LABEL
declare -a G_START
declare -a G_END

n=0              # number of processes
order=1          # 1 = smaller number is higher priority, 2 = larger number is higher
tie=0            # 1 = RR, 2 = SJF, 3 = SRTF
quantum=0        # RR time quantum
INPUT=""         # value returned by read_value

# ----------------------------- Input ---------------------------------

# read_value "prompt"
# Reads one value into the global INPUT.
# When the input is not a terminal (e.g. a test file), blank lines and
# lines starting with '#' are skipped and the value is echoed, so the
# output looks the same as an interactive run.
read_value() {
    local prompt=$1
    local line
    while true; do
        if [ -t 0 ]; then
            read -r -p "$prompt" line || { echo; echo "Input ended."; exit 1; }
        else
            read -r line || { echo; echo "ERROR: input ended unexpectedly."; exit 1; }
            line=$(echo "$line" | tr -d '\r')            # tolerate Windows line endings
            if [ -z "${line// /}" ] || [ "${line:0:1}" = "#" ]; then
                continue
            fi
            echo "$prompt$line"
        fi
        INPUT=$(echo "$line" | xargs)                    # trim spaces
        return 0
    done
}

# is_int value -> 0 if value is a non-negative integer
is_int() {
    [[ $1 =~ ^[0-9]+$ ]]
}

# read_int "prompt" min [max]
# Keeps asking until the user enters an integer in [min, max].
read_int() {
    local prompt=$1 min=$2 max=$3
    while true; do
        read_value "$prompt"
        if is_int "$INPUT"; then
            INPUT=$((10#$INPUT))                         # remove leading zeros
            if [ "$INPUT" -ge "$min" ] && { [ -z "$max" ] || [ "$INPUT" -le "$max" ]; }; then
                return 0
            fi
        fi
        if [ -n "$max" ]; then
            echo "  Invalid value. Enter an integer from $min to $max."
        else
            echo "  Invalid value. Enter an integer >= $min."
        fi
    done
}

# read_pid "prompt" -> reads a non-empty process ID that is not used yet
read_pid() {
    local prompt=$1 j used
    while true; do
        read_value "$prompt"
        if [ -z "$INPUT" ] || [[ $INPUT =~ [[:space:]] ]]; then
            echo "  Invalid ID. Enter an ID without spaces."
            continue
        fi
        used=0
        for ((j = 0; j < ${#PID[@]}; j++)); do
            if [ "${PID[$j]}" = "$INPUT" ]; then used=1; fi
        done
        if [ $used -eq 1 ]; then
            echo "  ID '$INPUT' is already used. Enter a different ID."
            continue
        fi
        return 0
    done
}

read_processes() {
    local i
    echo "=============================================="
    echo "        CPU Scheduling Simulation"
    echo "   Priority Scheduling with tie-breaking"
    echo "=============================================="
    read_int "Enter the number of processes: " 1
    n=$INPUT

    for ((i = 0; i < n; i++)); do
        echo
        echo "--- Process $((i + 1)) of $n ---"
        read_pid "  Process ID   : "
        PID[$i]=$INPUT
        read_int "  Arrival Time : " 0
        AT[$i]=$INPUT
        read_int "  Burst Time   : " 1
        BT[$i]=$INPUT
        read_int "  Priority     : " 0
        PR[$i]=$INPUT
    done
}

read_settings() {
    echo
    echo "Priority convention:"
    echo "  1) Smaller number = higher priority"
    echo "  2) Larger number  = higher priority"
    read_int "Choose (1-2): " 1 2
    order=$INPUT

    echo
    echo "Tie-breaking algorithm for processes with EQUAL priority:"
    echo "  1) RR   - Round Robin (preemptive, time quantum q)"
    echo "  2) SJF  - Shortest Job First (non-preemptive)"
    echo "  3) SRTF - Shortest Remaining Time First (preemptive)"
    read_int "Choose (1-3): " 1 3
    tie=$INPUT

    if [ $tie -eq 1 ]; then
        read_int "Enter the time quantum q: " 1
        quantum=$INPUT
    fi
}

# --------------------------- Helpers ---------------------------------

# higher_priority i j -> 0 (true) if process i has a STRICTLY higher priority than j
higher_priority() {
    if [ $order -eq 1 ]; then
        [ "${PR[$1]}" -lt "${PR[$2]}" ]
    else
        [ "${PR[$1]}" -gt "${PR[$2]}" ]
    fi
}

# better i j running -> 0 (true) if process i should be chosen before j
# Used by SJF and SRTF. Comparison order:
#   1. higher priority
#   2. shorter remaining time (for SJF a waiting job's remaining = its burst)
#   3. the process already running keeps the CPU (no useless context switch)
#   4. earlier arrival time
#   5. entered first
better() {
    local i=$1 j=$2 running=$3
    if higher_priority $i $j; then return 0; fi
    if higher_priority $j $i; then return 1; fi
    if [ "${REM[$i]}" -lt "${REM[$j]}" ]; then return 0; fi
    if [ "${REM[$i]}" -gt "${REM[$j]}" ]; then return 1; fi
    if [ "$i" -eq "$running" ]; then return 0; fi
    if [ "$j" -eq "$running" ]; then return 1; fi
    if [ "${AT[$i]}" -lt "${AT[$j]}" ]; then return 0; fi
    if [ "${AT[$i]}" -gt "${AT[$j]}" ]; then return 1; fi
    [ "$i" -lt "$j" ]
}

# add_gantt label time -> records that 'label' used the CPU during [time, time+1]
add_gantt() {
    local label=$1 t=$2
    local last=$((${#G_LABEL[@]} - 1))
    if [ $last -ge 0 ] && [ "${G_LABEL[$last]}" = "$label" ] && [ "${G_END[$last]}" -eq "$t" ]; then
        G_END[$last]=$((t + 1))
    else
        G_LABEL+=("$label")
        G_START+=("$t")
        G_END+=($((t + 1)))
    fi
}

# ------------------------- Scheduling --------------------------------
# The simulation advances the clock one time unit at a time.
# At every time unit the scheduler decides which process uses the CPU.
# If no process has arrived yet, the CPU stays IDLE for that unit.

# Priority + SJF (non-preemptive) or Priority + SRTF (preemptive)
schedule_sjf_srtf() {
    local t=0 done=0 running=-1 best i
    while [ $done -lt $n ]; do
        # SJF is non-preemptive: a running process keeps the CPU until it finishes.
        if [ $tie -eq 3 ] || [ $running -eq -1 ]; then
            best=-1
            for ((i = 0; i < n; i++)); do
                if [ "${AT[$i]}" -le $t ] && [ "${REM[$i]}" -gt 0 ]; then
                    if [ $best -eq -1 ] || better $i $best $running; then
                        best=$i
                    fi
                fi
            done
            running=$best
        fi

        if [ $running -eq -1 ]; then
            add_gantt "IDLE" $t                       # nothing has arrived yet
        else
            add_gantt "${PID[$running]}" $t
            REM[$running]=$((REM[$running] - 1))
            if [ "${REM[$running]}" -eq 0 ]; then
                CT[$running]=$((t + 1))
                done=$((done + 1))
                running=-1
            fi
        fi
        t=$((t + 1))
    done
}

# Priority + RR
# Ready queue keeps processes in FIFO order. The process picked is the
# FIRST process in the queue among those with the highest priority, so
# processes with the same priority take turns (Round Robin).
# The running process leaves the CPU when:
#   - its quantum expires (goes to the back of the ready queue), or
#   - a process with a higher priority is ready (preemption, goes to the back).
# Processes arriving at time t join the queue before a process whose
# quantum expires at time t (usual textbook convention).
schedule_rr() {
    local t=0 done=0 running=-1 slice=0 i k best pos
    local -a queue=()
    while [ $done -lt $n ]; do
        # 1. new arrivals join the ready queue
        for ((i = 0; i < n; i++)); do
            if [ "${AT[$i]}" -eq $t ]; then queue+=("$i"); fi
        done

        # 2. should the running process leave the CPU?
        if [ $running -ne -1 ]; then
            local preempt=0
            if [ $slice -ge $quantum ]; then
                preempt=1
            else
                for k in "${queue[@]}"; do
                    if higher_priority $k $running; then preempt=1; fi
                done
            fi
            if [ $preempt -eq 1 ]; then
                queue+=("$running")
                running=-1
            fi
        fi

        # 3. choose the next process from the ready queue
        if [ $running -eq -1 ] && [ ${#queue[@]} -gt 0 ]; then
            pos=0
            for ((k = 1; k < ${#queue[@]}; k++)); do
                if higher_priority ${queue[$k]} ${queue[$pos]}; then pos=$k; fi
            done
            running=${queue[$pos]}
            queue=("${queue[@]:0:$pos}" "${queue[@]:$((pos + 1))}")
            slice=0
        fi

        # 4. run one time unit
        if [ $running -eq -1 ]; then
            add_gantt "IDLE" $t
        else
            add_gantt "${PID[$running]}" $t
            REM[$running]=$((REM[$running] - 1))
            slice=$((slice + 1))
            if [ "${REM[$running]}" -eq 0 ]; then
                CT[$running]=$((t + 1))
                done=$((done + 1))
                running=-1
            fi
        fi
        t=$((t + 1))
    done
}

calculate_times() {
    local i
    for ((i = 0; i < n; i++)); do
        TAT[$i]=$((CT[$i] - AT[$i]))
        WT[$i]=$((TAT[$i] - BT[$i]))
    done
}

# ---------------------------- Output ---------------------------------

# repeat_char char count
repeat_char() {
    local s="" k
    for ((k = 0; k < $2; k++)); do s+="$1"; done
    echo -n "$s"
}

# divide a b -> a / b with 2 decimal places (bc as in the labs, awk as a fallback)
divide() {
    if command -v bc > /dev/null 2>&1; then
        printf "%.2f" "$(echo "scale=4; $1 / $2" | bc -l)"
    else
        awk -v a="$1" -v b="$2" 'BEGIN { printf "%.2f", a / b }'
    fi
}

print_settings() {
    local i
    echo
    echo "=============================================="
    echo "                  RESULTS"
    echo "=============================================="
    if [ $order -eq 1 ]; then
        echo "Priority     : smaller number = higher priority"
    else
        echo "Priority     : larger number = higher priority"
    fi
    case $tie in
        1) echo "Tie-breaking : Round Robin (q = $quantum)" ;;
        2) echo "Tie-breaking : SJF (non-preemptive)" ;;
        3) echo "Tie-breaking : SRTF (preemptive)" ;;
    esac
}

print_sequence() {
    local k seq=""
    for ((k = 0; k < ${#G_LABEL[@]}; k++)); do
        if [ "${G_LABEL[$k]}" != "IDLE" ]; then
            if [ -z "$seq" ]; then seq="${G_LABEL[$k]}"; else seq="$seq -> ${G_LABEL[$k]}"; fi
        fi
    done
    echo
    echo "1) Sequence of served processes:"
    echo "   $seq"
}

print_gantt() {
    local k w len pad_l pad_r
    local border="+" names="|" times=""
    local -a width=()

    # width of each box: enough for the label and the start time
    for ((k = 0; k < ${#G_LABEL[@]}; k++)); do
        w=$((${#G_LABEL[$k]} + 4))
        if [ $((${#G_START[$k]} + 2)) -gt $w ]; then w=$((${#G_START[$k]} + 2)); fi
        width[$k]=$w
    done

    for ((k = 0; k < ${#G_LABEL[@]}; k++)); do
        w=${width[$k]}
        len=${#G_LABEL[$k]}
        pad_l=$(((w - len) / 2))
        pad_r=$((w - len - pad_l))
        border+="$(repeat_char "-" $w)+"
        names+="$(repeat_char " " $pad_l)${G_LABEL[$k]}$(repeat_char " " $pad_r)|"
        times+="${G_START[$k]}$(repeat_char " " $((w + 1 - ${#G_START[$k]})))"
    done
    times+="${G_END[$((${#G_END[@]} - 1))]}"

    echo
    echo "2) Gantt Chart:"
    echo "   $border"
    echo "   $names"
    echo "   $border"
    echo "   $times"
}

print_table() {
    local i sum_wt=0 sum_tat=0
    echo
    echo "3) Process details:"
    printf "   +--------+------+------+----------+------+------+------+\n"
    printf "   | %-6s | %4s | %4s | %8s | %4s | %4s | %4s |\n" "PID" "AT" "BT" "Priority" "CT" "TAT" "WT"
    printf "   +--------+------+------+----------+------+------+------+\n"
    for ((i = 0; i < n; i++)); do
        printf "   | %-6s | %4d | %4d | %8d | %4d | %4d | %4d |\n" \
            "${PID[$i]}" "${AT[$i]}" "${BT[$i]}" "${PR[$i]}" "${CT[$i]}" "${TAT[$i]}" "${WT[$i]}"
        sum_wt=$((sum_wt + WT[$i]))
        sum_tat=$((sum_tat + TAT[$i]))
    done
    printf "   +--------+------+------+----------+------+------+------+\n"
    echo
    echo "4) Average Waiting Time    = $sum_wt / $n = $(divide $sum_wt $n)"
    echo "5) Average Turnaround Time = $sum_tat / $n = $(divide $sum_tat $n)"
}

# ----------------------------- Main ----------------------------------
main() {
    local i
    read_processes
    read_settings

    for ((i = 0; i < n; i++)); do REM[$i]=${BT[$i]}; done

    if [ $tie -eq 1 ]; then
        schedule_rr
    else
        schedule_sjf_srtf
    fi
    calculate_times

    print_settings
    print_sequence
    print_gantt
    print_table
}

main
