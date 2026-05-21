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

class _TimelineViewState extends State<TimelineView> {
  late ScrollController _scrollController;
  late TimelineLaneEngine _laneEngine;

  static const double _dPxPerMs = 360.0 / (30 * 86400000);
  static const double _minScale = 0.08;
  static const double _maxScale = 4.3;
  static const double _axisH = 40.0;
  static const int _padMs = 90 * 86400000;

  double _scale = 1.0;
  Offset? _tapPos;

  // 缓存：避免每次 build 重复计算
  TimelineLaneResult? _cachedLaneResult;
  double _cachedLaneHeight = 0;
  double _cachedPpm = 0;
  List<TimelineTask>? _cachedTasks;

  int get _now => DateTime.now().millisecondsSinceEpoch;
  double get _ppm => _dPxPerMs * _scale;

  int get _t0 {
    if (widget.tasks.isEmpty) return _now - _padMs;
    return widget.tasks.map((t) => t.timelineStart).reduce(min) - _padMs;
  }

  int get _tEnd {
    if (widget.tasks.isEmpty) return _now + _padMs;
    return max(widget.tasks.map((t) => t.timelineEnd).reduce(max),
        _now + 90 * 86400000) + _padMs;
  }

  @override
  void initState() {
    super.initState();
    _laneEngine = TimelineLaneEngine(pixelsPerMs: _ppm, laneHeight: 32, timeOriginMs: 0);
    _scrollController = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) => _goToday());
    _tick();
  }

  void _goToday() {
    if (!_scrollController.hasClients || widget.tasks.isEmpty) return;
    _scrollController.jumpTo(max(0.0, (_now - _t0) * _ppm - 200));
  }

  void _tick() {
    Future.delayed(const Duration(seconds: 60), () {
      if (mounted) { setState(() {}); _tick(); }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(TimelineView old) {
    super.didUpdateWidget(old);
    if (old.tasks != widget.tasks) _cachedLaneResult = null;
  }

  // ═══ 居中缩放 ═══

  void _zoom(double factor, Size viewport) {
    final old = _scale;
    final ns = (_scale * factor).clamp(_minScale, _maxScale);
    if ((ns - old).abs() < 0.001 || !_scrollController.hasClients) return;

    // 屏幕中点的全局X
    final cx = _scrollController.offset + viewport.width / 2;
    // 中点对应的时间戳
    final ct = (cx / (_dPxPerMs * old) + _t0).round();

    setState(() {
      _scale = ns;
      _cachedLaneResult = null; // 缩放变化需重算泳道
    });

    // 跳转到保持中点不变
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(max(0.0,
            (ct - _t0) * _dPxPerMs * ns - viewport.width / 2));
      }
    });
  }

  void _handleScaleUpdate(ScaleUpdateDetails d, Size vp) {
    final delta = d.scale - 1.0;
    final factor = 1.0 + delta * 0.35;
    _zoom(factor, vp);
  }

  void _handleDoubleTap(Size vp) {
    const target = 1.0;
    if ((target - _scale).abs() < 0.001) return;
    _zoom(target / _scale, vp);
  }

  // ═══ 点击 ═══

  void _onTapDown(TapDownDetails d) => _tapPos = d.localPosition;

  void _onTap() {
    final p = _tapPos;
    if (p == null || !_scrollController.hasClients) return;
    _tapPos = null;

    final x = p.dx + _scrollController.offset;
    final y = p.dy;
    final box = context.findRenderObject() as RenderBox?;
    final vpH = box?.size.height ?? 600;
    final ay = vpH / 2;

    final lr = _computeLanes(vpH);

    for (final t in widget.tasks) {
      final a = lr.forTask(t.id);
      if (a == null) continue;
      final isAbove = t.position != 'below';
      final laneH = _laneH(vpH, lr);
      final by = isAbove
          ? ay - (a.laneIndex + 1) * (laneH + 3)
          : ay + a.laneIndex * (laneH + 3) + _axisH / 2;
      if (y >= by && y <= by + laneH && x >= a.xStart && x <= a.xEnd) {
        widget.onTaskTap?.call(t);
        return;
      }
    }
  }

  // ═══ 泳道计算（缓存） ═══

  double _laneH(double vpH, TimelineLaneResult lr) {
    final total = lr.aboveLaneCount + lr.belowLaneCount + 1;
    return total > 0
        ? ((vpH - _axisH) / total - 3.0).clamp(18.0, 48.0)
        : 48.0;
  }

  TimelineLaneResult _computeLanes(double vpH) {
    if (_cachedLaneResult != null &&
        _cachedLaneHeight == vpH &&
        _cachedPpm == _ppm &&
        _cachedTasks == widget.tasks) {
      return _cachedLaneResult!;
    }

    final laneH = _laneH(vpH, TimelineLaneEngine(pixelsPerMs: _ppm, laneHeight: 18, timeOriginMs: _t0)
        .compute(widget.tasks));

    _laneEngine = TimelineLaneEngine(pixelsPerMs: _ppm, laneHeight: laneH, timeOriginMs: _t0);
    _cachedLaneResult = _laneEngine.compute(widget.tasks);
    _cachedLaneHeight = vpH;
    _cachedPpm = _ppm;
    _cachedTasks = widget.tasks;
    return _cachedLaneResult!;
  }

  // ═══ 构建 ═══

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    if (widget.tasks.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(builder: (ctx, c) {
      final vpw = c.maxWidth;
      final vph = c.maxHeight;

      final lr = _computeLanes(vph);
      final laneH = _laneH(vph, lr);
      final tw = max((_tEnd - _t0) * _ppm, vpw);
      final sp = (_scale * 100).round();

      // 日期标签提示文字
      final visibleDays = vpw / max(_ppm * 86400000, 1e-9);
      final labelHint = visibleDays > 240 ? '年视图'
          : visibleDays > 120 ? '半年视图'
          : visibleDays > 60 ? '季视图'
          : visibleDays > 30 ? '月视图'
          : visibleDays > 14 ? '双周视图'
          : visibleDays > 7  ? '周视图'
          : visibleDays > 3  ? '半周视图'
          : '日视图';

      return Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            onTapDown: _onTapDown,
            onTap: _onTap,
            onDoubleTap: () => _handleDoubleTap(Size(vpw, vph)),
            onScaleUpdate: (d) => _handleScaleUpdate(d, Size(vpw, vph)),
            child: SingleChildScrollView(
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: SizedBox(
                width: tw, height: vph,
                child: CustomPaint(
                  painter: TimelinePainter(
                    tasks: widget.tasks,
                    laneResult: lr,
                    pixelsPerMs: _ppm,
                    laneHeight: laneH,
                    laneGap: 3.0,
                    timeAxisTotal: _axisH,
                    timeOriginMs: _t0,
                    viewportWidth: vpw,
                    isDark: isDark,
                    nowMs: _now,
                  ),
                  size: Size(tw, vph),
                  isComplex: true,
                ),
              ),
            ),
          ),
        ),
        // 左下角：缩放 + 视图提示
        Positioned(
          left: 12, bottom: 12,
          child: _buildControls(theme, sp, labelHint),
        ),
      ]);
    });
  }

  Widget _buildControls(ThemeData t, int pct, String hint) {
    return Container(
      decoration: BoxDecoration(
        color: t.colorScheme.surfaceContainerHighest.withOpacity(0.92),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1),
            blurRadius: 8, offset: const Offset(0, 2))],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _ZBtn(Icons.remove, () {
          final vp = context.findRenderObject() as RenderBox?;
          _zoom(1 / 1.5, vp?.size ?? const Size(360, 600));
        }, t),
        GestureDetector(
          onTap: () {
            final vp = context.findRenderObject() as RenderBox?;
            _handleDoubleTap(vp?.size ?? const Size(360, 600));
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('$pct%',
                  style: t.textTheme.labelMedium
                      ?.copyWith(fontWeight: FontWeight.w600)),
              Text(hint,
                  style: t.textTheme.labelSmall?.copyWith(
                      color: t.colorScheme.onSurfaceVariant, fontSize: 9)),
            ]),
          ),
        ),
        _ZBtn(Icons.add, () {
          final vp = context.findRenderObject() as RenderBox?;
          _zoom(1.5, vp?.size ?? const Size(360, 600));
        }, t),
      ]),
    );
  }
}

class _ZBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final ThemeData theme;
  const _ZBtn(this.icon, this.onTap, this.theme);

  @override
  Widget build(BuildContext c) => Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap, borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      );
}
