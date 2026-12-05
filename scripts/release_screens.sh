#!/bin/bash
# Open-source release screenshots (5 Dec 2026): README and release-doc images.
# Native Mac only: no simulators, user store, real keys, widget writes or live feeds. 90 s limit.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-$PWD/docs/product/2026-12-05-screenshots}"
swift build --package-path MoneyKit >/dev/null
BIN_PATH=$(swift build --package-path MoneyKit --show-bin-path)
WORK="$PWD/build/oss-2026-12-05/screens"
APP_DIR="$WORK/Money Release Screens.app"
mkdir -p "$APP_DIR/Contents/MacOS"
cat > "$APP_DIR/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>sk.misia.money.release-screens</string>
<key>CFBundleExecutable</key><string>MoneyReleaseScreens</string>
<key>CFBundleName</key><string>Money Release Screens</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
if [ -f "$BIN_PATH/libMoneyKit.a" ]; then
  MODULE_PATH="$BIN_PATH"; MONEYKIT_OBJECTS=("$BIN_PATH/libMoneyKit.a")
else
  MODULE_PATH="$BIN_PATH/Modules"; MONEYKIT_OBJECTS=("$BIN_PATH"/MoneyKit.build/*.o)
fi
VIEW_SOURCES=()
while IFS= read -r file; do VIEW_SOURCES+=("$file"); done < <(find money/Views -name '*.swift')
swiftc -parse-as-library -default-isolation MainActor -I "$MODULE_PATH" \
  money/Models/*.swift money/Services/API/*.swift money/Services/Cache/*.swift \
  money/Services/Settings/*.swift money/Utils/Logger.swift money/ViewModels/*.swift \
  "${VIEW_SOURCES[@]}" MoneyWidget/WidgetProvider.swift MoneyWidget/MoneyWidgetView.swift \
  MoneyWidget/ConfigurationAppIntent.swift "${MONEYKIT_OBJECTS[@]}" \
  scripts/verification_fixtures.swift scripts/release_screens.swift \
  -o "$APP_DIR/Contents/MacOS/MoneyReleaseScreens"
PACKAGE_RESOURCE_BUNDLE_PATH="$BIN_PATH" python3 - "$APP_DIR/Contents/MacOS/MoneyReleaseScreens" "$OUT" <<'PY'
import subprocess, sys
process = subprocess.Popen(sys.argv[1:])
try:
    result = process.wait(timeout=90)
except subprocess.TimeoutExpired:
    process.terminate()
    try: process.wait(timeout=3)
    except subprocess.TimeoutExpired: process.kill(); process.wait()
    print("Release screens exceeded the 90-second limit", file=sys.stderr); result = 1
sys.exit(result)
PY
