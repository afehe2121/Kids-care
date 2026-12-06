# Kids Mission (foundation)
- supabase/schema.sql: tables + row level security. Run in the Supabase SQL editor of a free project.
- app/: Flutter skeleton (RTL Arabic + English, theme enum). Needs `flutter create .` in app/ to generate android/ then `flutter pub get`.
Isolation: every row reaches a family through children.family_id; access checked by child_access(). A guardian sees only children listed in guardian_children.
Status: not compiled or run yet (no Flutter SDK in this environment). Build is planned on GitHub Actions.

## Isolation tests
tests/rls_isolation.test.mjs runs the schema in an in-memory Postgres (PGlite, `npm i @electric-sql/pglite`) with a stub auth.uid(), as the `authenticated` role, 47 checks across two synthetic families. Last result: tests/last_result.txt (47 pass, 0 fail).
Limits: tests the database rules only, not the Supabase API/Flutter client or real JWTs. Rerun against a real Supabase project before any live test APK.
