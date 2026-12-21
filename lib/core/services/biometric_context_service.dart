/// Service to manage biometric authentication context
/// Prevents biometric prompts during account operations and provides grace periods
class BiometricContextService {
  static final BiometricContextService _instance =
      BiometricContextService._internal();
  /// Returns the shared singleton instance.
  factory BiometricContextService() => _instance;
  BiometricContextService._internal();

  bool _isAccountOperation = false;
  DateTime? _lastAccountOperationTime;
  final List<String> _activeOperations = [];
  static const Duration _accountOperationGracePeriod = Duration(seconds: 3);

  /// Whether at least one account operation is currently in progress.
  bool get isAccountOperation => _isAccountOperation;
  /// Names of the account operations currently in progress (read-only view).
  List<String> get activeOperations => List.unmodifiable(_activeOperations);

  /// Check if biometric authentication should be skipped
  ///
  /// `true` while an account operation is active and for 3 seconds after the
  /// last one started or ended.
  bool get shouldSkipBiometric {
    if (_isAccountOperation) {

      return true;
    }

    // Grace period after account operations
    if (_lastAccountOperationTime != null) {
      final timeSinceOperation = DateTime.now().difference(
        _lastAccountOperationTime!,
      );
      if (timeSinceOperation < _accountOperationGracePeriod) {

        return true;
      }
    }

    return false;
  }

  /// Mark the start of an account operation (for example switching or adding an
  /// account), identified by [operation]. Biometric prompts are suppressed until
  /// the matching [endAccountOperation] call and the grace period after it.
  void startAccountOperation(String operation) {
    _activeOperations.add(operation);
    _isAccountOperation = true;
    _lastAccountOperationTime = DateTime.now();

  }

  /// Mark the end of an account operation
  void endAccountOperation(String operation) {
    _activeOperations.remove(operation);
    _isAccountOperation = _activeOperations.isNotEmpty;
    _lastAccountOperationTime = DateTime.now();

  }

  /// Reset the biometric context state
  void reset() {

    _isAccountOperation = false;
    _lastAccountOperationTime = null;
    _activeOperations.clear();
  }
}
