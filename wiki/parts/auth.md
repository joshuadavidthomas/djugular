# Auth and social login

Users, sessions, permissions, email confirmation, password reset, and OAuth2 / OpenID Connect social login (ported from Django's `django.contrib.auth` and `django-allauth`).

## In the framework today

Built in [`src/djugular/auth/`](../../src/djugular/auth/models.blood) and documented in [docs/auth.md](../../docs/auth.md). Two-factor auth (`Ask for a second step`) is planned next.

- **Core auth:** `User`, `Group`, `Permission`, `Session`, Argon2id password hashing (19 MiB / 2 passes, transparently upgrading older/Django hashes), `Accounts` / `Logins` views, password reset, and email confirmation ([Mail](mail.md)).
- **Social login:** approved after [a blind 2x2 A/B test](../sources/2026-12-28-josh-social-login.md).
  - `SocialAccount` model (`provider`, `issuer`, `provider_uid`, `email`, `email_verified`, `display_name`, opt-in AEAD `encrypted_tokens`, `connected_at`) with `0003_social_account` migration and `morgue` admin.
  - `djugular.auth.Social` service (`default NoSocial` on `Host`/`Web`), `SocialProviders([...])` over `http.Client`, and offline `FakeSocial(providers, exchanges)` (enforcing real PKCE `S256` and single-use codes).
  - Built-in presets (`github`, `google`, `gitlab`/`gitlab_at`, `microsoft(tenant, ...)`, `apple(service_id, team_id, key_id, private_key)`, `oidc`), all taking `djugular.Secret` client secrets.
  - Per-provider policy (`allow_signup`, `allowed_domains`, `trust_unverified_email`, `link_verified_email`, opt-in AES-256-GCM + HKDF `store_tokens` decrypted via `social_access_token`/`social_refresh_token`).
  - Protocol hardening: CSRF-protected `POST` initiation, single-use session-bound `state` (10-minute TTL, up to 5 concurrent tabs, consumed before code exchange), PKCE `S256`, OIDC lazy discovery + JWKS caching + RS256/RS384/RS512/PS256/ES256/ES384/EdDSA signature verification (rejecting `alg: none` and `HS*`), GitHub `/user/emails` primary+verified lookup, and Apple `POST -> 303 -> GET` `form_post` handoff.
  - Account safety: link-mode ownership checks, no silent email auto-linking, unverified emails kept off `User.email`, atomic disconnect lockout guard counting only still-configured providers, passwordless `SetPasswordForm` on `/accounts/password_change/`, and transactional `SocialHook` (`on_signup`, `on_connect`, `on_login`) inside `hemorm.atomic`.

## What Blood changes

- **Service-first providers and hooks:** replacing `Social` with `FakeSocial` and providing `SocialHook` keeps credentials out of `Settings` and replaces Django signals with typed layers inside `hemorm.atomic`.
- **Direct `tls` + `std.crypto` primitives:** OIDC JWKS verification and Apple ES256 client JWTs use Blood's `tls` (`rsa_pkcs1_verify`, `rsa_pss_verify`, `ecdsa_verify`, `ecdsa_p256_sign`) and `std.crypto` (`ed25519_verify`, `aes_gcm`, `hkdf_sha256`), carrying Blood's pre-alpha unaudited-crypto caveat.

## Open

- **OAuth token refresh and provider-side revocation:** `store_tokens(true)` stores encrypted access and refresh tokens, but automatic refresh and calling provider revocation endpoints on disconnect aren't built yet.
