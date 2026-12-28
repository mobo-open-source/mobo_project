import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:permission_handler/permission_handler.dart';

/// Thin wrapper around `speech_to_text` for voice input in search fields.
///
/// Holds a single shared recogniser; all members are static.
class VoiceSearchService {
  static final SpeechToText _speech = SpeechToText();
  static bool _isInitialized = false;

  /// Initialises the speech recogniser once.
  ///
  /// Returns `true` if speech recognition is ready, `false` if it is unavailable
  /// on the device. Never throws.
  static Future<bool> init() async {
    if (_isInitialized) return true;
    try {
      _isInitialized = await _speech.initialize(
        onStatus: (status) {  },
        onError: (error) {  },
      );
      return _isInitialized;
    } catch (e) {
      return false;
    }
  }

  /// Requests the microphone permission, then listens for a single phrase.
  ///
  /// Returns without doing anything if the permission is denied or the recogniser
  /// cannot be initialised. Listening stops after 5 seconds, or after 3 seconds
  /// of silence. Only the final result is reported: [onResult] receives the
  /// recognised text, then [onDone] is called.
  static Future<void> startListening({
    required Function(String) onResult,
    required VoidCallback onDone,
  }) async {
    final status = await Permission.microphone.request();
    if (status != PermissionStatus.granted) return;

    if (!_isInitialized) {
      final ok = await init();
      if (!ok) return;
    }

    await _speech.listen(
      onResult: (result) {
        if (result.finalResult) {
          onResult(result.recognizedWords);
          onDone();
        }
      },
      listenFor: const Duration(seconds: 5),
      pauseFor: const Duration(seconds: 3),
    );
  }

  /// Stops the current listening session, if any.
  static Future<void> stopListening() async {
    await _speech.stop();
  }

  /// Whether the recogniser is currently listening.
  static bool get isListening => _speech.isListening;
}
