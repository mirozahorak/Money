#!/bin/bash
# In-memory SwiftData checks against the app's actual sources. No user store is opened.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build --package-path MoneyKit >/dev/null
BIN_PATH=$(swift build --package-path MoneyKit --show-bin-path)
TEST_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_DIR"' EXIT
if [ -f "$BIN_PATH/libMoneyKit.a" ]; then
  MODULE_PATH="$BIN_PATH"
  MONEYKIT_OBJECTS=("$BIN_PATH/libMoneyKit.a")
else
  MODULE_PATH="$BIN_PATH/Modules"
  MONEYKIT_OBJECTS=("$BIN_PATH"/MoneyKit.build/*.o)
fi
swiftc -parse-as-library -default-isolation MainActor \
  -I "$MODULE_PATH" \
  money/Models/*.swift money/Services/API/*.swift \
  money/Services/Cache/*.swift money/Services/Settings/*.swift money/Utils/Logger.swift \
  money/ViewModels/*.swift \
  "${MONEYKIT_OBJECTS[@]}" scripts/verification_fixtures.swift scripts/verify_app.swift \
  -o "$TEST_DIR/verify-app"
PACKAGE_RESOURCE_BUNDLE_PATH="$BIN_PATH" "$TEST_DIR/verify-app"
