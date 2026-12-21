import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:hugeicons/hugeicons.dart';

/// A widget that displays an Odoo user/partner avatar, supporting both
/// raster images (PNG/JPEG) and SVG images which Odoo can return from
/// the `image_1920` or `image_128` fields.
class OdooAvatarWidget extends StatelessWidget {
  /// Decoded image bytes (PNG/JPEG/SVG). Null or empty shows the placeholder icon.
  final Uint8List? imageBytes;
  /// Radius of the circular avatar.
  final double radius;
  /// Background behind the placeholder; defaults to a theme-dependent grey.
  final Color? backgroundColor;
  /// Colour of the placeholder icon; defaults to a theme-dependent grey.
  final Color? placeholderIconColor;

  const OdooAvatarWidget({
    super.key,
    this.imageBytes,
    this.radius = 24,
    this.backgroundColor,
    this.placeholderIconColor,
  });

  /// Detects if the given bytes represent an SVG image.
  static bool _isSvg(Uint8List bytes) {
    if (bytes.isEmpty) return false;
    try {
      // SVG files start with '<svg' or '<?xml'
      final prefix = String.fromCharCodes(bytes.take(512));
      return prefix.contains('<svg') || prefix.contains('<?xml');
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = backgroundColor ??
        (isDark ? Colors.grey[700]! : Colors.grey[300]!);
    final iconColor = placeholderIconColor ??
        (isDark ? Colors.grey[500]! : Colors.grey[600]!);

    if (imageBytes == null || imageBytes!.isEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: bgColor,
        child: HugeIcon(
          icon: HugeIcons.strokeRoundedUserCircle,
          size: radius * 0.85,
          color: iconColor,
        ),
      );
    }

    // Detect SVG
    if (_isSvg(imageBytes!)) {
      return ClipOval(
        child: SizedBox(
          width: radius * 2,
          height: radius * 2,
          child: SvgPicture.memory(
            imageBytes!,
            fit: BoxFit.cover,
            placeholderBuilder: (_) => CircleAvatar(
              radius: radius,
              backgroundColor: bgColor,
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedUserCircle,
                size: radius * 0.85,
                color: iconColor,
              ),
            ),
          ),
        ),
      );
    }

    // Raster image (PNG/JPEG)
    return CircleAvatar(
      radius: radius,
      backgroundColor: bgColor,
      backgroundImage: MemoryImage(imageBytes!),
      onBackgroundImageError: (_, __) {},
    );
  }
}
