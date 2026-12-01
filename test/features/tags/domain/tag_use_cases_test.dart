import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/core/errors/failure.dart';
import 'package:life_tracker/features/tags/domain/tag_repository.dart';
import 'package:life_tracker/features/tags/domain/tag_use_cases.dart';
import 'package:life_tracker/shared/domain/default_tags.dart';
import 'package:life_tracker/shared/domain/tag.dart';

import '../../../helpers/fake_tag_repository.dart';

void main() {
  late FakeTagRepository repo;

  const study = Tag(id: 'study', name: 'Study');
  const coding = Tag(id: 'coding', name: 'Coding', parentId: 'study');
  const algo = Tag(id: 'algo', name: 'Algorithms', parentId: 'coding');
  const old = Tag(id: 'old', name: 'Old', isArchived: true);

  setUp(() => repo = FakeTagRepository([study, coding, algo, old]));

  group('CreateTag', () {
    test('trims and collapses whitespace, uppercases color', () async {
      final tag = await CreateTag(repo)(
        const TagDraft(name: '  Deep   Work ', color: '#aabbcc'),
        existing: repo.tags,
      );
      expect(tag.name, 'Deep Work');
      expect(tag.color, '#AABBCC');
      expect(repo.tags, contains(tag));
    });

    test('rejects empty and too-long names', () {
      final create = CreateTag(repo);
      expect(
        () => create(const TagDraft(name: '   '), existing: repo.tags),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        () => create(TagDraft(name: 'x' * 61), existing: repo.tags),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('rejects bad color', () {
      expect(
        () => CreateTag(repo)(
          const TagDraft(name: 'A', color: 'red'),
          existing: repo.tags,
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('rejects duplicate sibling name (case-insensitive)', () {
      expect(
        () => CreateTag(repo)(
          const TagDraft(name: 'coding', parentId: 'study'),
          existing: repo.tags,
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('same name allowed under a different parent', () async {
      final tag = await CreateTag(repo)(
        const TagDraft(name: 'Coding'),
        existing: repo.tags,
      );
      expect(tag.parentId, isNull);
    });

    test('rejects missing or archived parent', () {
      final create = CreateTag(repo);
      expect(
        () => create(
          const TagDraft(name: 'A', parentId: 'nope'),
          existing: repo.tags,
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        () => create(
          const TagDraft(name: 'A', parentId: 'old'),
          existing: repo.tags,
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('UpdateTag', () {
    test('renames a tag', () async {
      final updated = await UpdateTag(repo)(
        coding.copyWith(name: ' Programming '),
        existing: repo.tags,
      );
      expect(updated.name, 'Programming');
    });

    test('rejects moving a tag under its own descendant', () {
      expect(
        () => UpdateTag(repo)(
          study.copyWith(parentId: () => 'algo'),
          existing: repo.tags,
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('allows moving to top level', () async {
      final updated = await UpdateTag(repo)(
        algo.copyWith(parentId: () => null),
        existing: repo.tags,
      );
      expect(updated.parentId, isNull);
    });
  });

  group('SetTagArchived', () {
    test('archiving archives the whole subtree', () async {
      await SetTagArchived(repo)('study', archived: true, existing: repo.tags);
      final archived = repo.tags.where((t) => t.isArchived).map((t) => t.id);
      expect(archived, containsAll(['study', 'coding', 'algo']));
    });

    test('restoring restores ancestors but not siblings/children', () async {
      await SetTagArchived(repo)('study', archived: true, existing: repo.tags);
      await SetTagArchived(repo)(
        'coding',
        archived: false,
        existing: repo.tags,
      );
      Tag byId(String id) => repo.tags.firstWhere((t) => t.id == id);
      expect(byId('study').isArchived, isFalse);
      expect(byId('coding').isArchived, isFalse);
      expect(byId('algo').isArchived, isTrue);
    });
  });

  group('DeleteTag', () {
    test('deletes tag and its subtree', () async {
      await DeleteTag(repo)('study');
      expect(repo.tags.map((t) => t.id), ['old']);
    });

    test('surfaces ConflictFailure when tag is in use', () {
      repo.referencedIds.add('coding');
      expect(() => DeleteTag(repo)('coding'), throwsA(isA<ConflictFailure>()));
    });
  });

  group('DefaultTagsCatalog & AddDefaultTagPresets', () {
    test('missingFrom excludes existing top-level tags case-insensitively', () {
      final missing = DefaultTagsCatalog.missingFrom(const [
        Tag(id: '1', name: 'study'),
        Tag(id: '2', name: 'Eating', isArchived: true),
      ]);
      final names = missing.map((p) => p.name).toList();
      expect(names, isNot(contains('Study')));
      expect(names, isNot(contains('Eating')));
      expect(names, containsAll(['Sleeping', 'Power Nap', 'Prayer']));
    });

    test('AddDefaultTagPresets creates roots with sub-tags idempotently', () async {
      final created = await AddDefaultTagPresets(repo)(
        DefaultTagsCatalog.presets,
        existing: repo.tags,
      );

      // Study already existed in repo, so it must be skipped while Sleeping,
      // Power Nap, Eating (+3 sub-tags), Prayer (+5 sub-tags), etc. are added.
      final createdNames = created.map((t) => t.name).toList();
      expect(createdNames, isNot(contains('Study')));
      expect(
        createdNames,
        containsAll([
          'Sleeping',
          'Power Nap',
          'Eating',
          'Breakfast',
          'Lunch',
          'Dinner',
          'Prayer',
          'Fajr',
        ]),
      );

      // Re-running with the updated repo creates 0 duplicates.
      final secondRun = await AddDefaultTagPresets(repo)(
        DefaultTagsCatalog.presets,
        existing: repo.tags,
      );
      expect(secondRun, isEmpty);
    });
  });
}
