# Muhasaba — Project Specification (v1.2)

> **Status:** Current (reflects implemented codebase as of commit `78800af`)  
> **App Name:** Muhasaba (`life_tracker` / Android ID `com.riyad.lifetracker`, `v1.0.0+1`)  
> **Architecture Decisions:** Recorded in [`docs/adr/`](../adr/)  
> **Database Schema:** Versioned in [`supabase/migrations/`](../../supabase/migrations/)

---

## 1. Vision & Scope

**Muhasaba** is a personal, cloud-backed Android life-tracker app built with Flutter and Supabase. Users plan each day as timed or anytime cards, track daily schedules via an hourly timeline or a 24-hour braided visual clock, schedule and track the 5 daily prayers with astronomical waqt windows, quit bad habits with live abstinence timers and milestone tracking, and inspect time/completion analytics across custom hierarchical tags.

### Core Goals
- **Fully customizable in-app:** Tags, nested sub-tags, templates, recurring daily cards, prayer schedules, and habits are all user data—no code changes required.
- **Online-first cloud truth:** Supabase PostgreSQL (with strict Row Level Security) is the single source of truth for all user data; no local SQLite database or sync engine. Lightweight device preferences (`ThemeMode`, one-time default-tag seed flag, and recurring auto-template flags) use `SharedPreferences`.
- **Modular, pluggable architecture:** Feature-first clean architecture with an Open/Closed `AppFeature` registry and pluggable `DayView` / `PrayerTimeProvider` interfaces.

### Out of Scope (Current Version)
- Social/sharing features, iOS/Web releases, push notifications/reminders, and offline write queueing.

---

## 2. Tech Stack

| Layer | Technology | Version / Notes |
|---|---|---|
| Framework | Flutter & Dart | Dart SDK `^3.14.0`, `material_ui: ^1.1.0` |
| State Management | Riverpod | `flutter_riverpod: ^3.5.0` (`Notifier` / `AsyncNotifier`) |
| Navigation | GoRouter | `go_router: ^18.1.4` (`StatefulShellRoute.indexedStack`) |
| Backend & Auth | Supabase | `supabase_flutter: ^2.18.3` (PostgreSQL `muhasaba` schema + RLS) |
| Sign-In | Native Google Sign-In | `google_sign_in: ^7.2.0` + Supabase ID-token exchange (ADR-0005) |
| Charts | fl_chart | `fl_chart: ^1.3.2` (Stats breakdowns & habit streak history) |
| Location | Geolocator | `geolocator: ^14.1.2` (GPS auto prayer calculation) |
| Local UI Prefs | SharedPreferences | `shared_preferences: ^2.5.6` (Theme, seed marker, auto-templates) |
| Formatting | intl | `intl: ^0.20.3` |

---

## 3. Navigation & Visual Design System

### Bottom Navigation Shell (5 Tabs)
Registered declaratively in [`lib/app/feature_registry.dart`](../../lib/app/feature_registry.dart):

| Order | Tab | Route | Feature Class | Purpose |
|---|---|---|---|---|
| 1 | **Daily** | `/today` | `DailyTrackerFeature` | Hourly timeline (default) + Card List toggle |
| 2 | **Clock** | `/clock` | `DailyClockFeature` | Dedicated full-size 24h braided visual clock |
| 3 | **Prayer** | `/prayer` | `PrayerFeature` | Waqt windows, manual perform-time scheduler, heatmap & streaks |
| 4 | **Habits** | `/habits` | `HabitsFeature` | Quit-bad-habit cards, live timers, milestones & relapse history |
| 5 | **Stats** | `/stats` | `StatsFeature` | Daily / Weekly / Monthly completion & tag time analytics |

### Secondary & Top-Level Routes
- `/login` — Google Sign-In screen (`AuthFeature`)
- `/tags` — Tags & sub-tags manager (`TagsFeature`, launched from Daily & Clock AppBars)
- `/settings` — Settings hub (`Appearance` theme toggle + dynamic feature entries)
- `/settings/account` — User profile, timezone, preferred day view, sign out
- `/settings/templates` — Reusable & auto-recurring card templates manager
- `/settings/prayer` — Manual / Auto prayer calculation settings
- `/habits/:habitId` — Habit detail, stats summary, streak history chart & relapse log

### Theme (`AppTheme`)
- Material 3 with **System / Light / Dark** switcher persisted locally (`ThemeModeNotifier`).
- **Dark palette:** Obsidian-slate scaffold (`#0B0F17`), elevated slate cards (`#141B28`), emerald primary (`#2DD4A0`), warm amber secondary (`#F5B041`), coral-rose tertiary (`#F44E66`).
- **Light palette:** Clean alabaster scaffold (`#F4F6FA`), crisp white cards, emerald primary (`#059669`), amber secondary (`#D97706`), rose tertiary (`#E11D48`).

---

## 4. Features

### 4.1 Daily Tracker (`/today`)
- **Top Hero Dashboard Card:** Displays the selected weekday, date (tap to open date picker), relative badge (`Today`, `Yesterday`, `Tomorrow`, `Xd ago`), live local clock (`h:mm:ss AM/PM`), day-stepping buttons (`<` / `>` / `Today`), and an integrated daily completion progress bar (`done / total`, skipped count, `%`).
- **Card Model (`DayCard`):** `title`, optional `startTime` and `endTime`, `tagId` (defaults to `Untagged` if none selected), optional `templateId`, `status` (`pending | done | skipped`), optional `note` (supports structured `Waqt: <start> – <end>` line + extra user notes), and `completedAt`.
- **Overnight Card Support:** Cards where `endTime < startTime` (e.g. `11:30 PM – 5:00 AM (+1d)`) are supported natively in forms, duration calculations, timeline rendering, and the 24h clock.
- **Pluggable Day Views (`DayView`):**
  1. **Hourly Timeline (`timeline`, default):**
     - Compact 24-hour vertical grid (`48 px/hour`, `12:00 AM` through `11:00 PM`, ~10–11 hours visible per screen) with crisp hour lines and subtle half-hour guides.
     - Cards position proportionally at exact start time, pack colliding/overlapping cards cleanly into side-by-side columns, and preserve `Waqt:` windows on compact prayer cards.
     - Live current-time indicator line when viewing Today.
     - Tap any empty hour slot to create a card pre-filled for that hour; swipe right to toggle Done, swipe left to toggle Skipped.
     - Collapsible **Anytime** tray pinned above the grid for untimed cards; compact inline quick-action banner on empty days (`Copy previous plan`, `Add from templates`).
  2. **Card List (`cards_list`, 1-tap toggle in Daily AppBar):**
     - Chronological card list with proportional diagonal-hatched free-time gap blocks between timed cards (tap any gap to schedule into it), swipe Done/Skip gestures, and an `Anytime` section.
- **Planning Tools:**
  - **Copy previous plan:** Pick any earlier date (quick chips + date picker) and copy the entire day or individually checked cards to the selected date.
  - **Card Templates (`/settings/templates`):** Create/edit/delete reusable templates, save any card as a template, bulk-add via "Add from templates", and toggle **Auto-add daily** per template so recurring cards expand automatically once per morning on Today (`AutoTemplatesStore`).
  - **Collapsible Tag Picker:** Shows top-level tags collapsed by default with expand toggles for nested sub-tags, plus an `Untagged` option.

### 4.2 24-Hour Visual Clock (`/clock`)
- Dedicated bottom-navigation tab (`ClockScreen`) synchronized with `selectedDateProvider` and `dailyCardsControllerProvider`.
- **Braided Double-Ring Geometry (`Clock24hGeometry`):**
  - **Outer ring:** Daytime (`6:00 AM – 6:00 PM`).
  - **Inner ring:** Nighttime (`6:00 PM – 6:00 AM`).
  - Smooth cosine over/under crossover at 6 o'clock (evening `5:12 PM – 6:48 PM` bridges cleanly over morning `5:00 AM – 7:00 AM`).
  - Edge-to-edge dial sizing (up to `440 px`, responsively capped to viewport height in landscape).
- **Radial Hour Spokes & Labels (`Clock24hPainter`):**
  - 12 radial spokes extending from the center hub to the outer rim, translucent hour hairlines across bands, and compact `12, 1–11` numerals tucked inside the inner circle.
- **Solid Card Ribbons & Adaptive Titles:**
  - Each scheduled card spans its exact duration in one continuous solid color (tag color, or deterministic palette color for untagged cards); overnight cards wrap seamlessly across midnight without a seam.
  - **Long/medium blocks:** Upright curved text along the arc centerline (auto-flipped right-side-up on the bottom half, auto-contrasted dark/white ink, Unicode-rune-safe ellipsis truncation).
  - **Short/narrow blocks (e.g. 15–30 min prayer cards):** Automatically rotate **radially across the band thickness** with adaptive font scaling so `Fajr`, `Dhuhr`, `Asr`, `Maghrib`, and `Isha` titles remain visible and legible.
- **Interactive Inspection:**
  - Tap any colored block on either ring (polar hit-testing) to open a contextual action banner (Done/Pending, Edit, Skip, Duplicate, Save as template, Delete).
  - Tap any empty spot on the ring to schedule a 1-hour slot at that time.
  - Live current-time indicator dot on Today; no redundant "Scheduled blocks" list beneath the dial.

### 4.3 Tags & Sub-tags (`/tags`)
- Arbitrary-depth hierarchical tags backed by a self-referencing `parent_id` with a PostgreSQL recursive cycle-prevention trigger.
- Custom hex color, icon picker (all Prayer tags use the `mosque` icon), collapse/expand sub-tag rows, and soft archiving (`is_archived`).
- **Auto-seeded Starter Tags (`DefaultTagsCatalog` & `DefaultTagsSeeder`):** Automatically seeds 12 everyday tags once per signed-in user via `SharedPreferences`:
  - `Study` (`Coding`, `Reading`, `Classes`), `Sleeping`, `Power Nap`, `Eating` (`Breakfast`, `Lunch`, `Dinner`), `Prayer` (`Fajr`, `Dhuhr`, `Asr`, `Maghrib`, `Isha`), `Exercise`, `Work`, `Quran`, `Family`, `Break`, `Commute`, `Personal Care`.
  - Missing starter presets can also be added individually or in one tap from the Tags screen.
- **Untagged System Tag:** Creating a card without picking a tag resolves automatically to a hidden system `Untagged` tag so `cards.tag_id` remains referentially sound.

### 4.4 Prayer Tracker (`/prayer`, `/settings/prayer`)
- **`PrayerTimeProvider` Interface:**
  - `ManualPrayerTimeProvider` — user-configured start times + default duration.
  - `AutoPrayerTimeProvider` + pure-Dart astronomical `PrayerTimeCalculator`:
    - **8 Calculation Methods:** Karachi (South Asia / Bangladesh), Muslim World League, ISNA, Umm al-Qura (Makkah), Egyptian General Authority, MUIS (Singapore / Malaysia), Dubai, Diyanet (Turkey).
    - **Asr Madhab:** Hanafi (`2×` shadow) and Shafi'i / Maliki / Hanbali (`1×` shadow), stored as `<method>:<madhab>` in `prayer_settings.calc_method`.
    - **Location Input:** One-tap GPS via `geolocator`, 11 built-in city presets (`Dhaka`, `Chattogram`, `Sylhet`, `Rajshahi`, `Khulna`, `Makkah`, `Madinah`, `Dubai`, `Kuala Lumpur`, `London`, `New York`), or manual latitude/longitude.
- **Waqt Windows & Manual Performing-Time Scheduler:**
  - Displays full **start → end waqt window** for every prayer plus **Sunrise** (`Fajr → Sunrise`, `Dhuhr → Asr`, `Asr → Maghrib`, `Maghrib → Isha`, `Isha → Fajr`).
  - Users manually select the exact time/duration they plan to perform each prayer inside its waqt window; generated Daily cards store both the chosen performing time (`start_time`/`end_time`) and a `Waqt: <start> – <end>` badge in `note`.
- **Prayer Statistics (zero duplicate tables):**
  - Computed directly from `cards` linked to the `Prayer` tag subtree: today's 5/5 completion status, monthly calendar heatmap (full / partial / missed), current streak, longest streak, missed count, and per-prayer completion rates.

### 4.5 Habit Tracker (`/habits`, `/habits/:habitId`)
- Tracks bad habits the user commits to quit (`"I commit to quit:"` header, coral `#F44E66` infinity icon and accent).
- **Live Abstinence Timer:** Computed client-side from `current_start_at` and ticks every second (`Xd Xh Xm Xs`).
- **Milestone Progress Bar (`HabitMilestone`):** Automatically targets the next milestone on the ladder (`1, 3, 7, 14, 30, 50, 90, 120, 180, 365, 500, 730, 1000` days, then yearly) with a segmented coral progress bar and percentage readout.
- **Relapse Logging & Detail Analytics:** Logging a relapse saves the finished streak permanently in `habit_streaks` (with optional note) and resets `current_start_at`. Detail view shows current streak, best streak, average streak, relapse count, and an `fl_chart` streak history chart. Supports archiving/unarchiving.

### 4.6 General Statistics (`/stats`)
- Segmented **Daily / Weekly / Monthly** period selector with previous/next stepping and tap-to-reset Today.
- Toggle between **All scheduled** vs **Completed only** time.
- Card completion rate summary (`done`, `pending`, `skipped`) and tag time distribution with interactive expandable sub-tag breakdowns (`fl_chart`).

### 4.7 Authentication & Multi-User Isolation (`/login`, `/settings/account`)
- Native Google Sign-In exchanging ID token + nonce with Supabase Auth (ADR-0005).
- Eager profile bootstrap (`ensureProfile`) on entering the authenticated shell.
- Full multi-user isolation enforced at the PostgreSQL layer via RLS policies and composite `(id, user_id)` foreign keys.

---

## 5. Data Model & Storage

### 5.1 Cloud Database (`muhasaba` Schema in Supabase PostgreSQL)
Defined in [`supabase/migrations/20261129000000_init_muhasaba_schema.sql`](../../supabase/migrations/20261129000000_init_muhasaba_schema.sql).

| Table | Key Columns | Constraints & Triggers |
|---|---|---|
| `muhasaba.profiles` | `id (pk = auth.users.id)`, `display_name`, `timezone`, `preferred_day_view` (`timeline` / `cards_list`), `created_at`, `updated_at` | RLS `id = auth.uid()`; `set_updated_at` trigger |
| `muhasaba.tags` | `id`, `user_id`, `parent_id` (nullable self-FK), `name` (1–60), `color` (`#RRGGBB`), `icon`, `is_archived` | `UNIQUE (id, user_id)`, composite parent FK, `tags_prevent_cycle` recursive trigger |
| `muhasaba.card_templates` | `id`, `user_id`, `tag_id`, `title` (1–120), `default_start`, `default_end` | `UNIQUE (id, user_id)`, composite tag FK |
| `muhasaba.cards` | `id`, `user_id`, `tag_id`, `template_id`, `card_date`, `title` (1–120), `start_time`, `end_time`, `status` (`pending\|done\|skipped`), `note`, `completed_at` | Index `(user_id, card_date)`, composite tag/template FKs, `cards_sync_completed_at` trigger |
| `muhasaba.prayer_settings` | `user_id (pk)`, `mode` (`manual\|auto`), `fajr_time`..`isha_time`, `default_duration_min` (1–240), `latitude`, `longitude`, `calc_method` (`<method>:<madhab>`) | Lat `[-90, 90]`, Lng `[-180, 180]` |
| `muhasaba.habits` | `id`, `user_id`, `name` (1–80), `current_start_at`, `is_archived` | `UNIQUE (id, user_id)`, index `(user_id)` |
| `muhasaba.habit_streaks` | `id`, `habit_id`, `user_id`, `started_at`, `ended_at`, `note` | `ended_at >= started_at`, composite habit FK (`on delete cascade`) |

All 7 tables enable RLS (`authenticated` role only; `anon` has zero access) and auto-maintain `updated_at`.

### 5.2 Device-Local Preferences (`SharedPreferences`)
No domain records are stored locally—only 3 lightweight per-device/per-user preference stores (each behind an interface with an in-memory test double):
1. `ThemeModeStore` — selected `ThemeMode` (`system | light | dark`).
2. `DefaultTagSeedStore` — tracks whether starter default tags have already been auto-seeded for a `userId`.
3. `AutoTemplatesStore` — stores which `card_templates.id` are enabled for daily auto-add and which template IDs have already been expanded for today's `YYYY-MM-DD` date.

---

## 6. Architecture & Folder Structure

Feature-first Clean Architecture (`data/` → `domain/` ← `presentation/`):

```text
lib/
├── main.dart
├── bootstrap.dart
├── app/
│   ├── app.dart
│   ├── app_config.dart             # AppConfig.appName ('Muhasaba')
│   ├── feature_registry.dart       # Single file importing all AppFeatures
│   ├── router/                     # app_router.dart, app_shell.dart, settings_screen.dart
│   └── theme/                      # app_theme.dart, theme_mode_provider.dart
├── core/                           # Never imports features/ or app/
│   ├── constants/                  # env_config.dart, route_paths.dart
│   ├── errors/                     # failure.dart, error_mapper.dart
│   ├── extensions/                 # color_extensions.dart
│   ├── feature/                    # app_feature.dart (AppFeature plugin contract)
│   ├── network/                    # auth_session.dart, supabase_provider.dart
│   └── utils/                      # app_provider_observer.dart
├── shared/                         # Cross-feature entities & widgets only
│   ├── data/                       # cards_revision_provider, default_tags_seeder, tag_catalog_provider
│   ├── domain/                     # day_card.dart, tag.dart, tag_tree.dart, default_tags.dart
│   └── widgets/                    # async_state_view, collapsible_tag_picker, settings_action_button, tag_icons
└── features/
    ├── auth/                       # Google Sign-In, profile bootstrap, account settings
    ├── daily_tracker/              # DailyTrackerFeature + DailyClockFeature
    │   ├── data/                   # Supabase repos, DTOs, AutoTemplatesStore
    │   ├── domain/                 # Repositories, CardTemplate, use cases
    │   └── presentation/
    │       ├── day_views/
    │       │   ├── day_view.dart
    │       │   ├── timeline_view/  # timeline_day_view.dart (default hourly panel)
    │       │   ├── list_view/      # list_day_view.dart (card list + time gaps)
    │       │   └── clock_view/     # clock_24h_geometry, clock_24h_painter, clock_24h_day_view
    │       ├── providers/
    │       ├── screens/            # daily_tracker_screen, clock_screen, templates_screen
    │       └── widgets/            # card_form_sheet, copy_previous_plan_sheet, templates_sheets
    ├── tags/                       # Hierarchical tag CRUD & quick-add defaults
    ├── prayer/                     # Manual + Auto astronomical provider, waqt scheduler, stats
    ├── habits/                     # Abstinence timer, milestones, relapse history
    └── stats/                      # Daily/Weekly/Monthly tag & completion analytics
```

### Enforced Dependency Rules
Verified automatically in [`test/architecture/dependency_rules_test.dart`](../../test/architecture/dependency_rules_test.dart):
1. `core/` and `shared/` never import `features/` or `app/`.
2. Features never import other features or `app/`.
3. Only `app/feature_registry.dart` imports feature entry points.
4. `domain/` never imports `data/`, `presentation/`, Flutter UI, Riverpod, or Supabase.

### Architecture Decision Records
- [`0001-online-only-supabase.md`](../adr/0001-online-only-supabase.md) — Online-only with Supabase as single source of truth
- [`0002-shared-project-schema-per-app.md`](../adr/0002-shared-project-schema-per-app.md) — Shared Supabase project, isolated `muhasaba` schema
- [`0003-feature-registry.md`](../adr/0003-feature-registry.md) — Open/Closed `AppFeature` registry
- [`0004-card-most-specific-tag.md`](../adr/0004-card-most-specific-tag.md) — Cards store only their most specific tag ID
- [`0005-native-google-sign-in.md`](../adr/0005-native-google-sign-in.md) — Native Google Sign-In + Supabase ID-token login

---

## 7. Quality, Testing & Release Build

### Automated Verification
- **Formatting:** `dart format --output=none --set-exit-if-changed lib test`
- **Static Analysis:** `dart analyze --fatal-infos` (0 warnings / 0 infos)
- **Test Suite:** **106 passing unit, architecture, and widget tests** across 21 test files covering every feature, DTO, use case, router flow, prayer calculator, 24h clock geometry/painter, hourly timeline layout, and dependency rules.
- **CI:** GitHub Actions workflow in [`.github/workflows/ci.yml`](../../.github/workflows/ci.yml).

### Build & Secrets Policy
- Secrets (`env.json`, `android/key.properties`, `*.jks`) are git-ignored and never committed.
- Signed release split-ABI Android APK build:
  ```bash
  flutter build apk --release --split-per-abi --dart-define-from-file=env.json
  ```
- Device install/update (ARM64):
  ```bash
  adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
  ```

---

## 8. Potential Next Extensions

Designed to plug in cleanly without rewriting existing modules:
1. **Reminders & Adhan / Card Notifications:** Local scheduled notifications before prayer waqt starts or upcoming timed cards.
2. **Daily Budget / Expense Module:** New `lib/features/budget/` folder + additive Supabase migration + 1 line in `featureRegistry`.
3. **Home-Screen Widgets:** Android glance widget showing next prayer waqt / current card / daily progress.
4. **Data Export / Backup:** JSON or CSV export of cards, prayer history, and habit streaks.
5. **Cross-Platform Targets:** Web or iOS builds using the same Supabase backend and Riverpod state layer.
