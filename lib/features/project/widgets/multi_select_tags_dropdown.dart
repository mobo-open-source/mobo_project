import 'package:hugeicons/hugeicons.dart';
import 'package:flutter/material.dart';
import 'package:dropdown_search/dropdown_search.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/core/config/app_colors.dart';

/// Searchable multi-select dropdown that displays the chosen items (maps with
/// `name`) as removable chips. Used for picking task tags.
class MultiSelectTagsDropdown extends StatefulWidget {
  /// All selectable items; each map needs a `name` key.
  final List<Map<String, dynamic>> items;
  /// Items that are selected initially; re-applied when the list instance changes.
  final List<Map<String, dynamic>> initialValue;
  /// Called with the full list of selected items whenever the selection changes.
  final void Function(List<Map<String, dynamic>>) onSelectionChanged;
  final String hintText;
  final String title;
  final String? label;
  /// Forces dark or light styling; follows the theme when null.
  final bool? isDark;
  /// Whether the field is marked as required.
  final bool isRequired;

  const MultiSelectTagsDropdown({
    super.key,
    required this.items,
    required this.initialValue,
    required this.onSelectionChanged,
    this.hintText = 'Select Tags',
    this.title = 'Select Tags',
    this.label,
    this.isDark,
    this.isRequired = false,
  });

  @override
  State<MultiSelectTagsDropdown> createState() =>
      _MultiSelectTagsDropdownState();
}

class _MultiSelectTagsDropdownState extends State<MultiSelectTagsDropdown> {
  late List<Map<String, dynamic>> _selectedItems;
  final _key = GlobalKey<DropdownSearchState<Map<String, dynamic>>>();
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedItems = List.from(widget.initialValue);
  }

  @override
  void didUpdateWidget(MultiSelectTagsDropdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialValue != oldWidget.initialValue) {
      setState(() => _selectedItems = List.from(widget.initialValue));
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // Popup sizing. The popup is always exactly its max-height tall (the list
  // fills the leftover space), so this estimate doubles as its real height.
  static const double _headerH = 148;
  static const double _itemH = 52;
  static const double _maxH = 380;

  // Gap between the field and the popup, and margin kept from screen edges.
  static const double _popupGap = 6;
  static const double _edgeMargin = 12;

  double get _desiredPopupHeight =>
      (_headerH + widget.items.length * _itemH).clamp(180.0, _maxH);

  // Free space below / above the field, measured each time the popup is about
  // to open. dropdown_search always anchors its menu under the field and only
  // slides it down over the system gesture bar when it doesn't fit — so for a
  // field near the bottom of the screen we flip the menu above the field
  // ourselves (see `positionCallback` in build()).
  double? _spaceBelow;
  double _spaceAbove = 0;
  bool _openUpward = false;

  Future<bool> _measureSpace() async {
    // Measure the field itself (not this whole widget, which also includes
    // the label above it).
    final box = _key.currentContext?.findRenderObject();
    if (box is RenderBox && box.attached) {
      final media = MediaQuery.of(context);
      final fieldTop = box.localToGlobal(Offset.zero).dy;
      final fieldBottom = fieldTop + box.size.height;
      final below = media.size.height -
          media.padding.bottom -
          media.viewInsets.bottom -
          fieldBottom -
          _edgeMargin;
      final above = fieldTop - _popupGap - media.padding.top - _edgeMargin;
      setState(() {
        _spaceBelow = below;
        _spaceAbove = above;
        // Open above only when it doesn't fit below and there's more room up
        // there; otherwise keep the default downward behaviour.
        _openUpward = below < _desiredPopupHeight && above > below;
      });
      await WidgetsBinding.instance.endOfFrame;
    }
    return true;
  }

  bool _isSame(Map<String, dynamic> a, Map<String, dynamic> b) =>
      a['id'] == b['id'];

  List<Map<String, dynamic>> get _sortedItems => [
        ...widget.items
            .where((i) => _selectedItems.any((s) => _isSame(s, i))),
        ...widget.items
            .where((i) => !_selectedItems.any((s) => _isSame(s, i))),
      ];

  @override
  Widget build(BuildContext context) {
    final isDark =
        widget.isDark ?? Theme.of(context).brightness == Brightness.dark;

    double popupH = _desiredPopupHeight;
    if (_spaceBelow != null) {
      if (_openUpward) {
        // Shrink to the room above the field if it's tighter than the list.
        if (_spaceAbove < popupH) popupH = _spaceAbove;
      } else if (_spaceBelow! < popupH) {
        popupH = _spaceBelow!.clamp(180.0, popupH);
      }
    }
    final openUpward = _openUpward;

    Widget dropdown = DropdownSearch<Map<String, dynamic>>.multiSelection(
      key: _key,
      dropdownButtonProps: DropdownButtonProps(
        icon: HugeIcon(
          icon: HugeIcons.strokeRoundedArrowDown01,
          size: 20,
          color: isDark ? Colors.white70 : Colors.black87,
        ),
      ),
      items: _sortedItems,
      itemAsString: (item) => item['name'] ?? '',
      selectedItems: _selectedItems,
      compareFn: _isSame,
      onBeforePopupOpening: (_) async {
        _searchController.clear();
        return _measureSpace();
      },
      onChanged: (items) {
        setState(() => _selectedItems = items);
        widget.onSelectionChanged(items);
      },

      // ── Field chip display ───────────────────────────────────────────────
      dropdownBuilder: (context, selectedItems) {
        const int maxVisible = 2;
        final visibleItems = selectedItems.take(maxVisible).toList();
        final extraCount = selectedItems.length - maxVisible;

        return Container(
          constraints: const BoxConstraints(minHeight: 32),
          alignment: Alignment.centerLeft,
          child: selectedItems.isEmpty
              ? Text(
                  widget.hintText,
                  style: TextStyle(
                    color: Colors.grey[500],
                    fontStyle: FontStyle.italic,
                    fontWeight: FontWeight.w400,
                    fontSize: 14,
                  ),
                )
              : Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ...visibleItems.map((item) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          // Pale pink pill with a pink outline; on a dark
                          // field the tint is the brand colour at low alpha.
                          color: isDark
                              ? AppColors.primary.withValues(alpha: 0.18)
                              : AppColors.primaryTint,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.35),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              item['name'] ?? '',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(width: 4),
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                final updated =
                                    List<Map<String, dynamic>>.from(
                                        _selectedItems)
                                      ..removeWhere((s) => _isSame(s, item));
                                setState(() => _selectedItems = updated);
                                widget.onSelectionChanged(updated);
                              },
                              child: const Icon(
                                Icons.close,
                                size: 14,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    // Overflow count: plain brand-coloured text, no pill, so it
                    // reads as a continuation of the chips rather than another one.
                    if (extraCount > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          '+$extraCount More',
                          style: GoogleFonts.manrope(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                  ],
                ),
        );
      },

      // ── Field border (grey outline, primary on focus) ────────────────────
      dropdownDecoratorProps: DropDownDecoratorProps(
        dropdownSearchDecoration: InputDecoration(
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          filled: true,
          fillColor: AppColors.inputFill(isDark),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          focusedBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
            borderSide: BorderSide(color: AppColors.primary, width: 1.5),
          ),
          disabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
      ),

      // ── Popup ────────────────────────────────────────────────────────────
      popupProps: PopupPropsMultiSelection.menu(
        containerBuilder: (ctx, popupWidget) =>
            TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          builder: (context, value, child) => Opacity(
            opacity: value,
            child: Transform.translate(
              // Slide out from the field's edge: down when opening below,
              // up when opening above.
              offset: Offset(0, (openUpward ? 8 : -8) * (1 - value)),
              child: Transform.scale(
                scale: 0.96 + 0.04 * value,
                alignment: openUpward
                    ? Alignment.bottomCenter
                    : Alignment.topCenter,
                child: child,
              ),
            ),
          ),
          child: popupWidget,
        ),
        showSearchBox: false,
        searchFieldProps: TextFieldProps(controller: _searchController),
        showSelectedItems: true,
        menuProps: MenuProps(
          backgroundColor:
              isDark ? AppColors.dialogDark : Colors.white,
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          // Default placement is directly under the field. When the field is
          // near the bottom of the screen, anchor the popup's bottom edge just
          // above the field instead. The popup is exactly `popupH` tall (the
          // list flexes to fill it), so its top edge is a simple subtraction.
          positionCallback: openUpward
              ? (RenderBox field, RenderBox overlay) {
                  final topLeft =
                      field.localToGlobal(Offset.zero, ancestor: overlay);
                  final topRight = field.localToGlobal(
                    field.size.topRight(Offset.zero),
                    ancestor: overlay,
                  );
                  final bottom = topLeft.dy - _popupGap;
                  return RelativeRect.fromSize(
                    Rect.fromLTRB(
                        topLeft.dx, bottom - popupH, topRight.dx, bottom),
                    overlay.size,
                  );
                }
              : null,
        ),
        constraints: BoxConstraints(maxHeight: popupH),
        onItemAdded: (selectedItems, _) {
          final updated = List<Map<String, dynamic>>.from(selectedItems);
          setState(() => _selectedItems = updated);
          widget.onSelectionChanged(updated);
        },
        onItemRemoved: (selectedItems, _) {
          final updated = List<Map<String, dynamic>>.from(selectedItems);
          setState(() => _selectedItems = updated);
          widget.onSelectionChanged(updated);
        },
        validationWidgetBuilder: (context, _) => const SizedBox.shrink(),

        // ── Popup header: title + search + Done ──────────────────────────
        title: Container(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: isDark
                    ? Colors.grey[700]!
                    : const Color(0xFFE0E0E0),
                width: 0.8,
              ),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Text(
                  widget.title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: TextField(
                  controller: _searchController,
                  style: TextStyle(
                    color: isDark
                        ? Colors.white
                        : const Color(0xFF1E1E1E),
                    fontWeight: FontWeight.w400,
                    fontSize: 14,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Search...',
                    hintStyle:
                        TextStyle(color: Colors.grey[400], fontSize: 14),
                    filled: true,
                    fillColor: isDark
                        ? AppColors.searchDark
                        : const Color(0xFFF3F4F6),
                    prefixIcon: Icon(
                      Icons.search,
                      size: 20,
                      color: isDark
                          ? Colors.grey[400]
                          : Colors.grey[600],
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    GestureDetector(
                      onTap: _selectedItems.isEmpty
                          ? null
                          : () {
                              // The open popup keeps its own internal
                              // selection copy (seeded once when it opened),
                              // separate from this field's state — clearing
                              // here can't un-check its already-rendered
                              // checkboxes. Close it too so the field and
                              // popup can never disagree; reopening shows
                              // the now-empty selection correctly.
                              _key.currentState?.clear();
                              _searchController.clear();
                              _key.currentState?.closeDropDownSearch();
                            },
                      child: Text(
                        'Clear All',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: _selectedItems.isEmpty
                              ? Colors.grey[400]
                              : (isDark ? Colors.white70 : Colors.black54),
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () {
                        _searchController.clear();
                        _key.currentState?.closeDropDownSearch();
                      },
                      child: const Text(
                        'Done',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        selectionWidget: (context, item, isSelected) =>
            const SizedBox.shrink(),

        // ── Item row: text left, primary checkbox right ───────────────────
        itemBuilder: (context, item, isSelected) {
          final index = _sortedItems.indexOf(item);
          final delay = (index < 0 ? 0 : index) * 30;
          return TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: Duration(milliseconds: 160 + delay),
            curve: Curves.easeOut,
            builder: (context, value, child) => Opacity(
              opacity: value,
              child: Transform.translate(
                offset: Offset(0, 10 * (1 - value)),
                child: child,
              ),
            ),
            child: Container(
              // Selection shows only on the checkbox; the row itself keeps
              // the plain look, unlike the single-select dropdowns.
              padding: const EdgeInsets.only(
                  left: 16, right: 4, top: 4, bottom: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      item['name'] ?? '',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.normal,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                  ),
                  Checkbox(
                    value: isSelected,
                    onChanged: null,
                    checkColor: Colors.white,
                    fillColor:
                        WidgetStateProperty.resolveWith<Color>(
                      (states) =>
                          states.contains(WidgetState.selected)
                              ? AppColors.primary
                              : Colors.transparent,
                    ),
                    side: const BorderSide(
                      color: AppColors.primary,
                      width: 1.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (widget.label == null) return dropdown;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: widget.label,
            style: GoogleFonts.manrope(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white70 : const Color(0xFF7F7F7F),
            ),
            children: widget.isRequired
                ? const [
                    TextSpan(
                      text: ' *',
                      style: TextStyle(
                        color: AppColors.error,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ]
                : null,
          ),
        ),
        const SizedBox(height: 8),
        dropdown,
      ],
    );
  }
}
