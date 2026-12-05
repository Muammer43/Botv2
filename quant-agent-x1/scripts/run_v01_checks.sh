#!/usr/bin/env sh
# Runs every V0.1 check that needs no network. Usage: sh scripts/run_v01_checks.sh
set -e
cd "$(dirname "$0")/.."
mkdir -p reports/v0.1
python3 scripts/termux_compat_check.py --json reports/v0.1/env_probe_local.json > /dev/null
echo "probe written: reports/v0.1/env_probe_local.json"
python3 -m pytest -rs | tee reports/v0.1/pytest_local.txt
python3 tools/bench_indicators.py | tee reports/v0.1/bench_indicators_local.json
