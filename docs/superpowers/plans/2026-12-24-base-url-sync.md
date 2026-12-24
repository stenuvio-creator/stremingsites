# stremingsites — BASE_URL Sync Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Repo GitHub pubblico `stenuvio-creator/stremingsites` che espone `base_url.txt` (URL + newline) sempre allineato a `BASE_URL` di `provider.js`, sincronizzato da un workflow cron orario.

**Architecture:** Un tool shell puro (`scripts/extract-base-url.sh`) estrae la dichiarazione `const BASE_URL = "..."` da un file. Un test fixture-based lo copre. Un workflow GitHub Actions scarica `provider.js` dal source repo, usa lo script, e fa commit+push solo se il valore è cambiato. Il repo viene creato e pushato con `gh`.

**Tech Stack:** bash + grep/sed (nessuna dipendenza), GitHub Actions, `gh` CLI (autenticato come stenuvio-creator).

**Spec:** `docs/superpowers/specs/2026-12-24-base-url-sync-design.md`

## Global Constraints

- Repo GitHub: `stenuvio-creator/stremingsites`, **public**, branch **`main`** (l'raw URL lo richiede).
- File esposto: `base_url.txt` — solo l'URL + una newline. Raw: `https://raw.githubusercontent.com/stenuvio-creator/stremingsites/main/base_url.txt`.
- Source (sola lettura): `https://raw.githubusercontent.com/Nicolz3/StreamSC-Extensions/main/streamingcommunity.scext/provider.js`.
- Nessuna dipendenza oltre a bash, grep, sed, curl, coreutils.
- Test runner unico: `scripts/test.sh` (exit 0 = tutto verde).
- Niente push verso alcun repo tranne la creazione esplicitata di `stenuvio-creator/stremingsites` (richiesta dall'utente); niente PR.
- Messaggi di commit: piccoli, in italiano, spiegano il *perché*, terminano con `Co-Authored-By: Claude Code <noreply@anthropic.com>`.

## Review Focus

Ogni riga è un modo in cui questo sistema va in errore, con il task e il test che la piantano:

1. **`provider.js` contiene molti *usi* di `BASE_URL`** (es. `BASE_URL + "/"`, regex a riga 96): l'estrazione deve catturare solo la dichiarazione → Task 1, test "dichiarazione valida + usi successivi" e test "solo usi senza dichiarazione".
2. **Il formato upstream cambia** (es. virgolette singole, indentazione): lo script deve fallire invece di scrivere dati sbagliati → Task 1, test "dichiarazione malformata → exit 1"; Task 4 verifica che il primo run reale abbia successo contro il formato attuale.
3. **Fetch fallito** (source repo renominato/404): `curl -f` deve far fallire il passo del workflow, zero commit → Task 2, verifica locale del flag `-f` su una URL 404 (exit ≠ 0); il pipeline locale dry-run prova il resto.
4. **Run senza cambiamento non deve produrre commit** (rumore orario nella storia) → Task 4, secondo run: il conteggio dei commit sul remote resta invariato.
5. **`base_url.txt` deve contenere esattamente URL + newline** (beryl fa parsing del raw) → Task 2, il seed usa redirect dello script (`> base_url.txt`, garantisce la newline); Task 4, confronto byte-equal tra raw URL e output dello script.

---

### Task 1: Init repo, script di estrazione, test (TDD)

**Files:**
- Create: `scripts/extract-base-url.sh`
- Create: `scripts/test.sh`
- (git init nel root del progetto)

**Interfaces:**
- Consumes: —
- Produces: `scripts/extract-base-url.sh <file>` → stampa l'URL su stdout e exit 0 se trova una riga che inizia con `const BASE_URL = "` seguita da un valore fra virgolette; altrimenti messaggio su stderr e **exit 1**, stdout vuoto. Prima dichiarazione valida vince. `scripts/test.sh` → exit 0 se tutti i casi passano, altrimenti stampa `FAIL: ...` e exit 1.

- [ ] **Step 1: git init su branch main**

```bash
cd /home/ste/repo/stremingsites && git init -b main
```
Expected: `Initialized empty Git repository in /home/ste/repo/stremingsites/.git/`
(Se git lamenta dubious ownership sul path, risolvere con `git config --global --add safe.directory /home/ste/repo/stremingsites` e ripetere — ultima risorsa, da segnalare all'utente.)

- [ ] **Step 2: Scrivere il test fallente `scripts/test.sh`**

Script bash `set -u`, senza `set -e` (deve raccogliere i fallimenti). Fissa `SCRIPT` accanto a sé, usa `mktemp -d` + `trap` per le fixture. Funzione `check name want_exit want_out file` che confronta exit code e stdout (command substitution) e stampa `PASS:`/`FAIL:`, accumulando `fail=1`. I 5 casi, con attes esatti:

```bash
# 1. dichiarazione valida + usi successivi (imita provider.js) → solo la dichiarazione
printf 'const BASE_URL = "https://example.com";\nreturn BASE_URL + "/";\n' > "$tmp/ok.js"
#   want_exit=0 want_out=https://example.com
# 2. solo usi, nessuna dichiarazione → exit 1, stdout vuoto
printf 'return BASE_URL + "/";\n' > "$tmp/uses.js"
#   want_exit=1 want_out=""
# 3. dichiarazione malformata (valore non fra virgolette) → exit 1, stdout vuoto
printf 'const BASE_URL = example;\n' > "$tmp/bad.js"
#   want_exit=1 want_out=""
# 4. file inesistente → exit 1, stdout vuoto
#   want_exit=1 want_out=""
# 5. due dichiarazioni → vale la prima
printf 'const BASE_URL = "https://first.com";\nconst BASE_URL = "https://second.com";\n' > "$tmp/multi.js"
#   want_exit=0 want_out=https://first.com
```
Fine con `exit $fail`.

- [ ] **Step 3: Eseguire il test e verificarne il fallimento**

Run: `bash scripts/test.sh`
Expected: FAIL su tutti i casi (script assente o non eseguibile), exit ≠ 0.

- [ ] **Step 4: Implementare `scripts/extract-base-url.sh`**

Approccio (il corpo resta all'implementatore): shebang `#!/usr/bin/env bash`, `set -euo pipefail`; esattamente 1 argomento, altrimenti usage su stderr + exit 1; file non esistente → stderr + exit 1; `grep -m1` con pattern **ancorato a inizio riga** `^const BASE_URL = "` (così gli usi non matchano), poi `sed -E 's/^const BASE_URL = "([^"]+)".*/\1/'`; se il risultato è vuoto → stderr + exit 1; altrimenti stampa il valore (il redirect a file gli garantisce la newline). Attenzione a `set -e` + grep senza match: intercettare il fallimento prima che uccida lo script.

- [ ] **Step 5: Eseguire il test e verificarne il passaggio**

Run: `bash scripts/test.sh`
Expected: `PASS` per tutti e 5 i casi, exit 0.

- [ ] **Step 6: Commit**

```bash
chmod +x scripts/extract-base-url.sh scripts/test.sh
git add scripts/
git commit -m "feat: estrae BASE_URL da provider.js, con test fixture

Lo script e i test sono il cuore riusabile: il workflow li chiama
senza logica propria di parsing.

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 2: Workflow cron, README, seed, creazione repo GitHub

**Files:**
- Create: `.github/workflows/sync-base-url.yml`
- Create: `README.md`
- Create: `base_url.txt`

**Interfaces:**
- Consumes: `scripts/extract-base-url.sh <file>` (Task 1), `scripts/test.sh`
- Produces: repo remoto `origin` = `stenuvio-creator/stremingsites` (public, main); workflow `sync-base-url.yml` attivo sul branch main; `base_url.txt` sul remote.

- [ ] **Step 1: Scrivere `.github/workflows/sync-base-url.yml`**

Valori fissati dallo spec (l'implementatore assembla lo YAML):

```yaml
name: sync-base-url
on:
  schedule:
    - cron: '0 * * * *'   # ogni ora, UTC
  workflow_dispatch:        # run manuale per i test
permissions:
  contents: write           # serve per il push con GITHUB_TOKEN
jobs:
  sync:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Scarica provider.js ed estrai BASE_URL
        run: |
          curl -sSfL "https://raw.githubusercontent.com/Nicolz3/StreamSC-Extensions/main/streamingcommunity.scext/provider.js" -o provider.js
          ./scripts/extract-base-url.sh provider.js > new_base_url.txt
      - name: Commit solo se cambiato
        run: |
          if cmp -s new_base_url.txt base_url.txt; then
            echo "invariato, nessun commit"
          else
            mv new_base_url.txt base_url.txt
            git config user.name "github-actions[bot]"
            git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
            git add base_url.txt
            git commit -m "chore: aggiorna BASE_URL da provider.js"
            git push
          fi
```

Nota: se `base_url.txt` non esistesse, `cmp -s` fallisce silenziosamente → va nel ramo commit: comportamento desiderato. La logica di estrazione **non** viene duplicata nello YAML: solo lo script.

- [ ] **Step 2: Seed di `base_url.txt` con il valore corrente**

```bash
curl -sSfL "https://raw.githubusercontent.com/Nicolz3/StreamSC-Extensions/main/streamingcommunity.scext/provider.js" | ./scripts/extract-base-url.sh /dev/stdin > base_url.txt || \
  { curl -sSfL "https://raw.githubusercontent.com/Nicolz3/StreamSC-Extensions/main/streamingcommunity.scext/provider.js" -o /tmp/provider.js && ./scripts/extract-base-url.sh /tmp/provider.js > base_url.txt; }
cat base_url.txt   # atteso: https://streamingcommunityz.gratis (o il valore corrente)
```
(Lo fallback copre il caso in cui lo script accetti solo file veri: se l'implementatore lo fa accettare anche da stdin, il primo ramo basta.)

- [ ] **Step 3: Dry-run locale del pipeline del workflow**

```bash
./scripts/test.sh                                        # attestato verde Task 1
curl -sSfL "https://raw.githubusercontent.com/Nicolz3/StreamSC-Extensions/main/streamingcommunity.scext/provider.js" -o /tmp/wf_provider.js
./scripts/extract-base-url.sh /tmp/wf_provider.js > /tmp/wf_new.txt && diff /tmp/wf_new.txt base_url.txt && echo "seed coerente"
curl -sSfL "https://raw.githubusercontent.com/Nicolz3/StreamSC-Extensions/main/questo-non-esiste.js" -o /dev/null; echo "curl -f exit: $?"
```
Expected: test verde; diff silenzioso (seed = estrazione corrente); `curl -f exit: 22` (o comunque ≠ 0).

- [ ] **Step 4: Scrivere `README.md`**

Contenuto minimo (italiano): cosa fa il repo (una frase); raw URL per beryl con formato atteso del file (solo URL + newline); come funziona (cron orario UTC, commit solo al cambiamento, `workflow_dispatch` per il run manuale); comando di test (`bash scripts/test.sh`); nota di runbook: GitHub disattiva i cron dopo 60 giorni di inattività → riattivare dalla tab Actions; source repo da cui tutto deriva.

- [ ] **Step 5: Commit**

```bash
git add .github base_url.txt README.md
git commit -m "ci: workflow orario che sincronizza base_url.txt con provider.js

Beryl aggiorna il dominio leggendo il raw di base_url.txt; il commit
avviene solo quando il valore cambia per non sporcare la storia.

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

- [ ] **Step 6: Creare il repo GitHub pubblico sotto stenuvio-creator e pushare**

```bash
gh auth status | head -5   # deve dire Logged in ... stenuvio-creator
gh repo create stremingsites --public --source . --remote origin --push
gh repo view stenuvio-creator/stremingsites --json name,visibility,defaultBranchRef --jq '{name, visibility: .visibility, branch: .defaultBranchRef.name}'
```
Expected: repo `stenuvio-creator/stremingsites`, visibility `public`, branch `main`. **Nessun altro push in tutto il progetto.**

---

### Task 3: Verifica end-to-end su GitHub

**Files:**
- Modify: nessuno (solo verifica; fix solo se qualcosa fallisce)

**Interfaces:**
- Consumes: repo pubblico con workflow (Task 2), `scripts/extract-base-url.sh`
- Produces: evidenza che il sistema reale funziona.

- [ ] **Step 1: Lanciare il workflow manualmente e aspettarne il successo**

```bash
gh workflow run sync-base-url.yml --repo stenuvio-creator/stremingsites
sleep 10 && gh run watch --repo stenuvio-creator/stremingsites "$(gh run list --repo stenuvio-creator/stremingsites --workflow sync-base-url.yml --limit 1 --json databaseId --jq '.[0].databaseId')" --exit-status
```
Expected: run conclude con successo.

- [ ] **Step 2: Verificare il raw URL che userà beryl**

```bash
curl -s "https://raw.githubusercontent.com/stenuvio-creator/stremingsites/main/base_url.txt" > /tmp/raw.txt
curl -sSfL "https://raw.githubusercontent.com/Nicolz3/StreamSC-Extensions/main/streamingcommunity.scext/provider.js" -o /tmp/e2e_provider.js
./scripts/extract-base-url.sh /tmp/e2e_provider.js | diff - /tmp/raw.txt && echo "raw coerente"
```
Expected: diff silenzioso — il raw restituisce esattamente l'URL estratto + newline.

- [ ] **Step 3: Verificare che un secondo run non produca commit**

```bash
before=$(gh api repos/stenuvio-creator/stremingsites/commits --jq 'length')
gh workflow run sync-base-url.yml --repo stenuvio-creator/stremingsites
sleep 10 && gh run watch --repo stenuvio-creator/stremingsites "$(gh run list --repo stenuvio-creator/stremingsites --workflow sync-base-url.yml --limit 1 --json databaseId --jq '.[0].databaseId')" --exit-status
after=$(gh api repos/stenuvio-creator/stremingsites/commits --jq 'length')
echo "commits: $before -> $after"
```
Expected: run success **e** `$before == $after` (nessun commit, log "invariato, nessun commit" nel run).

- [ ] **Step 4: Test finale locale**

Run: `bash scripts/test.sh`
Expected: tutti PASS, exit 0.
