import 'dart:async';
import 'package:flutter/material.dart';
import '../shared/widgets/snackbars/custom_snackbar.dart';
import 'connectivity_service.dart';
import '../exceptions/app_exceptions.dart';
import '../exceptions/odoo_error_mapper.dart';

/// Centralized service for handling offline and connectivity-related errors.
/// Provides automatic error classification, user-friendly messaging, and retry capabilities.
class OfflineErrorHandler {
  OfflineErrorHandler._();
  /// The shared singleton instance.
  static final OfflineErrorHandler instance = OfflineErrorHandler._();

  StreamSubscription<bool>? _internetSubscription;
  StreamSubscription<bool>? _serverSubscription;
  BuildContext? _lastContext;
  bool _hasShownOfflineSnackbar = false;
  bool _hasShownServerUnreachableSnackbar = false;

  /// Initialize the error handler with connectivity monitoring
  ///
  /// Subscribes to [ConnectivityService] and shows snackbars on [context] when the
  /// device goes offline or back online, or when the server becomes unreachable
  /// or reachable again. Replaces any previous subscriptions.
  void initialize(BuildContext context) {
    _lastContext = context;
    _startMonitoring();
  }

  /// Update the context (call this when navigating to ensure snackbars show in correct context)
  void updateContext(BuildContext context) {
    _lastContext = context;
  }

  void _startMonitoring() {
    // Listen to internet connectivity changes
    _internetSubscription?.cancel();
    _internetSubscription = ConnectivityService.instance.onInternetChanged
        .listen((isOnline) {
          if (!isOnline && !_hasShownOfflineSnackbar) {
            _hasShownOfflineSnackbar = true;
            _hasShownServerUnreachableSnackbar = false; // Reset server flag
            _showOfflineSnackbar();
          } else if (isOnline && _hasShownOfflineSnackbar) {
            _hasShownOfflineSnackbar = false;
            _showBackOnlineSnackbar();
          }
        });

    // Listen to server connectivity changes
    _serverSubscription?.cancel();
    _serverSubscription = ConnectivityService.instance.onServerChanged.listen((
      isReachable,
    ) {
      if (!isReachable &&
          !_hasShownServerUnreachableSnackbar &&
          !_hasShownOfflineSnackbar) {
        _hasShownServerUnreachableSnackbar = true;
        _showServerUnreachableSnackbar();
      } else if (isReachable && _hasShownServerUnreachableSnackbar) {
        _hasShownServerUnreachableSnackbar = false;
        _showServerReconnectedSnackbar();
      }
    });
  }

  void _showOfflineSnackbar() {
    if (_lastContext != null && _lastContext!.mounted) {
      CustomSnackbar.showOffline(_lastContext!);
    }
  }

  void _showBackOnlineSnackbar() {
    if (_lastContext != null && _lastContext!.mounted) {
      CustomSnackbar.showInfo(_lastContext!, 'Back online');
    }
  }

  void _showServerUnreachableSnackbar() {
    if (_lastContext != null && _lastContext!.mounted) {
      CustomSnackbar.showServerUnreachable(_lastContext!);
    }
  }

  void _showServerReconnectedSnackbar() {
    if (_lastContext != null && _lastContext!.mounted) {
      CustomSnackbar.showSuccess(_lastContext!, 'Server connection restored');
    }
  }

  /// Handle an error and show appropriate snackbar
  /// Returns a user-friendly error message
  ///
  /// The snackbar style depends on the error type (offline, server unreachable,
  /// network, or generic error); [fallbackMessage] is used when the error cannot
  /// be classified.
  String handleError(
    BuildContext context,
    Object error, {
    String? fallbackMessage,
  }) {
    final message = _classifyError(error, fallbackMessage);

    // Show snackbar based on error type
    if (error is NoInternetException) {
      CustomSnackbar.showOffline(context);
    } else if (error is ServerUnreachableException) {
      CustomSnackbar.showServerUnreachable(context);
    } else if (error is NetworkException) {
      CustomSnackbar.showNetworkError(context, message);
    } else if (error is AuthException) {
      CustomSnackbar.showError(context, message);
    } else {
      CustomSnackbar.showError(context, message);
    }

    return message;
  }

  /// Classify error and return user-friendly message
  String _classifyError(Object error, String? fallbackMessage) {
    // Check for connectivity exceptions first
    if (error is NoInternetException) {
      return error.message;
    }
    if (error is ServerUnreachableException) {
      return error.message;
    }
    if (error is NetworkException) {
      return error.message;
    }
    if (error is AuthException) {
      return error.message;
    }
    if (error is AppException) {
      return error.message;
    }

    // Use OdooErrorMapper for Odoo-specific errors
    final odooMessage = OdooErrorMapper.toUserMessage(error);
    if (odooMessage != OdooErrorMapper.fallbackMessage) {
      return odooMessage;
    }

    // Check error string for common patterns
    final errorStr = error.toString().toLowerCase();

    if (errorStr.contains('socketexception') ||
        errorStr.contains('connection refused') ||
        errorStr.contains('failed host lookup')) {
      return 'Network error. Please check your internet connection and try again.';
    }

    if (errorStr.contains('timeout') || errorStr.contains('timed out')) {
      return 'Connection timed out. Please check your internet connection and try again.';
    }

    if (errorStr.contains('ssl') || errorStr.contains('certificate')) {
      return 'SSL certificate error. Please contact your administrator.';
    }

    if (errorStr.contains('unauthorized') || errorStr.contains('401')) {
      return 'Authentication failed. Please log in again.';
    }

    if (errorStr.contains('forbidden') || errorStr.contains('403')) {
      return 'Access denied. You don\'t have permission to perform this action.';
    }

    if (errorStr.contains('not found') || errorStr.contains('404')) {
      return 'Resource not found. Please contact your administrator.';
    }

    if (errorStr.contains('500') ||
        errorStr.contains('internal server error')) {
      return 'Server error occurred. Please try again later.';
    }

    return fallbackMessage ?? 'An unexpected error occurred. Please try again.';
  }

  /// Execute an operation with automatic error handling and retry capability
  ///
  /// Returns the result of [operation], or `null` if it threw. When
  /// [showSnackbar] is set, the error is reported through [handleError] using
  /// [errorMessage] as the fallback text. If [onRetry] is given and the error is
  /// connectivity-related, an additional error snackbar is shown; [onRetry]
  /// itself is not invoked here.
  Future<T?> executeWithErrorHandling<T>({
    required BuildContext context,
    required Future<T> Function() operation,
    String? errorMessage,
    bool showSnackbar = true,
    VoidCallback? onRetry,
  }) async {
    try {
      return await operation();
    } catch (e) {

      if (showSnackbar) {
        final message = handleError(context, e, fallbackMessage: errorMessage);

        // If there's a retry callback and it's a connectivity issue, show retry option
        if (onRetry != null && _isConnectivityError(e)) {
          CustomSnackbar.show(
            context: context,
            title: 'Error',
            message: message,
            type: SnackbarType.error,
            duration: const Duration(seconds: 6),
          );
        }
      }

      return null;
    }
  }

  /// Check if error is connectivity-related
  bool _isConnectivityError(Object error) {
    return error is NoInternetException ||
        error is ServerUnreachableException ||
        error is NetworkException ||
        error.toString().toLowerCase().contains('socketexception') ||
        error.toString().toLowerCase().contains('connection') ||
        error.toString().toLowerCase().contains('timeout');
  }

  /// Retry an operation with exponential backoff
  ///
  /// Runs [operation] up to [maxAttempts] times, waiting [initialDelay] before the
  /// first retry and multiplying the delay by [backoffMultiplier] each time.
  /// Each attempt first checks for internet access and fails with
  /// [NoInternetException] if there is none. The last error is rethrown once
  /// attempts are exhausted.
  Future<T?> retryOperation<T>({
    required Future<T> Function() operation,
    int maxAttempts = 3,
    Duration initialDelay = const Duration(seconds: 1),
    double backoffMultiplier = 2.0,
  }) async {
    int attempt = 0;
    Duration delay = initialDelay;

    while (attempt < maxAttempts) {
      try {
        attempt++;

        // Check connectivity before retrying
        final hasInternet = await ConnectivityService.instance
            .hasInternetAccess();
        if (!hasInternet) {

          throw NoInternetException('No internet connection available');
        }

        return await operation();
      } catch (e) {

        if (attempt >= maxAttempts) {
          rethrow;
        }

        // Wait before next retry with exponential backoff
        await Future.delayed(delay);
        delay = Duration(
          milliseconds: (delay.inMilliseconds * backoffMultiplier).round(),
        );
      }
    }

    return null;
  }

  /// Dispose subscriptions
  ///
  /// Cancels the connectivity subscriptions and drops the stored context.
  void dispose() {
    _internetSubscription?.cancel();
    _serverSubscription?.cancel();
    _internetSubscription = null;
    _serverSubscription = null;
    _lastContext = null;
  }
}
