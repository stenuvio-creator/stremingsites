#!/usr/bin/env bash
# Estrae BASE_URL da un provider.js: stampa l'URL su stdout, exit 0.
# Se la dichiarazione manca o è malformata: messaggio su stderr, exit 1.
set -euo pipefail

if [ $# -ne 1 ]; then
  echo "usage: $0 <file>" >&2
  exit 1
fi
if [ ! -f "$1" ]; then
  echo "error: file not found: $1" >&2
  exit 1
fi

# Ancorato a inizio riga: gli usi di BASE_URL (es. `return BASE_URL + "/"`) non matchano.
# Richiede `";` subito dopo le virgolette: una concatenazione (`"https://" + domain;`)
# fallisce invece di pubblicare un URL parziale. Commenti a fine riga restano validi.
line="$(grep -m1 '^const BASE_URL = "' "$1" || true)"
value="$(printf '%s\n' "$line" | sed -nE 's/^const BASE_URL = "([^"]+)";.*/\1/p')"

if [ -z "$value" ]; then
  echo "error: dichiarazione 'const BASE_URL = \"...\"' non trovata in $1" >&2
  exit 1
fi

printf '%s\n' "$value"
