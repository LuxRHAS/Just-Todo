import 'dart:math';
import 'package:flutter/material.dart';
import '../../models/task.dart';
import 'timeline_lane_engine.dart';
import 'timeline_painter.dart';

/// 时间线主视图组件
///
/// 横向无限滚动的Gantt式时间线，支持捏合缩放和双击复位。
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

  /// 基准像素/毫秒（约每12小时 = 100px）
  static const double _defaultPixelsPerMs = 100.0 / (12 * 3600000);

  /// 缩放范围
  static const double _minScale = 0.3;
  static const double _maxScale = 5.0;

  /// 当前缩放级别
  double _currentScale = 1.0;

  /// 缩放动画控制器
  AnimationController? _zoomAnimationController;
  Animation<double>? _zoomAnimation;

  /// 固定时间轴高度
  static const double _timeAxisHeight = 50.0;

  /// 视口预加载范围（前后各30天毫秒）
  static const int _viewportPaddingMs = 30 * 86400000;

  int get _nowMs => DateTime.now().millisecondsSinceEpoch;

  double get _pixelsPerMs => _defaultPixelsPerMs * _currentScale;

  @override
  void initState() {
    super.initState();
    _laneEngine = TimelineLaneEngine(
      pixelsPerMs: _pixelsPerMs,
      laneHeight: 48.0,
    );

    _scrollController = ScrollController(
      initialScrollOffset: _nowMs * _defaultPixelsPerMs - 150,
    );

    _zoomAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );

    // 每分钟刷新"今天"指示器
    Future.delayed(const Duration(seconds: 60), _tick);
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

  @override
  void didUpdateWidget(covariant TimelineView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tasks != widget.tasks) {
      setState(() {});
    }
  }

  void _applyZoom(double newScale, {required double focalPixelX}) {
    final oldScale = _currentScale;
    final clampedScale = newScale.clamp(_minScale, _maxScale);

    if ((clampedScale - oldScale).abs() < 0.001) return;
    if (!_scrollController.hasClients) return;

    final focalGlobalX = _scrollController.offset + focalPixelX;
    final focalTimeMs = focalGlobalX / (_defaultPixelsPerMs * oldScale);

    setState(() => _currentScale = clampedScale);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        final newOffset =
            focalTimeMs * _defaultPixelsPerMs * clampedScale - focalPixelX;
        _scrollController.jumpTo(max(0, newOffset));
      }
    });
  }

  void _animateZoom(double targetScale) {
    final clamped = targetScale.clamp(_minScale, _maxScale);
    _zoomAnimation = Tween(begin: _currentScale, end: clamped).animate(
      CurvedAnimation(parent: _zoomAnimationController!, curve: Curves.easeInOutCubic),
    );
    _zoomAnimationController!
      ..reset()
      ..forward();
    _zoomAnimation!.addListener(() => setState(() => _currentScale = _zoomAnimation!.value));
  }

  void _handleDoubleTap() => _animateZoom(1.0);

  void _handleScaleUpdate(ScaleUpdateDetails details) {
    _applyZoom(_currentScale * details.scale, focalPixelX: details.localFocalPoint.dx);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final theme = Theme.of(context);

    if (widget.tasks.isEmpty) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // ★ 核心修复：使用LayoutBuilder提供的可用高度
        final viewportWidth = constraints.maxWidth;
        final viewportHeight = constraints.maxHeight;

        // 泳道区域高度 = 可用高度 - 时间轴高度
        final laneAreaHeight = max(100.0, viewportHeight - _timeAxisHeight);

        // 动态计算泳道参数：平均分配或使用默认值
        final maxLanes = widget.tasks.isEmpty
            ? 1
            : _laneEngine.compute(widget.tasks).values
                .fold<int>(0, (m, la) => la.laneIndex > m ? la.laneIndex : m) + 1;
        const laneGap = 6.0;
        final laneHeight = max(28.0, (laneAreaHeight / maxLanes) - laneGap);

        // 更新引擎参数
        _laneEngine = TimelineLaneEngine(
          pixelsPerMs: _pixelsPerMs,
          laneHeight: laneHeight,
        );

        final scrollOffset = _scrollController.hasClients
            ? _scrollController.offset
            : _nowMs * _pixelsPerMs - 150;

        final viewportLeftMs = (scrollOffset / _pixelsPerMs).round();
        final viewportRightMs =
            viewportLeftMs + (viewportWidth / _pixelsPerMs).round();

        final extendedLeft = viewportLeftMs - _viewportPaddingMs;
        final extendedRight = viewportRightMs + _viewportPaddingMs;

        final visibleTasks = widget.tasks.where((t) {
          return t.timelineEnd > extendedLeft &&
              t.timelineStart < extendedRight;
        }).toList();

        final laneMap = _laneEngine.compute(visibleTasks);
        final scalePercent = (_currentScale * 100).round();

        final totalWidth = max(
          (extendedRight - extendedLeft) * _pixelsPerMs,
          viewportWidth * 3,
        );

        // 泳道区域：高度根据可用空间自动适配

        return Stack(
          children: [
            // 主时间线（水平滚动）
            Positioned.fill(
              child: GestureDetector(
                onTapUp: (details) => _handleTap(details, laneMap, scrollOffset),
                onDoubleTap: _handleDoubleTap,
                onScaleStart: (_) {},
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
                        tasks: visibleTasks,
                        laneMap: laneMap,
                        pixelsPerMs: _pixelsPerMs,
                        laneHeight: laneHeight,
                        laneGap: laneGap,
                        timeAxisHeight: _timeAxisHeight,
                        laneAreaTopOffset: 0.0,
                        viewportLeftMs: extendedLeft.toDouble(),
                        viewportRightMs: extendedRight.toDouble(),
                        isDark: isDark,
                        nowMs: _nowMs,
                      ),
                      size: Size(totalWidth, viewportHeight),
                    ),
                  ),
                ),
              ),
            ),

            // 缩放控件（右下角，不参与横向滚动）
            Positioned(
              right: 12,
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
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ZoomButton(
            icon: Icons.remove,
            onTap: () => _animateZoom(_currentScale / 1.5),
            theme: theme,
          ),
          GestureDetector(
            onTap: () => _animateZoom(1.0),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                '$scalePercent%',
                style: theme.textTheme.labelMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ),
          _ZoomButton(
            icon: Icons.add,
            onTap: () => _animateZoom(_currentScale * 1.5),
            theme: theme,
          ),
        ],
      ),
    );
  }

  void _handleTap(
    TapUpDetails details,
    Map<int, LaneAssignment> laneMap,
    double scrollOffset,
  ) {
    final tapX = details.localPosition.dx + scrollOffset;
    final tapY = details.localPosition.dy;

    const topPadding = 8.0;
    const laneGap = 6.0;
    final maxLanes = laneMap.isEmpty
        ? 1
        : laneMap.values.fold<int>(0, (m, la) => la.laneIndex > m ? la.laneIndex : m) + 1;
    final viewportHeight = context.findRenderObject() is RenderBox
        ? (context.findRenderObject() as RenderBox).size.height
        : 600.0;
    final laneAreaHeight = max(100.0, viewportHeight - _timeAxisHeight);
    final laneHeight = max(28.0, (laneAreaHeight / maxLanes) - laneGap);

    for (final entry in laneMap.entries) {
      final la = entry.value;
      final laneY = topPadding + la.laneIndex * (laneHeight + laneGap);
      if (tapY >= laneY &&
          tapY <= laneY + laneHeight &&
          tapX >= la.xStart &&
          tapX <= la.xEnd) {
        final task = widget.tasks.where((t) => t.id == la.taskId).firstOrNull;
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
