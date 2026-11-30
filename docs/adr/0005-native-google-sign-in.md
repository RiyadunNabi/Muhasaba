# 0005: Native Google Sign-In + Supabase ID-token login

- **Status:** Accepted
- **Date:** 2026-11-29

## Context
Login is Google-only. Supabase supports either a browser OAuth redirect or a
native flow where the app obtains a Google ID token and exchanges it with
`auth.signInWithIdToken`.

## Decision
Use the native flow (`google_sign_in` + `signInWithIdToken`). It shows the
Android account picker instead of a browser tab. Client IDs are passed with
`--dart-define` (`GOOGLE_WEB_CLIENT_ID`), never committed.

All of this is behind the `AuthRepository` interface, so switching to the
browser OAuth flow later only means a new implementation.

## Consequences
- Requires two OAuth clients in Google Cloud: a **Web** client (its ID and secret
  go into Supabase → Auth → Google, and its ID is the `serverClientId`) and an
  **Android** client (package `com.riyad.lifetracker` + SHA-1 of the signing key).

## Rejected
- **Browser OAuth redirect:** simpler setup, but worse UX and needs deep links.
