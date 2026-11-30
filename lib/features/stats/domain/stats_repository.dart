import 'package:life_tracker/shared/domain/day_card.dart';

/// Read-only card query contract for general statistics.
abstract interface class StatsRepository {
  Future<List<DayCard>> fetchCardsInRange({
    required DateTime startDate,
    required DateTime endDate,
  });
}
