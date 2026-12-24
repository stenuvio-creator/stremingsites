#!/usr/bin/env bash
# Test per scripts/extract-base-url.sh — nessuna dipendenza oltre a bash.
set -u

SCRIPT="$(cd "$(dirname "$0")" && pwd)/extract-base-url.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail=0

# check <name> <want_exit> <want_out> <file>
# Confronto byte-esatto dello stdout: l'output atteso è want_out + una newline
# (o zero byte se want_out è vuoto), così una regressione sulla newline finale
# non passa inosservata.
check() {
  local name="$1" want_exit="$2" want_out="$3" file="$4"
  local got_exit
  "$SCRIPT" "$file" > "$tmp/out" 2>/dev/null
  got_exit=$?
  if [ "$got_exit" != "$want_exit" ]; then
    echo "FAIL: $name (exit $got_exit; atteso $want_exit)"
    fail=1
    return
  fi
  if [ -n "$want_out" ]; then
    printf '%s\n' "$want_out" > "$tmp/want"
  else
    : > "$tmp/want"
  fi
  if ! cmp -s "$tmp/want" "$tmp/out"; then
    echo "FAIL: $name (stdout non byte-esatto: atteso '$want_out' + newline)"
    fail=1
    return
  fi
  echo "PASS: $name"
}

# 1. dichiarazione valida + usi successivi (imita provider.js) → solo la dichiarazione
printf 'const BASE_URL = "https://example.com";\nreturn BASE_URL + "/";\n' > "$tmp/ok.js"
check "dichiarazione valida con usi" 0 "https://example.com" "$tmp/ok.js"

# 2. solo usi, nessuna dichiarazione → exit 1, stdout vuoto
printf 'return BASE_URL + "/";\n' > "$tmp/uses.js"
check "solo usi senza dichiarazione" 1 "" "$tmp/uses.js"

# 3. dichiarazione malformata (valore non fra virgolette) → exit 1, stdout vuoto
printf 'const BASE_URL = example;\n' > "$tmp/bad.js"
check "dichiarazione malformata" 1 "" "$tmp/bad.js"

# 4. file inesistente → exit 1, stdout vuoto
check "file inesistente" 1 "" "$tmp/does-not-exist.js"

# 5. due dichiarazioni → vale la prima
printf 'const BASE_URL = "https://first.com";\nconst BASE_URL = "https://second.com";\n' > "$tmp/multi.js"
check "due dichiarazioni vale la prima" 0 "https://first.com" "$tmp/multi.js"

# 6. dichiarazione concatenata → exit 1: mai pubblicare un URL parziale
printf 'const BASE_URL = "https://" + domain;\n' > "$tmp/concat.js"
check "dichiarazione concatenata" 1 "" "$tmp/concat.js"

exit $fail
