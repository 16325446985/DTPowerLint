#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
moon version
# A fresh runner has no Mooncakes registry index. Bootstrap before resolving deps.
moon update
moon fmt --check
moon check --deny-warn
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
moon build --target js --deny-warn
python3 scripts/build_fixture.py
python3 scripts/cli_smoke.py
