# Pre-release security checklist (OWASP Top 10:2025, from Ahmed's video)
Apply to every app before shipping. Video seen: frames and on-screen text only (A01, A04, A06, A08 and the closing checklist); no transcript was available, so items for the other categories follow the public OWASP list and are marked (std).

- A01 Broken access control: check permission on the server for every request (e.g. `if order.userId != user.id -> 403`). Here: Row Level Security on every table, owner/guardian/child checks inside every RPC. Test: a user must never read or change another family's rows by guessing an ID.
- A02 Security misconfiguration (std): no debug builds or default keys in production, least-privilege grants, revoke `anon` execute on helper functions, no secrets in the repo.
- A03 Supply chain (std): pin and review dependencies, build only in CI, keep tokens out of logs.
- A04 Cryptographic failures: never store plain-text passwords. Use the auth provider's hashing; hash PINs with bcrypt; HTTPS only; no secrets in the client.
- A05 Injection (std): parameterized queries only (Supabase client / RPC args); never build SQL from user text.
- A06 Insecure design: limit abuse by design. A "one-time" coupon must really be one-time (server-enforced). Here: one-time, short-lived codes, daily points cap, failed-attempt lockout for PIN and exit code.
- A07 Authentication failures (std): re-ask password for sensitive switches, lockout after failed tries, strong one-time codes.
- A08 Data integrity failures: verify signatures of updates and artifacts. Here: APK built only by CI from the repo; verify the signing key and publish a checksum.
- A09 Logging and alerting (std): log security events (failed pins, code redemptions) and review them.
- A10 Exceptional conditions (std): fail closed, never leak internals in errors.
Before release: walk A01 to A10, test one negative case per item, rotate and revoke any build-time tokens.
