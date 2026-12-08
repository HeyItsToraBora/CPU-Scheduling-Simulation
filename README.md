# CPU Scheduling Simulation

OS Final Project, Alexandria University, SIM, Spring 2026/2027.

A Bash script that simulates **Priority Scheduling**. When processes have the **same priority**, a tie-breaking algorithm decides between them. You choose that algorithm when the program runs: **RR**, **SJF (non-preemptive)** or **SRTF (preemptive)**.

## Files

| File | Purpose |
|---|---|
| `scheduler.sh` | The simulator |
| `run_tests.sh` | Runs every test scenario with RR, SJF and SRTF and saves the results |
| `tests/scenario1_all_arrive_at_0.txt` | Test 1: all processes arrive at time 0 |
| `tests/scenario2_different_arrivals.txt` | Test 2: different arrival times |
| `tests/scenario3_idle_cpu.txt` | Test 3: different arrival times with CPU idle periods |
| `tests/output/` | Output of every test run |

## How to run

```bash
chmod u+x scheduler.sh run_tests.sh

./scheduler.sh                 # interactive
./run_tests.sh                 # all scenarios, RR quantum = 2, smaller number = higher priority
./run_tests.sh 3               # same, with RR quantum = 3
./run_tests.sh 2 2             # quantum 2, larger number = higher priority
```

On Windows, run it from WSL or Git Bash.

## Input (nothing is hard-coded)

1. Number of processes
2. For each process: **Process ID, Arrival Time, Burst Time, Priority**
3. Priority convention: `1` = smaller number is higher priority (Lecture 4), `2` = larger number is higher priority
4. Tie-breaking algorithm: `1` RR, `2` SJF, `3` SRTF
5. Time quantum `q` (only if RR is chosen)

Every value is validated. IDs must be unique, times must be non-negative integers, and the burst time must be at least 1. Invalid input is asked for again.

The scenario files contain the same answers, one per line. Lines starting with `#` are comments. `run_tests.sh` adds the settings (3–5) after the process data.

## Output

1. The sequence of served processes
2. A Gantt chart with time intervals (`IDLE` marks the periods when the CPU is idle)
3. For each process: CT, TAT = CT − AT, and WT = TAT − BT
4. Average waiting time
5. Average turnaround time (computed with `bc`, as in Lab 5)

## How the scheduler works

The clock advances **one time unit at a time**. At every unit the scheduler looks only at processes that have **already arrived** (AT ≤ t) and still have remaining time. If there are none, the CPU stays **IDLE** for that unit.

The process with the **highest priority** always goes first. Ties are broken by the chosen algorithm:

| Tie-breaker | Rule among equal priorities | Preemption |
|---|---|---|
| **SJF** | shortest burst time first | Non-preemptive: a running process keeps the CPU until it finishes |
| **SRTF** | shortest remaining time first | Preemptive: checked every time unit, so a higher-priority process or a same-priority process with less remaining time takes the CPU |
| **RR** | FIFO ready queue, each process runs for at most `q` units, then goes to the back of the queue | Preemptive: when the quantum expires, or when a higher-priority process is ready |

Further ties (same priority and same burst or remaining time) go to the process that is already running, then to the earlier arrival time, then to the process entered first. In RR, a process that arrives at time t joins the queue **before** a process whose quantum expires at time t, which is the usual textbook convention.

### Main functions (`scheduler.sh`)

| Function | Role |
|---|---|
| `read_value`, `read_int`, `read_pid` | Read and validate input |
| `read_processes`, `read_settings` | Collect the process data and the settings |
| `higher_priority i j` | True if process i has a strictly higher priority than j, following the chosen convention |
| `better i j running` | SJF/SRTF comparison: priority, then remaining time, then running process, then AT, then input order |
| `schedule_sjf_srtf` | Simulation for Priority + SJF and Priority + SRTF |
| `schedule_rr` | Simulation for Priority + RR with a ready queue |
| `add_gantt` | Records one time unit and merges consecutive units of the same process |
| `calculate_times` | TAT and WT |
| `print_*` | Sequence, Gantt chart, table and averages |

## Verification

The program reproduces the Lab 5 answers:

* **Problem 4** (non-preemptive priority) → SJF mode: `P1 0–7, P2 7–11, P4 11–14, P3 14–16`
* **Problem 5** (preemptive priority) → SRTF mode: `P1 0–1, P2 1–2, P3 2–4, P2 4–7, P1 7–14, P4 14–17`
* **Problem 6** (RR, q = 3, all priorities equal): `P1 P2 P3 P4 P1 P2 P3 P1` with CT = 18, 15, 17, 11
* **Problem 9** (larger number = higher, all arrive at 0): `P3 P5 P1 P4 P2`

### Test results (q = 2, smaller number = higher priority)

| Scenario | RR avg WT / TAT | SJF avg WT / TAT | SRTF avg WT / TAT |
|---|---|---|---|
| 1. All arrive at 0 | 10.80 / 15.20 | 8.40 / 12.80 | 8.40 / 12.80 |
| 2. Different arrivals | 8.83 / 12.83 | 8.00 / 12.00 | 7.17 / 11.17 |
| 3. With idle CPU | 3.50 / 6.67 | 3.00 / 6.17 | 2.67 / 5.83 |

Full Gantt charts and tables are in `tests/output/`.
