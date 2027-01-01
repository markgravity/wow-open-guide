#!/bin/sh
# every test of the addon; stops at the first that fails
set -e
cd "$(dirname "$0")/.."
for t in game guide route arrow builder builder_ui report; do echo "== $t"; luajit "tests/${t}_test.lua"; done
echo "== code"; python3 tests/code_test.py
