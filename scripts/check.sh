#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "$0")/.."
export LEAN_NUM_THREADS="${LEAN_NUM_THREADS:-4}"

lake --wfail build
lake env lean -DwarningAsError=true tests/Audit.lean
lake env leanchecker Gallery MiniGPU MiniTensor MiniFloat MiniAttention MiniCompiler \
  MiniCollectives MiniAutodiff MiniKVCache Main --verbose
python3 tests/reference.py
python3 tests/autodiff.py
python3 -S tests/test_batchnorm.py
python3 tests/experiments.py
python3 tests/guides.py
python3 scripts/render.py --check
