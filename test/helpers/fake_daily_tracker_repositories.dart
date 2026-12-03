import 'package:life_tracker/core/errors/failure.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template_repository.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_card_repository.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_tracker_use_cases.dart';
import 'package:life_tracker/shared/domain/day_card.dart';

/// In-memory [DailyCardRepository] for unit and widget tests.
class FakeDailyCardRepository implements DailyCardRepository {
  FakeDailyCardRepository([List<DayCard> initial = const []])
    : cards = [...initial];

  final List<DayCard> cards;
  int _nextId = 1;
  Failure? failWith;

  void _maybeFail() {
    if (failWith != null) throw failWith!;
  }

  @override
  Future<List<DayCard>> fetchCardsForDate(DateTime date) async {
    _maybeFail();
    final target = dateOnly(date);
    return sortCardsChronologically(
      cards.where((c) => dateOnly(c.cardDate) == target),
    );
  }

  @override
  Future<DayCard> createCard(CardDraft draft) async {
    _maybeFail();
    final card = DayCard(
      id: 'card-${_nextId++}',
      tagId: draft.tagId,
      templateId: draft.templateId,
      cardDate: dateOnly(draft.cardDate),
      title: draft.title,
      startTime: draft.startTime,
      endTime: draft.endTime,
      status: draft.status,
      note: draft.note,
      completedAt: draft.status == CardStatus.done ? DateTime.now() : null,
    );
    cards.add(card);
    return card;
  }

  @override
  Future<List<DayCard>> createCards(List<CardDraft> drafts) async {
    _maybeFail();
    final out = <DayCard>[];
    for (final d in drafts) {
      out.add(await createCard(d));
    }
    return out;
  }

  @override
  Future<DayCard> updateCard(DayCard card) async {
    _maybeFail();
    final i = cards.indexWhere((c) => c.id == card.id);
    if (i < 0) throw const ServerFailure('card not found');
    final saved = card.copyWith(
      completedAt: () => card.status == CardStatus.done
          ? (card.completedAt ?? DateTime.now())
          : null,
    );
    cards[i] = saved;
    return saved;
  }

  @override
  Future<DayCard> updateStatus(String id, CardStatus status) async {
    _maybeFail();
    final i = cards.indexWhere((c) => c.id == id);
    if (i < 0) throw const ServerFailure('card not found');
    final saved = cards[i].copyWith(
      status: status,
      completedAt: () => status == CardStatus.done ? DateTime.now() : null,
    );
    cards[i] = saved;
    return saved;
  }

  @override
  Future<void> deleteCard(String id) async {
    _maybeFail();
    cards.removeWhere((c) => c.id == id);
  }

  @override
  Future<String> ensureUntaggedTagId() async {
    _maybeFail();
    return 'untagged';
  }
}

/// In-memory [CardTemplateRepository] for unit and widget tests.
class FakeCardTemplateRepository implements CardTemplateRepository {
  FakeCardTemplateRepository([List<CardTemplate> initial = const []])
    : templates = [...initial];

  final List<CardTemplate> templates;
  int _nextId = 1;
  Failure? failWith;

  void _maybeFail() {
    if (failWith != null) throw failWith!;
  }

  @override
  Future<List<CardTemplate>> fetchTemplates() async {
    _maybeFail();
    return List.unmodifiable(templates);
  }

  @override
  Future<CardTemplate> createTemplate(CardTemplateDraft draft) async {
    _maybeFail();
    final t = CardTemplate(
      id: 'tpl-${_nextId++}',
      tagId: draft.tagId,
      title: draft.title,
      defaultStart: draft.defaultStart,
      defaultEnd: draft.defaultEnd,
    );
    templates.add(t);
    return t;
  }

  @override
  Future<CardTemplate> updateTemplate(CardTemplate template) async {
    _maybeFail();
    final i = templates.indexWhere((t) => t.id == template.id);
    if (i < 0) throw const ServerFailure('template not found');
    templates[i] = template;
    return template;
  }

  @override
  Future<void> deleteTemplate(String id) async {
    _maybeFail();
    templates.removeWhere((t) => t.id == id);
  }
}
