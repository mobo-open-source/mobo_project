import 'package:hive_flutter/hive_flutter.dart';

/// Central Hive initialiser and box accessor.
/// All boxes store JSON-encoded strings — no type adapters needed.
class HiveService {
  /// Name of the box caching tasks.
  static const String tasksBox = 'tasks_box';
  /// Name of the box caching projects.
  static const String projectsBox = 'projects_box';
  /// Name of the box caching timesheet entries.
  static const String timesheetsBox = 'timesheets_box';

  static bool _initialized = false;

  /// Initialises Hive and opens the task, project and timesheet boxes.
  ///
  /// Must be called once in main() before runApp. Safe to call again; later
  /// calls return immediately.
  static Future<void> init() async {
    if (_initialized) return;
    await Hive.initFlutter();
    await Hive.openBox<String>(tasksBox);
    await Hive.openBox<String>(projectsBox);
    await Hive.openBox<String>(timesheetsBox);
    _initialized = true;
  }

  /// The box of cached tasks. Throws if [init] has not completed.
  static Box<String> get tasks => Hive.box<String>(tasksBox);
  /// The box of cached projects. Throws if [init] has not completed.
  static Box<String> get projects => Hive.box<String>(projectsBox);
  /// The box of cached timesheet entries. Throws if [init] has not completed.
  static Box<String> get timesheets => Hive.box<String>(timesheetsBox);

  /// Clear all cached data (call on logout / account switch).
  static Future<void> clearAll() async {
    if (!_initialized) return;
    await Hive.box<String>(tasksBox).clear();
    await Hive.box<String>(projectsBox).clear();
    await Hive.box<String>(timesheetsBox).clear();
  }
}
