#!/usr/bin/env bash
# Build files only. Never delete browser storage or a database.
set -euo pipefail
flutter --version
dart pub deps --style=compact | grep -E 'sqflite_common_ffi_web|sqflite_common_ffi|sqlite3'
# Pinned assets shipped with this release; verify before reuse. To regenerate,
# pass FAMILYAPP_REBUILD_SQLITE=1 with the same locked dependencies.
if [ "${FAMILYAPP_REBUILD_SQLITE:-0}" = 1 ] || ! sha256sum -c tool/sqlite-assets.sha256; then
  rm -f web/sqlite3.wasm web/sqflite_sw.js
  dart run sqflite_common_ffi_web:setup --force
fi
test -s web/sqlite3.wasm
test -s web/sqflite_sw.js
python3 - <<'PY'
from pathlib import Path
assert Path('web/sqlite3.wasm').read_bytes()[:4] == b'\x00asm', 'Invalid SQLite WASM file'
PY
sha256sum web/sqlite3.wasm web/sqflite_sw.js
