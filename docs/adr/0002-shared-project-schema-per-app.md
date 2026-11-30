# 0002: One shared Supabase project, one schema per app

- **Status:** Accepted
- **Date:** 2026-11-29

## Context
The free tier allows only a couple of active projects. Several personal apps are
planned, and one Google login should work for all of them.

## Decision
- One shared Supabase project (e.g. `riyad-apps-hub`, Mumbai region).
- Every Muhasaba table lives in the `muhasaba` schema, never in `public`.
- `user_id` columns reference `auth.users(id)` directly, so the same login works
  across apps. The app creates its own `muhasaba.profiles` row on first login
  (no trigger on `auth.users`, which would affect the other apps).
- Every table has `UNIQUE (id, user_id)`; children use composite foreign keys
  `(parent_id, user_id)`, so a row can never reference another user's data.
- The `muhasaba` schema is added to the project's *Exposed schemas*, and the
  Flutter client is configured with `PostgrestClientOptions(schema: 'muhasaba')`.

## Consequences
- Apps are isolated by schema; dropping an app = dropping its schema.
- Supabase CLI migration history (`supabase_migrations.schema_migrations`) is
  per project, not per schema. If several repos push migrations to the same
  project, `supabase db push` will see "unknown" remote migrations. Options:
  apply migrations through the SQL editor, or keep timestamps unique and use
  `supabase migration repair` when needed.

## Rejected
- **One project per app:** hits free-tier limits and splits logins.
- **Everything in `public` with table prefixes:** messy and easy to leak through
  the default exposed schema.
