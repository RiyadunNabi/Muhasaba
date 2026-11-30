import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Lightweight revision counter bumped whenever any feature mutates
/// `muhasaba.cards` (e.g. ticking a card in `daily_tracker` or generating
/// today's prayer cards in `prayer`).
///
/// Features watch this provider so `daily_tracker`, `prayer` and `stats` stay
/// fresh across tabs without importing each other.
class CardsRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final cardsRevisionProvider = NotifierProvider<CardsRevisionNotifier, int>(
  CardsRevisionNotifier.new,
);
