# 2026-12-28: Post-sprint peanut gallery audit (Astra 6.3 & Opus 5.6)

Independent code audit of everything shipped between the 2026-12-23 outside review and commit `ecdec4d` (`coroner`, `deploy`/`lambda`/`edge`, `auth` packs, `ribosome`, `cache`, `drip`, `env`, `inspect`/`check`, `skills/djugular/`, and `src/camp`).

## Key findings (both reviewers)

- **UTF-8 byte-slicing traps (`exit 101`) [Opus reproduced]:** fixed-offset slicing on external text in `coroner/fingerprint.blood`, `coroner/store.blood`, `coroner/verify.blood`, `auth/social_views.blood` (`truncate_str` used across passkey names and impersonation reasons), `deploy/embed.blood`, and `env/loader.blood` crashed the server on multibyte UTF-8 (`"Café"`).
- **Client IP spoofing & inconsistent rate-limit trust [Opus reproduced]:** `session.blood` trusted `X-Djugular-Peer` from live network clients; `api/layers.blood` trusted `X-Forwarded-For` regardless of `trust_proxy_headers` and read raw `std.time.wall_ns()`.
- **Auth boundaries [Opus]:** `auth.user()` / `auth.login_required()` accepted scoped PATs without checking scopes; `link_verified_email(true)` adopted unconfirmed passworded accounts (account pre-hijack); `impersonation_intercept` failed open on DB errors.
- **`coroner verify` broken end-to-end [both reproduced]:** invoked nonexistent `blood test --filter` (Blood uses `-k`), never copied the candidate test into the detached baseline worktree, relied on comment-embedded fingerprints with `status != 500`, and only unit-tested fake `VerifyRun` booleans. Also trap slots had no runtime writer, `set_user` had no callers, `views.blood` hardcoded `30, 30` limits, and SQLite resolution lacked a transaction.
- **`drip` multi-worker bugs [Astra reproduced, Opus read]:** `LIMIT 50` ran before `--queues` filtering (starving non-busy queues), `lock_key` was non-atomic check-then-claim, and completions filtered only by `id` (allowing stale workers to overwrite reclaimed jobs).
- **`cache` bugs [Astra reproduced]:** `add_key`/`incr_key` omitted tag generations (wrong keyspace vs `get_key`/`invalidate_tags`); `page()` sorted repeated query values despite `Request.get()` last-wins semantics.
- **`SIGTERM` draining [both]:** `set_draining(true)` ran after `run_server` returned instead of when the signal arrived.
- **Deploy gaps [both]:** generated Dockerfiles (common + Lambda) ran `blood build` without installing `blood`; `HEALTHCHECK` used bash `/dev/tcp` under dash `sh`; VPS exported `/usr/local/bin/$app` instead of `.djugular/out/$app`; `write_reconciled` ignored file modes; `lambda.blood` discarded response delivery errors; `cloudflare-workers` had no live Wasm host bindings or `djugular_fetch` export.
- **Agent-first & Camp gaps [both ran]:** `SKILL.md` omitted `src/<app>` at workspace root; `llms.txt` bootstrap failed before `makemigrations` due to unbound `myapp.migrations.all`; `inspect` hid live/disabled service state and swallowed migration DB errors; `check` ignored pending migrations and `coroner`; `src/camp` lagged behind and had no live smoke script.

## What was fixed immediately (4-pass hardening sprint)

- **Pass 1:** shared `djugular.truncate_utf8` + UTF-8 char-boundary scanning everywhere; `strip_internal_peer_header` in `server.blood` neutralizing `X-Djugular-Peer` on all live network requests; `RateLimit` obeying `trust_proxy_headers` and `Clock.wall()`; fail-closed scoped PAT refusal in `auth.user`/`login_required`/`turned_away`; anti-pre-hijack guard in `social_views`; fail-closed `impersonation_intercept`.
- **Pass 2:** real `coroner verify` (`blood test -k --show-output`, `picked=0` refusal, candidate test file transfer into detached worktree, structured `coroner-fingerprint:` output, real subprocess E2E test); atomic SQLite resolution transaction; `new_request_scope_slot` honoring `Options` limits and arming/clearing trap slots; `ctx.user` from `Request.visit().user`; `drip` SQL queue filtering before `LIMIT`, `hemorm.atomic` lock+claim, and lease-ownership `(state='running' AND tries=claimed_tries)` on all completions; tagged keyspace in `cache.add_key`/`incr_key` and order-preserving repeated query keys in `page()`; `DrainingSignals` flipping `Configuration.set_draining(true)` immediately on `SIGINT`/`SIGTERM`.
- **Pass 3:** Blood install + `curl -fsS` `HEALTHCHECK` + `FROM scratch AS export` (`--target export`) in Dockerfiles; `chmod 0755` in `write_reconciled`; Lambda response-POST error propagation; production `ribosome.check` failing when `Catalog` is `Disabled`; `cloudflare-workers` explicitly downgraded to experimental scaffolding across code and docs.
- **Pass 4:** `InspectServices` + migration error reporting in `inspect --json`, pending-migration & deploy-mode `coroner.disabled` warnings in `check --json`, `coroner.Sqlite` + `Capture` wired into `src/camp/main.blood`, workspace-qualified commands and `migrations: []` bootstrap steps in `SKILL.md`/`llms.txt`, and live `scripts/smoke.sh` E2E gate.

## Still open (architectural debt)

- Consolidate the 5-way service/bundle list in `project.blood`, split the ~75-op `Configuration` service, and unify `vitals` + `coroner` SQL observation inside `derive_serve`.
- Wire live JSPI host bindings and cdylib `djugular_fetch` export (or keep `cloudflare-workers` experimental) and run a real Linux container build in CI.
- Expose socket peer IP from Blood's `http` package so direct-connection IP lockouts and rate limits do not rely on a reverse proxy.
