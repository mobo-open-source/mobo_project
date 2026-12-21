import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobo_project/app/app_entry.dart';
import 'package:mobo_project/core/services/review_service.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:mobo_project/core/utils/global_keys.dart';
import 'package:video_player/video_player.dart';

/// Plays the bundled intro video full-screen, then hands over to [AppEntry].
///
/// The app never waits on the video: if it can't be loaded or stalls, the
/// splash moves on after a short delay.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  // No spaces in the name: Flutter stores such assets URL-encoded in the APK,
  // and the native player looks them up by the decoded name and can't find them.
  static const String _videoAsset = 'assets/splash/project_splash.mp4';
  static const Duration _loadFailureDelay = Duration(seconds: 1);
  static const Duration _stallGrace = Duration(seconds: 3);

  VideoPlayerController? _controller;
  Timer? _stallTimer;
  bool _isVideoReady = false;
  bool _hasNavigated = false;

  @override
  void initState() {
    super.initState();
    ReviewService().trackAppOpen();
    _playVideo();
  }

  Future<void> _playVideo() async {
    final controller = VideoPlayerController.asset(_videoAsset);
    _controller = controller;
    try {
      await controller.initialize();
      if (!mounted) return;

      controller.addListener(_onVideoChanged);
      setState(() => _isVideoReady = true);

      // A video that stalls would otherwise hold the user here indefinitely.
      _stallTimer = Timer(
        controller.value.duration + _stallGrace,
        _navigateToHome,
      );
      await controller.play();
    } catch (_) {
      await Future.delayed(_loadFailureDelay);
      _navigateToHome();
    }
  }

  void _onVideoChanged() {
    final value = _controller?.value;
    if (value == null) return;
    if (value.isCompleted || value.hasError) _navigateToHome();
  }

  void _navigateToHome() {
    if (_hasNavigated || !mounted) return;
    _hasNavigated = true;
    _stallTimer?.cancel();
    splashActive.value = false;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const AppEntry()),
    );
  }

  @override
  void dispose() {
    _stallTimer?.cancel();
    _controller?.removeListener(_onVideoChanged);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: ColorConstants.primaryRed,
      body: SizedBox.expand(
        child: _isVideoReady && controller != null
            ? FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: controller.value.size.width,
                  height: controller.value.size.height,
                  child: VideoPlayer(controller),
                ),
              )
            : null,
      ),
    );
  }
}
