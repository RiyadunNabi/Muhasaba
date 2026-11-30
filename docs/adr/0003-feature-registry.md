# 0003: Feature registry (Open/Closed app shell)

- **Status:** Accepted
- **Date:** 2026-11-29

## Context
Features (budget, more day views, ...) will keep being added and sometimes
removed. The app shell should not need edits each time.

## Decision
- `core/feature/app_feature.dart` defines `AppFeature`: `id`, `routes`, optional
  `navItem` (bottom navigation tab) and optional `settingsEntry`.
- `app/feature_registry.dart` holds the list of features. It is the **only** file
  that imports every feature.
- The registry is injected into Riverpod through `appFeaturesProvider`
  (declared in `core/`, overridden in `bootstrap.dart`). The router builds the
  bottom navigation from features that have a `navItem`; the Settings screen
  lists every feature's `settingsEntry`. Neither imports any feature.
- Dependency rules are enforced by `test/architecture/dependency_rules_test.dart`.

## Consequences
- Add a feature = new folder + one line in the registry (+ migration).
- Remove a feature = delete the folder + its registry line.

## Rejected
- **Hard-coded routes and tabs in the shell:** every feature change touches the shell.
