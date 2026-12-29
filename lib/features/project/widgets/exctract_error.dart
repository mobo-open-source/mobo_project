import 'package:odoo_rpc/odoo_rpc.dart';
import '../../../core/exceptions/odoo_error_mapper.dart';
import '../../../core/models/app_error.dart';
import '../../../core/services/connectivity_service.dart';

/// Extracts a human-readable message from an Odoo RPC error [e], preferring the
/// server-supplied `data.message`/`message` and stripping stack traces and map syntax.
String extractOdooErrorMessage(dynamic e) {
  if (e is OdooException) {
    final err = e.error;
    if (err is Map) {
      final data = err['data'];
      if (data is Map) {
        final msg = data['message'] ?? data['name'] ?? '';
        if (msg is String && msg.trim().isNotEmpty) {
          return _cleanOdooMessage(msg);
        }
      }
      final msg = err['message'];
      if (msg is String && msg.trim().isNotEmpty) {
        return _cleanOdooMessage(msg);
      }
    }
  }
  return _cleanOdooMessage(e.toString());
}

String _cleanOdooMessage(String msg) {
  // Try to find the inner "message" field if it's printed as stringified Map
  // In Dart's map.toString(), it looks like message: Value, key2: Value
  final messageRegex = RegExp(r'message:\s*(.*?)(?:,\s*\w+\s*:|\}\s*$)', dotAll: true);
  final matches = messageRegex.allMatches(msg);
  if (matches.isNotEmpty) {
    // We want the most specific message, which is usually the last one in nested maps
    final extracted = matches.last.group(1);
    if (extracted != null && extracted.trim().isNotEmpty) {
      String clean = extracted.trim();
      while (clean.endsWith('}') || clean.endsWith(']')) {
        clean = clean.substring(0, clean.length - 1).trim();
      }
      return clean;
    }
  }

  final lines = msg
      .split(RegExp(r'\r?\n'))
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty && l != '}' && l != '}}' && l != ']' && l != ']]')
      .toList();

  if (lines.isNotEmpty) {
    for (int i = lines.length - 1; i >= 0; i--) {
      final line = lines[i];
      if (line.contains('Traceback') || line.startsWith('at ') || line == '}' || line == '}}') {
        continue;
      }
      return line;
    }
    return lines.last;
  }
  return msg;
}

/// Maps an exception [e] to an [AppError] (title and subtitle) suitable for the
/// error screens, for example no connection, timeout, session expired or access denied.
AppError mapError(dynamic e) {
  if (e is ServerUnreachableException) {
    return AppError(title: 'Server Unreachable', subtitle: e.message);
  }

  final errorString = e.toString().toLowerCase();

  if (errorString.contains('socketexception') ||
      errorString.contains('failed host lookup') ||
      errorString.contains('network')) {
    return AppError(
      title: 'No Internet Connection',
      subtitle: 'Please check your internet connection and Tap retry to try again.',
    );
  }

  if (errorString.contains('timeout')) {
    return AppError(
      title: 'Request Timed Out',
      subtitle: 'Server is taking too long to respond. Tap retry to try again.',
    );
  }

  if (errorString.contains('session') ||
      errorString.contains('unauthorized')) {
    return AppError(
      title: 'Session Expired',
      subtitle: 'Please login again to continue.',
    );
  }

  if (errorString.contains('access error') ||
      errorString.contains('access denied')) {
    final specificMsg = extractOdooErrorMessage(e);
    return AppError(
      title: 'Access Denied',
      subtitle: (specificMsg.isNotEmpty && !specificMsg.contains('OdooException'))
          ? specificMsg
          : 'You do not have permission to perform this action.',
    );
  }

  if (errorString.contains('missingerror') ||
      errorString.contains('record does not exist') ||
      errorString.contains('has been deleted')) {
    return AppError(
      title: 'Record Not Found',
      subtitle: 'This record may have been deleted. Pull down to refresh.',
    );
  }

  // 404 / module not installed / endpoint not found
  if (errorString.contains('404') ||
      errorString.contains('not found') ||
      errorString.contains('werkzeug') ||
      errorString.contains('keyerror') ||
      (errorString.contains('model') && errorString.contains('does not exist'))) {
    final hint = OdooErrorMapper.toUserMessage(e);
    return AppError(
      title: 'Feature Not Available',
      subtitle: hint,
    );
  }

  if (errorString.contains('validationerror') ||
      errorString.contains('usererror') ||
      errorString.contains('user error')) {
    final specificMsg = extractOdooErrorMessage(e);
    return AppError(
      title: 'Action Failed',
      subtitle: (specificMsg.isNotEmpty && !specificMsg.contains('OdooException'))
          ? specificMsg
          : 'The server rejected this operation. Please check the data and try again.',
    );
  }

  final specificMsg = extractOdooErrorMessage(e);
  if (specificMsg.isNotEmpty &&
      !specificMsg.contains('OdooException') &&
      specificMsg != '}' &&
      specificMsg != '}}') {
    return AppError(
      title: 'Action Failed',
      subtitle: specificMsg,
    );
  }

  if (errorString.contains('odoo')) {
    // Use OdooErrorMapper for a richer message when we have an Odoo error
    // but no specific case matched above.
    final mapped = OdooErrorMapper.toUserMessage(e);
    return AppError(
      title: 'Server Error',
      subtitle: mapped,
    );
  }

  return AppError(
    title: 'Something went wrong',
    subtitle: 'Unexpected error occurred. Please try again.',
  );
}
