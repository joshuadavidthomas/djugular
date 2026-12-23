# Source: what pydantic does, and what Blood's JSON does (2026-12-23)

- **Raw:** [raw/2026-12-23-serialization-probe.md](../raw/2026-12-23-serialization-probe.md)
- **Whose:** an agent's, from pydantic's and Django's docs and a probe of Blood 0.0.19.

## What matters here

- **Blood reads JSON into structs already,** but has no rules for a length or a format, and stops at the first error. [Packages](../packages.md#serialization-and-checking)
- **Blood's OpenAPI document has routes but no bodies.** [Packages](../packages.md#first)
- **Django's own serializers aren't meant for APIs.** [Packages](../packages.md#serialization-and-checking)
