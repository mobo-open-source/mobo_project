/// Centralized application exceptions for consistent error handling.
abstract class AppException implements Exception {
  /// Human-readable description of the failure.
  final String message;
  /// Optional machine-readable error code.
  final String? code;
  /// The original error that triggered this exception, if any.
  final Object? cause;
  AppException(this.message, {this.code, this.cause});
  @override
  String toString() => '$runtimeType: $message';
}

/// The device has no usable connection, or a request failed or timed out in transit.
class NetworkException extends AppException {
  NetworkException(String message, {String? code, Object? cause})
      : super(message, code: code, cause: cause);
}

/// The server could not be reached or returned an error.
class ServerException extends AppException {
  ServerException(String message, {String? code, Object? cause})
      : super(message, code: code, cause: cause);
}

/// Authentication failed or the session has expired.
class AuthException extends AppException {
  AuthException(String message, {String? code, Object? cause})
      : super(message, code: code, cause: cause);
}

/// User input or data failed validation.
class ValidationException extends AppException {
  ValidationException(String message, {String? code, Object? cause})
      : super(message, code: code, cause: cause);
}

/// Fallback for errors that match no other [AppException] type.
class UnknownException extends AppException {
  UnknownException(String message, {String? code, Object? cause})
      : super(message, code: code, cause: cause);
}
