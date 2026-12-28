import 'package:flutter/material.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:mobo_project/core/utils/global_keys.dart';
import 'package:mobo_project/core/widgets/rating_dialog.dart';
import 'package:mobo_project/core/shared/widgets/snackbars/custom_snackbar.dart';

/// Decides when to ask the user to rate the app, and handles the follow-up.
///
/// Usage counters and cool-down dates are kept in [SharedPreferences]. A review
/// is requested once any of these holds: 5 app opens, 5 significant events, or 5
/// days since first launch (unless postponed or permanently declined).
class ReviewService {
  static final ReviewService _instance = ReviewService._internal();
  factory ReviewService() => _instance;
  ReviewService._internal();

  final InAppReview _inAppReview = InAppReview.instance;
  
  static const String _keyOpenCount = 'review_open_count';
  static const String _keyEventCount = 'review_event_count';
  static const String _keyFirstOpenDate = 'review_first_open_date';
  static const String _keyNextAllowedDate = 'review_next_allowed_date';
  static const String _keyNeverAskAgain = 'review_never_ask_again';

  // Thresholds
  static const int _thresholdOpens = 5; 
  static const int _thresholdEvents = 5;
  static const int _thresholdDays = 5;

  bool _wasRequestedThisRun = false;

  /// Records an app launch: stores the first-launch date once and increments the
  /// open counter.
  Future<void> trackAppOpen() async {
    final prefs = await SharedPreferences.getInstance();
    
    // 1. First Open Date
    if (!prefs.containsKey(_keyFirstOpenDate)) {
      await prefs.setInt(_keyFirstOpenDate, DateTime.now().millisecondsSinceEpoch);
    }

    // 2. Increment Open Count
    int currentOpens = prefs.getInt(_keyOpenCount) ?? 0;
    currentOpens++;
    await prefs.setInt(_keyOpenCount, currentOpens);
  }

  /// Increments the counter of significant user actions that count towards
  /// showing the rating prompt.
  Future<void> trackSignificantEvent() async {
    final prefs = await SharedPreferences.getInstance();
    
    // Increment Event Count
    int currentEvents = prefs.getInt(_keyEventCount) ?? 0;
    currentEvents++;
    await prefs.setInt(_keyEventCount, currentEvents);
  }

  Future<void> _checkAndRequestReview(SharedPreferences prefs, [BuildContext? context]) async {
    if (_wasRequestedThisRun) return;

    if (prefs.getBool(_keyNeverAskAgain) ?? false) {
      return;
    }

    // Check if we are past the next allowed date
    int? nextAllowedEpoch = prefs.getInt(_keyNextAllowedDate);
    if (nextAllowedEpoch != null) {
      final nextAllowedDate = DateTime.fromMillisecondsSinceEpoch(nextAllowedEpoch);
      if (DateTime.now().isBefore(nextAllowedDate)) {
        return;
      }
    }

    if (await _inAppReview.isAvailable()) {
      bool shouldRequest = false;

      // Criteria 1: Nth usage (open)
      int openCount = prefs.getInt(_keyOpenCount) ?? 0;
      if (openCount >= _thresholdOpens) {
        shouldRequest = true;
      }

      // Criteria 2:F Nth significant event
      int eventCount = prefs.getInt(_keyEventCount) ?? 0;
      if (eventCount >= _thresholdEvents) {
        shouldRequest = true;
      }

      // Criteria 3: N days usage
      int? firstOpenEpoch = prefs.getInt(_keyFirstOpenDate);
      if (firstOpenEpoch != null) {
        final firstOpenDate = DateTime.fromMillisecondsSinceEpoch(firstOpenEpoch);
        final diff = DateTime.now().difference(firstOpenDate).inDays;
        if (diff >= _thresholdDays) {
           shouldRequest = true;
        }
      }

      if (shouldRequest) {
        if (context != null && context.mounted) {
           _wasRequestedThisRun = true;
           CustomRatingDialog.show(context);
        }
      }
    }
  }

  /// Postpone the review dialog by a specific duration
  Future<void> postponeReview(Duration duration) async {
    final prefs = await SharedPreferences.getInstance();
    final nextAllowedDate = DateTime.now().add(duration);
    await prefs.setInt(_keyNextAllowedDate, nextAllowedDate.millisecondsSinceEpoch);
  }

  /// Shows the rating dialog if the prompt criteria are met.
  ///
  /// Does nothing if the user chose never to be asked again, the postpone date
  /// has not passed, in-app review is unavailable, the dialog was already shown
  /// in this run, or [context] is no longer mounted. This does not update the
  /// counters; see [trackAppOpen] and [trackSignificantEvent].
  Future<void> checkAndShowRating(BuildContext context) async {
     final prefs = await SharedPreferences.getInstance();
     if (context.mounted) {
       await _checkAndRequestReview(prefs, context);
     }
  }

  /// Force a review request. If the native dialog is suppressed by Google Play 
  /// (due to quotas), it will fall back to opening the Store Listing directly.
  ///
  /// Side effects: postpones further prompts for 30 days and shows an info
  /// snackbar on the root navigator's context.
  Future<void> forceRequestReview() async {
    final ctx = navigatorKey.currentContext;
    // Update next allowed date to enforce cooldown period
    await postponeReview(const Duration(days: 30));

    // Show a small snackbar so the user knows the code is working
    if (ctx != null && ctx.mounted) {
      CustomSnackbar.showInfo(ctx, 'Requesting review...');
    }

    try {
      if (await _inAppReview.isAvailable()) {
        _wasRequestedThisRun = true;
        await Future.delayed(const Duration(milliseconds: 2500));
        await _inAppReview.requestReview();
      } else {
        await openStoreListing();
      }
    } catch (e) {
      await openStoreListing();
    }
  }

  /// Opens the store listing directly. Use this as a fallback or for a "Rate Us" button.
  Future<void> openStoreListing() async {
    try {
      await _inAppReview.openStoreListing();
    } catch (e) {
      // Ignored
    }
  }

  /// Send email feedback for low ratings (1-3 stars).
  ///
  /// Opens the device mail app with a pre-filled subject and body containing
  /// [rating] and [comment]. Does nothing if no mail app can handle the link.
  Future<void> sendEmailFeedback(double rating, String comment) async {
    try {
      final Uri emailLaunchUri = Uri(
        scheme: 'mailto',
        path: 'cybroplay@gmail.com',
        query: encodeQueryParameters(<String, String>{
          'subject': 'Feedback for Mobo Project (${rating.toInt()} Stars)',
          'body': 'Rating: ${rating.toInt()}/5\n\nComment:\n$comment\n\n---\nSent from Mobo Project'
        }),
      );

      if (await canLaunchUrl(emailLaunchUri)) {
        await launchUrl(emailLaunchUri);
      }
    } catch (e) {
      // Ignored
    }
  }

  /// Encodes [params] as a percent-encoded `key=value&...` query string.
  String? encodeQueryParameters(Map<String, String> params) {
    return params.entries
        .map((MapEntry<String, String> e) =>
            '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
        .join('&');
  }

  /// Permanently disable future review requests
  Future<void> neverAskAgain() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyNeverAskAgain, true);
  }

  /// Reset all review tracking data (useful for testing)
  Future<void> resetReviewTracking() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyOpenCount);
    await prefs.remove(_keyEventCount);
    await prefs.remove(_keyFirstOpenDate);
    await prefs.remove(_keyNextAllowedDate);
    await prefs.remove(_keyNeverAskAgain);
  }
}
