import 'package:life_tracker/core/errors/failure.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template_repository.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_card_repository.dart';
import 'package:life_tracker/shared/domain/day_card.dart';

/// Strips time-of-day components to produce a pure calendar date.
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Formats a calendar date as ISO `YYYY-MM-DD` for Postgres `date` columns.
String formatSqlDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Sorts cards chronologically for timeline/list display:
/// timed cards first (by start time, then end time, then title), untimed cards
/// afterwards sorted by title.
List<DayCard> sortCardsChronologically(Iterable<DayCard> cards) {
  final sorted = cards.toList();
  sorted.sort((a, b) {
    final aStart = a.startTime;
    final bStart = b.startTime;
    if (aStart != null && bStart != null) {
      final cmp = aStart.compareTo(bStart);
      if (cmp != 0) return cmp;
    } else if (aStart != null) {
      return -1;
    } else if (bStart != null) {
      return 1;
    }

    final aEnd = a.endTime;
    final bEnd = b.endTime;
    if (aEnd != null && bEnd != null) {
      final cmp = aEnd.compareTo(bEnd);
      if (cmp != 0) return cmp;
    } else if (aEnd != null) {
      return -1;
    } else if (bEnd != null) {
      return 1;
    }

    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  });
  return sorted;
}

/// Shared validation rules for cards and card templates.
abstract final class CardRules {
  static const maxTitleLength = 120;

  static String validateTitle(String raw) {
    final title = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (title.isEmpty) {
      throw const ValidationFailure('Title cannot be empty.');
    }
    if (title.length > maxTitleLength) {
      throw const ValidationFailure(
        'Title must be at most $maxTitleLength characters.',
      );
    }
    return title;
  }

  static void validateTagId(String tagId) {
    if (tagId.trim().isEmpty) {
      throw const ValidationFailure('Please choose a tag.');
    }
  }

  /// Validates a card or template time range.
  ///
  /// Both same-day ranges (`end >= start`) and overnight ranges crossing
  /// midnight (`end < start`, e.g. Sleeping `11:30 PM – 5:00 AM`) are valid.
  static void validateTimeRange(ClockTime? start, ClockTime? end) {
    // Overnight ranges are supported; any pair of valid ClockTime values is
    // permitted.
  }

  static String? normalizeNote(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

class CreateCard {
  const CreateCard(this._repo);
  final DailyCardRepository _repo;

  Future<DayCard> call(CardDraft draft) {
    final title = CardRules.validateTitle(draft.title);
    CardRules.validateTagId(draft.tagId);
    CardRules.validateTimeRange(draft.startTime, draft.endTime);

    return _repo.createCard(
      CardDraft(
        tagId: draft.tagId,
        templateId: draft.templateId,
        cardDate: dateOnly(draft.cardDate),
        title: title,
        startTime: draft.startTime,
        endTime: draft.endTime,
        status: draft.status,
        note: CardRules.normalizeNote(draft.note),
      ),
    );
  }
}

class UpdateCard {
  const UpdateCard(this._repo);
  final DailyCardRepository _repo;

  Future<DayCard> call(DayCard card) {
    final title = CardRules.validateTitle(card.title);
    CardRules.validateTagId(card.tagId);
    CardRules.validateTimeRange(card.startTime, card.endTime);

    return _repo.updateCard(
      card.copyWith(
        cardDate: dateOnly(card.cardDate),
        title: title,
        note: () => CardRules.normalizeNote(card.note),
      ),
    );
  }
}

/// Duplicates [card] on the same day with `status = pending`.
class DuplicateCard {
  const DuplicateCard(this._repo);
  final DailyCardRepository _repo;

  Future<DayCard> call(DayCard card) {
    return _repo.createCard(
      CardDraft(
        tagId: card.tagId,
        templateId: card.templateId,
        cardDate: dateOnly(card.cardDate),
        title: card.title,
        startTime: card.startTime,
        endTime: card.endTime,
        note: card.note,
      ),
    );
  }
}

/// Copies the chosen [sourceCards] onto [targetDate] with fresh `pending`
/// status.
class CopyCardsToDate {
  const CopyCardsToDate(this._repo);
  final DailyCardRepository _repo;

  Future<List<DayCard>> call(
    List<DayCard> sourceCards, {
    required DateTime targetDate,
  }) async {
    if (sourceCards.isEmpty) return const [];
    final target = dateOnly(targetDate);
    final drafts = [
      for (final card in sortCardsChronologically(sourceCards))
        CardDraft(
          tagId: card.tagId,
          templateId: card.templateId,
          cardDate: target,
          title: card.title,
          startTime: card.startTime,
          endTime: card.endTime,
          note: card.note,
        ),
    ];
    return _repo.createCards(drafts);
  }
}

/// Copies all cards from the previous day onto [targetDate] with fresh
/// `pending` status. Returns the created cards (empty if yesterday had none).
class CopyPreviousDayPlan {
  const CopyPreviousDayPlan(this._repo);
  final DailyCardRepository _repo;

  Future<List<DayCard>> call(DateTime targetDate) async {
    final target = dateOnly(targetDate);
    final previous = DateTime(target.year, target.month, target.day - 1);
    final yesterdayCards = await _repo.fetchCardsForDate(previous);
    return CopyCardsToDate(_repo)(yesterdayCards, targetDate: target);
  }
}

/// Instantiates the selected [templates] as `pending` cards on [targetDate].
class AddCardsFromTemplates {
  const AddCardsFromTemplates(this._repo);
  final DailyCardRepository _repo;

  Future<List<DayCard>> call(
    List<CardTemplate> templates, {
    required DateTime targetDate,
  }) async {
    if (templates.isEmpty) return const [];
    final target = dateOnly(targetDate);
    final drafts = [
      for (final t in templates)
        CardDraft(
          tagId: t.tagId,
          templateId: t.id,
          cardDate: target,
          title: t.title,
          startTime: t.defaultStart,
          endTime: t.defaultEnd,
        ),
    ];
    return _repo.createCards(drafts);
  }
}

class CreateCardTemplate {
  const CreateCardTemplate(this._repo);
  final CardTemplateRepository _repo;

  Future<CardTemplate> call(CardTemplateDraft draft) {
    final title = CardRules.validateTitle(draft.title);
    CardRules.validateTagId(draft.tagId);
    CardRules.validateTimeRange(draft.defaultStart, draft.defaultEnd);

    return _repo.createTemplate(
      CardTemplateDraft(
        tagId: draft.tagId,
        title: title,
        defaultStart: draft.defaultStart,
        defaultEnd: draft.defaultEnd,
      ),
    );
  }
}

class UpdateCardTemplate {
  const UpdateCardTemplate(this._repo);
  final CardTemplateRepository _repo;

  Future<CardTemplate> call(CardTemplate template) {
    final title = CardRules.validateTitle(template.title);
    CardRules.validateTagId(template.tagId);
    CardRules.validateTimeRange(template.defaultStart, template.defaultEnd);

    return _repo.updateTemplate(template.copyWith(title: title));
  }
}
