# 0001: Online-only with Supabase as the single source of truth

- **Status:** Accepted
- **Date:** 2026-11-29

## Context
Muhasaba is a personal tracker used mainly on one phone, sometimes on a second
device. Offline-first apps need a local database plus conflict-resolving sync,
which is the most complex and bug-prone part of such apps.

## Decision
The app is online-only. Supabase (PostgreSQL + Auth + RLS) is the only data
store. The app talks to it through one repository per feature; Riverpod holds
data in memory while the app is open. Nothing is persisted locally except the
auth session.

## Consequences
- No sync code, no migrations on device, no conflict resolution.
- The app needs internet; every screen must show loading, error and retry states.
- Because repositories are interfaces, a cached/offline implementation can be
  added later without touching screens.

## Rejected
- **Drift/Isar + custom sync:** far more code for little benefit right now.
- **Firebase Firestore:** no real SQL, weaker for the statistics queries we need.
