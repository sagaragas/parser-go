# NASA Kennedy Space Center access logs

Source: [NASA-HTTP dataset](https://ita.ee.lbl.gov/html/contrib/NASA-HTTP.html) from the Internet Traffic Archive.

Two months of all HTTP requests to the NASA Kennedy Space Center web server in Florida, collected July--August 1995. The full dataset contains 3.46 million requests across both months.

## Files

- `nasa_10k.log` -- First 10,000 lines from the July 1995 log (1.1 MB). Committed to the repo for reproducible CI benchmarks.
- `NASA_access_log_Jul95` -- Full July 1995 log (205,242,368 bytes, 1,891,715 logical lines). Downloaded by `benchmark/run_nasa_comparison.sh` and ignored by Git.

## Full dataset

Download the complete July 1995 log over HTTPS and decompress it into this directory:

```sh
curl -fL -o /tmp/NASA_access_log_Jul95.gz https://ita.ee.lbl.gov/traces/NASA_access_log_Jul95.gz
sha256sum /tmp/NASA_access_log_Jul95.gz
gzip -dc /tmp/NASA_access_log_Jul95.gz > benchmark/corpora/nasa/NASA_access_log_Jul95
```

The compressed file SHA-256 is `199109ed0f273e095da6ccd5fc9dc4cd8bb58daa06d62135e62090fea9d27488`.

For the Go-only benchmark on the full log:

```sh
gzip -dc /tmp/NASA_access_log_Jul95.gz > /tmp/nasa_jul95
go test -bench=BenchmarkParse_NASAFull -benchmem ./internal/analysis/
```

For the reproducible Go-versus-Python comparison, see the [benchmark README](../README.md#reproducible-nasa-comparison) and run `./benchmark/run_nasa_comparison.sh` from the repository root.

## Format

Common Log Format (a subset of Combined Log Format):

```
199.72.81.55 - - [01/Jul/1995:00:00:01 -0400] "GET /history/apollo/ HTTP/1.0" 200 6245
```

## License

The traces may be freely redistributed. See the [original page](https://ita.ee.lbl.gov/html/contrib/NASA-HTTP.html) for attribution.
