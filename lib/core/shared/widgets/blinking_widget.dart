import 'package:flutter/material.dart';

/// Fades [child] in and out continuously while [blinking] is true (e.g. the
/// "Paused" status of a timer). When false the child is shown at full opacity
/// and no animation runs.
class BlinkingWidget extends StatefulWidget {
  /// Whether the fade animation is running.
  final bool blinking;
  final Widget child;
  /// Duration of one fade cycle (one direction).
  final Duration period;
  /// Lowest opacity reached at the dimmest point of the fade.
  final double minOpacity;

  const BlinkingWidget({
    super.key,
    required this.blinking,
    required this.child,
    this.period = const Duration(milliseconds: 800),
    this.minOpacity = 0.2,
  });

  @override
  State<BlinkingWidget> createState() => _BlinkingWidgetState();
}

class _BlinkingWidgetState extends State<BlinkingWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.period);
    _opacity = Tween<double>(begin: 1.0, end: widget.minOpacity).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
    if (widget.blinking) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(BlinkingWidget old) {
    super.didUpdateWidget(old);
    if (widget.blinking && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.blinking && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.blinking) return widget.child;
    return FadeTransition(opacity: _opacity, child: widget.child);
  }
}
