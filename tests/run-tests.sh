#!/bin/bash
set -e
cd "$(dirname "$0")/.."
for script in build-iso tests/*.sh; do
    bash -n "$script"
done
for test in tests/test-*.sh; do
    echo "Running $test"
    # Isolate tests from the builder's environment and bound stage-loop failures.
    env -i PATH="$PATH" HOME="$HOME" TMPDIR="${TMPDIR:-/tmp}" timeout 30s bash "$test" </dev/null
done
echo "All build-iso tests passed"
