# Source: Josh on two-factor auth (`djugular.auth`) (2026-12-28)

- **Whose:** Josh's, choosing two-factor auth next and approving the synthesized design after a blind 2x2 A/B test (`claude-opus-5-6` and `gpt-6.3-astra`).

## What Josh decided

- Ship the synthesized Proposal B design for two-factor auth in `djugular.auth`: TOTP authenticator apps with pure-Blood inline SVG QR codes, WebAuthn passkeys (as second step and optional discoverable passwordless login), single-use Crockford Base32 recovery codes, `second_step_required()`, `fresh_auth_required()`, `auth_required(AuthPolicy)`, `TwoFactorOptions`, `Settings.admin_second_step`, `Settings.secret_key_fallbacks`, `reset2fa` CLI, `Client.login_2fa`, and offline `FakeAuthenticator`. [Auth, social login and two-factor auth](../parts/auth.md)

## Blind 2x2 A/B test summary

Proposal B (`TwoFactorOptions` + step-up freshness + rate limits + discoverable passkeys + `FakeAuthenticator`) beat Proposal A (Minimal TOTP + Passkeys + `second_step_required`) on both models, averaging **25.5 / 40** vs **22.0 / 40** (Opus: 26 vs 23; Astra: 25 vs 21). The blind committee caught six critical security and operational traps fixed in the shipped implementation:

1. **Guarding all factor changes:** Requiring fresh auth only on deletes let a stolen session register a rogue passkey or enroll TOTP; fixed by requiring fresh auth for every factor change (add/enroll/delete/regenerate) once a user has 2FA enabled, with reauth requiring 2FA (not password alone) for 2FA-enabled users.
2. **Dual TOTP rate limits & passkey isolation:** A small per-window limit alone still allowed slow brute force across days, while sharing limits with passkeys let TOTP lockout block a real security key; fixed with independent short-window (`max_verify_attempts` / `verify_window_secs`) and daily (`max_daily_attempts`) TOTP/recovery limits that never block WebAuthn passkeys.
3. **Purpose-bound single-use WebAuthn challenges:** Reusing one session key across registration, 2FA, login, and reauth risked cross-ceremony confusion; fixed by binding every challenge to its purpose (`register`, `verify`, `login`, `reauth`), `user_id`, and TTL, and deleting it before verification completes.
4. **Zero-downtime `secret_key` rotation:** Encrypting TOTP secrets solely under `Settings.secret_key` broke every enrolled user on key rotation; fixed by adding `Settings.secret_key_fallbacks`, encrypting under the current primary key (HKDF + AES-256-GCM) and trying fallbacks on decrypt.
5. **Atomic single-use & clone invariants:** Read-then-write checks on TOTP `last_step`, recovery code `used_at`, and WebAuthn `sign_count` raced under concurrent requests; fixed with conditional `UPDATE ... WHERE` checks inside transactions, synced-passkey `0 -> 0` support, and automatic recovery code cleanup when the last factor is deleted.
6. **Admin, Bearer, and row-layer boundaries:** Built-in `morgue` registrations for `TotpDevice` and `Passkey` are strictly read-only (no `secret_encrypted` or `public_key` exposure; lockout recovery goes through `blood run -- reset2fa <username>`); `Authorization: Bearer` tokens fail closed with `403` on `second_step_required()` / `fresh_auth_required()`; `djugular.auth.is_auth_query(query)` lets row-level `hemorm.Db` layers pass auth tables through cleanly before login completes while still failing closed if denied.
