import 'package:hive_flutter/hive_flutter.dart';

/// Central Hive initialiser and box accessor.
/// All boxes store JSON-encoded strings — no type adapters needed.
class HiveService {
  static const String tasksBox = 'tasks_box';
  static const String projectsBox = 'projects_box';
  static const String timesheetsBox = 'timesheets_box';

  static bool _initialized = false;

  /// Must be called once in main() before runApp.
  static Future<void> init() async {
    if (_initialized) return;
    await Hive.initFlutter();
    await Hive.openBox<String>(tasksBox);
    await Hive.openBox<String>(projectsBox);
    await Hive.openBox<String>(timesheetsBox);
    _initialized = true;
  }

  static Box<String> get tasks => Hive.box<String>(tasksBox);
  static Box<String> get projects => Hive.box<String>(projectsBox);
  static Box<String> get timesheets => Hive.box<String>(timesheetsBox);

  /// Clear all cached data (call on logout / account switch).
  static Future<void> clearAll() async {
    if (!_initialized) return;
    await Hive.box<String>(tasksBox).clear();
    await Hive.box<String>(projectsBox).clear();
    await Hive.box<String>(timesheetsBox).clear();
  }
}
