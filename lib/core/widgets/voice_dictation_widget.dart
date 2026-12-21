import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:mobo_project/core/services/runtime_permission_service.dart';
import 'package:mobo_project/core/shared/widgets/snackbars/custom_snackbar.dart';

/// Microphone button that dictates speech into [controller]. Tapping it opens a recording bar (with
/// pause, stop and cancel) and inserts the recognised text at the cursor or over the current selection.
class VoiceDictationWidget extends StatefulWidget {
  /// Text field controller that receives the dictated text.
  final TextEditingController controller;
  /// Optional label. Not currently used by the widget.
  final String? label;

  const VoiceDictationWidget({super.key, required this.controller, this.label});

  @override
  State<VoiceDictationWidget> createState() => _VoiceDictationWidgetState();
}

class _VoiceDictationWidgetState extends State<VoiceDictationWidget> {
  late stt.SpeechToText _speech;
  bool _isListening = false;
  // True while user has explicitly paused — prevents onStatus:'done' from
  // closing the sheet when speech recognition stops due to the pause.
  bool _isPaused = false;
  // True once the user taps Stop/Cancel — distinguishes a deliberate end of
  // dictation from the recognizer naturally ending a segment after a pause
  // (which should trigger an automatic restart, not close the sheet).
  bool _userEnded = false;

  String? _localeId;
  bool _localeLookedUp = false;
  bool _restartScheduled = false;

  // Text already in the field + selection at the moment dictation started,
  // so recognized words are inserted at the cursor (or replace a selection)
  // instead of always being tacked onto the very end of the field.
  String _originalText = '';
  int _insertStart = 0;
  int _insertEnd = 0;
  // Accumulated, formatted text recognized during the current session.
  String _sessionText = '';
  // Latest interim phrase not yet delivered as a final result. Committed when
  // the user stops/pauses so words spoken just before tapping are not lost.
  String _pendingPartial = '';
  // Context of the open recording sheet, so a fatal recognizer error can
  // close it instead of leaving a dead "recording" bar on screen.
  BuildContext? _sheetContext;

  @override
  void initState() {
    super.initState();
    _speech = stt.SpeechToText();
  }

  @override
  void dispose() {
    if (_isListening) _speech.stop();
    super.dispose();
  }

  String _capitalizeFirst(String s) {
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1);
  }

  /// Joins a newly recognized phrase onto the session text so far, adding
  /// terminal punctuation between phrases and capitalizing each new phrase —
  /// the recognizer returns each finalized phrase bare, with no punctuation
  /// or capitalization of its own.
  String _joinSegments(String existing, String newSegment) {
    if (existing.isEmpty) return _capitalizeFirst(newSegment);
    final trimmed = existing.trimRight();
    final needsPunctuation = !RegExp(r'[.!?]$').hasMatch(trimmed);
    final separator = needsPunctuation ? '. ' : ' ';
    return '$trimmed$separator${_capitalizeFirst(newSegment)}';
  }

  void _handleResult(SpeechRecognitionResult val) {
    if (!mounted) return;
    final newSegment = val.recognizedWords.trim();
    if (!val.finalResult) {
      _pendingPartial = newSegment;
      return;
    }
    _pendingPartial = '';
    if (newSegment.isEmpty) return;

    _sessionText = _joinSegments(_sessionText, newSegment);
    _applySessionTextToController();
  }

  void _applySessionTextToController() {
    final before = _originalText.substring(0, _insertStart);
    final after = _originalText.substring(_insertEnd);
    final needsLeadingSpace =
        before.isNotEmpty && !before.endsWith(' ') && !before.endsWith('\n');

    final newText = '$before${needsLeadingSpace ? ' ' : ''}$_sessionText$after';
    widget.controller.text = newText;
    final cursorPos =
        before.length + (needsLeadingSpace ? 1 : 0) + _sessionText.length;
    widget.controller.selection = TextSelection.collapsed(offset: cursorPos);
  }

  /// Starts (or restarts) a single recognizer session tuned for long-form
  /// dictation. On Android in particular, the recognizer stops on its own
  /// once it detects a pause and delivers a final result — [_onStatus]
  /// calls this again automatically so dictation keeps going across
  /// multiple sentences instead of silently going dead after the first one.
  void _listenOnce() {
    _speech
        .listen(
          onResult: _handleResult,
          localeId: _localeId,
          listenFor: const Duration(minutes: 5),
          pauseFor: const Duration(seconds: 5),
          listenOptions: stt.SpeechListenOptions(
            partialResults: true,
            // false: a silence/no-match error must not cancel the session
            // (the plugin reports all errors as permanent); real failures are
            // handled in _onError.
            cancelOnError: false,
            listenMode: stt.ListenMode.dictation,
            autoPunctuation: true,
          ),
        )
        .catchError((Object e) {
          // listen() can throw (e.g. recognizer died); surface it and close the
          // recording bar instead of failing silently.
          if (!mounted) return;
          _userEnded = true;
          setState(() => _isListening = false);
          final ctx = _sheetContext;
          if (ctx != null && ctx.mounted) Navigator.of(ctx).pop();
          CustomSnackbar.showError(
            context,
            e is PlatformException
                ? _friendlyPlatformError(e)
                : 'Voice input failed. Please try again.',
          );
        });
  }

  /// Stops the recognizer and commits any interim phrase that never got a
  /// final result (some engines only deliver it after a delay, or not at all
  /// once stopped).
  Future<void> _stopAndFlush() async {
    await _speech.stop();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    if (_pendingPartial.isNotEmpty) {
      _sessionText = _joinSegments(_sessionText, _pendingPartial);
      _pendingPartial = '';
      _applySessionTextToController();
    }
  }

  void _onError(SpeechRecognitionError error) {
    if (!mounted) return;
    // No-match / silence timeouts are normal while dictating (the user simply
    // paused): the status callback restarts listening. Don't look at
    // `error.permanent` — on Android the plugin flags *every* error permanent,
    // so checking it made each pause close the recorder with an error.
    // Anything else is fatal — stop instead of restarting in a loop.
    const soft = {'error_no_match', 'error_speech_timeout'};
    if (soft.contains(error.errorMsg)) return;

    _userEnded = true;
    setState(() => _isListening = false);
    final ctx = _sheetContext;
    if (ctx != null && ctx.mounted) Navigator.of(ctx).pop();
    final msg = switch (error.errorMsg) {
      'error_permission' =>
        'Microphone permission is required for voice input.',
      'error_network' ||
      'error_network_timeout' => 'Voice input needs an internet connection.',
      'error_language_not_supported' || 'error_language_unavailable' =>
        'Speech recognition is not available for this language.',
      _ => 'Voice input failed (${error.errorMsg}). Please try again.',
    };
    CustomSnackbar.showError(context, msg);
  }

  void _onStatus(String status) {
    if (!mounted) return;
    if (status != 'done' && status != 'notListening') return;
    if (_isPaused || _userEnded) {
      setState(() => _isListening = false);
      return;
    }
    // Recognizer ended this segment on its own (e.g. a detected pause) but
    // the user hasn't stopped/paused — keep dictating continuously. The
    // plugin usually reports both 'notListening' and 'done' for one ending, so
    // schedule a single restart (a second listen() while the first is still
    // starting fails with "recognizer busy").
    if (_restartScheduled) return;
    _restartScheduled = true;
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      _restartScheduled = false;
      if (!mounted || _isPaused || _userEnded) return;
      _listenOnce();
    });
  }

  /// Guards against double taps while permission/initialize are in flight.
  bool _isStarting = false;

  Future<void> _startListening() async {
    if (_isListening || _isStarting) return;
    _isStarting = true;
    try {
      await _startListeningImpl();
    } on PlatformException catch (e) {
      // speech_to_text reports e.g. "recognizerNotAvailable" by throwing from
      // initialize()/listen(); without this the tap silently did nothing.
      if (mounted) {
        setState(() => _isListening = false);
        CustomSnackbar.showError(context, _friendlyPlatformError(e));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isListening = false);
        CustomSnackbar.showError(
          context,
          'Voice input could not be started. Please try again.',
        );
      }
    } finally {
      _isStarting = false;
    }
  }

  String _friendlyPlatformError(PlatformException e) {
    final code = e.code.toLowerCase();
    if (code.contains('recognizernotavailable') ||
        code.contains('notavailable')) {
      return 'Speech recognition is not available on this device. Install or '
          'enable a speech service (e.g. the Google app / Google voice typing) '
          'in Settings and try again.';
    }
    if (code.contains('permission')) {
      return 'Microphone permission is required for voice input.';
    }
    if (code == 'timeout') {
      return 'The speech recognition service did not respond. Check that the '
          'Google app / voice typing is installed and enabled, then try again.';
    }
    return 'Voice input failed (${e.code}). Please try again.';
  }

  Future<void> _startListeningImpl() async {
    final granted = await RuntimePermissionService.requestMicrophonePermission(
      context,
    );
    if (!mounted) return;
    if (!granted) {
      CustomSnackbar.showError(
        context,
        'Microphone permission is required for voice input.',
      );
      return;
    }

    final bool available = await _speech
        .initialize(
          onStatus: _onStatus,
          onError: _onError,
          // Skip the Bluetooth-headset routing: the app declares
          // BLUETOOTH_CONNECT, and on Android 12+ that can stall start-up.
          options: [stt.SpeechToText.androidNoBluetooth],
        )
        .timeout(
          const Duration(seconds: 10),
          onTimeout: () => throw PlatformException(
            code: 'timeout',
            message: 'Speech recognition service did not respond',
          ),
        );
    if (!mounted) return;
    if (!available) {
      CustomSnackbar.showError(
        context,
        'Speech recognition is not available on this device. '
        'Make sure a speech service (e.g. Google) is installed and enabled.',
      );
      return;
    }

    if (_localeId == null && !_localeLookedUp) {
      _localeLookedUp = true;
      // On Android 13+ the plugin only answers this lookup when on-device
      // recognition is available; on phones without it (e.g. Nokia G21) the
      // call never completes and dictation silently never started. Don't wait
      // for it: a null locale makes the recognizer use the device language.
      _localeId = (await _speech.systemLocale().timeout(
        const Duration(milliseconds: 1500),
        onTimeout: () => null,
      ))?.localeId;
    }
    if (!mounted) return;

    _originalText = widget.controller.text;
    final selection = widget.controller.selection;
    _insertStart = selection.start >= 0
        ? selection.start
        : _originalText.length;
    _insertEnd = selection.end >= 0 ? selection.end : _originalText.length;
    _sessionText = '';
    _pendingPartial = '';
    _isPaused = false;
    _userEnded = false;

    setState(() => _isListening = true);
    _listenOnce();

    await showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.06),
      builder: (ctx) {
        _sheetContext = ctx;
        return _RecordingBar(
          onStop: () {
            _userEnded = true;
            Navigator.of(ctx).pop();
            _stopAndFlush();
          },
          onCancel: () {
            _userEnded = true;
            widget.controller.text = _originalText;
            widget.controller.selection = TextSelection.collapsed(
              offset: _insertStart,
            );
            _speech.cancel();
            Navigator.of(ctx).pop();
          },
          onPause: () {
            _isPaused = true;
            _stopAndFlush();
          },
          onResume: () {
            _isPaused = false;
            _listenOnce();
          },
        );
      },
    );
    _sheetContext = null;

    if (mounted) setState(() => _isListening = false);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: _startListening,
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _isListening
                ? ColorConstants.primaryRed
                : (isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : const Color(0xFFE8E8E8)),
          ),
          child: Icon(
            Icons.mic_rounded,
            size: 18,
            color: _isListening ? Colors.white : ColorConstants.primaryRed,
          ),
        ),
      ),
    );
  }
}

// ── WhatsApp-style recording bar ──────────────────────────────────────────────

/// Recording bar with an elapsed-time counter, animated waveform and pause/resume, stop and cancel controls.
class _RecordingBar extends StatefulWidget {
  final VoidCallback onStop;
  final VoidCallback onCancel;
  final VoidCallback onPause;
  final VoidCallback onResume;

  const _RecordingBar({
    required this.onStop,
    required this.onCancel,
    required this.onPause,
    required this.onResume,
  });

  @override
  State<_RecordingBar> createState() => _RecordingBarState();
}

class _RecordingBarState extends State<_RecordingBar>
    with SingleTickerProviderStateMixin {
  late AnimationController _waveCtrl;
  Duration _elapsed = Duration.zero;
  Timer? _timer;
  bool _isPaused = false;

  // Seeded random phases → deterministic natural wave per bar
  static final List<double> _phases = List.generate(
    22,
    (i) => Random(i * 37 + 11).nextDouble() * 2 * pi,
  );

  @override
  void initState() {
    super.initState();
    _waveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
    _startTimer();
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !_isPaused) {
        setState(() => _elapsed += const Duration(seconds: 1));
      }
    });
  }

  void _togglePause() {
    if (_isPaused) {
      setState(() => _isPaused = false);
      _waveCtrl.repeat();
      widget.onResume();
    } else {
      setState(() => _isPaused = true);
      _waveCtrl.stop();
      widget.onPause();
    }
  }

  @override
  void dispose() {
    _waveCtrl.dispose();
    _timer?.cancel();
    super.dispose();
  }

  String get _timerText {
    final m = _elapsed.inMinutes.toString().padLeft(2, '0');
    final s = (_elapsed.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Container(
          height: 68,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
            borderRadius: BorderRadius.circular(40),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.14),
                blurRadius: 28,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              // ── Delete / Cancel ─────────────────────────────
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: IconButton(
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                    size: 24,
                  ),
                  tooltip: 'Cancel',
                  onPressed: widget.onCancel,
                ),
              ),

              // ── Pulsing red dot ─────────────────────────────
              AnimatedBuilder(
                animation: _waveCtrl,
                builder: (_, __) {
                  final t = _isPaused
                      ? 0.5
                      : (sin(_waveCtrl.value * 2 * pi) + 1) / 2;
                  return Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: ColorConstants.primaryRed.withValues(
                        alpha: 0.45 + t * 0.55,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 8),

              // ── Waveform bars ───────────────────────────────
              Expanded(
                child: ClipRect(
                  child: AnimatedBuilder(
                    animation: _waveCtrl,
                    builder: (_, __) => CustomPaint(
                      painter: _WaveformPainter(
                        progress: _waveCtrl.value,
                        color: _isPaused
                            ? ColorConstants.primaryRed.withValues(alpha: 0.3)
                            : ColorConstants.primaryRed,
                        phases: _phases,
                        isPaused: _isPaused,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),

              // ── Pause / Resume ──────────────────────────────
              GestureDetector(
                onTap: _togglePause,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _isPaused
                        ? ColorConstants.primaryRed.withValues(alpha: 0.12)
                        : (isDark
                              ? Colors.white.withValues(alpha: 0.1)
                              : Colors.grey.withValues(alpha: 0.1)),
                    border: Border.all(
                      color: _isPaused
                          ? ColorConstants.primaryRed.withValues(alpha: 0.5)
                          : (isDark
                                ? Colors.white.withValues(alpha: 0.15)
                                : Colors.grey.withValues(alpha: 0.25)),
                      width: 1,
                    ),
                  ),
                  child: Icon(
                    _isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    size: 20,
                    color: _isPaused
                        ? ColorConstants.primaryRed
                        : (isDark ? Colors.white60 : Colors.grey[600]),
                  ),
                ),
              ),
              const SizedBox(width: 6),

              // ── Timer ───────────────────────────────────────
              Text(
                _timerText,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white60 : Colors.grey[700],
                  letterSpacing: 1,
                ),
              ),

              // ── Stop + Confirm ──────────────────────────────
              GestureDetector(
                onTap: widget.onStop,
                child: Container(
                  margin: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 8,
                  ),
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: ColorConstants.primaryRed,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Waveform painter ──────────────────────────────────────────────────────────

/// Paints the animated waveform bars of the recording bar; bars freeze while paused.
class _WaveformPainter extends CustomPainter {
  final double progress;
  final Color color;
  final List<double> phases;
  final bool isPaused;

  const _WaveformPainter({
    required this.progress,
    required this.color,
    required this.phases,
    required this.isPaused,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const int barCount = 22;
    const double barW = 3.0;
    const double gap = 3.5;

    final double totalW = barCount * barW + (barCount - 1) * gap;
    final double startX = (size.width - totalW) / 2;
    final double cy = size.height / 2;
    final double maxH = size.height * 0.88;

    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeWidth = barW;

    for (int i = 0; i < barCount; i++) {
      final double h;
      if (isPaused) {
        // Flat short bars when paused
        h = 4.0 + (i % 2 == 0 ? 4.0 : 8.0);
      } else {
        final phase = phases[i] + progress * 2 * pi;
        final n = (sin(phase) + 1) / 2; // 0 → 1
        h = 4.0 + n * (maxH - 4.0);
      }
      final x = startX + i * (barW + gap) + barW / 2;
      canvas.drawLine(Offset(x, cy - h / 2), Offset(x, cy + h / 2), paint);
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.isPaused != isPaused;
}
