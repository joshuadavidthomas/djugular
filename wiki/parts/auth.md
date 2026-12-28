# Auth, social login and two-factor auth

Users, sessions, permissions, email confirmation, password reset, OAuth2 / OpenID Connect social login, and two-factor auth (ported from Django's `django.contrib.auth`, `django-allauth`, and `django-otp`).

## In the framework today

Built in [`src/djugular/auth/`](../../src/djugular/auth/models.blood) and documented in [docs/auth.md](../../docs/auth.md). All auth stubs have been removed.

- **Core auth:** `User`, `Group`, `Permission`, `Session`, Argon2id password hashing (19 MiB / 2 passes, transparently upgrading older/Django hashes), `Accounts` / `Logins` views, password reset, email confirmation ([Mail](mail.md)), and `is_auth_query(query)` for row-level `hemorm.Db` layers.
- **Social login:** approved after [a blind 2x2 A/B test](../sources/2026-12-28-josh-social-login.md).
  - `SocialAccount` model (`provider`, `issuer`, `provider_uid`, `email`, `email_verified`, `display_name`, opt-in AEAD `encrypted_tokens`, `connected_at`) with `0003_social_account` migration and `morgue` admin.
  - `djugular.auth.Social` service (`default NoSocial` on `Host`/`Web`), `SocialProviders([...])` over `http.Client`, and offline `FakeSocial(providers, exchanges)` (enforcing real PKCE `S256` and single-use codes).
  - Built-in presets (`github`, `google`, `gitlab`/`gitlab_at`, `microsoft(tenant, ...)`, `apple(service_id, team_id, key_id, private_key)`, `oidc`), all taking `djugular.Secret` client secrets.
  - Per-provider policy (`allow_signup`, `allowed_domains`, `trust_unverified_email`, `link_verified_email`, opt-in AES-256-GCM + HKDF `store_tokens` decrypted via `social_access_token`/`social_refresh_token`).
  - Protocol hardening: CSRF-protected `POST` initiation, single-use session-bound `state` (10-minute TTL, up to 5 concurrent tabs, consumed before code exchange), PKCE `S256`, OIDC lazy discovery + JWKS caching + RS256/RS384/RS512/PS256/ES256/ES384/EdDSA signature verification (rejecting `alg: none` and `HS*`), GitHub `/user/emails` primary+verified lookup, and Apple `POST -> 303 -> GET` `form_post` handoff.
  - Account safety: link-mode ownership checks, no silent email auto-linking, unverified emails kept off `User.email`, atomic disconnect lockout guard counting only still-configured providers, passwordless `SetPasswordForm` on `/accounts/password_change/`, and transactional `SocialHook` (`on_signup`, `on_connect`, `on_login`) inside `hemorm.atomic`.
- **Two-factor auth:** approved after [a blind 2x2 A/B test](../sources/2026-12-28-josh-two-factor.md).
  - `TotpDevice`, `Passkey`, and `RecoveryCode` models with `0004_two_factor` migration, `User.has_second_step()`, and strictly read-only `morgue` admin registrations (never exposing secrets or raw public keys).
  - `TwoFactorOptions` (`issuer`, `rp_id`, `origins`, `allow_passkey_login`, `pending_ttl_secs`, `max_verify_attempts`, `max_daily_attempts`, `verify_window_secs`, `require_fresh_for_factor_changes_secs`), `Settings.admin_second_step`, and `Settings.secret_key_fallbacks` for zero-downtime key rotation.
  - RFC 6238 SHA-1 TOTP (`totp_code_at`, `±1` step skew, atomic `last_step` replay prevention, HKDF + AES-256-GCM secret encryption with fallback decryption), pure-Blood ISO/IEC 18004 QR Code SVG generator (Versions 2–10, ECC-L, no third-party URLs), and 80-bit Crockford Base32 single-use recovery codes (keyed HMAC-SHA256, automatically cleared when the last device is removed).
  - WebAuthn L2 passkeys: strict deterministic RFC 8949 CBOR reader/writer, COSE_Key validation and `ES256`/`EdDSA`/`RS256` signature verification, purpose-bound single-use challenges (`register`, `verify`, `login`, `reauth`), atomic `sign_count` clone detection (allowing synced `0 -> 0` passkeys), optional discoverable passwordless login, CSP-safe built-in `/static/auth/passkeys.js`, and offline `FakeAuthenticator`.
  - Unified `begin_login(u, next, status)` across password, social, and `morgue` logins (rotating into a short-lived pending pre-auth state where `user()` stays `.None`); `second_step_required()`, `fresh_auth_required(max_age_secs)`, `auth_required(AuthPolicy)`, and `is_second_step_verified()` (failing closed with `403` on `Authorization: Bearer` tokens); fresh-auth protection for all factor changes (requiring 2FA on reauth for 2FA users); dual short-window and daily TOTP/recovery rate limits that never block passkeys; `revoke_other_sessions`; `blood run -- reset2fa <username>` CLI recovery; and `Client.login_2fa(user)`.

## What Blood changes

- **Service-first providers and hooks:** replacing `Social` with `FakeSocial` and providing `SocialHook` keeps credentials out of `Settings` and replaces Django signals with typed layers inside `hemorm.atomic`.
- **Direct `tls` + `std.crypto` primitives:** OIDC JWKS verification, Apple ES256 client JWTs, TOTP encryption/HMAC, and WebAuthn COSE signatures (`ES256`/`EdDSA`/`RS256`) use Blood's `tls` (`rsa_pkcs1_verify`, `rsa_pss_verify`, `ecdsa_verify`, `ecdsa_p256_sign`) and `std.crypto` (`ed25519_verify`, `aes_gcm`, `hkdf_sha256`, `hmac_sha1`, `hmac_sha256`), carrying Blood's pre-alpha unaudited-crypto caveat.

## Open

- **OAuth token refresh and provider-side revocation:** `store_tokens(true)` stores encrypted access and refresh tokens, but automatic refresh and calling provider revocation endpoints on disconnect aren't built yet.
- **2FA security alert emails and WebAuthn attestation:** sending email alerts via `capillary` when 2FA devices or recovery codes change, and optional WebAuthn attestation statement verification beyond `"none"` / self-attestation.
