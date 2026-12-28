# Source: Josh on social login (`djugular.auth`) (2026-12-28)

- **Whose:** Josh's, choosing social login (OAuth2 / OIDC) first ahead of two-factor auth, and approving the synthesized design after a blind 2x2 A/B test (`claude-opus-5-6` and `gpt-6.3-astra`).

## What Josh decided

- Build social login first and leave two-factor auth for the next pass.
- Ship the synthesized Proposal B design: service-first `djugular.auth.Social` (`SocialProviders`, `FakeSocial`, `default NoSocial`), per-provider policy, transactional `SocialHook`, `SocialAccount` with issuer binding, passwordless first-password support, Apple `form_post` `POST -> 303 -> GET` handoff, and full OIDC JWKS verification. [Auth and social login](../parts/auth.md)

## Blind 2x2 A/B test summary

Proposal B (Service-First + Policy + `SocialHook`) beat Proposal A (Settings-First + `hemorm.Db` hook) on both models, averaging **28.0 / 40** vs **23.5 / 40** (Opus: 26 vs 22; Astra: 30 vs 25). The blind committee caught seven concrete security and Blood 0.0.21 traps fixed in the shipped implementation:

1. **Link-mode precedence:** Checking "existing `SocialAccount`" before link mode would log a user into another user's account; fixed by handling link mode first, requiring the same initiating `user.id`, and refusing accounts owned by another user.
2. **Unverified email pre-hijacking:** Copying an unverified email onto `User.email` let attackers block or claim addresses; fixed by populating `User.email` / `confirmed_email` only from verified emails and hiding account-existence messages from unverified callers.
3. **First-password dead end:** Social-only users (`password == ""`) had no way to set a password before unlinking their sole provider; fixed by rendering `SetPasswordForm` (without `old_password`) on `/accounts/password_change/` when `!user.has_usable_password()`.
4. **Provider-name rebinding:** Storing only `(provider, provider_uid)` broke if an OIDC provider name moved to a new issuer; fixed with `unique_together: "provider,issuer,provider_uid"` on `SocialAccount`.
5. **Pre-provisioned SSO lockout:** `allow_signup(false)` + strict no-auto-link locked out admin-created passwordless users; fixed with explicit `.link_verified_email(true)` for trusted issuers.
6. **Apple & Microsoft specifics:** Apple requires `(service_id, team_id, key_id, private_key)` ES256 client-secret JWTs plus a `POST -> 303 -> GET` single-use handoff so cross-site `form_post` works with `SameSite=Lax` sessions; Microsoft requires an explicit `tenant` argument and does not treat `email` as verified by default.
7. **Blood 0.0.21 & routing probes:** `std.Json` is a trait (`SocialIdentity.claims` uses `std.json.Value`); `hemorm.atomic` operates on the same `Db` layer so `SocialHook` writes roll back cleanly on failure; `/connections/connect/{provider}/` and `/connections/disconnect/{id}/` avoid radix-router `AmbiguousParam` conflicts; `tls` provides `rsa_pkcs1_verify`, `rsa_pss_verify`, `ecdsa_verify`, and `ecdsa_p256_sign` directly alongside `std.crypto.ed25519_verify`.
