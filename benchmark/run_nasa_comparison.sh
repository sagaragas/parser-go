#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCENARIO_PATH="$REPO_ROOT/benchmark/scenarios/nasa-http-jul95.json"
DEFAULT_CORPUS="$REPO_ROOT/benchmark/corpora/nasa/NASA_access_log_Jul95"
CORPUS="${NASA_CORPUS:-$DEFAULT_CORPUS}"
NASA_LOG_URL="${NASA_LOG_URL:-https://ita.ee.lbl.gov/traces/NASA_access_log_Jul95.gz}"
NASA_LOG_SHA256="${NASA_LOG_SHA256:-199109ed0f273e095da6ccd5fc9dc4cd8bb58daa06d62135e62090fea9d27488}"
BASELINE_PYTHON="${BENCH_BASELINE_PYTHON:-python3}"
GO_BINARY="${BENCH_GO_BINARY:-go}"
RESULTS_DIR="${NASA_RESULTS_DIR:-}"
EVIDENCE_SET_DIR=""
BENCH_BIN="$REPO_ROOT/benchmark/results/bin/parsergo-bench"
TMP_DIR=""

cleanup() {
  if [ -n "$TMP_DIR" ] && [ -d "$TMP_DIR" ]; then
    rm -rf "$TMP_DIR"
  fi
}
trap cleanup EXIT

usage() {
  cat <<'EOF'
Usage: benchmark/run_nasa_comparison.sh [options]

Download the public NASA July 1995 access log over HTTPS, build the Go
benchmark binary once, and run the matched nasa-http-jul95 scenario.

Options:
  --corpus PATH            Corpus path (default: benchmark/corpora/nasa/NASA_access_log_Jul95)
  --results-dir DIR        Output directory (default: benchmark/results/nasa-http-jul95-<timestamp>)
  --baseline-python PATH   Python interpreter for the matched baseline (default: $BENCH_BASELINE_PYTHON or python3)
  --go-binary PATH         Go binary used for the build (default: $BENCH_GO_BINARY or go)
  --evidence-set-dir DIR   Also publish a publishable evidence bundle to DIR
  -h, --help               Show this help

Environment:
  NASA_LOG_URL             Override the NASA log URL (HTTPS by default)
  NASA_LOG_SHA256          Expected SHA-256 of the downloaded .gz file
  NASA_CORPUS              Default corpus path
  NASA_RESULTS_DIR         Default results directory
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --corpus)
      CORPUS="$2"
      shift 2
      ;;
    --results-dir)
      RESULTS_DIR="$2"
      shift 2
      ;;
    --baseline-python)
      BASELINE_PYTHON="$2"
      shift 2
      ;;
    --go-binary)
      GO_BINARY="$2"
      shift 2
      ;;
    --evidence-set-dir)
      EVIDENCE_SET_DIR="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "error: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [ ! -s "$CORPUS" ]; then
  mkdir -p "$(dirname "$CORPUS")"
  TMP_DIR="$(mktemp -d)"
  gz_path="$TMP_DIR/NASA_access_log_Jul95.gz"

  echo "Downloading NASA July 1995 access log from $NASA_LOG_URL"
  curl -fL --retry 3 --retry-delay 2 -o "$gz_path" "$NASA_LOG_URL"

  if [ -n "$NASA_LOG_SHA256" ]; then
    actual_sha=""
    if command -v sha256sum >/dev/null 2>&1; then
      actual_sha="$(sha256sum "$gz_path" | awk '{print $1}')"
    elif command -v shasum >/dev/null 2>&1; then
      actual_sha="$(shasum -a 256 "$gz_path" | awk '{print $1}')"
    fi
    if [ -n "$actual_sha" ] && [ "$actual_sha" != "$NASA_LOG_SHA256" ]; then
      echo "error: downloaded log SHA-256 mismatch: got $actual_sha, want $NASA_LOG_SHA256" >&2
      exit 1
    fi
  fi

  gzip -dc "$gz_path" > "$CORPUS.tmp"
  mv "$CORPUS.tmp" "$CORPUS"
  rm -f "$gz_path"
fi

if [ ! -s "$CORPUS" ]; then
  echo "error: corpus is missing or empty: $CORPUS" >&2
  exit 1
fi

if ! [ -x "$BASELINE_PYTHON" ] && ! command -v "$BASELINE_PYTHON" >/dev/null 2>&1; then
  echo "error: baseline Python interpreter not found: $BASELINE_PYTHON" >&2
  exit 1
fi

SCENARIO_TO_RUN="$SCENARIO_PATH"
if [ "$CORPUS" != "$DEFAULT_CORPUS" ]; then
  if [ -z "$TMP_DIR" ]; then
    TMP_DIR="$(mktemp -d)"
  fi
  SCENARIO_TO_RUN="$TMP_DIR/nasa-http-jul95.json"
  "$BASELINE_PYTHON" - "$SCENARIO_PATH" "$SCENARIO_TO_RUN" "$CORPUS" <<'PY'
import json
import os
import sys

source, destination, corpus = sys.argv[1], sys.argv[2], os.path.abspath(sys.argv[3])
with open(source, encoding="utf-8") as handle:
    scenario = json.load(handle)
scenario["corpus"]["path"] = corpus
with open(destination, "w", encoding="utf-8") as handle:
    json.dump(scenario, handle, indent=2)
    handle.write("\n")
PY
fi

if [ -z "$RESULTS_DIR" ]; then
  RESULTS_DIR="$REPO_ROOT/benchmark/results/nasa-http-jul95-$(date -u +%Y%m%dT%H%M%SZ)"
fi

mkdir -p "$(dirname "$BENCH_BIN")"
echo "Building Go benchmark CLI at $BENCH_BIN"
(cd "$REPO_ROOT" && "$GO_BINARY" build -o "$BENCH_BIN" ./cmd/bench)

echo "Corpus: $CORPUS ($(wc -c < "$CORPUS") bytes)"
echo "Results: $RESULTS_DIR"

bench_args=(
  run
  --scenario-file "$SCENARIO_TO_RUN"
  --repo-root "$REPO_ROOT"
  --results-dir "$RESULTS_DIR"
  --baseline-python "$BASELINE_PYTHON"
  --go-binary "$GO_BINARY"
)
if [ -n "$EVIDENCE_SET_DIR" ]; then
  bench_args+=(--evidence-set-dir "$EVIDENCE_SET_DIR")
fi

"$BENCH_BIN" "${bench_args[@]}"

"$BASELINE_PYTHON" - "$RESULTS_DIR" <<'PY'
import json
import os
import sys

results_dir = sys.argv[1]
with open(os.path.join(results_dir, "parity.json"), encoding="utf-8") as handle:
    parity = json.load(handle)
with open(os.path.join(results_dir, "fairness.json"), encoding="utf-8") as handle:
    fairness = json.load(handle)
with open(os.path.join(results_dir, "aggregate-summary.json"), encoding="utf-8") as handle:
    aggregate = json.load(handle)

baseline_ms = aggregate["implementations"]["baseline"]["wall_ms"]["mean"]
rewrite_ms = aggregate["implementations"]["rewrite"]["wall_ms"]["mean"]
ratio = baseline_ms / rewrite_ms if rewrite_ms else 0.0
print(f"parity_passed={parity.get('passed')}")
print(f"performance_claims_allowed={parity.get('performance_claims_allowed')}")
print(f"fairness_claimable={fairness.get('claimable')}")
print(f"baseline_mean_ms={baseline_ms:.3f}")
print(f"rewrite_mean_ms={rewrite_ms:.3f}")
print(f"wall_time_ratio={ratio:.3f}x")
PY
