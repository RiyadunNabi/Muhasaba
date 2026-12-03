import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/features/tags/domain/tag_tree.dart';
import 'package:life_tracker/shared/domain/tag.dart';

void main() {
  // Study › Coding › Algorithms ; Prayer › Asr ; Eating
  const study = Tag(id: 'study', name: 'Study', color: '#3B82F6');
  const coding = Tag(id: 'coding', name: 'Coding', parentId: 'study');
  const algo = Tag(
    id: 'algo',
    name: 'Algorithms',
    parentId: 'coding',
    color: '#8B5CF6',
  );
  const prayer = Tag(id: 'prayer', name: 'Prayer');
  const asr = Tag(id: 'asr', name: 'Asr', parentId: 'prayer');
  const eating = Tag(id: 'eating', name: 'eating');

  final tree = TagTree([algo, asr, study, coding, prayer, eating]);

  group('buildForest', () {
    test('roots are sorted case-insensitively and children nested', () {
      final forest = tree.buildForest();
      expect(forest.map((n) => n.tag.id), ['eating', 'prayer', 'study']);

      final studyNode = forest.last;
      expect(studyNode.depth, 0);
      expect(studyNode.children.single.tag.id, 'coding');
      expect(studyNode.children.single.depth, 1);
      expect(studyNode.children.single.children.single.tag.id, 'algo');
      expect(studyNode.children.single.children.single.depth, 2);
    });

    test('orphans (parent missing) become roots', () {
      final t = TagTree([coding, algo]);
      expect(t.buildForest().map((n) => n.tag.id), ['coding']);
    });

    test('survives corrupt cyclic data without looping forever', () {
      final t = TagTree(const [
        Tag(id: 'a', name: 'A', parentId: 'b'),
        Tag(id: 'b', name: 'B', parentId: 'a'),
      ]);
      expect(t.buildForest(), isEmpty);
      expect(t.pathTo('a').length, 2);
    });
  });

  test('flatten is depth-first', () {
    expect(tree.flatten().map((n) => n.tag.id), [
      'eating',
      'prayer',
      'asr',
      'study',
      'coding',
      'algo',
    ]);
  });

  test('descendantIdsOf returns the whole subtree', () {
    expect(tree.descendantIdsOf('study'), {'coding', 'algo'});
    expect(tree.descendantIdsOf('algo'), isEmpty);
  });

  test('pathTo and rootOf', () {
    expect(tree.pathTo('algo').map((t) => t.name), [
      'Study',
      'Coding',
      'Algorithms',
    ]);
    expect(tree.rootOf('asr')?.id, 'prayer');
    expect(tree.pathTo('missing'), isEmpty);
  });

  test('effectiveColor inherits from nearest ancestor', () {
    expect(tree.effectiveColor('coding'), '#3B82F6');
    expect(tree.effectiveColor('algo'), '#8B5CF6');
    expect(tree.effectiveColor('asr'), isNull);
  });

  test(
    'effectiveIcon resolves mosque for all Prayer tags and inherits otherwise',
    () {
      final iconTree = TagTree(const [
        Tag(id: 'study', name: 'Study', icon: 'school'),
        Tag(id: 'math', name: 'Math', parentId: 'study'),
        Tag(id: 'prayer', name: 'Prayer'),
        Tag(id: 'fajr', name: 'Fajr', parentId: 'prayer'),
        Tag(id: 'dhuhr', name: 'Dhuhr', parentId: 'prayer', icon: 'label'),
      ]);
      expect(iconTree.effectiveIcon('study'), 'school');
      expect(iconTree.effectiveIcon('math'), 'school');
      expect(iconTree.effectiveIcon('prayer'), 'mosque');
      expect(iconTree.effectiveIcon('fajr'), 'mosque');
      expect(iconTree.effectiveIcon('dhuhr'), 'mosque');
    },
  );

  test('canMoveUnder prevents cycles', () {
    expect(tree.canMoveUnder('study', null), isTrue);
    expect(tree.canMoveUnder('study', 'study'), isFalse);
    expect(tree.canMoveUnder('study', 'algo'), isFalse);
    expect(tree.canMoveUnder('algo', 'prayer'), isTrue);
  });
}
