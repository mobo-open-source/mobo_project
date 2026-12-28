import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Skeleton ("shimmer") loading, in the same restrained style as LinkedIn /
/// Facebook: content sections stay **plain white and static**; only the
/// placeholder bars and circles are very light grey and a soft highlight
/// sweeps across them (one sweep for the whole skeleton, so everything moves
/// in sync).
///
/// Usage: wrap a skeleton in [ShimmerLoading] and build it from white
/// containers plus [ShimmerLoading.box] / [ShimmerLoading.circle]. The
/// placeholders draw themselves (see [_ShimmerBar]); the wrapper only supplies
/// the shared animation — it never repaints the cards, so no card ever turns
/// grey.
///
/// Dark mode: screens build skeleton cards with `Colors.white`, so in dark mode
/// the wrapper maps the white cards to a dark surface with a colour filter, and
/// the bars use colours chosen to come out slightly lighter than the cards.
class ShimmerLoading extends StatelessWidget {
  /// Skeleton content built from static containers and [box] / [circle] placeholders.
  final Widget child;
  /// Whether to render with the dark-mode colour treatment.
  final bool isDark;

  const ShimmerLoading({
    super.key,
    required this.isDark,
    required this.child,
  });

  // Light mode bar colours (white card behind): very light grey with a soft,
  // slightly lighter highlight — like the reference style.
  static const Color _lightBase = Color(0xFFEDEEF0);
  static const Color _lightHighlight = Color(0xFFF8F8F9);

  // Dark mode: these are the colours BEFORE the inverting filter below
  // (out = 297 − in), so 0xEF → 0x3A and 0xE2 → 0x47 on a 0x2A card.
  static const Color _darkBase = Color(0xFFEFEFEF);
  static const Color _darkHighlight = Color(0xFFE2E2E2);

  // white (255) → 42 (0x2A); lighter input → darker output.
  static const ColorFilter _darkFilter = ColorFilter.matrix(<double>[
    -1, 0, 0, 0, 297, //
    0, -1, 0, 0, 297,
    0, 0, -1, 0, 297,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    // Nested wrapper (e.g. a card helper used inside a skeleton that is already
    // wrapped): reuse the outer one — one animation, one dark filter.
    if (_ShimmerScope.maybeOf(context) != null) return child;
    return _ShimmerHost(isDark: isDark, child: child);
  }

  /// Rounded rectangle placeholder.
  static Widget box({
    double? width,
    double height = 14,
    double radius = 8,
  }) =>
      _ShimmerBar(width: width, height: height, radius: radius);

  /// Circle placeholder.
  static Widget circle({double size = 40}) =>
      _ShimmerBar(width: size, height: size, circle: true);

  /// Mirrors TaskListTile exactly:
  /// margin:bottom:8, padding:all:14, radius:12
  /// → SizedBox(h:4) → title row [title h:18 | badge 84×22 r:12 | menu 32×32 r:6]
  /// → SizedBox(h:8) assignee h:15 → SizedBox(h:4) project h:15
  /// → SizedBox(h:4) → date row [label 90×15 | value 90×15] → SizedBox(h:4)
  static Widget taskTile({double bottomMargin = 8}) => Container(
        margin: EdgeInsets.only(bottom: bottomMargin),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            // Title row: [Expanded title] [status badge 84×22] [menu 32×32]
            // fontSize:15 title → rendered ~18px; badge px:9 py:4 fontSize:11 → ~22px
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: box(height: 18)),
                const SizedBox(width: 8),
                box(width: 84, height: 22, radius: 12),
                const SizedBox(width: 4),
                box(width: 32, height: 32, radius: 6),
              ],
            ),
            // Assignee: Padding(top:8) in real tile; fontSize:13 → ~15px
            const SizedBox(height: 8),
            box(width: 150, height: 15),
            // Project name: Padding(top:4) in real tile
            const SizedBox(height: 4),
            box(width: 120, height: 15),
            const SizedBox(height: 4),
            // "Created Date" label (left) + date value (right), both fontSize:13
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                box(width: 90, height: 15),
                box(width: 90, height: 15),
              ],
            ),
            const SizedBox(height: 4),
          ],
        ),
      );

  /// Mirrors TimesheetListTile exactly:
  /// margin:bottom:8, padding:all:14, radius:12
  /// → SizedBox(h:4) → title row [title h:18 | hours badge 48×22 r:12]
  /// → SizedBox(h:8) project h:15 → SizedBox(h:4) user h:15
  /// → SizedBox(h:4) → date row [label 90×15 | value 90×15] → SizedBox(h:4)
  /// The action menu never renders (isAdmin always false in list) and
  /// the PENDING badge is rare, so the common-case title row is title + badge only.
  static Widget timesheetTile() => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            // Title row: [Expanded title h:18] [hours badge 48×22 r:12]
            // fontSize:15 title → ~18px; badge px:9 py:4 fontSize:11 → ~22px tall,
            // ~48px wide ("2.50h" = 4 chars × ~8px + 18px padding)
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: box(height: 18)),
                const SizedBox(width: 8),
                box(width: 48, height: 22, radius: 12),
              ],
            ),
            // Project name: Padding(top:8) in real tile; fontSize:13 → ~15px
            const SizedBox(height: 8),
            box(width: 140, height: 15),
            // User name: Padding(top:4) in real tile
            const SizedBox(height: 4),
            box(width: 110, height: 15),
            const SizedBox(height: 4),
            // "Created Date" label (left) + date value (right), both fontSize:13
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                box(width: 90, height: 15),
                box(width: 90, height: 15),
              ],
            ),
            const SizedBox(height: 4),
          ],
        ),
      );

  /// Mirrors _projectCard in project_list_screen exactly:
  /// margin:bottom:8, padding:all:14, radius:12
  /// → SizedBox(h:4) → name row [name h:18 | stage badge 76×22 r:12]
  /// → SizedBox(h:8) partner h:15 → SizedBox(h:4) task-count h:15
  /// → SizedBox(h:6) tag chips (Wrap) → SizedBox(h:4) date row → SizedBox(h:4)
  static Widget projectCard() => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            // Name row: [Expanded name h:18] [stage badge 76×22 r:12]
            // fontSize:15 → ~18px; badge px:9 py:4 fontSize:11 → ~22px
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: box(height: 18)),
                const SizedBox(width: 8),
                box(width: 76, height: 22, radius: 12),
              ],
            ),
            // Partner name: Padding(top:8); fontSize:13 → ~15px
            const SizedBox(height: 8),
            box(width: 130, height: 15),
            // Task count: Padding(top:4); "N Tasks" text fontSize:13
            const SizedBox(height: 4),
            box(width: 60, height: 15),
            // Tag chips: SizedBox(h:6) + Wrap(spacing:5, runSpacing:4)
            // chip px:8 py:3 fontSize:11 → ~22px tall
            const SizedBox(height: 6),
            Row(
              children: [
                box(width: 65, height: 22, radius: 12),
                const SizedBox(width: 5),
                box(width: 52, height: 22, radius: 12),
              ],
            ),
            const SizedBox(height: 4),
            // "Created Date" label (left) + date value (right), both fontSize:13
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                box(width: 90, height: 15),
                box(width: 90, height: 15),
              ],
            ),
            const SizedBox(height: 4),
          ],
        ),
      );

  // Per-card variation for the list skeletons below, so the placeholder list
  // looks like real data (different title lengths, some cards with extra
  // badges / lines) instead of N identical copies.
  static const _titleWidths = [150.0, 200.0, 120.0, 230.0, 170.0, 140.0, 190.0];
  static const _lineWidths = [130.0, 170.0, 110.0, 200.0, 150.0, 120.0, 160.0];

  /// Timesheets-list card, like TimesheetListTile: title row [task name |
  /// hours pill (+ PENDING pill on some)], project line, user line, then
  /// "Created Date" (left) and the date (right).
  static Widget timesheetCard({
    required bool isDark,
    int index = 0,
  }) {
    final i = index % _titleWidths.length;
    final hasPending = i == 0;
    final hoursWidth = const [34.0, 40.0, 48.0][i % 3];
    return layered(
      isDark: isDark,
      radius: 12,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(child: box(width: _titleWidths[i], height: 18)),
              const SizedBox(width: 12),
              const Spacer(),
              box(width: hoursWidth, height: 24, radius: 12),
              if (hasPending) ...[
                const SizedBox(width: 6),
                box(width: 62, height: 22, radius: 8),
              ],
            ],
          ),
          const SizedBox(height: 12),
          box(width: _lineWidths[i], height: 14),
          // Some entries have no user line (offline / pending ones).
          if (!hasPending) ...[
            const SizedBox(height: 8),
            box(width: 96, height: 14),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              box(width: 88, height: 14),
              box(width: 78, height: 14),
            ],
          ),
        ],
      ),
    );
  }

  /// Projects-list card, like the real project card: name, customer (not on
  /// every project), "N Tasks", tag chips (not on every project), then
  /// "Created Date" (left) and the date (right).
  static Widget projectListCard({
    required bool isDark,
    int index = 0,
  }) {
    final i = index % _titleWidths.length;
    final hasCustomer = i % 3 != 2;
    final tagCount = const [0, 2, 1, 0, 2, 1, 0][i];
    return layered(
      isDark: isDark,
      radius: 12,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          box(width: _titleWidths[i] + 40, height: 18),
          if (hasCustomer) ...[
            const SizedBox(height: 10),
            box(width: _lineWidths[i], height: 14),
          ],
          const SizedBox(height: 8),
          box(width: 58, height: 14),
          if (tagCount > 0) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                for (var t = 0; t < tagCount; t++) ...[
                  if (t > 0) const SizedBox(width: 6),
                  box(width: t == 0 ? 78 : 62, height: 24, radius: 12),
                ],
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              box(width: 88, height: 14),
              box(width: 78, height: 14),
            ],
          ),
        ],
      ),
    );
  }

  /// Task list card, like TaskListTile: title (task name) + status pill + menu
  /// dots on the first row, then assignees, project, and "Created Date" with
  /// the date. Widths vary per [index] so a list looks like real data.
  static Widget taskListCard({
    required bool isDark,
    int index = 0,
  }) {
    final i = index % _titleWidths.length;
    final badgeWidth = const [92.0, 112.0, 84.0][i % 3];
    return layered(
      isDark: isDark,
      radius: 12,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Flexible so a long title bar shrinks instead of overflowing a
              // narrow card (360dp phones).
              Flexible(child: box(width: _titleWidths[i], height: 18)),
              const SizedBox(width: 12),
              const Spacer(),
              box(width: badgeWidth, height: 28, radius: 14),
              const SizedBox(width: 12),
              box(width: 5, height: 20, radius: 3),
            ],
          ),
          const SizedBox(height: 12),
          box(width: _lineWidths[i], height: 14),
          const SizedBox(height: 8),
          box(width: _lineWidths[(i + 2) % _lineWidths.length], height: 14),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              box(width: 88, height: 14),
              box(width: 78, height: 14),
            ],
          ),
        ],
      ),
    );
  }

  /// A shimmering card whose placeholders stay visible: the card background
  /// shimmers on a lighter layer *behind* the placeholders (siblings in a
  /// Stack, not nested — a nested ShaderMask would re-tint the inner layer).
  /// Use for cards that contain [box]/[circle] placeholders; don't wrap the
  /// result in another [ShimmerLoading].
  static Widget layered({
    required bool isDark,
    required Widget child,
    double radius = 16,
    double? height,
    EdgeInsetsGeometry? padding,
    EdgeInsetsGeometry? margin,
  }) =>
      ShimmerLoading(
        isDark: isDark,
        child: Container(
          height: height,
          margin: margin,
          padding: padding,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(radius),
            // hairline so a white card still reads on the off-white page
            border: Border.all(color: const Color(0xFFEEEEEE)),
          ),
          child: child,
        ),
      );

  /// Mirrors TaskKanbanTile: margin-bottom 6, padding 8, radius 12, 1px border
  /// → title row [2-line title | play 28 | menu 28] → project subtitle
  /// → bottom row [avatar 22 | spacer | 3 stars 18].
  static Widget kanbanCard() => Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE6E6E6)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      box(height: 15),
                      const SizedBox(height: 5),
                      box(width: 90, height: 15),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                box(width: 28, height: 28, radius: 14),
                const SizedBox(width: 4),
                box(width: 28, height: 28, radius: 14),
              ],
            ),
            const SizedBox(height: 6),
            box(width: 150, height: 12),
            const SizedBox(height: 10),
            Row(
              children: [
                circle(size: 22),
                const Spacer(),
                box(width: 18, height: 18, radius: 4),
                const SizedBox(width: 4),
                box(width: 18, height: 18, radius: 4),
                const SizedBox(width: 4),
                box(width: 18, height: 18, radius: 4),
              ],
            ),
          ],
        ),
      );

  /// One kanban column like the real board: a rounded container holding the
  /// stage header row [pill | spacer | add | menu] and [cards] task cards
  /// inset by 6.
  ///
  /// The container shimmers too, but on its own lighter shimmer layer *behind*
  /// the placeholders. A single shimmer over both would paint them the same
  /// grey and the cards would vanish into the container. (Layers are siblings
  /// in a Stack, not nested: a nested ShaderMask would re-tint the inner one.)
  /// Don't wrap this in another [ShimmerLoading].
  static Widget kanbanColumn({
    required double width,
    required bool isDark,
    int cards = 3,
    // Stage-name pill width and whether the header also has the "⋮" menu
    // (project kanban: "+" and "⋮"; Tasks tab: only "+").
    double pillWidth = 110,
    bool showStageMenu = true,
    EdgeInsetsGeometry margin = EdgeInsets.zero,
  }) =>
      ShimmerLoading(
        isDark: isDark,
        child: Container(
          width: width,
          margin: margin,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min, // as tall as its cards
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding:
                    const EdgeInsets.only(left: 10, right: 8, top: 8, bottom: 8),
                child: SizedBox(
                  height: 32,
                  child: Row(
                    children: [
                      box(width: pillWidth, height: 30, radius: 20),
                      const Spacer(),
                      box(width: 20, height: 20, radius: 6),
                      if (showStageMenu) ...[
                        const SizedBox(width: 10),
                        box(width: 20, height: 20, radius: 6),
                      ],
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 14),
                child: Column(
                  children: List.generate(cards, (_) => kanbanCard()),
                ),
              ),
            ],
          ),
        ),
      );

  /// Mirrors _buildTaskItem / _buildTimesheetItem in dashboard:
  /// padding:all:16, radius:16
  /// → Row: [icon box 40x40 radius:12] [SizedBox w:12] [Expanded Column([title h:14, SizedBox h:4, subtitle h:12])] [trailing]
  /// Pass [trailing] to mirror the real card's right-edge widget — the task
  /// item ends with a 28px play button, the timesheet item with an hours label.
  static Widget dashboardCard({Widget? trailing}) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            box(width: 40, height: 40, radius: 12),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  box(height: 14),
                  const SizedBox(height: 4),
                  box(width: 120, height: 12),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing,
            ],
          ],
        ),
      );

  /// A detail row (icon + label/value) used in detail screens.
  /// Mirrors _buildDetailRow: icon Container(padding:8 + 18px icon) = 34x34,
  /// gap 12, Column[label fontSize:13, SizedBox:2, value fontSize:15].
  static Widget detailRow({double bottomPadding = 16}) => Padding(
        padding: EdgeInsets.only(bottom: bottomPadding),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            box(width: 34, height: 34, radius: 8),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  box(width: 80, height: 13),
                  const SizedBox(height: 2),
                  box(height: 16),
                ],
              ),
            ),
          ],
        ),
      );

  /// A simple two-text detail row (label left, value right) — used by detail
  /// screens whose rows are a plain spaceBetween Row with no icon.
  static Widget detailTextRow({double bottomPadding = 12}) => Padding(
        padding: EdgeInsets.only(bottom: bottomPadding),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            box(width: 100, height: 13),
            box(width: 90, height: 13),
          ],
        ),
      );

  /// A form field placeholder (label + input box). [fieldHeight] lets a
  /// multi-line field (e.g. a notes text area) reserve more height.
  static Widget formField({double fieldHeight = 48}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          box(width: 100, height: 13),
          const SizedBox(height: 8),
          box(height: fieldHeight, radius: 12),
          const SizedBox(height: 20),
        ],
      );

  /// A horizontally-scrolling kanban board placeholder: [columns] columns the
  /// same width as the real board's columns (see CustomKanbanBoard) with the
  /// real header row and [cardsPerColumn] task cards. Handles its own shimmer
  /// (the column containers stay solid) — do NOT wrap it in [ShimmerLoading].
  static Widget kanbanBoard({
    // Cards per column — varied, like a real board, instead of identical
    // columns. The list length is the column count.
    List<int> cardsPerColumn = const [4, 3, 2],
    double? columnWidth,
    bool showStageMenu = true,
    List<double> pillWidths = const [96, 128, 84],
  }) =>
      Builder(
        builder: (context) {
          final screen = MediaQuery.of(context).size.width;
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final width = columnWidth ??
              ((screen >= 600
                      ? 304.0
                      : (screen - 80).floorToDouble().clamp(210.0, 285.0)) -
                  12);
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.only(left: 6, right: 16, top: 16),
            // Vertical scroller (never scrolled by the user) so columns taller
            // than the screen are clipped instead of "overflowed".
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: List.generate(
                  cardsPerColumn.length,
                  (i) => kanbanColumn(
                    width: width,
                    isDark: isDark,
                    cards: cardsPerColumn[i],
                    pillWidth: pillWidths[i % pillWidths.length],
                    showStageMenu: showStageMenu,
                    margin: EdgeInsets.only(
                      right: i == cardsPerColumn.length - 1 ? 0 : 12,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Engine: shared animation (host/scope) + self-painting placeholder bars.
// ─────────────────────────────────────────────────────────────────────────────

/// Shares the skeleton's animation, brightness and bounding-box key with the placeholder bars below it.
class _ShimmerScope extends InheritedWidget {
  final Animation<double> animation;
  final bool isDark;
  final GlobalKey boxKey;

  const _ShimmerScope({
    required this.animation,
    required this.isDark,
    required this.boxKey,
    required super.child,
  });

  static _ShimmerScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ShimmerScope>();

  @override
  bool updateShouldNotify(_ShimmerScope old) => isDark != old.isDark;
}

/// Owns the single animation controller for one skeleton.
class _ShimmerHost extends StatefulWidget {
  final bool isDark;
  final Widget child;

  const _ShimmerHost({required this.isDark, required this.child});

  @override
  State<_ShimmerHost> createState() => _ShimmerHostState();
}

class _ShimmerHostState extends State<_ShimmerHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  // Marks the skeleton's own box: the sweep spans its width, so bars at
  // different positions all show one continuous moving highlight.
  final GlobalKey _boxKey = GlobalKey();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget content = KeyedSubtree(key: _boxKey, child: widget.child);
    if (widget.isDark) {
      content = ColorFiltered(
        colorFilter: ShimmerLoading._darkFilter,
        child: content,
      );
    }
    return _ShimmerScope(
      animation: _controller,
      isDark: widget.isDark,
      boxKey: _boxKey,
      child: content,
    );
  }
}

/// A placeholder bar / circle that paints its own sweeping gradient.
class _ShimmerBar extends LeafRenderObjectWidget {
  final double? width;
  final double height;
  final double radius;
  final bool circle;

  const _ShimmerBar({
    this.width,
    required this.height,
    this.radius = 8,
    this.circle = false,
  });

  @override
  RenderObject createRenderObject(BuildContext context) {
    final scope = _ShimmerScope.maybeOf(context);
    return _RenderShimmerBar(
      width: width,
      height: height,
      radius: radius,
      circle: circle,
      animation: scope?.animation,
      isDark: scope?.isDark ?? false,
      boxKey: scope?.boxKey,
    );
  }

  @override
  void updateRenderObject(BuildContext context, _RenderShimmerBar renderObject) {
    final scope = _ShimmerScope.maybeOf(context);
    renderObject
      ..width = width
      ..height = height
      ..radius = radius
      ..circle = circle
      ..animation = scope?.animation
      ..isDark = scope?.isDark ?? false
      ..boxKey = scope?.boxKey;
  }
}

/// Render object that paints one placeholder bar or circle with a gradient positioned from the skeleton's shared animation.
class _RenderShimmerBar extends RenderBox {
  _RenderShimmerBar({
    required double? width,
    required double height,
    required double radius,
    required bool circle,
    required Animation<double>? animation,
    required bool isDark,
    required GlobalKey? boxKey,
  })  : _width = width,
        _height = height,
        _radius = radius,
        _circle = circle,
        _animation = animation,
        _isDark = isDark,
        _boxKey = boxKey;

  double? _width;
  double _height;
  double _radius;
  bool _circle;
  Animation<double>? _animation;
  bool _isDark;
  GlobalKey? _boxKey;

  set width(double? v) {
    if (_width == v) return;
    _width = v;
    markNeedsLayout();
  }

  set height(double v) {
    if (_height == v) return;
    _height = v;
    markNeedsLayout();
  }

  set radius(double v) {
    if (_radius == v) return;
    _radius = v;
    markNeedsPaint();
  }

  set circle(bool v) {
    if (_circle == v) return;
    _circle = v;
    markNeedsPaint();
  }

  set isDark(bool v) {
    if (_isDark == v) return;
    _isDark = v;
    markNeedsPaint();
  }

  set boxKey(GlobalKey? v) {
    _boxKey = v;
  }

  set animation(Animation<double>? v) {
    if (_animation == v) return;
    if (attached) _animation?.removeListener(markNeedsPaint);
    _animation = v;
    if (attached) _animation?.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _animation?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _animation?.removeListener(markNeedsPaint);
    super.detach();
  }

  double _resolveWidth(BoxConstraints c) {
    final w = _width;
    if (w == null || w.isInfinite) {
      return c.hasBoundedWidth ? c.maxWidth : 0.0;
    }
    return w;
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(Size(_resolveWidth(constraints), _height));

  @override
  void performLayout() {
    size = computeDryLayout(constraints);
  }

  @override
  double computeMinIntrinsicWidth(double height) => _width ?? 0.0;

  @override
  double computeMaxIntrinsicWidth(double height) => _width ?? 0.0;

  @override
  double computeMinIntrinsicHeight(double width) => _height;

  @override
  double computeMaxIntrinsicHeight(double width) => _height;

  @override
  void paint(PaintingContext context, Offset offset) {
    final rect = offset & size;
    final shape = _circle
        ? RRect.fromRectAndRadius(rect, Radius.circular(size.shortestSide / 2))
        : RRect.fromRectAndRadius(rect, Radius.circular(_radius));

    final base = _isDark ? ShimmerLoading._darkBase : ShimmerLoading._lightBase;
    final highlight =
        _isDark ? ShimmerLoading._darkHighlight : ShimmerLoading._lightHighlight;
    final paint = Paint()..color = base;

    final t = _animation?.value;
    final scopeBox = _boxKey?.currentContext?.findRenderObject();
    if (t != null &&
        scopeBox is RenderBox &&
        scopeBox.attached &&
        scopeBox.hasSize &&
        scopeBox.size.width > 0) {
      // Skeleton's box in this bar's canvas coordinates.
      final topLeft = offset + globalToLocal(scopeBox.localToGlobal(Offset.zero));
      final w = scopeBox.size.width;
      // Gradient one skeleton-width wide, slid from fully left to fully right.
      final span = Rect.fromLTWH(
        topLeft.dx + w * (2 * t - 1),
        topLeft.dy,
        w,
        scopeBox.size.height,
      );
      paint.shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [base, highlight, base],
        stops: const [0.3, 0.5, 0.7],
      ).createShader(span);
    }
    context.canvas.drawRRect(shape, paint);
  }
}
