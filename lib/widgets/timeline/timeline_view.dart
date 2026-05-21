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

  static const double _dPxPerMs = 360.0 / (30 * 86400000);
  static const double _minScale = 0.08;
  static const double _maxScale = 4.3;
  static const double _axisH = 40.0;
  static const int _padMs = 90 * 86400000;

  double _scale = 1.0;

  // 双击/按钮缩放动画
  AnimationController? _animCtrl;
  Animation<double>? _anim;

  // 点击位置
  Offset? _tapPos;

  // 捏合手势起始缩放（解决复合叠加bug）
  double _pinchStartScale = 1.0;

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
    _laneEngine = TimelineLaneEngine(
        pixelsPerMs: _ppm, laneHeight: 32.0, timeOriginMs: 0);
    _scrollController = ScrollController();
    _animCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 250));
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
    _animCtrl?.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ═══ 核心缩放：焦点时间戳不变 ═══

  void _applyZoom(double targetScale, {required double focalScreenX}) {
    final old = _scale;
    final ns = targetScale.clamp(_minScale, _maxScale);
    if ((ns - old).abs() < 0.001 || !_scrollController.hasClients) return;

    final focalGlobal = _scrollController.offset + focalScreenX;
    final focalMs = (focalGlobal / (_dPxPerMs * old) + _t0).round();

    setState(() => _scale = ns);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(max(0.0,
            (focalMs - _t0) * _dPxPerMs * ns - focalScreenX));
      }
    });
  }

  // ═══ 捏合缩放（修复合叠加bug） ═══

  void _onScaleStart(ScaleStartDetails d) {
    _pinchStartScale = _scale;
  }

  void _onScaleUpdate(ScaleUpdateDetails d, double vpw) {
    // 基于手势起始 scale，不复合叠加
    final factor = 1.0 + (d.scale - 1.0) * 0.35;
    _applyZoom(_pinchStartScale * factor, focalScreenX: vpw / 2);
  }

  // ═══ 按钮/双击缩放（动画过渡） ═══

  void _animateZoom(double targetScale) {
    final clamped = targetScale.clamp(_minScale, _maxScale);
    _anim = Tween(begin: _scale, end: clamped).animate(
        CurvedAnimation(parent: _animCtrl!, curve: Curves.easeInOutCubic));
    _animCtrl!
      ..reset()
      ..forward();
    _anim!.addListener(() => setState(() => _scale = _anim!.value));
  }

  void _handleDoubleTap(double vpw) => _animateZoom(1.0);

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

    final lr = _computeLaneResult(vpH);
    const laneGap = 3.0;
    final laneH = _laneH(vpH, lr);

    for (final t in widget.tasks) {
      final a = lr.forTask(t.id);
      if (a == null) continue;
      final by = t.position != 'below'
          ? ay - (a.laneIndex + 1) * (laneH + laneGap)
          : ay + a.laneIndex * (laneH + laneGap) + _axisH / 2;
      if (y >= by && y <= by + laneH && x >= a.xStart && x <= a.xEnd) {
        widget.onTaskTap?.call(t);
        return;
      }
    }
  }

  // ═══ 泳道计算 ═══

  TimelineLaneResult _computeLaneResult(double vpH) {
    // 用最小高度探针获取泳道数
    final probe = TimelineLaneEngine(
        pixelsPerMs: _ppm, laneHeight: 18.0, timeOriginMs: _t0);
    final probeResult = probe.compute(widget.tasks);
    final laneH = _laneH(vpH, probeResult);

    _laneEngine = TimelineLaneEngine(
        pixelsPerMs: _ppm, laneHeight: laneH, timeOriginMs: _t0);
    return _laneEngine.compute(widget.tasks);
  }

  double _laneH(double vpH, TimelineLaneResult lr) {
    final total = lr.aboveLaneCount + lr.belowLaneCount + 1;
    return total > 0
        ? ((vpH - _axisH) / total - 3.0).clamp(18.0, 48.0)
        : 48.0;
  }

  // ═══ 构建 ═══

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    if (widget.tasks.isEmpty) return const SizedBox.shrink();

    return RepaintBoundary(
      child: LayoutBuilder(builder: (ctx, c) {
        final vpw = c.maxWidth;
        final vph = c.maxHeight;

        final lr = _computeLaneResult(vph);
        final laneH = _laneH(vph, lr);
        final tw = max((_tEnd - _t0) * _ppm, vpw);
        final sp = (_scale * 100).round();

        // 日期标签提示
        final visDays = vpw / max(_ppm * 86400000, 1e-9);
        final hint = visDays > 240 ? '年视图'
            : visDays > 120 ? '半年视图'
            : visDays > 60  ? '季视图'
            : visDays > 30  ? '月视图'
            : visDays > 14  ? '双周视图'
            : visDays > 7   ? '周视图'
            : visDays > 3   ? '半周视图'
            : '日视图';

        return Stack(children: [
          Positioned.fill(
            child: GestureDetector(
              onTapDown: _onTapDown,
              onTap: _onTap,
              onDoubleTap: () => _handleDoubleTap(vpw),
              onScaleStart: _onScaleStart,
              onScaleUpdate: (d) => _onScaleUpdate(d, vpw),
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
                    willChange: true,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 12, bottom: 12,
            child: _buildControls(theme, sp, hint),
          ),
        ]);
      }),
    );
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
        _ZBtn(Icons.remove, () => _animateZoom(_scale / 1.5), t),
        GestureDetector(
          onTap: () => _animateZoom(1.0),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('$pct%', style: t.textTheme.labelMedium
                  ?.copyWith(fontWeight: FontWeight.w600)),
              Text(hint, style: t.textTheme.labelSmall?.copyWith(
                  color: t.colorScheme.onSurfaceVariant, fontSize: 9)),
            ]),
          ),
        ),
        _ZBtn(Icons.add, () => _animateZoom(_scale * 1.5), t),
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
        child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(20),
          child: Padding(padding: const EdgeInsets.all(8),
            child: Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      );
}
