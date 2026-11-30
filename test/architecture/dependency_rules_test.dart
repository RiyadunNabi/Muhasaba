// Enforces the dependency rules from docs/architecture/spec.md §7.
//
// Runs as a normal unit test, so CI fails if a rule is broken.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _import = RegExp(
  r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
  multiLine: true,
);

/// Returns every `package:life_tracker/...` or relative import of [file],
/// normalized to a path relative to `lib/`.
List<String> _importsOf(File file) {
  final libDir = Directory('lib').absolute.path;
  final source = file.readAsStringSync();
  final result = <String>[];
  for (final m in _import.allMatches(source)) {
    final uri = m.group(1)!;
    if (uri.startsWith('package:life_tracker/')) {
      result.add(uri.substring('package:life_tracker/'.length));
    } else if (!uri.contains(':')) {
      final resolved = File('${file.parent.absolute.path}/$uri').absolute.uri
          .normalizePath()
          .toFilePath();
      if (resolved.startsWith(libDir)) {
        result.add(resolved.substring(libDir.length + 1));
      }
    } else {
      result.add(uri); // package:flutter/..., dart:..., etc.
    }
  }
  return result;
}

Iterable<File> _dartFiles(String dir) =>
    Directory(dir)
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));

String _rel(File f) =>
    f.absolute.path.substring(Directory('lib').absolute.path.length + 1);

String? _featureOf(String libPath) {
  final parts = libPath.split('/');
  return parts.length > 1 && parts.first == 'features' ? parts[1] : null;
}

void main() {
  test('core/ and shared/ never import features/ or app/', () {
    final violations = <String>[];
    for (final dir in ['lib/core', 'lib/shared']) {
      if (!Directory(dir).existsSync()) continue;
      for (final f in _dartFiles(dir)) {
        for (final i in _importsOf(f)) {
          if (i.startsWith('features/') || i.startsWith('app/')) {
            violations.add('${_rel(f)} → $i');
          }
        }
      }
    }
    expect(violations, isEmpty);
  });

  test('features never import other features or app/', () {
    final violations = <String>[];
    for (final f in _dartFiles('lib/features')) {
      final own = _featureOf(_rel(f));
      for (final i in _importsOf(f)) {
        final other = _featureOf(i);
        if ((other != null && other != own) || i.startsWith('app/')) {
          violations.add('${_rel(f)} → $i');
        }
      }
    }
    expect(violations, isEmpty);
  });

  test('only app/feature_registry.dart imports feature entry points', () {
    final violations = <String>[];
    final outside = [
      ..._dartFiles('lib/app'),
      File('lib/main.dart'),
      File('lib/bootstrap.dart'),
    ].where((f) => f.existsSync());
    for (final f in outside) {
      if (_rel(f) == 'app/feature_registry.dart') continue;
      for (final i in _importsOf(f)) {
        if (i.startsWith('features/')) violations.add('${_rel(f)} → $i');
      }
    }
    expect(violations, isEmpty);
  });

  test('domain/ never imports data/, presentation/, Flutter or Supabase', () {
    final violations = <String>[];
    for (final f in _dartFiles('lib')) {
      final path = _rel(f);
      if (!path.contains('/domain/')) continue;
      for (final i in _importsOf(f)) {
        if (i.contains('/data/') ||
            i.contains('/presentation/') ||
            i.startsWith('package:flutter/') ||
            i.startsWith('package:material_ui/') ||
            i.startsWith('package:cupertino_ui/') ||
            i.startsWith('package:flutter_riverpod/') ||
            i.startsWith('package:supabase')) {
          violations.add('$path → $i');
        }
      }
    }
    expect(violations, isEmpty);
  });
}
