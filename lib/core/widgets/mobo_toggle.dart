import 'package:flutter/material.dart';
import '../utils/color_constants.dart';

/// Mobo design-system toggle — always uses a solid primaryRed track.
/// OFF state: thumb is on the left, white fill with a red/pink border ring.
/// ON  state: thumb is on the right, solid white fill.
class MoboToggle extends StatelessWidget {
  /// Whether the switch is on.
  final bool value;
  /// Called with the new value on tap. A null callback shows the switch dimmed and disabled.
  final ValueChanged<bool>? onChanged;

  const MoboToggle({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final disabled = onChanged == null;

    return Opacity(
      opacity: disabled ? 0.5 : 1.0,
      child: GestureDetector(
        onTap: disabled ? null : () => onChanged!(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
          width: 52,
          height: 28,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            // Track: OFF -> White with red border, ON -> Solid primaryRed
            color: value ? ColorConstants.primaryRed : Colors.white,
            border: value
                ? null
                : Border.all(
                    color: ColorConstants.primaryRed,
                    width: 1.5,
                  ),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 22,
              height: 22,
              margin: EdgeInsets.all(value ? 3 : 1.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                // Thumb: OFF -> primaryRed, ON -> white
                color: value ? Colors.white : ColorConstants.primaryRed,
                boxShadow: value ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ] : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
