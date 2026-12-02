import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists whether the starter set of frequently used default tags has
/// already been auto-seeded for a given user so any tag the user later deletes
/// stays deleted instead of respawning.
abstract interface class DefaultTagSeedStore {
  Future<bool> hasSeeded(String userId);
  Future<void> markSeeded(String userId);
}

/// Device-local [DefaultTagSeedStore] backed by [SharedPreferences].
class SharedPrefsDefaultTagSeedStore implements DefaultTagSeedStore {
  const SharedPrefsDefaultTagSeedStore();

  static String _keyFor(String userId) =>
      'muhasaba_default_tags_seeded_v1_$userId';

  @override
  Future<bool> hasSeeded(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyFor(userId)) ?? false;
  }

  @override
  Future<void> markSeeded(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyFor(userId), true);
  }
}

/// In-memory [DefaultTagSeedStore] for unit and widget tests.
class InMemoryDefaultTagSeedStore implements DefaultTagSeedStore {
  InMemoryDefaultTagSeedStore({Set<String>? seededUserIds})
    : _seeded = {...?seededUserIds};

  final Set<String> _seeded;

  @override
  Future<bool> hasSeeded(String userId) async => _seeded.contains(userId);

  @override
  Future<void> markSeeded(String userId) async {
    _seeded.add(userId);
  }
}

/// Active [DefaultTagSeedStore]. Override in tests with
/// [InMemoryDefaultTagSeedStore].
final defaultTagSeedStoreProvider = Provider<DefaultTagSeedStore>(
  (ref) => const SharedPrefsDefaultTagSeedStore(),
);

/// Coordinates one-time auto-seeding per user across concurrent tag loaders
/// (e.g. `tagCatalogProvider` on Today and `tagsControllerProvider` on Tags)
/// so defaults are never inserted twice in a race.
abstract final class DefaultTagsSeedCoordinator {
  static final Map<String, Future<bool>> _inFlight = {};

  /// Runs [seed] at most once for [userId] (according to [store]).
  ///
  /// Returns `true` if seeding ran during this call (or an in-flight seed just
  /// finished), signaling the caller to refresh its tag list.
  static Future<bool> runOncePerUser({
    required String userId,
    required DefaultTagSeedStore store,
    required Future<void> Function() seed,
  }) {
    final active = _inFlight[userId];
    if (active != null) return active;

    final future = _execute(userId: userId, store: store, seed: seed);
    _inFlight[userId] = future;
    return future.whenComplete(() {
      if (identical(_inFlight[userId], future)) {
        _inFlight.remove(userId);
      }
    });
  }

  static Future<bool> _execute({
    required String userId,
    required DefaultTagSeedStore store,
    required Future<void> Function() seed,
  }) async {
    if (await store.hasSeeded(userId)) return false;
    await seed();
    await store.markSeeded(userId);
    return true;
  }
}
