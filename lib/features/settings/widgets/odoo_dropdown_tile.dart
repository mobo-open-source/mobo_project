import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_dropdown_option_tile.dart';

/// Settings list row for choosing one value from options loaded from Odoo (language, currency, timezone),
/// with a loading state and a "last updated" hint.
class OdooDropdownTile extends StatelessWidget {
  final String title;
  final String subtitle;
  /// HugeIcons icon data shown at the start of the row.
  final List<List<dynamic>> icon;
  /// Currently selected value, matched against each option's [valueKey].
  final String? selectedValue;
  /// Available options as maps containing [displayKey] and [valueKey].
  final List<Map<String, dynamic>> options;
  final bool isLoading;
  /// Called with the chosen option's [valueKey] value.
  final Function(String?) onChanged;
  /// Key in each option map holding the text to show.
  final String displayKey;
  /// Key in each option map holding the value to select.
  final String valueKey;
  /// When the options were last refreshed, shown as a relative time.
  final DateTime? lastUpdated;

  const OdooDropdownTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selectedValue,
    required this.options,
    required this.isLoading,
    required this.onChanged,
    required this.displayKey,
    required this.valueKey,
    this.lastUpdated,
  });

  String _formatLastUpdated(DateTime? dt) {
    if (dt == null) return '';
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} hr ago';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Ensure the currently selected value exists in the options list
    final bool hasCurrent = options.any(
      (option) => option[valueKey] == selectedValue,
    );
    final List<Map<String, dynamic>> effectiveOptions = hasCurrent
        ? options
        : [
            {valueKey: selectedValue, displayKey: selectedValue},
            ...options,
          ];

    return ListTile(
      leading: HugeIcon(
        icon:
        icon,
        color: isDark ? Colors.grey[400] : Colors.black,
        size: 22,
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.w500,
          color: isDark ? Colors.white : Colors.black87,
        ),
        overflow: TextOverflow.ellipsis,
        maxLines: 1,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          if (lastUpdated != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Last updated • ${_formatLastUpdated(lastUpdated)}',
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.grey[500] : Colors.grey[500],
                ),
              ),
            ),
        ],
      ),
      trailing: (isLoading && options.isEmpty)
          ? const SizedBox(
              width: 140,
              height: 32,
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          : SizedBox(
              width: MediaQuery.of(context).size.width * .35,
              child: MoboDropdownMenu.coreDropdown(
                context,
                child: DropdownButton<String>(
                icon: HugeIcon(icon: HugeIcons.strokeRoundedArrowDown01, size: 18, color: isDark ? Colors.grey[400]! : Colors.grey[600]!),
                dropdownColor: isDark ? Colors.grey[900]! : Colors.white,
                isExpanded: true,
                value:
                    effectiveOptions.any(
                      (option) => option[valueKey] == selectedValue,
                    )
                    ? selectedValue
                    : null,
                onChanged: onChanged,
                underline: const SizedBox(),
                selectedItemBuilder: (context) {
                  return effectiveOptions.map((option) {
                    final String displayText =
                        (option[displayKey] ?? option[valueKey] ?? '')
                            .toString();
                    return Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        displayText,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                        maxLines: 1,
                      ),
                    );
                  }).toList();
                },
                // The picked option is highlighted in the brand colour in the
                // menu; the closed field keeps its own selectedItemBuilder.
                items: MoboDropdownMenu.highlightSelected(
                  effectiveOptions.map((Map<String, dynamic> option) {
                    final String displayText =
                        (option[displayKey] ?? option[valueKey] ?? '')
                            .toString();

                    return DropdownMenuItem<String>(
                      value: option[valueKey],
                      child: Text(
                        displayText,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                        maxLines: 1,
                      ),
                    );
                  }).toList(),
                  selectedValue,
                  showCheck: false,
                ),
              ),
              ),
            ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    );
  }
}
