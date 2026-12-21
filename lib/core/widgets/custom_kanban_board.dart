import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:drag_and_drop_lists/drag_and_drop_lists.dart';
import 'package:hugeicons/hugeicons.dart';
import '../shared/widgets/shimmer_loading.dart';
import '../config/app_colors.dart';

/// Horizontally scrolling kanban board with drag-and-drop between stage columns, pinned column
/// headers, pull-to-refresh and a shimmer skeleton while loading. Items whose stage is not in [stages] are
/// collected in an extra 'None' column.
/// Dropping an item on another column calls [onReorder]; moves within a column are ignored.
class CustomKanbanBoard<T> extends StatefulWidget {
  /// All items to place on the board.
  final List<T> data;
  /// Stage columns in display order; each map needs an integer `id` and a `name`.
  final List<Map<String, dynamic>> stages;
  /// Returns the stage name of an item.
  final String Function(T) getStageName;
  /// Returns the id of the stage an item belongs to; used to group items into columns.
  final int Function(T) getStageId;
  /// Builds the card for one item.
  final Widget Function(T) itemBuilder;
  /// Called with the dropped item, the target stage id and the target stage name.
  final Function(T, int, String) onReorder;
  /// Called on pull-to-refresh.
  final VoidCallback? onRefresh;
  /// Shows the loading skeleton instead of the columns.
  final bool isLoading;
  final Widget Function(int stageId, String stageName, List<T> items)?
  /// Replaces the default column header content (stage name pill and actions).
  headerBuilder;
  /// Called with the stage id when a column's '+' button is tapped. The button is hidden when null.
  final Function(int stageId)? onAddPressed;
  /// Called when the trailing 'add stage' column is tapped. The column is hidden when null.
  final VoidCallback? onAddStagePressed;
  /// Called with the stage id and 'edit' or 'delete' from a column's overflow menu. The menu is hidden when null.
  final Function(int stageId, String action)? onStageAction;

  const CustomKanbanBoard({
    super.key,
    required this.data,
    required this.stages,
    required this.getStageName,
    required this.getStageId,
    required this.itemBuilder,
    required this.onReorder,
    this.onRefresh,
    this.isLoading = false,
    this.headerBuilder,
    this.onAddPressed,
    this.onAddStagePressed,
    this.onStageAction,
  });

  @override
  State<CustomKanbanBoard<T>> createState() => _CustomKanbanBoardState<T>();
}

class _CustomKanbanBoardState<T> extends State<CustomKanbanBoard<T>> {
  final ScrollController _scrollController = ScrollController();
  Timer? _scrollTimer;
  List<DragAndDropList> _dragAndDropLists = [];
  Map<int, List<T>> _groupedData = {};
  List<Map<String, dynamic>> _orderedStages = [];

  @override
  void dispose() {
    _scrollTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  // Column width: phone columns fill most of the screen so one is clearly
  // primary; tablets keep a fixed 304dp to show multiple columns.
  double _columnWidth(BuildContext context) {
    final screen = MediaQuery.of(context).size.width;
    if (screen >= 600) return 304.0;
    return (screen - 80).floorToDouble().clamp(210.0, 285.0);
  }

  void _buildDragAndDropLists() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    _groupedData = {};
    for (var item in widget.data) {
      final stageId = widget.getStageId(item);
      _groupedData.putIfAbsent(stageId, () => []).add(item);
    }

    final knownStageIds = widget.stages.map((s) => s['id'] as int).toSet();
    final orphanedItems = _groupedData.entries
        .where((e) => !knownStageIds.contains(e.key))
        .expand((e) => e.value)
        .toList();

    _orderedStages = List.from(widget.stages);
    if (orphanedItems.isNotEmpty) {
      _orderedStages.add({'id': 0, 'name': 'None'});
      _groupedData[0] = orphanedItems;
    }

    final feedbackWidth = _columnWidth(context) - 16;

    _dragAndDropLists = _orderedStages.map((stage) {
      final stageId = stage['id'] as int;
      final items = _groupedData[stageId] ?? [];

      final dragItems = <DragAndDropItem>[
        ...items.map((item) {
          final dynamic dItem = item;
          final key = dItem is Map ? dItem['id'] : (dItem.id ?? item.hashCode);
          return DragAndDropItem(
            key: ValueKey('item_$key'),
            feedbackWidget: SizedBox(
              width: feedbackWidth,
              child: Material(
                elevation: 12,
                shadowColor: Colors.black54,
                borderRadius: BorderRadius.circular(12),
                color: Colors.transparent,
                child: Opacity(
                  opacity: 0.96,
                  child: Transform.scale(
                    scale: 1.03,
                    child: widget.itemBuilder(item),
                  ),
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: widget.itemBuilder(item),
            ),
          );
        }),
        // Bottom spacer — the drop target for an empty column. A column that
        // has cards doesn't need it (the cards are drop targets themselves),
        // and there it only left a blank strip under the last card.
        if (items.isEmpty) DragAndDropItem(child: const SizedBox(height: 16)),
      ];

      return DragAndDropList(
        key: ValueKey('list_$stageId'),
        // Under the last card the end-of-list drop target is trimmed from the
        // board's 20dp to 2dp, so with the card's own 6dp margin the gap below
        // the last card is 8dp — the same as the gap above the first one. An
        // empty column keeps the default target.
        lastTarget: items.isEmpty ? null : const SizedBox(height: 2),
        // The header is rendered as a separate, pinned overlay row above
        // this board (see build()) rather than in this per-list `header:`
        // slot — that slot lives *inside* the same scrolling Column as this
        // list's cards, so it would scroll away vertically with them
        // instead of staying fixed at the top of the column.
        header: const SizedBox.shrink(),
        children: dragItems,
        canDrag: false,
      );
    }).toList();

    if (widget.onAddStagePressed != null) {
      _dragAndDropLists.add(
        DragAndDropList(
          key: const ValueKey('list_add_stage'),
          canDrag: false,
          header: _buildAddStageHeader(isDark),
          children: [
            DragAndDropItem(canDrag: false, child: const SizedBox(height: 8)),
          ],
        ),
      );
    }
  }

  void _onItemReorder(
    int oldItemIndex,
    int oldListIndex,
    int newItemIndex,
    int newListIndex,
  ) {
    if (oldListIndex == newListIndex) return;

    if (oldListIndex >= _orderedStages.length ||
        newListIndex >= _orderedStages.length) {
      return;
    }

    final fromStage = _orderedStages[oldListIndex];
    final toStage = _orderedStages[newListIndex];

    final fromItems = _groupedData[fromStage['id']] ?? [];
    // oldItemIndex is 0-based into DragAndDropList.children (header is NOT
    // counted). An empty column's only child is its spacer, so guard against
    // an index past the real items.
    if (oldItemIndex >= fromItems.length) return;

    final movedItem = fromItems[oldItemIndex];

    HapticFeedback.mediumImpact();
    widget.onReorder(movedItem, toStage['id'], toStage['name']);
  }

  void _startAutoScroll(double deltaX) {
    const double scrollSpeed = 8.0;
    const double edgeThreshold = 80.0;
    final screenWidth = MediaQuery.of(context).size.width;

    _scrollTimer?.cancel();

    if (deltaX < edgeThreshold && _scrollController.offset > 0) {
      _scrollTimer = Timer.periodic(const Duration(milliseconds: 20), (t) {
        if (_scrollController.offset > 0) {
          _scrollController.jumpTo(_scrollController.offset - scrollSpeed);
        } else {
          t.cancel();
        }
      });
    } else if (deltaX > screenWidth - edgeThreshold &&
        _scrollController.offset < _scrollController.position.maxScrollExtent) {
      _scrollTimer = Timer.periodic(const Duration(milliseconds: 20), (t) {
        if (_scrollController.offset <
            _scrollController.position.maxScrollExtent) {
          _scrollController.jumpTo(_scrollController.offset + scrollSpeed);
        } else {
          t.cancel();
        }
      });
    }
  }

  void _stopAutoScroll() {
    _scrollTimer?.cancel();
    _scrollTimer = null;
  }

  Widget _buildHeaderContent(
    int stageId,
    String stageName,
    List<T> items,
    bool isDark,
  ) {
    final capitalizedName = stageName.isNotEmpty
        ? stageName[0].toUpperCase() + stageName.substring(1)
        : stageName;
    final columnWidth = _columnWidth(context);
    // Leave room for inner padding (14dp) + largest possible button set (58dp).
    final pillMaxWidth = (columnWidth - 72).clamp(100.0, 200.0);

    return Padding(
      padding: const EdgeInsets.only(left: 10, right: 4, top: 8, bottom: 8),
      child: SizedBox(
        height: 32,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: pillMaxWidth),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.92)
                      : Colors.black,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$capitalizedName  ${items.length}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.black : Colors.white,
                  ),
                ),
              ),
            ),
            const Spacer(),
            if (widget.onAddPressed != null)
              IconButton(
                onPressed: () => widget.onAddPressed!(stageId),
                padding: const EdgeInsets.all(4.0),
                constraints: const BoxConstraints(),
                icon: HugeIcon(
                  icon: HugeIcons.strokeRoundedAdd01,
                  size: 20,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
            if (widget.onStageAction != null) ...[
              const SizedBox(width: 2),
              PopupMenuButton<String>(
                color: isDark ? Colors.grey[900] : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 8,
                // A PopupMenuButton's own `constraints`/`padding` only size
                // the popup menu overlay, not the trigger itself — its
                // internal icon button keeps Material's default 48x48
                // minimum tap target regardless, which was the real source
                // of the large gap next to the "+" button (that one shrinks
                // correctly since a plain IconButton's `constraints` *does*
                // override its own size). Providing `child` instead of
                // `icon` bypasses that forced minimum so this hugs its
                // padding+icon exactly like the "+" button does.
                padding: EdgeInsets.zero,
                offset: const Offset(0, 36),
                onSelected: (action) => widget.onStageAction!(stageId, action),
                itemBuilder: (ctx) => [
                  PopupMenuItem<String>(
                    value: 'edit',
                    child: Row(
                      children: [
                        HugeIcon(
                          icon: HugeIcons.strokeRoundedPencilEdit02,
                          size: 20,
                          color: isDark ? Colors.white : Colors.black,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Edit',
                          style: TextStyle(
                            color: isDark ? Colors.white : Colors.black,
                            fontWeight: FontWeight.w500,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'delete',
                    child: Row(
                      children: [
                        HugeIcon(
                          icon: HugeIcons.strokeRoundedDelete02,
                          size: 20,
                          color: Colors.red,
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Delete',
                          style: TextStyle(
                            color: Colors.red,
                            fontWeight: FontWeight.w500,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                child: Padding(
                  padding: const EdgeInsets.all(4.0),
                  child: HugeIcon(
                    icon: HugeIcons.strokeRoundedMoreVertical,
                    size: 20,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAddStageHeader(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: InkWell(
        onTap: widget.onAddStagePressed,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? Colors.white : Colors.black,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.add,
                size: 16,
                color: isDark ? Colors.black : Colors.white,
              ),
              const SizedBox(width: 6),
              Text(
                'Add Stage',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.black : Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (widget.isLoading && widget.data.isEmpty) {
      // Mirror the real board's column sizing exactly: DragAndDropLists
      // renders each column (columnWidth - 12) wide starting at a left
      // inset of 6 (see the header-alignment comment below), so the
      // shimmer must use the same math — otherwise the columns are wider
      // than the real ones and there's a visible width jump on load.
      return Container(
        color: isDark ? AppColors.scaffoldDark : const Color(0xFFF7F7F7),
        child: ShimmerLoading.kanbanBoard(),
      );
    }

    _buildDragAndDropLists();

    if (_orderedStages.isEmpty) {
      return const Center(child: Text('No columns available'));
    }

    final columnWidth = _columnWidth(context);
    final bgColor = isDark ? AppColors.scaffoldDark : const Color(0xFFF7F7F7);
    // Lighter than the scaffold (0xFF212121) so the columns stay visible.
    final colColor = isDark ? const Color(0xFF2A2A2A) : Colors.white;

    return Container(
      color: bgColor,
      padding: const EdgeInsets.only(left: 8.0, right: 8.0, top: 16.0),
      child: Column(
        children: [
          // ── Pinned column headers ───────────────────────────────────
          // Stays fixed at the top of each column (only the cards below
          // scroll vertically) while tracking the body's horizontal scroll
          // *exactly* — not via a second, independently-scrolled widget
          // whose own content width/maxScrollExtent could drift from the
          // body's (that was the root cause of the header ending up
          // misaligned specifically at the far right edge). Instead this
          // just mirrors the body's real scroll offset as a raw pixel
          // translation, so the header's position is mathematically tied
          // to the body's at every point in the scroll, including the end.
          // Fixed to the header content's own height (matches
          // _buildHeaderContent: padding(top:8,bottom:8) + 32dp row = 48dp).
          // Needed so the OverflowBox below has a bounded height to report
          // to this Column — it only unbounds the *width* axis.
          SizedBox(
            height: 48,
            child: ClipRect(
              child: OverflowBox(
                // SingleChildScrollView used to give the header Row
                // unbounded width to lay out in; a bare Transform doesn't,
                // so without this the Row is squeezed into the Column's
                // bounded width and overflows for anything wider than one
                // screen (e.g. a long stage name) — this restores that same
                // unbounded-width layout behavior while ClipRect keeps only
                // the actual viewport-width slice visible.
                alignment: Alignment.centerLeft,
                minWidth: 0,
                maxWidth: double.infinity,
                child: AnimatedBuilder(
                  animation: _scrollController,
                  builder: (context, child) {
                    final offset = _scrollController.hasClients
                        ? _scrollController.offset
                        : 0.0;
                    return Transform.translate(
                      offset: Offset(-offset, 0),
                      child: child,
                    );
                  },
                  child: Padding(
                    // DragAndDropLists applies listPadding (horizontal: 6) as a
                    // Padding wrapper around each column *and* subtracts
                    // listPadding.horizontal from listWidth when sizing the
                    // content box (drag_and_drop_list.dart line 105). Net
                    // result: each card column is (columnWidth - 12) wide,
                    // starting at x = 6. Match that here so each header sits
                    // at the same unscrolled x-position as its column — since
                    // both are then shifted by the identical raw offset above,
                    // they stay aligned at every scroll position, not just
                    // proportionally close.
                    padding: const EdgeInsets.only(left: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (int i = 0; i < _orderedStages.length; i++) ...[
                          if (i > 0) const SizedBox(width: 12),
                          Container(
                            width: columnWidth - 12,
                            decoration: BoxDecoration(
                              color: colColor,
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(12),
                                topRight: Radius.circular(12),
                              ),
                            ),
                            child: widget.headerBuilder != null
                                ? widget.headerBuilder!(
                                    _orderedStages[i]['id'] as int,
                                    _orderedStages[i]['name'] as String,
                                    _groupedData[_orderedStages[i]['id']] ?? [],
                                  )
                                : _buildHeaderContent(
                                    _orderedStages[i]['id'] as int,
                                    _orderedStages[i]['name'] as String,
                                    _groupedData[_orderedStages[i]['id']] ?? [],
                                    isDark,
                                  ),
                          ),
                        ],
                        if (widget.onAddStagePressed != null) ...[
                          if (_orderedStages.isNotEmpty)
                            const SizedBox(width: 12),
                          SizedBox(
                            width: columnWidth - 12,
                            child: _buildAddStageHeader(isDark),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          // ── Scrollable kanban items ──────────────────────────────────
          Expanded(
            child: Listener(
              onPointerMove: (event) => _startAutoScroll(event.position.dx),
              onPointerUp: (event) => _stopAutoScroll(),
              child: RefreshIndicator(
                onRefresh: () async {
                  if (widget.onRefresh != null) widget.onRefresh!();
                },
                child: DragAndDropLists(
                  children: _dragAndDropLists,
                  onItemReorder: _onItemReorder,
                  onListReorder: (_, __) {},
                  axis: Axis.horizontal,
                  scrollController: _scrollController,
                  listPadding: const EdgeInsets.symmetric(horizontal: 6),
                  itemDivider: const Divider(
                    height: 4,
                    color: Colors.transparent,
                  ),
                  listDecoration: BoxDecoration(
                    color: colColor,
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(12),
                      bottomRight: Radius.circular(12),
                    ),
                  ),
                  listInnerDecoration: BoxDecoration(
                    color: colColor,
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(12),
                      bottomRight: Radius.circular(12),
                    ),
                  ),
                  lastItemTargetHeight: 20,
                  addLastItemTargetHeightToTop: false,
                  lastListTargetSize: 10,
                  listWidth: columnWidth,
                  itemDragOnLongPress: true,
                  itemGhostOpacity: 0.3,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
