# Parts

The parts of djugular, and the piece of Django each one ports. Inertia, bloodbank, vitals and specimens aren't in Django.

- [templatelet](templatelet.md): the template engine, and the first part to build.
- [hemorm](hemorm.md): the ORM.
- [bloodline](bloodline.md): migrations.
- [bloodbank](bloodbank.md): backups, in Litestream's format.
- [Views](views.md): URLs, the request, middleware and sessions.
- [Environment and secrets](env.md): typed `.env`, Varlock `@env-spec`, `djugular.Secret`, and runtime Secret Guard.
- [Caching](cache.md): typed `@derive(djugular.cache.Key)`, atomic `Counters`, six vendor-neutral backends (`Memory`, `Database`, `RespStore`, `Memcached`, `CloudflareKv`, `Disabled`), `{% cache %}`, and HTTP `page()`.
- [Uploaded files and storage](files.md): shared `djugular.storage` (`ObjectStore`, `Local`, `S3`, `Memory`), `@derive(djugular.files.Policy)`, byte-safe multipart parsing, staged cleanup, named stores, and two-step verified direct uploads.
- [Mail](mail.md): email, forgotten passwords and confirming an address.
- [Auth, social login and two-factor auth](auth.md): users, sessions, permissions, OAuth2/OIDC social login (`SocialProviders`, `SocialHook`, `FakeSocial`), and two-factor auth (TOTP, WebAuthn passkeys, recovery codes, `FakeAuthenticator`).
- [intake](intake.md): forms and format-agnostic schemas (`intake.Schema`).
- [APIs](api.md): format-agnostic REST, OpenAPI 3.1, SSE, WebSockets, and generated TypeScript clients.
- [Inertia](inertia.md): React, Vue and Svelte pages, and Vite.
- [drip](drip.md): background tasks, database/immediate queues, retries, cron schedules, and `runworker`.
- [tourniquet](tourniquet.md): feature flags, emergency kill-switches, monotonic percentage rollouts, `morgue` admin, and CLI.
- [morgue](morgue.md): the admin, what it needs, and what it can't do in Blood.
- [vitals](vitals.md): a debug toolbar.
- [coroner](coroner.md): agent-first error tracking, isolated WAL SQLite dossiers, honest repro scaffolds, proof-carrying resolution, and Sentry envelope export.
- [specimens](specimens.md): made-up rows for tests.
- [ribosome](ribosome.md): translation (`@derive(djugular.ribosome.Messages)`, explicit `Locale`, pure-Blood `.po`/`.mo` compiler and plural evaluator, `{% trans %}`, and `makemessages`/`compilemessages`).
- [Deployment](deploy.md): `django-simple-deploy`-style plugin engine, runtime primitives, four deployment tiers (VPS, containers/Cloudflare Containers, native serverless, edge Wasm), and Blood `wasm32` probe results.
