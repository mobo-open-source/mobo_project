import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:mobo_project/core/widgets/mobo_back_button.dart';

/// Full-screen image viewer with pinch-to-zoom and double-tap to toggle a 2.5x zoom.
/// The app bar shows [imageName] if given, otherwise [title], otherwise 'Image'.
class FullImageScreen extends StatefulWidget {
  /// Raw encoded image bytes to display.
  final Uint8List imageBytes;
  /// Secondary heading; shown under [imageName] when the two differ.
  final String? title;
  /// File name shown as the main app bar title when provided.
  final String? imageName;

  const FullImageScreen({
    super.key,
    required this.imageBytes,
    this.title,
    this.imageName,
  });

  @override
  State<FullImageScreen> createState() => _FullImageScreenState();
}

class _FullImageScreenState extends State<FullImageScreen> {
  final TransformationController _transformationController =
      TransformationController();
  TapDownDetails? _doubleTapDetails;
  static const double _zoomScale = 2.5;

  @override
  void dispose() {
    _transformationController.dispose();
    super.dispose();
  }

  void _handleDoubleTap() {
    final matrix = _transformationController.value;
    if (matrix != Matrix4.identity()) {
      _transformationController.value = Matrix4.identity();
    } else if (_doubleTapDetails != null) {
      final position = _doubleTapDetails!.localPosition;
      _transformationController.value = Matrix4.identity()
        ..translate(
          -position.dx * (_zoomScale - 1),
          -position.dy * (_zoomScale - 1),
        )
        ..scale(_zoomScale);
    }
  }

  String _getDisplayTitle() {
    if (widget.imageName != null && widget.imageName!.isNotEmpty) {
      return widget.imageName!;
    }
    return widget.title ?? 'Image';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final displayTitle = _getDisplayTitle();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              displayTitle,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black,
              ),
              overflow: TextOverflow.ellipsis,
            ),
            if (widget.title != null &&
                widget.imageName != null &&
                widget.title != widget.imageName)
              Text(
                widget.title!,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black,
                ),
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
        leading: const MoboBackButton(),
        titleSpacing: 4,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        foregroundColor: Theme.of(context).primaryColor,
        elevation: 0,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => Stack(
          children: [
            GestureDetector(
              onDoubleTapDown: (details) => _doubleTapDetails = details,
              onDoubleTap: _handleDoubleTap,
              child: SizedBox.expand(
                child: InteractiveViewer(
                  transformationController: _transformationController,
                  minScale: 1.0,
                  maxScale: 5.0,
                  boundaryMargin: EdgeInsets.zero,
                  constrained: true,
                  child: Image.memory(
                    widget.imageBytes,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => Center(
                      child: Icon(
                        Icons.error,
                        color: isDark ? Colors.red[300] : Colors.red,
                        size: 48,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
