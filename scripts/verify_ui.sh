#!/bin/bash
# Native Mac only. No simulators, user store, real keys, widget writes or live feeds.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build --package-path MoneyKit >/dev/null
BIN_PATH=$(swift build --package-path MoneyKit --show-bin-path)
AUDIT_DIR="$PWD/build/release-audit"
APP_DIR="$AUDIT_DIR/Money Release Audit.app"
mkdir -p "$APP_DIR/Contents/MacOS"
cat > "$APP_DIR/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>sk.misia.money.release-audit</string>
<key>CFBundleExecutable</key><string>MoneyReleaseAudit</string>
<key>CFBundleName</key><string>Money Release Audit</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
if [ -f "$BIN_PATH/libMoneyKit.a" ]; then
  MODULE_PATH="$BIN_PATH"
  MONEYKIT_OBJECTS=("$BIN_PATH/libMoneyKit.a")
else
  MODULE_PATH="$BIN_PATH/Modules"
  MONEYKIT_OBJECTS=("$BIN_PATH"/MoneyKit.build/*.o)
fi
VIEW_SOURCES=()
while IFS= read -r file; do VIEW_SOURCES+=("$file"); done < <(rg --files money/Views -g '*.swift')
swiftc -parse-as-library -default-isolation MainActor -I "$MODULE_PATH" \
  money/Models/*.swift money/Services/API/*.swift money/Services/Cache/*.swift \
  money/Services/Settings/*.swift money/Utils/Logger.swift money/ViewModels/*.swift \
  "${VIEW_SOURCES[@]}" "${MONEYKIT_OBJECTS[@]}" \
  scripts/verification_fixtures.swift scripts/verify_ui.swift \
  -o "$APP_DIR/Contents/MacOS/MoneyReleaseAudit"
# Bound unexpected native UI hangs without leaving a background watchdog behind.
PACKAGE_RESOURCE_BUNDLE_PATH="$BIN_PATH" python3 - "$APP_DIR/Contents/MacOS/MoneyReleaseAudit" "$AUDIT_DIR/screenshots" <<'PY'
import subprocess
import sys

process = subprocess.Popen(sys.argv[1:])
try:
    result = process.wait(timeout=30)
except subprocess.TimeoutExpired:
    process.terminate()
    try:
        process.wait(timeout=3)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait()
    print("Native UI fixture exceeded the 30-second limit", file=sys.stderr)
    result = 1
sys.exit(result)
PY
