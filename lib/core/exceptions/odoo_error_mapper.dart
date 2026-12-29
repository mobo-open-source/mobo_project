import '../services/connectivity_service.dart';

/// Maps raw Odoo exceptions to user-friendly messages.
///
/// This is intentionally light-weight and string-based because most errors
/// surface as stringified exceptions from the HTTP layer (werkzeug NotFound,
/// KeyError on model names, etc.).
class OdooErrorMapper {
  /// The message returned when nothing more specific could be determined.
  /// Exposed so callers (e.g. [OfflineErrorHandler]) can detect "this wasn't
  /// actually mapped to anything specific" without duplicating the literal.
  static const String fallbackMessage =
      'An unexpected server error occurred. Please try again or contact support.';

  /// Returns a user-friendly message for [error]: connectivity problems, models
  /// missing on the server (with a hint about which Odoo app to install), 404s,
  /// access denied, invalid sessions and missing databases. Falls back to
  /// [fallbackMessage].
  static String toUserMessage(Object error) {
    final raw = error.toString();

    // Connectivity and reachability
    if (error is NoInternetException) {
      _debug('Mapped NoInternetException');
      return 'No internet connection. Please check Wi‑Fi or mobile data and try again.';
    }
    if (error is ServerUnreachableException) {
      _debug('Mapped ServerUnreachableException');
      return 'Cannot reach the server. Please verify the server URL and your network connection.';
    }

    // Common 404 from /web/dataset with KeyError for models
    final modelKeyErr = RegExp(r"KeyError: '([a-zA-Z0-9_.]+)'");
    final match = modelKeyErr.firstMatch(raw);
    if (match != null) {
      final model = match.group(1) ?? '';
      final hint = _moduleHintForModel(model);
      final message = StringBuffer(
        'The "$model" feature is not available on this server. ',
      );
      if (hint != null) {
        message.write(hint);
      } else {
        message.write(
          'The required Odoo module is not installed.',
        );
      }
      message.write(' Please contact your administrator.');
      _debug('Mapped Odoo KeyError for model: $model');
      return message.toString();
    }

    // Check for model not found in error message
    if (raw.contains('model') &&
        (raw.contains('not found') || raw.contains('does not exist'))) {
      _debug('Mapped model not found error');
      return 'The required Odoo module is not installed on this server. Please contact your administrator.';
    }

    // werkzeug / HTTP 404
    if (raw.contains('werkzeug.exceptions.NotFound') ||
        raw.contains('404 Not Found') ||
        raw.contains('404')) {
      _debug('Mapped werkzeug 404 Not Found');
      return 'This feature is not available on your Odoo server (404). '
          'The required module may not be installed or you may not have access. '
          'Please contact your administrator.';
    }

    // Access rights / permissions
    if (raw.contains('Access Denied') || raw.contains('AccessError')) {
      _debug('Mapped access denied error');
      return 'You do not have permission to access this feature. Contact your administrator to grant the required access.';
    }

    // Authentication/session issues
    if (raw.contains('authentication') ||
        (raw.contains('uid') && raw.contains('context'))) {
      _debug('Mapped authentication-like error');
      return 'Your session is invalid or expired. Please sign in again and retry.';
    }

    // Database errors
    if (raw.contains('database') && raw.contains('not exist')) {
      _debug('Mapped database error');
      return 'Database not found. Please verify the database name in your server configuration.';
    }

    // Default fallback
    return fallbackMessage;
  }

  static String? _moduleHintForModel(String model) {
    switch (model) {
      // Inventory/Stock related
      case 'stock.picking':
      case 'stock.picking.type':
        return 'Install the Inventory app to manage stock transfers.';

      case 'stock.move':
      case 'stock.move.line':
        return 'Install the Inventory app to track stock movements.';

      case 'stock.quant':
      case 'stock.location':
      case 'stock.warehouse':
        return 'Install the Inventory app to manage warehouses and stock.';

      case 'product.product':
      case 'product.template':
        return 'Install the Sales or Inventory app to access product data.';

      case 'product.category':
        return 'Install the Sales or Inventory app to access product categories.';

      case 'mrp.production':
      case 'mrp.bom':
      case 'mrp.workcenter':
        return 'Install the Manufacturing app to manage production orders.';

      case 'purchase.order':
      case 'purchase.order.line':
        return 'Install the Purchase app to manage supplier orders.';

      case 'sale.order':
      case 'sale.order.line':
        return 'Install the Sales app to manage customer orders.';

      case 'account.move':
      case 'account.invoice':
        return 'Install the Accounting app to manage invoices.';

      case 'hr.employee':
      case 'hr.attendance':
        return 'Install the Employees or Attendance app to access this feature.';

      case 'res.partner':
        return 'Install the Contacts app to access partner data.';

      default:
        return null;
    }
  }

  static void _debug(String msg) {

  }
}
