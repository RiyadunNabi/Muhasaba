# Muhasaba (life_tracker)

A personal, online-only Android app to plan each day as cards, tick them off and
see statistics. Flutter + Riverpod + go_router on the client, Supabase
(PostgreSQL, Auth, RLS) as the only data store.

- Product spec: [`docs/architecture/spec.md`](docs/architecture/spec.md)
- Decisions: [`docs/adr/`](docs/adr/)
- Database: [`supabase/migrations/`](supabase/migrations/)

## Status

| Milestone | State |
|---|---|
| M0: repo, skeleton, auth, CI, DB schema | ✅ |
| M1: tags and sub-tags CRUD | ✅ |
| M2: daily tracker (cards, templates, tick, list view) | ✅ |
| M3: loading, error & retry states (offline handling) | ✅ |
| M4: prayer tracker (manual schedule, card generator, stats & heatmap) | ✅ |
| M5: habit tracker (live timer, relapse history & chart) | ✅ |
| M6: general statistics (daily/weekly/monthly tag & sub-tag rollups) | ✅ |

## 1. Supabase setup (shared project, `muhasaba` schema)

1. Create (or reuse) the shared project, e.g. `riyad-apps-hub` in Mumbai.
2. **SQL editor** → run [`supabase/migrations/20261129000000_init_muhasaba_schema.sql`](supabase/migrations/20261129000000_init_muhasaba_schema.sql).
3. **Project Settings → Data API → Exposed schemas** → add `muhasaba` and save.
   (Without this the app gets `PGRST106` / "schema must be one of …".)
4. **Project Settings → API**: copy the Project URL and the `anon` / publishable key.
5. Optional, after your first login: run [`supabase/seed.sql`](supabase/seed.sql)
   for a starter tag tree (Eating, Study › Coding › Algorithms, Prayer › Fajr…Isha).

## 2. Google Sign-In setup

In [Google Cloud Console](https://console.cloud.google.com/) → APIs & Services → Credentials:

1. Configure the OAuth consent screen (External, add yourself as a test user).
2. Create an OAuth client of type **Web application**. Copy its *Client ID* and *Client secret*.
3. Create an OAuth client of type **Android**:
   - Package name: `com.riyad.lifetracker`
   - SHA-1: `keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android`
     (or `cd android && ./gradlew signingReport`). Add the release key's SHA-1 later too.
4. Supabase → **Authentication → Sign In / Providers → Google**: enable, paste the
   **Web** client ID and secret. Leave *Skip nonce checks* off.

## 3. Run the app

Secrets are passed with `--dart-define`, never committed.

```bash
cp env.example.json env.json      # env.json is git-ignored
# fill in SUPABASE_URL, SUPABASE_ANON_KEY, GOOGLE_WEB_CLIENT_ID

flutter pub get
flutter run --dart-define-from-file=env.json
```

## Development

```bash
flutter analyze            # lints (strict)
flutter test               # unit, widget and architecture tests
dart format lib test
```

CI ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)) runs format check,
analyze and tests on every push.

## Architecture in one minute

```
lib/
  main.dart, bootstrap.dart     entry point + async init
  app/                          shell: router, theme, config, feature_registry.dart
  core/                         framework-level code (never imports features)
    feature/app_feature.dart    the AppFeature interface every feature implements
    network/                    Supabase client + auth session providers
    errors/                     Failure types + error mapping
  shared/                       cross-feature entities (Tag) and widgets
  features/<name>/              data/ domain/ presentation/ per feature
```

- **Add a feature:** create `lib/features/<name>/`, implement `AppFeature`, add one
  line to [`lib/app/feature_registry.dart`](lib/app/feature_registry.dart), add a migration.
- **Remove a feature:** delete its folder and its registry line.
- **Rename the app:** `AppConfig.appName` in [`lib/app/app_config.dart`](lib/app/app_config.dart)
  and `app_name` in `android/app/src/main/res/values/strings.xml`.
- Dependency rules are enforced by [`test/architecture/dependency_rules_test.dart`](test/architecture/dependency_rules_test.dart).
