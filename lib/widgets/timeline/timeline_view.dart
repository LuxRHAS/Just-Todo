import 'dart:math';
import 'package:flutter/material.dart';
import '../../models/task.dart';
import 'timeline_lane_engine.dart';
import 'timeline_painter.dart';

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

  static const double _defaultPixelsPerMs = 360.0 / (30 * 86400000);
  static const double _minScale = 0.08;
  static const double _maxScale = 4.3;
  static const double _timeAxisTotal = 40.0;
  static const int _timeRangePaddingMs = 90 * 86400000;

  double _currentScale = 1.0;
  AnimationController? _zoomAnimationController;
  Animation<double>? _zoomAnimation;

  // 修复 3: 用 onTapDown 记录位置，onTap 触发点击
  Offset? _lastTapPosition;

  int get _nowMs => DateTime.now().millisecondsSinceEpoch;
  double get _pixelsPerMs => _defaultPixelsPerMs * _currentScale;

  @override
  void initState() {
    super.initState();
    _laneEngine = TimelineLaneEngine(
        pixelsPerMs: _pixelsPerMs, laneHeight: 32.0, timeOriginMs: 0);
    _scrollController = ScrollController();
    _zoomAnimationController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 250));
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
    return max(widget.tasks.map((t) => t.timelineEnd).reduce(max),
        _nowMs + 90 * 86400000) + _timeRangePaddingMs;
  }

  void _scrollToToday() {
    if (!_scrollController.hasClients || widget.tasks.isEmpty) return;
    _scrollController.jumpTo(
        max(0.0, (_nowMs - _timeOriginMs) * _pixelsPerMs - 200));
  }

  void _tick() {
    if (!mounted) return;
    setState(() {});
    Future.delayed(const Duration(seconds: 60), _tick);
  }

  @override
  void dispose() {
    _zoomAnimationController?.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ═══ 缩放 (降低灵敏度) ═══

  void _applyZoom(double newScale, {required double focalPixelX}) {
    final oldScale = _currentScale;
    final clampedScale = newScale.clamp(_minScale, _maxScale);
    if ((clampedScale - oldScale).abs() < 0.001 || !_scrollController.hasClients) {
      return;
    }
    final focalGlobalX = _scrollController.offset + focalPixelX;
    final focalTimeMs =
        (focalGlobalX / (_defaultPixelsPerMs * oldScale) + _timeOriginMs).round();
    setState(() => _currentScale = clampedScale);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(max(0.0,
            (focalTimeMs - _timeOriginMs) * _defaultPixelsPerMs * clampedScale -
                focalPixelX));
      }
    });
  }

  void _handleScaleUpdate(ScaleUpdateDetails d) {
    // 修复 2: 增量式缩放，0.35 倍灵敏度，手感更稳
    final delta = d.scale - 1.0;
    final factor = 1.0 + delta * 0.35;
    _applyZoom(_currentScale * factor, focalPixelX: d.localFocalPoint.dx);
  }

  void _animateZoom(double targetScale) {
    final clamped = targetScale.clamp(_minScale, _maxScale);
    _zoomAnimation = Tween(begin: _currentScale, end: clamped).animate(
        CurvedAnimation(
            parent: _zoomAnimationController!, curve: Curves.easeInOutCubic));
    _zoomAnimationController!
      ..reset()
      ..forward();
    _zoomAnimation!.addListener(
        () => setState(() => _currentScale = _zoomAnimation!.value));
  }

  void _handleDoubleTap() => _animateZoom(1.0);

  // 修复 3: onTapDown + onTap 替代 onTapUp，确保点击可识别
  void _handleTapDown(TapDownDetails d) {
    _lastTapPosition = d.localPosition;
  }

  void _handleTap() {
    if (_lastTapPosition == null) return;
    final pos = _lastTapPosition!;
    _lastTapPosition = null;
    _doTap(pos);
  }

  // ═══ 构建 ═══

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final theme = Theme.of(context);
    if (widget.tasks.isEmpty) return const SizedBox.shrink();

    return RepaintBoundary(
      child: LayoutBuilder(builder: (context, constraints) {
        final viewportWidth = constraints.maxWidth;
        final viewportHeight = constraints.maxHeight;

        const laneGap = 3.0;
        const minLaneHeight = 18.0;

        final tempEngine = TimelineLaneEngine(
            pixelsPerMs: _pixelsPerMs, laneHeight: minLaneHeight,
            timeOriginMs: _timeOriginMs);
        final tempResult = tempEngine.compute(widget.tasks);
        final totalLanes =
            tempResult.aboveLaneCount + tempResult.belowLaneCount + 1;

        final availableForLanes = viewportHeight - _timeAxisTotal;
        final laneHeight = totalLanes > 0
            ? (availableForLanes / totalLanes - laneGap).clamp(minLaneHeight, 48.0)
            : 48.0;

        _laneEngine = TimelineLaneEngine(
            pixelsPerMs: _pixelsPerMs, laneHeight: laneHeight,
            timeOriginMs: _timeOriginMs);
        final laneResult = _laneEngine.compute(widget.tasks);

        final totalWidth = max(
            (_globalEndMs - _timeOriginMs) * _pixelsPerMs, viewportWidth);

        final scalePercent = (_currentScale * 100).round();

        return Stack(children: [
          Positioned.fill(
            child: GestureDetector(
              onTapDown: _handleTapDown,
              onTap: _handleTap,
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
                      viewportWidth: viewportWidth,
                      isDark: isDark,
                      nowMs: _nowMs,
                    ),
                    size: Size(totalWidth, viewportHeight),
                    isComplex: true,
                    willChange: true,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 12, bottom: 12,
            child: _buildZoomControls(theme, scalePercent),
          ),
        ]);
      }),
    );
  }

  Widget _buildZoomControls(ThemeData theme, int scalePercent) {
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.92),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _ZoomBtn(Icons.remove, () => _animateZoom(_currentScale / 1.5), theme),
        GestureDetector(
          onTap: () => _animateZoom(1.0),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text('$scalePercent%',
                style: theme.textTheme.labelMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
          ),
        ),
        _ZoomBtn(Icons.add, () => _animateZoom(_currentScale * 1.5), theme),
      ]),
    );
  }

  void _doTap(Offset localPos) {
    if (!_scrollController.hasClients) return;
    final tapX = localPos.dx + _scrollController.offset;
    final tapY = localPos.dy;

    // 用实际 laneHeight 和 laneGap 计算
    const laneGap = 3.0;
    final box = (context.findRenderObject() as RenderBox?)?.size;
    final viewportH = box?.height ?? 600.0;
    final axisY = viewportH / 2;

    final tempEngine = TimelineLaneEngine(
        pixelsPerMs: _pixelsPerMs, laneHeight: 18.0, timeOriginMs: _timeOriginMs);
    final tempResult = tempEngine.compute(widget.tasks);
    final totalLanes = tempResult.aboveLaneCount + tempResult.belowLaneCount + 1;
    final laneH = ((viewportH - _timeAxisTotal) / totalLanes - laneGap).clamp(18.0, 48.0);

    for (final task in widget.tasks) {
      final la = tempResult.forTask(task.id);
      if (la == null) continue;
      final isAbove = task.position != 'below';
      final y = isAbove
          ? axisY - (la.laneIndex + 1) * (laneH + laneGap)
          : axisY + la.laneIndex * (laneH + laneGap) + _timeAxisTotal / 2;
      if (tapY >= y && tapY <= y + laneH &&
          tapX >= la.xStart && tapX <= la.xEnd) {
        widget.onTaskTap?.call(task);
        return;
      }
    }
  }
}

class _ZoomBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final ThemeData theme;
  const _ZoomBtn(this.icon, this.onTap, this.theme);

  @override
  Widget build(BuildContext context) => Material(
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
