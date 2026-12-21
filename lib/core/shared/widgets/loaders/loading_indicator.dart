import 'package:flutter/material.dart';

import 'loading_widget.dart';

/// Centered staggered-dots loader with an optional message underneath.
class LoadingIndicator extends StatelessWidget {
  final String? message;
  final Color? color;
  final double size;

  const LoadingIndicator({
    super.key,
    this.message,
    this.color,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LoadingWidget(
            color: color ?? theme.primaryColor,
            size: size,
            variant: LoadingVariant.staggeredDots,
          ),
          if (message != null) ...[
            const SizedBox(height: 16),
            Text(
              message!,
              style: TextStyle(
                color: isDark ? Colors.grey[300] : Colors.black87,
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

/// Compact (20px) staggered-dots loader for inline use, for example inside buttons or list footers.
class SmallLoadingIndicator extends StatelessWidget {
  final Color? color;

  const SmallLoadingIndicator({super.key, this.color});

  @override
  Widget build(BuildContext context) {
    return LoadingWidget(
      color: color ?? Theme.of(context).primaryColor,
      size: 20,
      variant: LoadingVariant.staggeredDots,
    );
  }
}

