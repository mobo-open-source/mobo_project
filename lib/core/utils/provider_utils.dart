import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../features/company/providers/company_provider.dart';
import '../../features/profile/providers/profile_provider.dart';
import '../../features/project/provider/project_provider.dart';
import '../../features/project/provider/task_provider.dart';
import '../../features/timesheet/provider/timesheet_provider.dart';
import '../providers/main_navigation_provider.dart';

/// Resets every globally-scoped provider and clears on-disk caches that
/// belong to the outgoing account. Call this immediately before the
/// session swap so no Consumer ever reads the previous account's data.
///
/// Each provider reset is wrapped in its own guard so a single failure
/// (e.g. a provider that isn't registered in this build variant) cannot
/// short-circuit the rest of the cleanup.
Future<void> resetAllAppProviders(BuildContext context) async {
  // Capture every provider reference up-front, BEFORE the first `await`.
  // Resetting ProfileProvider triggers a rebuild that can unmount the
  // caller's `context`; if we try to `context.read` later calls would
  // silently skip (the error-swallowing `safe` wrapper would hide it),
  // leaving e.g. CompanyProvider holding the previous account's data.
  ProfileProvider? profile;
  ProjectProvider? project;
  TaskProvider? task;
  TimesheetProvider? timesheet;
  CompanyProvider? company;
  MainNavigationProvider? navigation;
  try { profile = context.read<ProfileProvider>(); } catch (_) {}
  try { project = context.read<ProjectProvider>(); } catch (_) {}
  try { task = context.read<TaskProvider>(); } catch (_) {}
  try { timesheet = context.read<TimesheetProvider>(); } catch (_) {}
  try { company = context.read<CompanyProvider>(); } catch (_) {}
  try { navigation = context.read<MainNavigationProvider>(); } catch (_) {}

  // Clear on-disk profile caches. Doing this before any provider work
  // guarantees the SharedPreferences entries are wiped even if a provider
  // reset throws.
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('user_profile');
    await prefs.remove('user_profile_write_date');
    await prefs.remove('user_profile_pending_users');
    await prefs.remove('user_profile_pending_partner');
    await prefs.remove('selected_company_id');
    await prefs.remove('pending_company_id');
    await prefs.remove('selected_allowed_company_ids');
  } catch (_) {}

  void safe(void Function() fn) {
    try {
      fn();
    } catch (_) {}
  }

  // Company first: wiping the previous account's company list before any
  // rebuild that might read it avoids the selector briefly rendering the
  // outgoing account's company name.
  if (company != null) safe(() => company!.reset());
  if (project != null) safe(() => project!.clearProjects());
  if (task != null) safe(() => task!.clearTasks());
  if (timesheet != null) safe(() => timesheet!.reset());
  if (navigation != null) safe(() => navigation!.reset());
  if (profile != null) safe(() => profile!.resetState());
}

/// Triggers a parallel refresh of the providers that drive the primary
/// UI surfaces affected by an account switch: dashboard header, profile
/// details, configuration screen, company selector.
Future<void> refreshAllAppProviders(BuildContext context) async {
  ProfileProvider? profile;
  CompanyProvider? company;
  try {
    profile = context.read<ProfileProvider>();
  } catch (_) {}
  try {
    company = context.read<CompanyProvider>();
  } catch (_) {}

  final tasks = <Future<void>>[];
  if (profile != null) {
    tasks.add(profile.fetchUserProfile(forceRefresh: true));
  }
  if (company != null) {
    tasks.add(company.initialize());
  }
  if (tasks.isNotEmpty) {
    try {
      await Future.wait(tasks);
    } catch (_) {}
  }
}
