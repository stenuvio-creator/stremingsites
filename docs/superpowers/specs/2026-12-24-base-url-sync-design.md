# Design: stremingsites — sync BASE_URL

Data: 2026-12-24

## Perché

Beryl (cliente esterno) deve aggiornare il dominio corrente di StreamingCommunity
scaricando un semplice file di testo da raw GitHub. Il dominio cambia di frequente:
il repo Nicolz3/StreamSC-Extensions riceve commit "auto-update domain from Telegram"
(3 nella sola ultima settimana) su `streamingcommunity.scext/provider.js`, dove a
riga 12 c'è `const BASE_URL = "https://...";`.

## Goal

Repo GitHub pubblico `stenuvio-creator/stremingsites` il cui unico scopo è esporre
`base_url.txt` sempre allineato a `BASE_URL` di `provider.js`.

Raw URL per beryl:
`https://raw.githubusercontent.com/stenuvio-creator/stremingsites/main/base_url.txt`

## Non-goal / anti-goal

- Nessuna modifica al source repo StreamSC-Extensions (non ne abbiamo push: stenuvio-creator ha solo lettura).
- Nessun trigger istantaneo: latenza fino a ~1h accettata.
- Niente altro nel repo: niente app, niente dipendenze, niente build.

## Vincoli

- `gh` autenticato come stenuvio-creator (push sui repo propri, solo lettura sul source).
- Source repo pubblico → fetch del file raw senza token.
- Repo di destinazione pubblico (beryl legge il raw senza credenziali).
- AGENTS.md: git init, commit iniziale, README, almeno un test che passa; niente dipendenze superflue.

## Approcci considerati

1. **Cron polling in questo repo (scelto)** — autocontenuto, latenza ≤ ~1h, nessuna
   dipendenza da accessi al source repo.
2. **`repository_dispatch` dal source repo** — trigger istantaneo, ma richiede push
   su Nicolz3/StreamSC-Extensions che non abbiamo: scartato.

## Come funziona (deciso)

- `.github/workflows/sync-base-url.yml`
  - trigger: `schedule: cron '0 * * * *'` (ogni ora, orario UTC) + `workflow_dispatch`
    per i run manuali (scelta mia, per testare senza aspettare il cron).
  - `permissions: contents: write` (il push con GITHUB_TOKEN ci vuole).
  - passi:
    1. scarica `https://raw.githubusercontent.com/Nicolz3/StreamSC-Extensions/main/streamingcommunity.scext/provider.js`;
    2. estrae `BASE_URL` con `scripts/extract-base-url.sh` → se non trovata, il
       workflow fallisce e **non** tocca il file;
    3. confronta con `base_url.txt`; se identico → nessun commit;
    4. se diverso → commit + push di `base_url.txt`.
- `scripts/extract-base-url.sh` — grep/sed sul pattern `const BASE_URL = "...";`,
  exit ≠ 0 se assente. Nessuna dipendenza oltre a shell + coreutils.
- `scripts/test.sh` — il test richiesto da AGENTS.md: gira l'estrazione su una
  fixture (con BASE_URL valida, senza, e con formato inatteso) e fallisce se
  l'output non è quello atteso.
- `base_url.txt` — contiene solo l'URL + newline. Inizializzato al primo run
  (o creato al setup col valore corrente, mia scelta durante l'implementazione).
- `README.md` — cosa fa il repo e l'raw URL da dare a beryl.

## Limitazione accettata

GitHub disattiva i cron dopo 60 giorni di inattività del repo: se il dominio non
cambia per 60 giorni il workflow va riattivato dalla tab Actions (un click).
Lo storico suggerisce update ~settimanali, quindi rischio basso; niente no-op
commit per evitarlo (rumore nella storia).

## Lasciato all'implementazione

Dettagli del pattern di estrazione, messaggio di commit, ordine dei file nel setup.
