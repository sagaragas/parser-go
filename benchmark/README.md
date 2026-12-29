# Benchmarks

## Reproducible NASA comparison

The July 1995 NASA Kennedy Space Center HTTP access log is the public corpus for the full-log cross-language comparison:

- Dataset page: [NASA-HTTP dataset](https://ita.ee.lbl.gov/html/contrib/NASA-HTTP.html)
- Log download (HTTPS): [NASA_access_log_Jul95.gz](https://ita.ee.lbl.gov/traces/NASA_access_log_Jul95.gz)
  - gzip SHA-256: `199109ed0f273e095da6ccd5fc9dc4cd8bb58daa06d62135e62090fea9d27488`
  - 205,242,368 bytes uncompressed, 1,891,715 logical lines
- Python baseline reference: [JeffXue/web-log-parser](https://github.com/JeffXue/web-log-parser) at commit `904f838ddce5defc8715f2e444063520b7b0d612`

The runnable scenario is `benchmark/scenarios/nasa-http-jul95.json`. It compares the Go parser with `benchmark/support/matched_python_baseline.py`, a single-pass Python baseline with the same named-group log pattern, health-check filter, canonical summary, and workload accounting as `internal/analysis/engine.go`. The matched baseline uses only the Python standard library. The Go benchmark CLI is built before timing, so `go run` build checks are not part of the measured interval.

Run the full setup and comparison from the repository root:

```sh
./benchmark/run_nasa_comparison.sh
```

The script:

1. Downloads and verifies the compressed NASA log if `benchmark/corpora/nasa/NASA_access_log_Jul95` is absent.
2. Builds `benchmark/results/bin/parsergo-bench` from `./cmd/bench`.
3. Runs the `nasa-http-jul95` scenario with 1 warmup and 2 measured iterations per implementation.
4. Prints parity, fairness, and mean wall-time results under `benchmark/results/nasa-http-jul95-<timestamp>/`.

Expected workload accounting on the full July 1995 log: 1,891,715 total lines, 1,887,880 matched lines, 1 filtered line (`GET /ping`), and 3,834 rejected lines.

Manual commands equivalent to the runner:

```sh
mkdir -p benchmark/corpora/nasa
curl -fL https://ita.ee.lbl.gov/traces/NASA_access_log_Jul95.gz -o /tmp/NASA_access_log_Jul95.gz
sha256sum /tmp/NASA_access_log_Jul95.gz
gzip -dc /tmp/NASA_access_log_Jul95.gz > benchmark/corpora/nasa/NASA_access_log_Jul95
go build -o benchmark/results/bin/parsergo-bench ./cmd/bench
./benchmark/results/bin/parsergo-bench run \
  --scenario nasa-http-jul95 \
  --baseline-python python3
```

Use `--evidence-set-dir DIR` with the runner to also publish a publishable evidence bundle.

## Go-native benchmarks

The primary benchmarks use Go's `testing.B` framework and run on real data from the [NASA Kennedy Space Center HTTP access logs](https://ita.ee.lbl.gov/html/contrib/NASA-HTTP.html) (July 1995).

A 10,000-line sample is committed to the repo at `corpora/nasa/nasa_10k.log`. To run:

```sh
go test -bench=. -benchmem ./internal/analysis/
```

For extended benchmarks on the full 1.89M-line dataset (205,242,368 bytes), download it over HTTPS:

```sh
curl -fL -o /tmp/NASA_access_log_Jul95.gz https://ita.ee.lbl.gov/traces/NASA_access_log_Jul95.gz
gzip -dc /tmp/NASA_access_log_Jul95.gz > /tmp/nasa_jul95
go test -bench=BenchmarkParse_NASAFull -benchmem ./internal/analysis/
```

## Cross-language parity harness

A separate harness in `cmd/bench` compares Go against a Python baseline on the same input, enforcing output parity before allowing performance comparison. You need:

- Go 1.26 or newer on your `PATH` (or set `BENCH_GO_BINARY` or `--go-binary`)
- A Python interpreter for the baseline (`BENCH_BASELINE_PYTHON` or `--baseline-python`)
- For the legacy `synthetic-small` and `homelab-jellyfin-illustrative` scenarios, a checkout of [JeffXue/web-log-parser](https://github.com/JeffXue/web-log-parser) at commit `904f838ddce5defc8715f2e444063520b7b0d612`

```sh
git clone https://github.com/JeffXue/web-log-parser.git /tmp/web-log-parser
git -C /tmp/web-log-parser checkout 904f838ddce5defc8715f2e444063520b7b0d612

python3 -m venv /tmp/web-log-parser-venv
/tmp/web-log-parser-venv/bin/pip install numpy jinja2 requests

BENCH_BASELINE_PYTHON=/tmp/web-log-parser-venv/bin/python \
BENCH_LEGACY_REPO=/tmp/web-log-parser \
go run ./cmd/bench run --scenario synthetic-small
```

The legacy adapter in `benchmark/support/legacy_baseline_adapter.py` applies the upstream Python config and filter behavior for the small committed fixtures. The NASA scenario uses `benchmark/support/matched_python_baseline.py` so both sides apply the same pattern, filter, and single-pass workload.

## Contents

- `corpora/nasa/` -- NASA KSC access log sample (real data)
- `corpora/synthetic/` -- Small synthetic fixtures
- `scenarios/` -- Cross-language scenario definitions (JSON)
- `results/` -- Runtime output (gitignored)
