import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobo_project/core/services/odoo_session_manager.dart';
import 'package:mobo_project/core/services/connectivity_service.dart';
import 'package:intl/intl.dart';
import '../model/timesheet_model.dart';
import '../provider/timesheet_provider.dart';

/// Service for managing offline timesheet entries.
/// Stores pending timesheets locally and syncs them when online.
class OfflineTimesheetService {
  OfflineTimesheetService._();
  static final OfflineTimesheetService instance = OfflineTimesheetService._();

  static const String _pendingKey = 'offline_pending_timesheets';
  static const String _timerStateKey = 'active_timer_state';

  /// Get all pending (unsynced) timesheets from local storage.
  Future<List<TimesheetModel>> getPendingTimesheets() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_pendingKey);
    if (jsonString == null || jsonString.isEmpty) return [];

    try {
      final List<dynamic> jsonList = json.decode(jsonString);
      return jsonList.map((j) => TimesheetModel.fromLocalJson(j)).toList();
    } catch (e) {
      return [];
    }
  }

  /// Save a timesheet entry locally for offline storage.
  Future<void> savePendingTimesheet(TimesheetModel timesheet) async {
    final pending = await getPendingTimesheets();
    pending.add(timesheet);
    await _savePendingList(pending);
  }

  /// Remove a synced timesheet from the pending list.
  Future<void> removePending(String localId) async {
    final pending = await getPendingTimesheets();
    pending.removeWhere((ts) => ts.localId == localId);
    await _savePendingList(pending);
  }

  /// Attempt to sync all pending timesheets to Odoo.
  /// Returns the number of successfully synced entries.
  Future<int> syncPendingTimesheets() async {
    final hasInternet = await ConnectivityService.instance.hasInternetAccess();
    if (!hasInternet) return 0;

    final pending = await getPendingTimesheets();
    if (pending.isEmpty) return 0;

    int synced = 0;
    for (final ts in pending) {
      if (ts.projectId == null || ts.projectId! <= 0) {
        // Optionally remove it so it doesn't keep failing
        await removePending(ts.localId!);
        continue;
      }
      Map<String, dynamic>? values;
      try {
        final session = await OdooSessionManager.getCurrentSession();
        final bool statusSupported =
            await TimesheetProvider.isStatusFieldSupported();
        values = <String, dynamic>{
          'name': ts.name,
          'project_id': ts.projectId,
          'unit_amount': ts.unitAmount,
          'date': DateFormat('yyyy-MM-dd').format(ts.date),
          if (statusSupported) 'status': ts.status,
        };
        if (ts.taskId != null && ts.taskId != 0) {
          values['task_id'] = ts.taskId;
        }

        // Add company_id if available to avoid multi-company validation issues in Odoo 18
        if (session != null && session.companyId > 0) {
          values['company_id'] = session.companyId;
        }

        // Odoo 19 requires an analytic account on the line; fetch the
        // project's account if it isn't auto-derived server-side.
        final accountId =
            await TimesheetProvider.resolveProjectAccountId(ts.projectId!);
        if (accountId != null) {
          values['account_id'] = accountId;
        }

        await OdooSessionManager.safeCallKw({
          'model': 'account.analytic.line',
          'method': 'create',
          'args': [values],
          'kwargs': {},
        });

        await removePending(ts.localId!);
        synced++;
      } catch (_) {
        // Continue trying other entries even if one fails
        continue;
      }
    }
    return synced;
  }

  /// Save active timer state to survive app restarts.
  ///
  /// [lastResumeTime] should be set to the moment the timer was last started or
  /// resumed (null when paused). On app-kill-and-restart, `_restoreTimerState`
  /// uses this to add the time elapsed in the current running segment to
  /// [accumulatedSeconds] before creating a fresh Stopwatch.
  Future<void> saveTimerState({
    required int projectId,
    int? taskId,
    required String? projectName,
    required String? taskName,
    required DateTime startTime,
    double? latitude,
    double? longitude,
    String? locationAddress,
    bool isPaused = false,
    int accumulatedSeconds = 0,
    DateTime? lastResumeTime,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final state = {
      'project_id': projectId,
      'task_id': taskId,
      'project_name': projectName,
      'task_name': taskName,
      'start_time': startTime.toIso8601String(),
      'latitude': latitude,
      'longitude': longitude,
      'location_address': locationAddress,
      'is_paused': isPaused,
      'accumulated_seconds': accumulatedSeconds,
      'last_resume_time': lastResumeTime?.toIso8601String(),
    };
    await prefs.setString(_timerStateKey, json.encode(state));
  }

  /// Load saved timer state (returns null if no saved state).
  Future<Map<String, dynamic>?> loadTimerState() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_timerStateKey);
    if (jsonString == null || jsonString.isEmpty) return null;
    try {
      return json.decode(jsonString);
    } catch (e) {
      return null;
    }
  }

  /// Clear saved timer state.
  Future<void> clearTimerState() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_timerStateKey);
  }

  Future<void> _savePendingList(List<TimesheetModel> list) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = list.map((ts) => ts.toJson()).toList();
    await prefs.setString(_pendingKey, json.encode(jsonList));
  }

  /// Get count of pending entries.
  Future<int> getPendingCount() async {
    final pending = await getPendingTimesheets();
    return pending.length;
  }
}
