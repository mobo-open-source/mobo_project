import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:mobo_project/core/utils/color_constants.dart';

/// Represents a single filter option (checkbox, chip, dropdown, range, etc.)
class FilterOption {
  /// Option label. Also used to derive the key (lower-cased, spaces replaced by underscores) in the map passed to onApply.
  final String title;
  /// Optional secondary text shown under the title.
  final String? subtitle;
  /// Whether the option is switched on.
  bool value;
  /// Kind of option (defaults to 'checkbox'). Copied with the option but not read by the sheet itself.
  final String? type;
  /// Choices for list-style options. Copied with the option but not read by the sheet itself.
  final List<Map<String, dynamic>>? options;
  /// Range metadata for range-style options. Copied with the option but not read by the sheet itself.
  final Map<String, dynamic>? rangeData;
  /// Extra value chosen for the option, for example a date or a unit such as 'day'.
  dynamic selectedValue;

  FilterOption({
    required this.title,
    this.subtitle,
    required this.value,
    this.type = 'checkbox',
    this.options,
    this.rangeData,
    this.selectedValue,
  });
}

/// Logical grouping of related filter options (e.g. "Status", "Date", "Salesperson")
class FilterGroup {
  /// Group heading, also used as a key prefix in the applied map.
  final String title;
  /// Options belonging to this group.
  final List<FilterOption> options;
  /// Whether the group is expanded in the sheet.
  bool isExpanded;

  FilterGroup({
    required this.title,
    required this.options,
    this.isExpanded = false,
  });
}

/// Advanced filter bottom sheet with tabs: Filters + Group By
class PremiumFilterBottomSheet extends StatefulWidget {
  /// Groups shown on the Filters tab.
  final List<FilterGroup> filterGroups;
  /// Groups shown on the Group By tab.
  final List<FilterGroup> groupByOptions;
  /// Called with the chosen values when the user applies. Keys are `<group>_<option>` (lower-case, underscores) mapped to the
  /// option's on/off value, plus `<group>_<option>_value` for options with a [FilterOption.selectedValue].
  final Function(Map<String, dynamic>) onApply;
  /// Heading shown at the top of the sheet.
  final String title;
  /// Accent colour used for the sheet's selected states and highlights.
  final Color primaryColor;

  const PremiumFilterBottomSheet({
    super.key,
    required this.filterGroups,
    this.groupByOptions = const [],
    required this.onApply,
    this.title = 'Filters',
    this.primaryColor = ColorConstants.primaryRed,
  });

  /// Convenience method to show the bottom sheet
  /// Shows the sheet as a modal bottom sheet.
  static void show({
    required BuildContext context,
    required List<FilterGroup> filterGroups,
    List<FilterGroup> groupByOptions = const [],
    required Function(Map<String, dynamic>) onApply,
    String title = 'Filters',
    Color primaryColor = ColorConstants.primaryRed,
  }) {
    showModalBottomSheet(
      isScrollControlled: true,
      context: context,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) {
        return PremiumFilterBottomSheet(
          filterGroups: filterGroups,
          groupByOptions: groupByOptions,
          onApply: onApply,
          title: title,
          primaryColor: primaryColor,
        );
      },
    );
  }

  @override
  State<PremiumFilterBottomSheet> createState() =>
      _PremiumFilterBottomSheetState();
}

class _PremiumFilterBottomSheetState extends State<PremiumFilterBottomSheet>
    with TickerProviderStateMixin {
  /// Working copy of [filterGroups]; edits are only reported on apply.
  late List<FilterGroup> _tempFilterGroups;
  /// Working copy of [groupByOptions].
  late List<FilterGroup> _tempGroupByOptions;
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      setState(() {});
    });

    _tempFilterGroups = widget.filterGroups.map((group) {
      return FilterGroup(
        title: group.title,
        isExpanded: group.isExpanded,
        options: group.options.map((option) {
          return FilterOption(
            title: option.title,
            subtitle: option.subtitle,
            value: option.value,
            type: option.type,
            options: option.options,
            rangeData: option.rangeData,
            selectedValue: option.selectedValue,
          );
        }).toList(),
      );
    }).toList();

    _tempGroupByOptions = widget.groupByOptions.map((group) {
      return FilterGroup(
        title: group.title,
        isExpanded: group.isExpanded,
        options: group.options.map((option) {
          return FilterOption(
            title: option.title,
            subtitle: option.subtitle,
            value: option.value,
            type: option.type,
            options: option.options,
            rangeData: option.rangeData,
            selectedValue: option.selectedValue,
          );
        }).toList(),
      );
    }).toList();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Map<String, dynamic> _collectValues() {
    Map<String, dynamic> result = {};

    for (var group in _tempFilterGroups) {
      String groupPrefix = '${group.title.toLowerCase().replaceAll(' ', '_')}_';
      for (var option in group.options) {
        String key = option.title.toLowerCase().replaceAll(' ', '_');
        result['$groupPrefix$key'] = option.value;
        if (option.selectedValue != null) {
          result['${groupPrefix}${key}_value'] = option.selectedValue;
        }
      }
    }

    for (var group in _tempGroupByOptions) {
      String groupPrefix = '${group.title.toLowerCase().replaceAll(' ', '_')}_';
      for (var option in group.options) {
        String key = option.title.toLowerCase().replaceAll(' ', '_');
        result['$groupPrefix$key'] = option.value;
        if (option.selectedValue != null) {
          result['${groupPrefix}${key}_value'] = option.selectedValue;
        }
      }
    }

    return result;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      height: MediaQuery.of(context).size.height * 0.8,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.grey[50],
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(16),
        ),
      ),
      // Transparent Material so the tiles' ink splashes paint above the sheet
      // colour instead of on the Material underneath it.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.only(top: 12, bottom: 8),
              child: Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.grey[700] : Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            _buildHeader(isDark),
            _buildTabBar(isDark),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [_buildFiltersTab(isDark), _buildGroupByTab(isDark)],
              ),
            ),
            _buildBottomActions(isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(bool isDark) {
    // Spacing: the title row sits straight
    // under the drag handle (no extra vertical padding — the close button is
    // already 48dp tall), 8dp above the tab bar, and starts on the same 16dp
    // line as the tab bar below it.
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              widget.title,
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black87,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(
              Icons.close,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
            splashRadius: 20,
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar(bool isDark) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[900] : Colors.grey[100],
        borderRadius: BorderRadius.circular(12),
      ),
      child: TabBar(
        controller: _tabController,
        indicator: BoxDecoration(
          color: widget.primaryColor,
          borderRadius: BorderRadius.circular(10),
        ),
        indicatorPadding: const EdgeInsets.all(4),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelColor: Colors.white,
        unselectedLabelColor: isDark ? Colors.grey[500] : Colors.grey[600],
        labelStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
        unselectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 14,
        ),
        splashFactory: NoSplash.splashFactory,
        overlayColor: WidgetStateProperty.all(Colors.transparent),
        tabs: const [
          Tab(height: 48, text: 'Filter'),
          Tab(height: 48, text: 'Group By'),
        ],
        onTap: (index) {
          setState(() {});
        },
      ),
    );
  }

  Widget _buildFiltersTab(bool isDark) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildActiveSelections(isDark),
          ...List.generate(_tempFilterGroups.length, (groupIndex) {
            return _buildFilterGroup(groupIndex, isDark);
          }),
        ],
      ),
    );
  }

  Widget _buildActiveSelections(bool isDark) {
    List<Widget> activeChips = [];

    for (var group in _tempFilterGroups) {
      int count = 0;
      for (var option in group.options) {
        if (option.value == true) count++;
      }
      if (count > 0) {
        activeChips.add(
          _buildActiveChip(
            label: '${group.title} ($count)',
            isDark: isDark,
            onRemove: () {
              setState(() {
                for (var opt in group.options) {
                  opt.value = false;
                }
              });
            },
          ),
        );
      }
    }

    if (activeChips.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Active Filters',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: widget.primaryColor,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: activeChips,
          ),
        ],
      ),
    );
  }

  Widget _buildActiveChip({
    required String label,
    required bool isDark,
    required VoidCallback onRemove,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: widget.primaryColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: widget.primaryColor.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: widget.primaryColor,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: onRemove,
            child: Icon(
              Icons.close,
              size: 14,
              color: widget.primaryColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterGroup(int groupIndex, bool isDark) {
    final group = _tempFilterGroups[groupIndex];
    final isDateField = group.title.toLowerCase().contains('date');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 24, 0, 12),
          child: Text(
            group.title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
        ),
        if (isDateField)
          _buildDateRangeGroup(group, isDark)
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: group.options.asMap().entries.map((entry) {
              return _buildChipOption(groupIndex, entry.key, isDark);
            }).toList(),
          ),
      ],
    );
  }

  Widget _buildDateRangeGroup(FilterGroup group, bool isDark) {
    return Column(
      children: group.options.map((option) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _buildDateInput(
            label: option.title,
            value: option.selectedValue,
            isDark: isDark,
            onTap: () async {
              final date = await showDatePicker(
                context: context,
                initialDate: option.selectedValue ?? DateTime.now(),
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
                builder: (context, child) {
                  return Theme(
                    data: Theme.of(context).copyWith(
                      colorScheme: ColorScheme.light(
                        primary: widget.primaryColor,
                        onPrimary: Colors.white,
                        onSurface: isDark ? Colors.white : Colors.black,
                      ),
                      dialogBackgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                    ),
                    child: child!,
                  );
                },
              );
              if (date != null) {
                setState(() {
                  option.selectedValue = date;
                  option.value = true;
                });
              }
            },
            onClear: () {
              setState(() {
                option.selectedValue = null;
                option.value = false;
              });
            },
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDateInput({
    required String label,
    required dynamic value,
    required bool isDark,
    required VoidCallback onTap,
    required VoidCallback onClear,
  }) {
    final displayValue = value is DateTime
        ? DateFormat('MMM dd, yyyy').format(value)
        : 'Select $label';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? Colors.grey[900] : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isDark ? Colors.grey[800]! : Colors.grey[200]!),
        ),
        child: Row(
          children: [
            HugeIcon(
              icon: HugeIcons.strokeRoundedCalendar03,
              size: 20,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                displayValue,
                style: TextStyle(
                  color: value != null
                      ? (isDark ? Colors.white : Colors.black87)
                      : Colors.grey[400],
                  fontSize: 14,
                ),
              ),
            ),
            if (value != null)
              GestureDetector(
                onTap: onClear,
                child: Icon(
                  Icons.close,
                  size: 16,
                  color: Colors.grey[400],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildChipOption(int groupIndex, int optionIndex, bool isDark) {
    final option = _tempFilterGroups[groupIndex].options[optionIndex];

    return ChoiceChip(
      label: Text(
        option.title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: option.value ? FontWeight.w600 : FontWeight.w400,
          color: option.value
              ? Colors.white
              : (isDark ? Colors.grey[300] : Colors.black87),
        ),
      ),
      selected: option.value,
      selectedColor: widget.primaryColor,
      backgroundColor: widget.primaryColor.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: option.value
              ? widget.primaryColor
              : (isDark ? Colors.grey[800]! : Colors.grey[300]!),
        ),
      ),
      onSelected: (val) {
        setState(() {
          option.value = val;
        });
      },
      showCheckmark: false,
    );
  }

  Widget _buildGroupByTab(bool isDark) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Group by',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : Colors.grey[800],
            ),
          ),
          const SizedBox(height: 16),
          _buildNoneGroupByOption(isDark),
          const SizedBox(height: 8),
          Divider(color: isDark ? Colors.grey[800] : Colors.grey[200]),
          ...List.generate(_tempGroupByOptions.length, (groupIndex) {
            return _buildGroupByGroup(groupIndex, isDark);
          }),
        ],
      ),
    );
  }

  Widget _buildNoneGroupByOption(bool isDark) {
    bool isNoneSelected = true;
    for (var group in _tempGroupByOptions) {
      for (var option in group.options) {
        if (option.value == true) {
          isNoneSelected = false;
          break;
        }
      }
    }

    return RadioListTile<bool>(
      title: Text(
        'None',
        style: TextStyle(
          color: isDark ? Colors.white : Colors.black87,
          fontWeight: FontWeight.w500,
        ),
      ),
      subtitle: Text(
        'Display as a simple list',
        style: TextStyle(
          color: isDark ? Colors.grey[500] : Colors.grey[600],
          fontSize: 12,
        ),
      ),
      value: true,
      groupValue: isNoneSelected,
      onChanged: (value) {
        setState(() {
          for (var group in _tempGroupByOptions) {
            for (var option in group.options) {
              option.value = false;
            }
          }
        });
      },
      activeColor: widget.primaryColor,
      contentPadding: EdgeInsets.zero,
    );
  }

  Widget _buildGroupByGroup(int groupIndex, bool isDark) {
    final group = _tempGroupByOptions[groupIndex];
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (group.title.isNotEmpty && group.title != 'Group By')
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              group.title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
          ),
        ...group.options.asMap().entries.map((entry) {
          final option = entry.value;
          final isDateField = option.title.toLowerCase().contains('date') || 
                            option.title.toLowerCase().contains('deadline') ||
                            option.title.toLowerCase().contains('last stage');

          return Column(
            children: [
              RadioListTile<String>(
                title: Text(
                  option.title,
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                subtitle: option.subtitle != null
                    ? Text(
                        option.subtitle!,
                        style: TextStyle(
                          color: isDark ? Colors.grey[500] : Colors.grey[600],
                          fontSize: 12,
                        ),
                      )
                    : null,
                value: option.title,
                groupValue: _getSelectedGroupByTitle(),
                onChanged: (value) {
                  setState(() {
                    for (var g in _tempGroupByOptions) {
                      for (var opt in g.options) {
                        opt.value = opt.title == value;
                        if (opt.value && isDateField) {
                          opt.selectedValue ??= 'day';
                        }
                      }
                    }
                  });
                },
                activeColor: widget.primaryColor,
                contentPadding: EdgeInsets.zero,
              ),
              if (option.value && isDateField)
                Padding(
                  padding: const EdgeInsets.only(left: 32, bottom: 16),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: ['Year', 'Quarter', 'Month', 'Week', 'Day'].map((unit) {
                      final selected = option.selectedValue == unit.toLowerCase();
                      return ChoiceChip(
                        label: Text(
                          unit,
                          style: TextStyle(
                            fontSize: 12,
                            color: selected ? Colors.white : (isDark ? Colors.grey[300] : Colors.black87),
                            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                        selected: selected,
                        onSelected: (val) {
                          if (val) {
                            setState(() {
                              option.selectedValue = unit.toLowerCase();
                            });
                          }
                        },
                        selectedColor: widget.primaryColor,
                        backgroundColor: widget.primaryColor.withValues(alpha: 0.08),
                        showCheckmark: false,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: BorderSide(
                            color: selected
                                ? widget.primaryColor
                                : (isDark ? Colors.grey[800]! : Colors.grey[300]!),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
            ],
          );
        }),
      ],
    );
  }

  String? _getSelectedGroupByTitle() {
    for (var group in _tempGroupByOptions) {
      for (var option in group.options) {
        if (option.value) return option.title;
      }
    }
    return null;
  }

  Widget _buildBottomActions(bool isDark) {
    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: 20 + MediaQuery.of(context).padding.bottom,
        top: 20,
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.grey[50],
        border: Border(
          top: BorderSide(
            color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 52,
              child: OutlinedButton(
                onPressed: () {
                  for (var group in _tempFilterGroups) {
                    for (var opt in group.options) {
                      opt.value = false;
                      opt.selectedValue = null;
                    }
                  }
                  for (var group in _tempGroupByOptions) {
                    for (var opt in group.options) {
                      opt.value = false;
                      opt.selectedValue = null;
                    }
                  }
                  widget.onApply(_collectValues());
                  Navigator.pop(context);
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: widget.primaryColor,
                  side: BorderSide(color: widget.primaryColor, width: 1.5),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Clear All',
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: () {
                  widget.onApply(_collectValues());
                  Navigator.pop(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: widget.primaryColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: const Text(
                  'Apply',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
