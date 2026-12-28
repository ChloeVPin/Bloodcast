# Measure Bloodcast on macOS

Use a logged-in Mac with Metal, the project's Blood compiler on PATH, Apple
command line tools and Python 3.9 or later. Run only trusted commits. The
benchmark builds and runs both revisions, including their build scripts.

From the repository root, start by measuring the same commit twice.

```sh
make benchmark > noise.json
python3 benchmarks/check.py < noise.json
make benchmark BENCH_BASE=main BENCH_CANDIDATE=HEAD BENCH_ROUNDS=8 > comparison.json
python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["delta"])' comparison.json
```

Both revisions default to HEAD. Local edits to the app are excluded. The
current benchmark scripts apply to both builds. Set an even number of rounds
(at least two, default six). Progress goes to stderr. Keep the JSON for the
commit IDs, machine, OS, compiler, workload hash, order and raw samples.

Each side gets a separate Git archive and an ad hoc signed release build.
The script instruments the sandbox startup and headless rendering paths
in the archives only. If those paths change, check the anchors in
`workload.py` before comparing revisions. The benchmark uses self-check
data, including apps from /System/Applications, and a fresh temporary
home for each process. It leaves the installed app running.

After one discarded warm-up per build, each round starts both processes
in turn, alternating which build goes first. Each process renders its first
frame offscreen, waits hidden, then opens, searches and hides 100 times
using ten fixed queries. The measurements exclude hotkey delivery, user
catalogues, clipboard monitoring and the desktop compositor.

## Interpret the results

- `launch_ms` runs from spawning the process through receipt of the first
  completed frame marker. System caches are warm.
- `open_*` and `search_*` include offscreen rendering. Each process reports
  the median and the 95th value of 100 sorted durations, in milliseconds.
- `idle_cpu_pct` is the share of one CPU core during two hidden seconds.
- `idle_mib` and `end_mib` measure macOS physical footprint before and after
  the cycles. `growth_mib` includes retained allocations and caches.
- `peak_rss_mib` measures peak resident memory over the process lifetime.
  macOS accounts for this differently from physical footprint.

`median` summarizes the per-process values for each build. For p95 this
gives the median of the process percentiles. `delta` subtracts the base
median from the candidate median in the original units. Inspect the
individual samples and repeat the same-commit run under similar load
before attributing a small difference to code. No threshold gates CI.
