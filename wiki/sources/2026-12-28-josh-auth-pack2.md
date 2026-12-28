# Josh: Staff impersonation and scoped Personal Access Tokens (Auth Pack #2)

In the thread following [Auth Pack #1](2026-12-28-josh-auth-pack1.md), Josh approved running a blind 2x2 A/B test and building Auth Pack #2: staff impersonation ("view site as user") and scoped, expiring Personal Access Tokens (PATs), completing the modern `djugular.auth` stack while leaving Identity Provider / SAML 2.0 (Pack #3) open for later.

## Blind 2x2 A/B test

Two competing specifications were evaluated blind by Claude Opus 5.6 and GPT 6.3 Astra (each writing a Camp Redwater module and scoring first-try guessability, security & fail-closed guarantees, expressiveness, and fit with Blood 0.0.21 and djugular, out of 40):

| Evaluator | Proposal A (String Scopes + Writable-Default Impersonation) | Proposal B (Typed `@derive(djugular.api.Scopes)` + Read-Only-Default Impersonation + Hook) |
|---|---:|---:|
| Claude Opus 5.6 | 22 / 40 | 24 / 40 |
| GPT 6.3 Astra | 23 / 40 | 27 / 40 |
| **Average** | **22.5 / 40** | **25.5 / 40** |

Proposal B won on both models. Both evaluators also surfaced seven concrete design and Blood 0.0.21 issues that were folded into the built design:

1. **Bearer isolation:** `Authorization: Bearer` must be strictly refused (`403`) on `/admin/*` and browser `/accounts/*` pages.
2. **Fail-closed unscoped endpoints:** scoped PATs must fail closed (`403 insufficient_scope`) on `djugular.api.login_required()` instead of silently granting access, and legacy `create_token` tokens must fail closed on `require_scope` by default (`allow_unscoped_legacy: false`).
3. **Blood 0.0.21 typed scopes:** `@derive(djugular.api.Scopes)` on a unit enum (`attrs: ScopeAttrs`, `outputs: ["default"]`) with slice parameters `[S]` (`create_pat`, `require_all_scopes`), plus `require_token_scope` for token-only endpoints.
4. **No third hook service:** fold `before_impersonate` as a defaulted method on `AccountHook` instead of adding a new `ImpersonationHook` service to `Host`/`Web`.
5. **Actor-owned session & read-only-by-default impersonation:** keep `Session.user_id` pointing at the staff actor, require `auth.impersonate_user` plus a non-superuser permission-superset check, preserve original freshness/2FA timestamps (never refreshing them on stop), enforce read-only writes and revocation auto-termination in central `djugular.intercept` (zero `Vary: Cookie` overhead when disabled or unauthenticated), and inject a CSP-safe top exit banner on full HTML responses (`auto_banner: true`).
6. **Atomic conditional rotation:** `rotate_token` must conditionally flip `revoked = false -> true` inside `hemorm.atomic` and preserve remaining `expires_at` so concurrent rotations cannot double-mint or extend lifetimes.
7. **Admin surface hardening:** lock `ApiToken` in `morgue` to read-only + bulk "Revoke selected", add `ModelAdmin.superuser_only` (for `ImpersonationLog` and `AuthLockout`), and keep `morgue.AdminViews` free of `capillary.Mailer`.

## What Josh decided

- Approved synthesizing Proposal B with all seven committee fixes and building Auth Pack #2.
- Left Pack #3 (OAuth2/OIDC Identity Provider & SAML 2.0 SP) open for later.
