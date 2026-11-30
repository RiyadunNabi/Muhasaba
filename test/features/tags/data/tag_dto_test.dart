import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/features/tags/data/tag_dto.dart';
import 'package:life_tracker/features/tags/domain/tag_repository.dart';
import 'package:life_tracker/shared/domain/tag.dart';

void main() {
  test('TagDto.fromMap parses full row', () {
    final tag = TagDto.fromMap({
      'id': 't-1',
      'parent_id': 't-0',
      'name': 'Algorithms',
      'color': '#8B5CF6',
      'icon': 'code',
      'is_archived': true,
      'updated_at': '2026-11-29T12:00:00Z',
    });

    expect(tag.id, 't-1');
    expect(tag.parentId, 't-0');
    expect(tag.name, 'Algorithms');
    expect(tag.color, '#8B5CF6');
    expect(tag.icon, 'code');
    expect(tag.isArchived, isTrue);
    expect(tag.updatedAt, DateTime.utc(2026, 11, 29, 12));
  });

  test('TagDto.toInsertMap and toUpdateMap serialize expected columns', () {
    const draft = TagDraft(name: 'Study', color: '#3B82F6', icon: 'school');
    expect(TagDto.toInsertMap(draft), {
      'name': 'Study',
      'parent_id': null,
      'color': '#3B82F6',
      'icon': 'school',
    });

    const tag = Tag(
      id: 't-1',
      name: 'Study',
      parentId: 't-root',
      color: '#3B82F6',
      icon: 'school',
      isArchived: true,
    );
    expect(TagDto.toUpdateMap(tag), {
      'name': 'Study',
      'parent_id': 't-root',
      'color': '#3B82F6',
      'icon': 'school',
      'is_archived': true,
    });
  });
}
