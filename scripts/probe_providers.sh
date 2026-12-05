#!/usr/bin/env bash
# Re-measures the provider facts recorded in docs/PROVIDERS.md.
#
# Every provider claim in the original docs/PROVIDERS.md was wrong within a year:
# exchangerate.host went key-only, Frankfurter's domain moved, and the
# recommended Frankfurter query asked for currencies ECB has never carried.
# This app's core promise depends on third-party endpoints that change without
# notice, so re-measure rather than trust the doc.
#
# Usage:  ./scripts/probe_providers.sh
# Exit:   0 = all expectations met, 1 = drift detected (fails CI)

set -uo pipefail

FAIL=0
ok()   { printf '  \033[32m✓\033[0m %s\n' "$1"; }
bad()  { printf '  \033[31m✗\033[0m %s\n' "$1"; FAIL=1; }
note() { printf '  \033[33m•\033[0m %s\n' "$1"; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# Currencies that justify this app's existence. If these stop resolving,
# the product promise is broken regardless of what else still works.
CORE_EXOTIC=(ugx kes cdf npr ssp mga lak srd)

fetch() { curl -sSL --max-time 25 -o "$1" -w '%{http_code}' "$2" 2>/dev/null; }

echo
echo "Provider probe — $(date -u '+%Y-%m-%d %H:%M UTC')"
echo "=================================================="

# ---------------------------------------------------------------- Tier 1
echo
echo "Community currency-api (broad fallback + daily history)"

CODE=$(fetch "$TMP/latest.json" \
  "https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.json")
if [ "$CODE" = "200" ]; then
  ok "latest endpoint reachable"
  COUNT=$(python3 -c "import json;print(len(json.load(open('$TMP/latest.json'))['usd']))" 2>/dev/null || echo 0)
  if [ "$COUNT" -ge 300 ]; then ok "entry count: $COUNT (expected >=300)"
  else bad "entry count: $COUNT — expected >=300; breadth has regressed"; fi

  MISSING=""
  for c in "${CORE_EXOTIC[@]}"; do
    python3 -c "
import json,sys
sys.exit(0 if '$c' in json.load(open('$TMP/latest.json'))['usd'] else 1)" 2>/dev/null || MISSING="$MISSING $c"
  done
  [ -z "$MISSING" ] && ok "all core exotic currencies present" \
                    || bad "MISSING core currencies:$MISSING"
else
  bad "latest endpoint returned HTTP $CODE"
fi

# Historical depth: date-pinned URLs are the whole history mechanism.
DATE_RECENT=$(date -u -v-30d '+%Y-%m-%d' 2>/dev/null || date -u -d '30 days ago' '+%Y-%m-%d')
CODE=$(fetch "$TMP/hist.json" \
  "https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@$DATE_RECENT/v1/currencies/usd.json")
[ "$CODE" = "200" ] && ok "historical (30d ago, $DATE_RECENT) reachable" \
                    || bad "historical 30d ago returned HTTP $CODE — charts will break"

# ---------------------------------------------------------------- Default v2
echo
echo "Frankfurter v2 — default daily reference data"
CODE=$(fetch "$TMP/v2-latest.json" "https://api.frankfurter.dev/v2/rates?base=USD")
if [ "$CODE" = "200" ]; then
  if python3 - "$TMP/v2-latest.json" <<'CHECK'
import json,sys
rows=json.load(open(sys.argv[1]))
codes={row['quote'] for row in rows if row.get('rate',0)>0 and row.get('date')}
missing={'EUR','UGX','KES','CDF','NPR','SSP'}-codes
print(f"  v2 latest: {len(codes)} quotes, missing core: {sorted(missing)}")
sys.exit(bool(missing))
CHECK
  then ok "v2 latest covers core currencies with observation dates"
  else bad "v2 latest shape or core coverage changed"; fi
else
  bad "Frankfurter v2 latest returned HTTP $CODE"
fi

CODE=$(fetch "$TMP/v2-history.json" "https://api.frankfurter.dev/v2/rates?base=USD&quotes=UGX&from=$DATE_RECENT")
if [ "$CODE" = "200" ]; then
  if python3 - "$TMP/v2-history.json" <<'CHECK'
import json,sys
rows=json.load(open(sys.argv[1]))
valid=[row for row in rows if row.get('quote')=='UGX' and row.get('rate',0)>0 and row.get('date')]
print(f"  v2 UGX history: {len(valid)} observations")
sys.exit(len(valid)<10)
CHECK
  then ok "v2 historical range works for UGX"
  else bad "v2 UGX history too sparse or malformed"; fi
else
  bad "Frankfurter v2 history returned HTTP $CODE"
fi

# ---------------------------------------------------------------- Tier 2
echo
echo "Frankfurter v1 / ECB (optional source for majors)"
CODE=$(fetch "$TMP/fr.json" "https://api.frankfurter.dev/v1/latest?base=USD")
if [ "$CODE" = "200" ]; then
  N=$(python3 -c "import json;print(len(json.load(open('$TMP/fr.json'))['rates']))" 2>/dev/null || echo 0)
  ok "reachable — $N currencies"
  note "ECB carries no UGX/KES/CDF/NPR by design; v2 below has broader coverage"
else
  bad "Frankfurter returned HTTP $CODE"
fi

# ---------------------------------------------------------------- Tier 3
echo
echo "Tier 3 — open.er-api.com (latest-only fallback)"
CODE=$(fetch "$TMP/er.json" "https://open.er-api.com/v6/latest/USD")
if [ "$CODE" = "200" ]; then
  N=$(python3 -c "import json;print(len(json.load(open('$TMP/er.json')).get('rates',{})))" 2>/dev/null || echo 0)
  [ "$N" -ge 150 ] && ok "reachable — $N currencies" \
                   || bad "only $N currencies — expected >=150"
else
  bad "open.er-api returned HTTP $CODE"
fi

echo
echo "=================================================="
if [ "$FAIL" -eq 0 ]; then
  echo "PASS — docs/PROVIDERS.md expectations still hold."
else
  echo "DRIFT DETECTED — re-measure and update docs/PROVIDERS.md before shipping."
fi
exit "$FAIL"
