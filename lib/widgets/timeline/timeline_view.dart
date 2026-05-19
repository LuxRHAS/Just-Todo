import 'dart:math';
import 'package:flutter/material.dart';
import '../../models/task.dart';
import 'timeline_lane_engine.dart';
import 'timeline_painter.dart';

/// 时间线主视图组件
///
/// 横向无限滚动的Gantt式时间线，支持捏合缩放和双击复位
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

  /// 泳道高度
  static const double _laneHeight = 52.0;

  /// 时间轴高度
  static const double _timeAxisHeight = 50.0;

  /// 顶部间距
  static const double _topPadding = 20.0;

  /// 泳道间隙
  static const double _laneGap = 8.0;

  /// 视口预加载范围（前后各30天毫秒）
  static const int _viewportPaddingMs = 30 * 86400000;

  int get _nowMs => DateTime.now().millisecondsSinceEpoch;

  /// 当前使用的像素/毫秒比例
  double get _pixelsPerMs => _defaultPixelsPerMs * _currentScale;

  @override
  void initState() {
    super.initState();
    _laneEngine = TimelineLaneEngine(
      pixelsPerMs: _pixelsPerMs,
      laneHeight: _laneHeight,
    );

    _scrollController = ScrollController(
      initialScrollOffset: _nowMs * _defaultPixelsPerMs - 150,
    );

    _zoomAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );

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

  int get numLanes {
    _laneEngine = TimelineLaneEngine(
      pixelsPerMs: _pixelsPerMs,
      laneHeight: _laneHeight,
    );
    final laneMap = _laneEngine.compute(widget.tasks);
    if (laneMap.isEmpty) return 1;
    int maxLane = 0;
    for (final la in laneMap.values) {
      if (la.laneIndex > maxLane) maxLane = la.laneIndex;
    }
    return maxLane + 1;
  }

  double get totalHeight {
    return _topPadding + numLanes * (_laneHeight + _laneGap) + _timeAxisHeight;
  }

  /// 以指定焦点为中心进行缩放
  void _applyZoom(double newScale, {required double focalPixelX}) {
    final oldScale = _currentScale;
    final clampedScale = newScale.clamp(_minScale, _maxScale);

    if ((clampedScale - oldScale).abs() < 0.001) return;

    if (!_scrollController.hasClients) return;

    // 焦点在时间轴上的位置（相对于视口，即滚动偏移 + 屏幕像素位置）
    final focalGlobalX = _scrollController.offset + focalPixelX;

    // 该焦点对应的时间戳
    final focalTimeMs = focalGlobalX / (_defaultPixelsPerMs * oldScale);

    setState(() {
      _currentScale = clampedScale;
    });

    // 缩放后，焦点的新像素位置
    final newFocalGlobalX = focalTimeMs * _defaultPixelsPerMs * clampedScale;

    // 调整滚动偏移，让焦点保持在相同屏幕位置
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        final newOffset = newFocalGlobalX - focalPixelX;
        _scrollController.jumpTo(max(0, newOffset));
      }
    });
  }

  /// 动画缩放到指定级别
  void _animateZoom(double targetScale) {
    final clamped = targetScale.clamp(_minScale, _maxScale);

    _zoomAnimation = Tween<double>(
      begin: _currentScale,
      end: clamped,
    ).animate(CurvedAnimation(
      parent: _zoomAnimationController!,
      curve: Curves.easeInOutCubic,
    ));

    _zoomAnimationController!
      ..reset()
      ..forward();

    _zoomAnimation!.addListener(() {
      setState(() {
        _currentScale = _zoomAnimation!.value;
      });
    });
  }

  /// 双击复位
  void _handleDoubleTap() {
    _animateZoom(1.0);
  }

  /// 捏合缩放
  void _handleScaleUpdate(ScaleUpdateDetails details) {
    final newScale = _currentScale * details.scale;
    _applyZoom(newScale, focalPixelX: details.localFocalPoint.dx);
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
        final viewportWidth = constraints.maxWidth;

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

        final totalWidth = max(
          (extendedRight - extendedLeft) * _pixelsPerMs,
          viewportWidth * 3,
        );

        // 缩放级别标签
        final scalePercent = (_currentScale * 100).round();

        return Stack(
          children: [
            // 主时间线
            GestureDetector(
              onTapUp: (details) => _handleTap(details, laneMap, scrollOffset),
              onDoubleTap: _handleDoubleTap,
              onScaleStart: (_) {
                // 捏合开始，记录当前缩放（scale在update时相对于start为1.0）
              },
              onScaleUpdate: _handleScaleUpdate,
              child: SingleChildScrollView(
                controller: _scrollController,
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: SizedBox(
                  width: totalWidth,
                  height: totalHeight,
                  child: CustomPaint(
                    painter: TimelinePainter(
                      tasks: visibleTasks,
                      laneMap: laneMap,
                      pixelsPerMs: _pixelsPerMs,
                      laneHeight: _laneHeight,
                      viewportLeftMs: extendedLeft.toDouble(),
                      viewportRightMs: extendedRight.toDouble(),
                      isDark: isDark,
                      nowMs: _nowMs,
                    ),
                    size: Size(totalWidth, totalHeight),
                  ),
                ),
              ),
            ),

            // 缩放指示器
            Positioned(
              right: 12,
              bottom: 12,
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
          // 缩小按钮
          _ZoomButton(
            icon: Icons.remove,
            onTap: () => _animateZoom(_currentScale / 1.5),
            theme: theme,
          ),
          // 缩放百分比
          GestureDetector(
            onTap: () => _animateZoom(1.0),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                '$scalePercent%',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          // 放大按钮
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

    for (final entry in laneMap.entries) {
      final la = entry.value;
      final laneY = _topPadding + la.laneIndex * (_laneHeight + _laneGap);

      if (tapY >= laneY &&
          tapY <= laneY + _laneHeight &&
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

/// 缩放控制按钮
class _ZoomButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final ThemeData theme;

  const _ZoomButton({
    required this.icon,
    required this.onTap,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(
            icon,
            size: 20,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
