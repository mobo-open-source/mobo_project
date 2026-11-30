import 'package:flutter/material.dart';

// Status palette (source: sales-app quotation/invoice list screens —
// Flutter Material defaults, do NOT swap for custom hex).
const statusGreen  = Colors.green;  // #4CAF50 — done / sale / paid / in_payment
const statusBlue   = Colors.blue;   // #2196F3 — assigned / sent
const statusOrange = Colors.orange; // #FF9800 — waiting / confirmed / partial
const statusRed    = Colors.red;    // #F44336 — cancel
const statusGrey   = Colors.grey;   // #9E9E9E — draft / expired / blocked / fallback
const statusPurple = Colors.purple; // #9C27B0 — payment reversed (invoice-only)
const statusAmber  = Colors.amber;  // #FFC107 — payment invoicing_legacy (invoice-only)

/// Reusable status badge widget for displaying states with colors.
/// Light: background = color at 10% alpha, text = full-strength color, w600.
/// Dark: background = white at 15% alpha, text = white, bold.
/// Shape: pill, radius 12, padding horizontal 9 / vertical 4, font size 11.
class StatusBadge extends StatelessWidget {
  final String status;
  final StatusBadgeStyle? style;

  const StatusBadge({
    super.key,
    required this.status,
    this.style,
  });

  factory StatusBadge.transfer(String state) =>
      StatusBadge(status: state, style: _getTransferStyle(state));

  factory StatusBadge.order(String state) =>
      StatusBadge(status: state, style: _getOrderStyle(state));

  factory StatusBadge.invoice(String state) =>
      StatusBadge(status: state, style: _getInvoiceStyle(state));

  static StatusBadgeStyle _getTransferStyle(String state) {
    switch (state.toLowerCase()) {
      case 'done':
        return StatusBadgeStyle(label: 'Done',      color: statusGreen);
      case 'assigned':
        return StatusBadgeStyle(label: 'Ready',     color: statusBlue);
      case 'waiting':
      case 'confirmed':
        return StatusBadgeStyle(label: 'Waiting',   color: statusOrange);
      case 'cancel':
      case 'cancelled':
        return StatusBadgeStyle(label: 'Cancelled', color: statusRed);
      case 'draft':
        return StatusBadgeStyle(label: 'Draft',     color: statusGrey);
      default:
        return StatusBadgeStyle(
          label: state[0].toUpperCase() + state.substring(1),
          color: statusGrey,
        );
    }
  }

  static StatusBadgeStyle _getOrderStyle(String state) {
    switch (state.toLowerCase()) {
      case 'sale':
      case 'done':
        return StatusBadgeStyle(label: state == 'sale' ? 'Sale Order' : 'Done',
            color: statusGreen);
      case 'sent':
        return StatusBadgeStyle(label: 'Sent',      color: statusBlue);
      case 'cancel':
        return StatusBadgeStyle(label: 'Cancelled', color: statusRed);
      case 'draft':
        return StatusBadgeStyle(label: 'Draft',     color: statusGrey);
      default:
        return StatusBadgeStyle(label: state, color: statusGrey);
    }
  }

  static StatusBadgeStyle _getInvoiceStyle(String state) {
    switch (state.toLowerCase()) {
      case 'paid':
      case 'in_payment':
        return StatusBadgeStyle(label: 'Paid',      color: statusGreen);
      case 'posted':
        return StatusBadgeStyle(label: 'Posted',    color: statusBlue);
      case 'partial':
        return StatusBadgeStyle(label: 'Partial',   color: statusOrange);
      case 'reversed':
        return StatusBadgeStyle(label: 'Reversed',  color: statusPurple);
      case 'invoicing_legacy':
        return StatusBadgeStyle(label: 'Legacy',    color: statusAmber);
      case 'cancel':
        return StatusBadgeStyle(label: 'Cancelled', color: statusRed);
      case 'draft':
      case 'expired':
      case 'blocked':
        return StatusBadgeStyle(label: 'Draft',     color: statusGrey);
      default:
        return StatusBadgeStyle(label: state, color: statusGrey);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final s = style ?? StatusBadgeStyle(label: status, color: statusGrey);

    final fgColor = isDark ? Colors.white : s.color;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.15)
            : s.color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (s.icon != null) ...[
            Icon(s.icon, size: 13, color: fgColor),
            const SizedBox(width: 4),
          ],
          Text(
            s.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isDark ? FontWeight.bold : FontWeight.w600,
              color: fgColor,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}

class StatusBadgeStyle {
  final String label;
  final Color color;
  final IconData? icon;

  const StatusBadgeStyle({
    required this.label,
    required this.color,
    this.icon,
  });
}
