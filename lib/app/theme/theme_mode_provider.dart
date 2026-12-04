import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists the user's chosen [ThemeMode] (`system`, `light`, or `dark`).
abstract interface class ThemeModeStore {
  Future<ThemeMode?> read();
  Future<void> write(ThemeMode mode);
}

class SharedPrefsThemeModeStore implements ThemeModeStore {
  const SharedPrefsThemeModeStore();

  static const _key = 'muhasaba_theme_mode_v1';

  @override
  Future<ThemeMode?> read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      return switch (raw) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        'system' => ThemeMode.system,
        _ => null,
      };
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(ThemeMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, mode.name);
    } catch (_) {
      // Theme already updated in memory; ignore storage write issues.
    }
  }
}

/// In-memory [ThemeModeStore] for unit and widget tests.
class InMemoryThemeModeStore implements ThemeModeStore {
  InMemoryThemeModeStore([this._mode]);

  ThemeMode? _mode;

  @override
  Future<ThemeMode?> read() async => _mode;

  @override
  Future<void> write(ThemeMode mode) async {
    _mode = mode;
  }
}

final themeModeStoreProvider = Provider<ThemeModeStore>(
  (ref) => const SharedPrefsThemeModeStore(),
);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final store = ref.watch(themeModeStoreProvider);
    unawaited(
      Future<void>(() async {
        final saved = await store.read();
        if (ref.mounted && saved != null) {
          state = saved;
        }
      }),
    );
    return ThemeMode.system;
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    await ref.read(themeModeStoreProvider).write(mode);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);
