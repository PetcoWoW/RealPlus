#!/usr/bin/env bash
# Every check: bash tools/test/run.sh. Installs lupa (Lua 5.1 for Python) the first time. Exit 1 if anything failed.
cd "$(dirname "$0")/../.." || exit 1
python3 -c "import lupa.lua51" 2>/dev/null || pip install -q lupa --break-system-packages >/dev/null 2>&1 || pip install -q lupa >/dev/null 2>&1
python3 tools/test/test.py .
