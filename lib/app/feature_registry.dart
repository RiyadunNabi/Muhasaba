import 'package:life_tracker/app/app_config.dart';
import 'package:life_tracker/core/feature/app_feature.dart';
import 'package:life_tracker/features/auth/auth_feature.dart';
import 'package:life_tracker/features/daily_tracker/daily_tracker_feature.dart';
import 'package:life_tracker/features/habits/habits_feature.dart';
import 'package:life_tracker/features/prayer/prayer_feature.dart';
import 'package:life_tracker/features/stats/stats_feature.dart';
import 'package:life_tracker/features/tags/tags_feature.dart';

/// Single place that imports and wires every feature into the app
/// (see docs/adr/0003-feature-registry.md).
///
/// To add a feature: create `lib/features/<name>/` and add it here.
/// To remove a feature: delete its folder and remove its line here.
const List<AppFeature> featureRegistry = [
  AuthFeature(appName: AppConfig.appName, appTagline: AppConfig.appTagline),
  DailyTrackerFeature(),
  DailyClockFeature(),
  TagsFeature(),
  PrayerFeature(),
  HabitsFeature(),
  StatsFeature(),
];
