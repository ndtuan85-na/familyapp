#!/usr/bin/env bash
# Build files only. Never delete browser storage or a database.
set -euo pipefail
flutter --version
dart pub deps --style=compact | grep -E 'sqflite_common_ffi_web|sqflite_common_ffi|sqlite3'
rm -f web/sqlite3.wasm web/sqflite_sw.js
dart run sqflite_common_ffi_web:setup --force
test -s web/sqlite3.wasm
test -s web/sqflite_sw.js
python3 - <<'PY'
from pathlib import Path
assert Path('web/sqlite3.wasm').read_bytes()[:4] == b'\x00asm', 'Invalid SQLite WASM file'
PY
sha256sum web/sqlite3.wasm web/sqflite_sw.js
