import 'dart:math';
import 'package:flutter/material.dart';
import '../../models/task.dart';
import 'timeline_lane_engine.dart';
import 'timeline_painter.dart';

/// 时间线主视图组件
///
/// 横向滚动的Gantt式时间线，支持捏合缩放和双击复位。
/// 画布宽度基于所有任务的时间跨度 + 前后各60天边距，确保完整可滚动。
/// 自适应屏幕高度：时间轴固定在底部，泳道区填满剩余空间。
class TimelineView extends StatefulWidget {
  final List<TimelineTask> tasks;
  final void Function(TimelineTask task)? onTaskTap;

  const TimelineView({
    super.key,
    required this.tasks,
    this.onTaskTap,
  });

  @override
  State<TimelineView> createState() => _TimelineViewState();
}

class _TimelineViewState extends State<TimelineView> with TickerProviderStateMixin {
  late ScrollController _scrollController;
  late TimelineLaneEngine _laneEngine;

  static const double _defaultPixelsPerMs = 100.0 / (12 * 3600000);
  static const double _minScale = 0.3;
  static const double _maxScale = 5.0;
  static const double _timeAxisHeight = 50.0;
  static const int _timeRangePaddingMs = 60 * 86400000; // 前后各60天边距

  double _currentScale = 1.0;
  AnimationController? _zoomAnimationController;
  Animation<double>? _zoomAnimation;

  int get _nowMs => DateTime.now().millisecondsSinceEpoch;
  double get _pixelsPerMs => _defaultPixelsPerMs * _currentScale;

  @override
  void initState() {
    super.initState();
    _laneEngine = TimelineLaneEngine(
      pixelsPerMs: _pixelsPerMs,
      laneHeight: 48.0,
      timeOriginMs: _timeOriginMs,
    );
    _scrollController = ScrollController();
    _zoomAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    // 在首帧后滚动到"今天"
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToToday());
    Future.delayed(const Duration(seconds: 60), _tick);
  }

  void _scrollToToday() {
    if (!_scrollController.hasClients || widget.tasks.isEmpty) return;
    final todayX = _nowMs * _pixelsPerMs;
    _scrollController.jumpTo(max(0, todayX - 200));
  }

  void _tick() {
    if (mounted) {
      setState(() {});
      Future.delayed(const Duration(seconds: 60), _tick);
    }
  }

  @override
  void dispose() {
    _zoomAnimationController?.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ═══ 计算全局时间范围 ═══

  /// 所有任务的最早时间
  int get _globalStartMs {
    if (widget.tasks.isEmpty) return _nowMs - _timeRangePaddingMs;
    return widget.tasks
            .map((t) => t.timelineStart)
            .reduce(min) -
        _timeRangePaddingMs;
  }

  /// 所有任务的最晚时间（至少到今天+30天）
  int get _globalEndMs {
    if (widget.tasks.isEmpty) return _nowMs + _timeRangePaddingMs;
    return max(
      widget.tasks.map((t) => t.timelineEnd).reduce(max),
      _nowMs + 30 * 86400000,
    ) + _timeRangePaddingMs;
  }

  /// 全局时间原点（所有坐标的基准）
  int get _timeOriginMs => _globalStartMs;

  /// 时间戳 → 画布 X 坐标
  double _toX(int timestampMs) =>
      (timestampMs - _timeOriginMs) * _pixelsPerMs;

  // ═══ 缩放 ═══

  void _applyZoom(double newScale, {required double focalPixelX}) {
    final oldScale = _currentScale;
    final clampedScale = newScale.clamp(_minScale, _maxScale);
    if ((clampedScale - oldScale).abs() < 0.001) return;
    if (!_scrollController.hasClients) return;

    final focalGlobalX = _scrollController.offset + focalPixelX;
    final focalTimeMs =
        (focalGlobalX / (_defaultPixelsPerMs * oldScale) + _timeOriginMs).round();

    setState(() => _currentScale = clampedScale);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        final newOffset = _toX(focalTimeMs) - focalPixelX;
        _scrollController.jumpTo(max(0, newOffset));
      }
    });
  }

  void _animateZoom(double targetScale) {
    final clamped = targetScale.clamp(_minScale, _maxScale);
    _zoomAnimation = Tween(begin: _currentScale, end: clamped).animate(
      CurvedAnimation(
          parent: _zoomAnimationController!, curve: Curves.easeInOutCubic),
    );
    _zoomAnimationController!
      ..reset()
      ..forward();
    _zoomAnimation!.addListener(() => setState(() => _currentScale = _zoomAnimation!.value));
  }

  void _handleDoubleTap() => _animateZoom(1.0);

  void _handleScaleUpdate(ScaleUpdateDetails details) {
    _applyZoom(_currentScale * details.scale,
        focalPixelX: details.localFocalPoint.dx);
  }

  // ═══ 构建 ═══

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final theme = Theme.of(context);

    if (widget.tasks.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = constraints.maxWidth;
        final viewportHeight = constraints.maxHeight;

        // ── 泳道参数（动态适配可用高度） ──
        final laneAreaHeight = max(100.0, viewportHeight - _timeAxisHeight);
        const laneGap = 6.0;
        const minLaneHeight = 28.0;
        final maxLanes = widget.tasks.isEmpty
            ? 1
            : _laneEngine.compute(widget.tasks).values.fold<int>(
                  0, (m, la) => la.laneIndex > m ? la.laneIndex : m) + 1;
        final laneHeight =
            max(minLaneHeight, (laneAreaHeight / maxLanes) - laneGap);

        _laneEngine = TimelineLaneEngine(
          pixelsPerMs: _pixelsPerMs,
          laneHeight: laneHeight,
          timeOriginMs: _timeOriginMs,
        );

        // ── 全局画布 ──
        // 基于所有任务的时间跨度，而非视口
        final totalWidth =
            (_globalEndMs - _timeOriginMs) * _pixelsPerMs;

        // 为所有任务计算泳道分配（不筛选）
        final laneMap = _laneEngine.compute(widget.tasks);

        final scalePercent = (_currentScale * 100).round();

        return Stack(
          children: [
            // 主时间线
            Positioned.fill(
              child: GestureDetector(
                onTapUp: (details) => _handleTap(details, laneMap),
                onDoubleTap: _handleDoubleTap,
                onScaleStart: (_) {},
                onScaleUpdate: _handleScaleUpdate,
                child: SingleChildScrollView(
                  controller: _scrollController,
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: SizedBox(
                    width: max(totalWidth, viewportWidth),
                    height: viewportHeight,
                    child: CustomPaint(
                      painter: TimelinePainter(
                        tasks: widget.tasks,
                        laneMap: laneMap,
                        pixelsPerMs: _pixelsPerMs,
                        laneHeight: laneHeight,
                        laneGap: laneGap,
                        timeAxisHeight: _timeAxisHeight,
                        laneAreaTopOffset: 0.0,
                        timeOriginMs: _timeOriginMs,
                        isDark: isDark,
                        nowMs: _nowMs,
                      ),
                      size: Size(max(totalWidth, viewportWidth), viewportHeight),
                    ),
                  ),
                ),
              ),
            ),

            // 缩放控件（左下角）
            Positioned(
              left: 12,
              bottom: 12 + _timeAxisHeight / 2,
              child: _buildZoomControls(theme, scalePercent),
            ),
          ],
        );
      },
    );
  }

  Widget _buildZoomControls(ThemeData theme, int scalePercent) {
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.92),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 8,
              offset: const Offset(0, 2)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ZoomButton(
              icon: Icons.remove,
              onTap: () => _animateZoom(_currentScale / 1.5),
              theme: theme),
          GestureDetector(
            onTap: () => _animateZoom(1.0),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text('$scalePercent%',
                  style: theme.textTheme.labelMedium
                      ?.copyWith(fontWeight: FontWeight.w600)),
            ),
          ),
          _ZoomButton(
              icon: Icons.add,
              onTap: () => _animateZoom(_currentScale * 1.5),
              theme: theme),
        ],
      ),
    );
  }

  void _handleTap(TapUpDetails details, Map<int, LaneAssignment> laneMap) {
    if (!_scrollController.hasClients) return;
    final tapX =
        details.localPosition.dx + _scrollController.offset;
    final tapY = details.localPosition.dy;

    const topPadding = 8.0;
    const laneGap = 6.0;
    final maxLanes = laneMap.isEmpty
        ? 1
        : laneMap.values
                .fold<int>(0, (m, la) => la.laneIndex > m ? la.laneIndex : m) +
            1;
    final viewportHeight =
        (context.findRenderObject() as RenderBox?)?.size.height ?? 600.0;
    final laneAreaHeight = max(100.0, viewportHeight - _timeAxisHeight);
    final laneHeight = max(28.0, (laneAreaHeight / maxLanes) - laneGap);

    for (final entry in laneMap.entries) {
      final la = entry.value;
      final laneY = topPadding + la.laneIndex * (laneHeight + laneGap);
      if (tapY >= laneY &&
          tapY <= laneY + laneHeight &&
          tapX >= la.xStart &&
          tapX <= la.xEnd) {
        final task =
            widget.tasks.where((t) => t.id == la.taskId).firstOrNull;
        if (task != null) {
          widget.onTaskTap?.call(task);
          return;
        }
      }
    }
  }
}

class _ZoomButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final ThemeData theme;
  const _ZoomButton(
      {required this.icon, required this.onTap, required this.theme});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child:
              Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}
