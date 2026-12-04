import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists which [CardTemplate] IDs should be automatically added to Today
/// each morning, plus which template IDs have already been applied for each
/// calendar date so deleted cards never respawn on the same day.
abstract interface class AutoTemplatesStore {
  Future<Set<String>> getAutoTemplateIds(String userId);

  Future<Set<String>> setAutoTemplate(
    String userId,
    String templateId, {
    required bool enabled,
  });

  Future<void> removeTemplate(String userId, String templateId);

  Future<Set<String>> getAppliedForDate(String userId, String sqlDate);

  Future<void> markAppliedForDate(
    String userId,
    String sqlDate,
    Iterable<String> templateIds,
  );
}

class SharedPrefsAutoTemplatesStore implements AutoTemplatesStore {
  const SharedPrefsAutoTemplatesStore();

  static String _autoKey(String userId) => 'muhasaba_auto_templates_v1_$userId';

  static String _appliedKey(String userId, String sqlDate) =>
      'muhasaba_auto_templates_applied_v1_${userId}_$sqlDate';

  @override
  Future<Set<String>> getAutoTemplateIds(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_autoKey(userId)) ?? const <String>[])
          .toSet();
    } catch (_) {
      return const {};
    }
  }

  @override
  Future<Set<String>> setAutoTemplate(
    String userId,
    String templateId, {
    required bool enabled,
  }) async {
    final current = (await getAutoTemplateIds(userId)).toSet();
    if (enabled) {
      current.add(templateId);
    } else {
      current.remove(templateId);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_autoKey(userId), current.toList());
    } catch (_) {
      // Ignore transient local storage failures.
    }
    return current;
  }

  @override
  Future<void> removeTemplate(String userId, String templateId) async {
    await setAutoTemplate(userId, templateId, enabled: false);
  }

  @override
  Future<Set<String>> getAppliedForDate(String userId, String sqlDate) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_appliedKey(userId, sqlDate)) ??
              const <String>[])
          .toSet();
    } catch (_) {
      return const {};
    }
  }

  @override
  Future<void> markAppliedForDate(
    String userId,
    String sqlDate,
    Iterable<String> templateIds,
  ) async {
    final ids = templateIds.toSet();
    if (ids.isEmpty) return;
    final current = (await getAppliedForDate(userId, sqlDate)).toSet()
      ..addAll(ids);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_appliedKey(userId, sqlDate), current.toList());
    } catch (_) {
      // Ignore transient local storage failures.
    }
  }
}

/// In-memory [AutoTemplatesStore] for unit and widget tests.
class InMemoryAutoTemplatesStore implements AutoTemplatesStore {
  InMemoryAutoTemplatesStore({Set<String>? initialAutoIds, String userId = ''})
    : _autoByUser = {
        if (initialAutoIds != null && initialAutoIds.isNotEmpty)
          userId: {...initialAutoIds},
      };

  final Map<String, Set<String>> _autoByUser;
  final Map<String, Set<String>> _appliedByKey = {};

  @override
  Future<Set<String>> getAutoTemplateIds(String userId) async =>
      Set.unmodifiable(_autoByUser[userId] ?? const <String>{});

  @override
  Future<Set<String>> setAutoTemplate(
    String userId,
    String templateId, {
    required bool enabled,
  }) async {
    final set = _autoByUser.putIfAbsent(userId, () => <String>{});
    if (enabled) {
      set.add(templateId);
    } else {
      set.remove(templateId);
    }
    return Set.unmodifiable(set);
  }

  @override
  Future<void> removeTemplate(String userId, String templateId) async {
    _autoByUser[userId]?.remove(templateId);
  }

  @override
  Future<Set<String>> getAppliedForDate(String userId, String sqlDate) async =>
      Set.unmodifiable(_appliedByKey['${userId}_$sqlDate'] ?? const <String>{});

  @override
  Future<void> markAppliedForDate(
    String userId,
    String sqlDate,
    Iterable<String> templateIds,
  ) async {
    _appliedByKey
        .putIfAbsent('${userId}_$sqlDate', () => <String>{})
        .addAll(templateIds);
  }
}

final autoTemplatesStoreProvider = Provider<AutoTemplatesStore>(
  (ref) => const SharedPrefsAutoTemplatesStore(),
);
