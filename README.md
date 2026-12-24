# stremingsites

Espone il dominio corrente di StreamingCommunity come semplice file di testo
raw, per essere letto da beryl e aggiornare il dominio senza parsing.

## Raw URL (per beryl)

```
https://raw.githubusercontent.com/stenuvio-creator/stremingsites/main/base_url.txt
```

Formato del file: **solo l'URL + una newline**. Esempio:

```
https://streamingcommunityz.gratis
```

## Come funziona

- Un GitHub Action (`.github/workflows/sync-base-url.yml`) gira **ogni ora
  (cron `0 * * * *`, UTC)** e su `workflow_dispatch` manuale.
- Scarica `streamingcommunity.scext/provider.js` dal source repo
  [Nicolz3/StreamSC-Extensions](https://github.com/Nicolz3/StreamSC-Extensions),
  estrae `const BASE_URL = "..."` con `scripts/extract-base-url.sh` e fa
  commit+push di `base_url.txt` **solo se il valore è cambiato**.
- Se l'estrazione fallisce (formato cambiato, file introvabile), il workflow
  va in errore e `base_url.txt` resta com'è: nessun dato sbagliato viene
  pubblicato.

## Test locale

```bash
bash scripts/test.sh
```

## Runbook

- **GitHub disattiva i cron dopo 60 giorni di inattività del repo**: se il
  dominio non cambia per 60 giorni, riattivare il workflow dalla tab
  **Actions** del repo (un click su "Enable").
- Run manuale: tab Actions → `sync-base-url` → **Run workflow**.
