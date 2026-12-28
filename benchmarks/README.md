# Compare two builds on a Mac

`make benchmark` measures how fast two commits open and search, and how much memory they take, without showing a window. It builds and runs both, so give it only commits you trust.

```sh
make benchmark > noise.json
make benchmark BENCH_BASE=main BENCH_CANDIDATE=HEAD > comparison.json
python3 benchmarks/check.py < comparison.json
```

The first line compares HEAD with itself and shows how much the numbers vary. `delta` in the report is the candidate minus the base. When the start of `main.blood` changes, `workload.py` may stop and need new anchors.
