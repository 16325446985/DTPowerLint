#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
moon version
moon fmt --check
moon check --deny-warn
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
moon build --target js --deny-warn
python3 scripts/build_fixture.py
set +e
result=$(moon run cmd/main -- fixtures/disabled-source.dtb 2>&1)
status=$?
set -e
printf '%s\n' "$result"
test "$status" = 1
grep -qx 'DISABLED-UPSTREAM /regulator' <<< "$result"
grep -qx 'DISABLED-UPSTREAM /example-load' <<< "$result"
printf '%s\n' 'CLI disabled dependency smoke: PASS'
set +e
result=$(moon run cmd/main -- README.md 2>&1)
status=$?
set -e
test "$status" = 2
grep -q 'DeviceTree decode error:' <<< "$result"
printf '%s\n' 'CLI invalid DTB smoke: PASS'
