#!/usr/bin/env python3
"""Single-pass Python baseline for parity benchmarks.

This script mirrors the Go parser contract in internal/analysis/engine.go:
the same named-group combined-log pattern, the same health-check filter, and
the same canonical summary and workload accounting. Both implementations read
the corpus once and emit the canonical benchmark JSON.

The original legacy implementation is JeffXue/web-log-parser at commit
904f838ddce5defc8715f2e444063520b7b0d612. That tool uses a positional config
pattern, different filters, and a second pass for per-URL details. This
baseline keeps the single-pass Python work comparable to the Go rewrite.
"""

import argparse
import datetime
import json
import locale
import os
import re
import sys

COMBINED_LOG_PATTERN = re.compile(
    rb"^(?P<remote>\S+)\s+"
    rb"(?P<ident>\S+)\s+"
    rb"(?P<auth>\S+)\s+"
    rb"\[(?P<timestamp>[^\]]+)\]\s+"
    rb'"(?P<method>\S+)\s+(?P<path>\S+)\s+(?P<protocol>\S+)"\s+'
    rb"(?P<status>\d+)\s+"
    rb"(?P<size>\d+|-)"
)

TIMESTAMP_LAYOUT = "%d/%b/%Y:%H:%M:%S %z"

HEALTH_FILTERS = (
    b"/health",
    b"/healthz",
    b"/readyz",
    b"/ping",
    b"/alive",
    b"/_health",
)


def parse_args():
    parser = argparse.ArgumentParser(
        description="Run the matched single-pass Python benchmark baseline."
    )
    parser.add_argument("--corpus", required=True)
    parser.add_argument("--out", required=True)
    return parser.parse_args()


def should_filter(path):
    for prefix in HEALTH_FILTERS:
        if path == prefix or path.startswith(prefix + b"/"):
            return True
    return False


def analyze(corpus_path):
    counts = {}
    total_lines = 0
    matched_lines = 0
    filtered_lines = 0
    rejected_lines = 0
    first_timestamp = None
    last_timestamp = None

    with open(corpus_path, "rb") as handle:
        for raw_line in handle:
            total_lines += 1
            line = raw_line[:-1] if raw_line.endswith(b"\n") else raw_line
            if line.endswith(b"\r"):
                line = line[:-1]

            match = COMBINED_LOG_PATTERN.match(line)
            if match is None:
                rejected_lines += 1
                continue

            try:
                timestamp = datetime.datetime.strptime(
                    match.group("timestamp").decode("ascii"), TIMESTAMP_LAYOUT
                )
            except (UnicodeDecodeError, ValueError):
                rejected_lines += 1
                continue

            try:
                status = int(match.group("status"))
            except ValueError:
                rejected_lines += 1
                continue
            if status > 9223372036854775807:
                rejected_lines += 1
                continue

            path = match.group("path")
            if should_filter(path):
                filtered_lines += 1
                continue

            method = match.group("method")
            matched_lines += 1
            if first_timestamp is None:
                first_timestamp = timestamp
            last_timestamp = timestamp
            key = (path, method)
            counts[key] = counts.get(key, 0) + 1

    ranked = []
    for (path, method), count in counts.items():
        percentage = 0.0
        if matched_lines:
            percentage = float(count * 100) / float(matched_lines)
        ranked.append(
            {
                "path": path.decode("utf-8", errors="replace"),
                "method": method.decode("utf-8", errors="replace"),
                "count": count,
                "percentage": percentage,
            }
        )
    ranked.sort(key=lambda item: (-item["count"], item["path"], item["method"]))

    requests_per_sec = 0.0
    if matched_lines >= 2 and first_timestamp is not None and last_timestamp is not None:
        duration = (last_timestamp - first_timestamp).total_seconds()
        if duration > 0:
            requests_per_sec = float(matched_lines) / duration

    return {
        "summary": {
            "requests_total": matched_lines,
            "requests_per_sec": requests_per_sec,
            "ranked_requests": ranked,
        },
        "workload": {
            "input_bytes": os.path.getsize(corpus_path),
            "total_lines": total_lines,
            "matched_lines": matched_lines,
            "filtered_lines": filtered_lines,
            "rejected_lines": rejected_lines,
            "row_count": matched_lines,
        },
    }


def main():
    try:
        locale.setlocale(locale.LC_TIME, "C")
    except locale.Error:
        pass

    args = parse_args()
    output = analyze(args.corpus)
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as handle:
        json.dump(output, handle, indent=2)
        handle.write("\n")


if __name__ == "__main__":
    sys.exit(main() or 0)
