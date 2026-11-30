# Muhasaba: Life Tracker App Project Spec (v0.8 Draft)

> Source of truth for product scope. Implementation decisions that refine this
> spec are recorded in [`docs/adr/`](../adr/).

## 1. Vision
A personal, online-only Android app to plan each day as a set of custom cards, tick them off, and see statistics over time. All data lives in an online database; the app reads and writes to it directly, with no local database. Built to grow: new features will be added later without rewrites.

## 2. Goals and Non-Goals
**Goals**
- Fully user-customizable (cards, tags, sub-tags, habits) from inside the app, with no code changes needed.
- Online-only: the cloud database is the single source of truth, with no local database and no sync logic.
- Clean, scalable, professional architecture.

**Non-Goals (for v1)**
- Social features (sharing, friends), iOS release, web dashboard, reminders and notifications.

## 3. Tech Stack
| Layer | Choice | Why |
|---|---|---|
| App | Flutter (Dart) | One codebase, great for Android, strong ecosystem |
| State management | Riverpod | Testable, scalable |
| Backend | Supabase (PostgreSQL, Auth, Row Level Security) | Real SQL, free tier, built-in auth |
| Auth | Supabase Auth with Google Sign-In | Multi-user ready, no password handling |
| Realtime | Supabase Realtime (optional) | Live updates across devices |
| Navigation | go_router | Standard |
| Charts | fl_chart | Stats views |

## 4. Features

### 4.1 Daily Tracker (core)
- Each day has a list of **cards**.
- A card has: title, start time, end time, tag, optional sub-tag, optional note, status (pending/done/skipped).
- Workflow: the night before, create next day's cards. During the day, tick them off.
- Quick tools: duplicate card, copy yesterday's plan, reusable **card templates** (e.g. Breakfast 7:00 to 7:30) with an "Add from templates" button. Auto-adding templates to every day can come later.
- The day view is **pluggable**: several view modes show the same cards, and the user switches between them.
  - **v1:** List/timeline sorted by time.
  - **Future:** Spiral clock (a mosquito-coil style spiral where time runs along the coil and each card is a colored arc by its tag), circular 24h clock, Kanban, etc.
  - The chosen view is saved as a user setting (`profiles.preferred_day_view`).
  - Adding a new view must not touch card data or backend logic, only a new widget.

### 4.2 Tags and Sub-tags (fully customizable)
- User creates, edits, archives and colors tags (e.g. Eating, Study, Prayer).
- Sub-tags are nested under a tag (Study → Coding → Algorithms; Prayer → Asr).
- Arbitrary depth is supported by a self-referencing table.

### 4.3 Prayer Tracker
- Prayer cards appear in the Daily Tracker like any other card, using the Prayer tag and sub-tags Fajr, Dhuhr, Asr, Maghrib and Isha.
- **Prayer times are a manual setting for now** (the user sets the time for each prayer). A "Generate today's prayer cards" button creates the 5 cards from these settings.
- **Extensible to auto times**: the app reads times through a `PrayerTimeProvider` interface. `ManualPrayerTimeProvider` is used now; an `AutoPrayerTimeProvider` (location and calculation method) can be added later without changing the rest of the app.
- A separate **Prayer section** shows statistics, computed from existing cards (no duplicate data):
  - Did I complete all 5 prayers today?
  - Calendar heatmap (full, partial, missed)
  - Current streak, longest streak, missed count, per-prayer completion rate

### 4.4 Habit Tracker (quit bad habits)
- Create a habit to abstain from (e.g. Scrolling Facebook) with a start date and time.
- Live timer shows days, hours, minutes and seconds since the start.
- **Relapse**: resets the timer, but the finished streak is saved permanently.
- Stats: current streak, best streak, average streak, relapse count, streak history chart.

### 4.5 Statistics (general)
- Time spent per tag and sub-tag (daily, weekly, monthly).
- Completion rate of cards.

### 4.6 Authentication and Multi-user
- Login with Google (Supabase Auth). Each user has their own private data.
- Isolation is enforced in the database with Row Level Security, not only in the app.

## 5. Data Model
The implemented schema is [`supabase/migrations/`](../../supabase/migrations/).

```
Table profiles {
  id uuid [pk]  // = auth.users.id
  display_name text
  timezone text
  preferred_day_view text [default: 'list']  // list | spiral_clock | ...
  created_at timestamptz
}

Table tags {
  id uuid [pk]
  user_id uuid [ref: > profiles.id]
  parent_id uuid [ref: > tags.id, null]  // null = top-level tag
  name text [not null]
  color text
  icon text
  is_archived boolean [default: false]
  updated_at timestamptz
}

Table card_templates {
  id uuid [pk]
  user_id uuid [ref: > profiles.id]
  tag_id uuid [ref: > tags.id]
  title text [not null]
  default_start time
  default_end time
  updated_at timestamptz
}

Table cards {
  id uuid [pk]
  user_id uuid [ref: > profiles.id]
  tag_id uuid [ref: > tags.id]
  template_id uuid [ref: > card_templates.id, null]
  card_date date [not null]
  title text [not null]
  start_time time
  end_time time
  status text [default: 'pending']  // pending | done | skipped
  note text
  completed_at timestamptz
  updated_at timestamptz
}

Table prayer_settings {
  user_id uuid [pk, ref: - profiles.id]
  mode text [default: 'manual']  // manual | auto (future)
  fajr_time time
  dhuhr_time time
  asr_time time
  maghrib_time time
  isha_time time
  default_duration_min int [default: 20]
  latitude numeric [null]  // used only when mode = auto
  longitude numeric [null]
  calc_method text [null]
  updated_at timestamptz
}

Table habits {
  id uuid [pk]
  user_id uuid [ref: > profiles.id]
  name text [not null]
  current_start_at timestamptz [not null]
  is_archived boolean [default: false]
  updated_at timestamptz
}

Table habit_streaks {
  id uuid [pk]
  habit_id uuid [ref: > habits.id]
  user_id uuid [ref: > profiles.id]
  started_at timestamptz [not null]
  ended_at timestamptz [not null]  // set on relapse
  note text
  updated_at timestamptz
}
```

Notes:
- `user_id` columns reference `auth.users(id)` directly, so one login works across all apps in the shared project. The app creates the user's `profiles` row on first login. Composite foreign keys `(id, user_id)` stop a row from pointing at another user's data.
- All Muhasaba tables live in their own `muhasaba` schema (not `public`), inside a shared Supabase project that can host other apps in their own schemas. The `muhasaba` schema must be added to the project's exposed schemas, and the Flutter client is configured to use it.
- Prayer stats are queries over `cards` filtered by the Prayer tag, so there is no separate prayer table.
- Every table has `updated_at` for auditing. Deletes are normal deletes; use `is_archived` where history matters.
- Row Level Security on every table: `user_id = auth.uid()`.

## 6. Data Access Strategy (online-only)
1. The Supabase client is created once in `core/network/` and exposed as a Riverpod provider. The app talks to Supabase through repositories (one per feature).
2. Riverpod providers hold data in memory while the app is open; nothing is persisted on the device except the login session.
3. Every screen handles loading, error and retry states.
4. Optional: Supabase Realtime so changes on one device appear on another.
5. The habit timer needs no extra data. It is computed on the device from `current_start_at`, so it keeps ticking smoothly.

## 7. Architecture and Folder Structure
Feature-first, with clean architecture layers inside each feature. Every feature has the same shape (`data/`, `domain/`, `presentation/`), but folders are created only when needed.

```
lib/
├── main.dart                   # calls bootstrap(), then runs the app
├── bootstrap.dart              # async init (Supabase.initialize, provider observers)
├── app/
│   ├── app.dart
│   ├── app_config.dart         # app name and app-wide constants
│   ├── feature_registry.dart   # list of all AppFeature (only place that imports every feature)
│   ├── router/
│   └── theme/
├── core/                       # must never import features/
│   ├── constants/
│   ├── errors/
│   ├── extensions/
│   ├── feature/                # AppFeature interface
│   ├── network/                # Supabase client provider, connectivity
│   └── utils/
├── shared/
│   ├── domain/                 # cross-feature entities only: Tag, DayCard (no logic)
│   └── widgets/
└── features/
    ├── auth/
    ├── daily_tracker/
    │   ├── data/
    │   ├── domain/
    │   └── presentation/
    │       ├── day_views/      # one folder per view mode
    │       ├── providers/
    │       ├── screens/
    │       └── widgets/
    ├── tags/
    ├── prayer/
    ├── habits/
    └── stats/
```

**Dependency rules** (enforced by `test/architecture/dependency_rules_test.dart`)
- `core/` and `shared/` never import `features/`.
- A feature never imports another feature's internals; cross-feature entities live in `shared/domain/`.
- Only `app/feature_registry.dart` may import every feature.
- `domain/` never imports `data/` or Flutter UI code.

## 8. Non-Functional Requirements
- **Online-only**: needs internet; show clear loading, error and retry states when offline.
- **Scalability**: new features are added as new folders under `features/`.
- **Quality**: lint rules enforced, unit tests for use cases, CI on every push.
- **Security**: RLS on every table, secrets never committed (use `.env` or `--dart-define`).
- **Performance**: day view loads in under 1 s on a normal connection.

## 9. Milestones
1. **M0**: Repo setup, Supabase project, auth, CI, folder skeleton
2. **M1**: Tags and sub-tags CRUD (connected to Supabase)
3. **M2**: Daily tracker (cards, templates, tick, day view)
4. **M3**: Loading, error and retry states (no-internet handling)
5. **M4**: Prayer stats
6. **M5**: Habit tracker (timer, relapse, history)
7. **M6**: General stats and polish

## 10. Decisions and Future Extensions
**Decided**
- Backend project: one shared Supabase project (e.g. `riyad-apps-hub`, Mumbai region), one schema per app
- App name: **Muhasaba** (working name; may change, see section 11)
- Login: Google only
- Prayer times: manual setting for now
- No reminders or notifications in v1
- Overnight cards (crossing midnight): not handled in v1
- Templates: manual "Add from templates" button in v1

**Kept extensible for later**
- Auto prayer times via `PrayerTimeProvider`
- Auto-adding templates to each day
- Daily budget tracking (income and expenses per day), to be added as a new feature module
- More day views (spiral clock, circular clock). The spiral's lap length (12h or 24h) will be decided when it is built.

## 11. Design Principles for Change
Everything in this spec is allowed to change, so the design must make change cheap.

1. **Rename in one place.** The display name lives in `AppConfig.appName` and the Android app label resource. The internal code name and package ID stay neutral (`life_tracker`, `com.riyad.lifetracker`), because the package ID is the one thing that is painful to change after publishing.
2. **User-facing things are data, not code.** Tags, sub-tags, templates, habits and prayer times are database rows, so changing them never needs a code change.
3. **Depend on interfaces, not implementations.** Repositories, `PrayerTimeProvider` and `DayView` are all interfaces, so an implementation can be swapped without touching its users.
4. **Add a feature = add a folder.** A new feature lives in its own folder under `features/` and is registered in one place.
   - Each feature implements an `AppFeature` interface (id, routes, navigation item, optional settings page). The `AppFeature` interface lives in `core/feature/`; the `featureRegistry` list lives in `app/feature_registry.dart`. The app shell loops over that list.
   - Example: Budget tracking later = new `features/budget/` folder + new migration + one registry line. Nothing else changes.
5. **Remove a feature = delete its folder** and its one registration line.
6. **Database changes only through versioned migrations** in `supabase/migrations/`. Prefer additive changes.
7. **Record decisions** as short notes in `docs/adr/`.
8. **Safety net:** unit tests for use cases and CI on every push.
