import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Service for handling biometric authentication
/// Provides methods for checking availability, enabling/disabling, and authenticating
class BiometricService {
  static LocalAuthentication? _localAuth;
  static bool _isInitialized = false;

  static Future<void> _ensureInitialized() async {
    if (!_isInitialized) {
      _localAuth = LocalAuthentication();
      _isInitialized = true;

    }
  }
  /// Check if biometric authentication is available on the device
  static Future<bool> isBiometricAvailable() async {
    try {
      await _ensureInitialized();

      if (_localAuth == null) {

        return false;
      }

      final bool isDeviceSupported = await _localAuth!.isDeviceSupported();

      if (!isDeviceSupported) {
        return false;
      }

      /// Supported AND at least one biometric enrolled.
      final enrolled = await _localAuth!.getAvailableBiometrics();
      return enrolled.isNotEmpty;
    } on PlatformException catch (_) {

      return false;
    } catch (e) {

      return false;
    }
  }

  /// Get list of available biometric types on the device
  static Future<List<BiometricType>> getAvailableBiometrics() async {
    try {
      await _ensureInitialized();
      if (_localAuth == null) return [];

      return await _localAuth!.getAvailableBiometrics();
    } catch (e) {

      return [];
    }
  }

  /// Check if biometric authentication is enabled in app settings.
  ///
  /// Reads the `biometric_enabled` flag from [SharedPreferences]; `false` if unset.
  static Future<bool> isBiometricEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('biometric_enabled') ?? false;
  }

  /// Enable or disable biometric authentication in app settings.
  ///
  /// Persists the `biometric_enabled` flag in [SharedPreferences].
  static Future<void> setBiometricEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('biometric_enabled', enabled);

  }

  /// Perform biometric authentication
  /// Returns true if authentication succeeds, false otherwise
  ///
  /// Biometric-only (no device PIN fallback). Never throws: unavailability, user
  /// cancellation and platform errors all yield `false`.
  static Future<bool> authenticateWithBiometrics({
    String reason = 'Please authenticate to access the app',
  }) async {
    try {
      await _ensureInitialized();
      if (_localAuth == null) {

        return false;
      }

      final bool isAvailable = await isBiometricAvailable();
      if (!isAvailable) {

        return false;
      }

      final bool didAuthenticate = await _localAuth!.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
          useErrorDialogs: true,
        ),
      );

      return didAuthenticate;
    } on PlatformException catch (e) {

      // Handle specific error cases
      switch (e.code) {
        case 'NotAvailable':

          break;
        case 'NotEnrolled':

          break;
        case 'LockedOut':

          break;
        case 'PermanentlyLockedOut':

          break;
        default:

      }
      return false;
    } catch (e) {

      return false;
    }
  }

  /// Get human-readable name for biometric type
  static String getBiometricTypeName(BiometricType type) {
    switch (type) {
      case BiometricType.face:
        return 'Face ID';
      case BiometricType.fingerprint:
        return 'Fingerprint';
      case BiometricType.iris:
        return 'Iris';
      case BiometricType.weak:
        return 'PIN/Pattern';
      case BiometricType.strong:
        return 'Strong Biometric';
    }
  }

  /// Get list of available biometric type names
  static Future<List<String>> getAvailableBiometricNames() async {
    final types = await getAvailableBiometrics();
    return types.map((type) => getBiometricTypeName(type)).toList();
  }

  /// Check if biometric prompt should be shown
  /// Returns true if biometric is enabled and available
  static Future<bool> shouldPromptBiometric() async {
    try {
      final isEnabled = await isBiometricEnabled();
      if (!isEnabled) {

        return false;
      }

      final isAvailable = await isBiometricAvailable();

      return isAvailable;
    } catch (e) {

      return false;
    }
  }

  /// Get user-friendly error message for biometric errors
  static String getErrorMessage(PlatformException e) {
    switch (e.code) {
      case 'NotAvailable':
        return 'Biometric authentication is not available on this device';
      case 'NotEnrolled':
        return 'No biometric credentials enrolled. Please set up biometric authentication in your device settings';
      case 'LockedOut':
        return 'Too many failed attempts. Please try again later';
      case 'PermanentlyLockedOut':
        return 'Biometric authentication is locked. Please use your device password';
      case 'PasscodeNotSet':
        return 'Please set up a device passcode first';
      case 'OtherOperatingSystem':
        return 'Biometric authentication is not supported on this platform';
      default:
        return 'Biometric authentication failed: ${e.message ?? 'Unknown error'}';
    }
  }

  /// Initialize the biometric service.
  ///
  /// Optional warm-up of the underlying `LocalAuthentication` instance; errors
  /// are ignored.
  static Future<void> initialize() async {
    try {
      await _ensureInitialized();
      // Pre-initialize the local auth instance
      await _localAuth?.isDeviceSupported();

    } catch (e) {

    }
  }
}
