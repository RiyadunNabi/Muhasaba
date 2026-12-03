import 'package:life_tracker/shared/domain/day_card.dart';

/// Data needed to create a new [DayCard].
class CardDraft {
  const CardDraft({
    required this.tagId,
    required this.cardDate,
    required this.title,
    this.templateId,
    this.startTime,
    this.endTime,
    this.status = CardStatus.pending,
    this.note,
  });

  final String tagId;
  final String? templateId;
  final DateTime cardDate;
  final String title;
  final ClockTime? startTime;
  final ClockTime? endTime;
  final CardStatus status;
  final String? note;
}

/// Contract for reading and writing daily cards (`muhasaba.cards`).
abstract interface class DailyCardRepository {
  /// Fetches all cards scheduled on [date] (year/month/day only).
  Future<List<DayCard>> fetchCardsForDate(DateTime date);

  Future<DayCard> createCard(CardDraft draft);

  /// Inserts several cards in one network round-trip (used by copy-yesterday
  /// and add-from-templates).
  Future<List<DayCard>> createCards(List<CardDraft> drafts);

  Future<DayCard> updateCard(DayCard card);

  Future<DayCard> updateStatus(String id, CardStatus status);

  Future<void> deleteCard(String id);

  /// Finds (or creates if missing) the user's neutral top-level `Untagged` tag
  /// so users can save cards without picking a tag.
  Future<String> ensureUntaggedTagId();
}
