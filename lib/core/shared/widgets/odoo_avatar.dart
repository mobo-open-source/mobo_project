import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:hugeicons/hugeicons.dart';

/// A specialized avatar widget for Odoo profile images.
///
/// Automatically decodes base64 strings and handles both SVG and standard image formats.
/// Provides a [fallbackIcon] placeholder if the image is missing or invalid.
class OdooAvatar extends StatelessWidget {
  /// Base64-encoded image from an Odoo binary field. Null, empty or Odoo's 'false' shows the placeholder.
  final String? imageBase64;
  /// Width and height of the image in logical pixels.
  final double size;
  /// Size of the placeholder icon.
  final double iconSize;
  final BoxFit fit;
  /// Background of the placeholder; defaults to a theme-dependent grey.
  final Color? placeholderColor;
  /// Colour of the placeholder icon; defaults to a theme-dependent grey.
  final Color? iconColor;
  /// Clips the image to this radius. No clipping is applied when null.
  final BorderRadius? borderRadius;
  /// HugeIcons icon data for the placeholder; defaults to a user icon.
  final dynamic fallbackIcon;

  const OdooAvatar({
    super.key,
    required this.imageBase64,
    this.size = 40.0,
    this.iconSize = 20.0,
    this.fit = BoxFit.cover,
    this.placeholderColor,
    this.iconColor,
    this.borderRadius,
    this.fallbackIcon,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectivePlaceholderColor =
        placeholderColor ?? (isDark ? Colors.grey[800] : Colors.grey[100]);
    final effectiveIconColor =
        iconColor ?? (isDark ? Colors.grey[400] : Colors.grey[600]);

    Widget content;

    if (imageBase64 == null || imageBase64!.isEmpty || imageBase64 == 'false') {
      content = _buildPlaceholder(
        effectivePlaceholderColor!,
        effectiveIconColor!,
      );
    } else {
      try {
        final imageBytes = const Base64Decoder().convert(imageBase64!);

        // Check if it's an SVG
        bool isSvg = false;
        if (imageBytes.length > 10) {
          final head = utf8.decode(
            imageBytes.sublist(0, math.min(100, imageBytes.length)),
            allowMalformed: true,
          );
          if (head.contains('<svg')) {
            isSvg = true;
          }
        }

        if (isSvg) {
          content = SvgPicture.memory(
            imageBytes,
            width: size,
            height: size,
            fit: fit,
            placeholderBuilder: (context) => _buildPlaceholder(
              effectivePlaceholderColor!,
              effectiveIconColor!,
            ),
          );
        } else {
          content = Image.memory(
            imageBytes,
            width: size,
            height: size,
            fit: fit,
            errorBuilder: (context, error, stackTrace) => _buildPlaceholder(
              effectivePlaceholderColor!,
              effectiveIconColor!,
            ),
          );
        }
      } catch (e) {
        content = _buildPlaceholder(
          effectivePlaceholderColor!,
          effectiveIconColor!,
        );
      }
    }

    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: content);
    }
    return content;
  }

  Widget _buildPlaceholder(Color color, Color iconColor) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        borderRadius: borderRadius,
      ),
      child: Center(
        child: HugeIcon(
          icon: (fallbackIcon ?? HugeIcons.strokeRoundedUser) as List<List<dynamic>>,
          size: iconSize,
          color: iconColor,
        ),
      ),
    );
  }
}
