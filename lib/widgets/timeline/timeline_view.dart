import 'dart:math';
import 'package:flutter/material.dart';
import '../../models/task.dart';
import 'timeline_lane_engine.dart';
import 'timeline_painter.dart';

/// 时间线主视图 — 中央横轴版
///
/// 横轴居中，任务堆叠在横轴上方或下方。
/// 画布覆盖全部任务全局时间范围 + 边距，横向滚动。
class TimelineView extends StatefulWidget {
  final List<TimelineTask> tasks;
  final void Function(TimelineTask task)? onTaskTap;

  const TimelineView({super.key, required this.tasks, this.onTaskTap});

  @override
  State<TimelineView> createState() => _TimelineViewState();
}

class _TimelineViewState extends State<TimelineView>
    with TickerProviderStateMixin {
  late ScrollController _scrollController;
  late TimelineLaneEngine _laneEngine;

  static const double _defaultPixelsPerMs = 100.0 / (12 * 3600000);
  static const double _minScale = 0.3;
  static const double _maxScale = 5.0;
  static const double _timeAxisTotal = 54.0; // 横轴+标签+间距
  static const int _timeRangePaddingMs = 60 * 86400000;

  double _currentScale = 1.0;
  AnimationController? _zoomAnimationController;
  Animation<double>? _zoomAnimation;

  int get _nowMs => DateTime.now().millisecondsSinceEpoch;
  double get _pixelsPerMs => _defaultPixelsPerMs * _currentScale;

  @override
  void initState() {
    super.initState();
    _laneEngine = TimelineLaneEngine(
        pixelsPerMs: _pixelsPerMs, laneHeight: 48.0, timeOriginMs: 0);
    _scrollController = ScrollController();
    _zoomAnimationController =
        AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToToday());
    Future.delayed(const Duration(seconds: 60), _tick);
  }

  int get _timeOriginMs {
    if (widget.tasks.isEmpty) return _nowMs - _timeRangePaddingMs;
    return widget.tasks.map((t) => t.timelineStart).reduce(min) -
        _timeRangePaddingMs;
  }

  int get _globalEndMs {
    if (widget.tasks.isEmpty) return _nowMs + _timeRangePaddingMs;
    return max(
      widget.tasks.map((t) => t.timelineEnd).reduce(max),
      _nowMs + 30 * 86400000,
    ) + _timeRangePaddingMs;
  }

  void _scrollToToday() {
    if (!_scrollController.hasClients || widget.tasks.isEmpty) return;
    _scrollController.jumpTo(max(0.0, (_nowMs - _timeOriginMs) * _pixelsPerMs - 200));
  }

  void _tick() {
    if (mounted) { setState(() {}); Future.delayed(const Duration(seconds: 60), _tick); }
  }

  @override
  void dispose() {
    _zoomAnimationController?.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _applyZoom(double newScale, {required double focalPixelX}) {
    final oldScale = _currentScale;
    final clampedScale = newScale.clamp(_minScale, _maxScale);
    if ((clampedScale - oldScale).abs() < 0.001 || !_scrollController.hasClients) return;
    final focalGlobalX = _scrollController.offset + focalPixelX;
    final focalTimeMs =
        (focalGlobalX / (_defaultPixelsPerMs * oldScale) + _timeOriginMs).round();
    setState(() => _currentScale = clampedScale);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(max(0.0,
            (focalTimeMs - _timeOriginMs) * _pixelsPerMs * clampedScale - focalPixelX));
      }
    });
  }

  void _animateZoom(double targetScale) {
    final clamped = targetScale.clamp(_minScale, _maxScale);
    _zoomAnimation = Tween(begin: _currentScale, end: clamped).animate(
        CurvedAnimation(parent: _zoomAnimationController!, curve: Curves.easeInOutCubic));
    _zoomAnimationController!..reset()..forward();
    _zoomAnimation!.addListener(() => setState(() => _currentScale = _zoomAnimation!.value));
  }

  void _handleDoubleTap() => _animateZoom(1.0);
  void _handleScaleUpdate(ScaleUpdateDetails d) =>
      _applyZoom(_currentScale * d.scale, focalPixelX: d.localFocalPoint.dx);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final theme = Theme.of(context);
    if (widget.tasks.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(builder: (context, constraints) {
      final viewportWidth = constraints.maxWidth;
      final viewportHeight = constraints.maxHeight;

      // ── 泳道参数（动态适配） ──
      const laneGap = 6.0;
      const minLaneHeight = 28.0;

      // 用临时引擎获取泳道数
      final tempEngine = TimelineLaneEngine(
          pixelsPerMs: _pixelsPerMs, laneHeight: minLaneHeight,
          timeOriginMs: _timeOriginMs);
      final tempResult = tempEngine.compute(widget.tasks);
      final totalLanes =
          tempResult.aboveLaneCount + tempResult.belowLaneCount + 1; // +1 for axis

      final availableForLanes = viewportHeight - _timeAxisTotal;
      final laneHeight = max(minLaneHeight,
          (availableForLanes / totalLanes) - laneGap);

      _laneEngine = TimelineLaneEngine(
          pixelsPerMs: _pixelsPerMs, laneHeight: laneHeight,
          timeOriginMs: _timeOriginMs);
      final laneResult = _laneEngine.compute(widget.tasks);

      final totalWidth =
          max((_globalEndMs - _timeOriginMs) * _pixelsPerMs, viewportWidth);

      final scalePercent = (_currentScale * 100).round();

      return Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            onTapUp: (d) => _handleTap(d, laneResult),
            onDoubleTap: _handleDoubleTap,
            onScaleUpdate: _handleScaleUpdate,
            child: SingleChildScrollView(
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: SizedBox(
                width: totalWidth,
                height: viewportHeight,
                child: CustomPaint(
                  painter: TimelinePainter(
                    tasks: widget.tasks,
                    laneResult: laneResult,
                    pixelsPerMs: _pixelsPerMs,
                    laneHeight: laneHeight,
                    laneGap: laneGap,
                    timeAxisTotal: _timeAxisTotal,
                    timeOriginMs: _timeOriginMs,
                    isDark: isDark,
                    nowMs: _nowMs,
                  ),
                  size: Size(totalWidth, viewportHeight),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 12,
          bottom: 12,
          child: _buildZoomControls(theme, scalePercent),
        ),
      ]);
    });
  }

  Widget _buildZoomControls(ThemeData theme, int scalePercent) {
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.92),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _ZoomButton(icon: Icons.remove, onTap: () => _animateZoom(_currentScale / 1.5), theme: theme),
        GestureDetector(
          onTap: () => _animateZoom(1.0),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text('$scalePercent%', style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600)),
          ),
        ),
        _ZoomButton(icon: Icons.add, onTap: () => _animateZoom(_currentScale * 1.5), theme: theme),
      ]),
    );
  }

  void _handleTap(TapUpDetails details, TimelineLaneResult laneResult) {
    if (!_scrollController.hasClients) return;
    final tapX = details.localPosition.dx + _scrollController.offset;
    final tapY = details.localPosition.dy;

    final axisY = (context.findRenderObject() as RenderBox?)?.size.height ?? 600.0 / 2;
    const laneGap = 6.0;
    final viewportH = (context.findRenderObject() as RenderBox?)?.size.height ?? 600.0;
    final allLanes = laneResult.aboveLaneCount + laneResult.belowLaneCount + 1;
    final laneH = max(28.0, (viewportH - _timeAxisTotal) / allLanes - laneGap);

    for (final task in widget.tasks) {
      final la = laneResult.forTask(task.id);
      if (la == null) continue;
      final isAbove = task.position != 'below';
      final y = isAbove
          ? axisY - (la.laneIndex + 1) * (laneH + laneGap) - 2
          : axisY + la.laneIndex * (laneH + laneGap) + _timeAxisTotal / 2 + 2;
      if (tapY >= y && tapY <= y + laneH && tapX >= la.xStart && tapX <= la.xEnd) {
        widget.onTaskTap?.call(task);
        return;
      }
    }
  }
}

class _ZoomButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final ThemeData theme;
  const _ZoomButton({required this.icon, required this.onTap, required this.theme});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}
