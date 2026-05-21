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
  late ScrollController _sc;
  late TimelineLaneEngine _le;

  static const double _dpm = 360.0 / (30 * 86400000);
  static const double _minS = 0.08, _maxS = 4.3;
  static const double _axH = 40.0;
  static const int _pad = 90 * 86400000;

  double _s = 1.0;
  AnimationController? _ac;
  Animation<double>? _an;
  VoidCallback? _al; // zoom animation listener（可控清理）
  Offset? _tap;

  // 捏合快照
  double _ps = 1.0, _po = 0.0;

  // 缓存
  TimelineLaneResult? _cr;
  double _crS = -1, _crH = -1;
  double _cacheTW = 0;
  double _cachePpm = -1;

  int get _nw => DateTime.now().millisecondsSinceEpoch;
  double get _ppm => _dpm * _s;

  int get _t0 {
    if (widget.tasks.isEmpty) return _nw - _pad;
    int m = widget.tasks.first.timelineStart;
    for (final t in widget.tasks) { if (t.timelineStart < m) m = t.timelineStart; }
    return m - _pad;
  }
  int get _t1 {
    if (widget.tasks.isEmpty) return _nw + _pad;
    int m = widget.tasks.first.timelineEnd;
    for (final t in widget.tasks) { if (t.timelineEnd > m) m = t.timelineEnd; }
    return max(m, _nw + 90 * 86400000) + _pad;
  }

  double _t2x(int ms, double s) => (ms - _t0) * _dpm * s;

  @override
  void didUpdateWidget(TimelineView o) {
    super.didUpdateWidget(o);
    if (o.tasks != widget.tasks) { _cr = null; _cachePpm = -1; }
  }

  @override
  void initState() {
    super.initState();
    _le = TimelineLaneEngine(pixelsPerMs: _ppm, laneHeight: 32, timeOriginMs: 0);
    _sc = ScrollController();
    _ac = AnimationController(vsync: this, duration: const Duration(milliseconds: 200));
    WidgetsBinding.instance.addPostFrameCallback((_) => _today());
    _tick();
  }

  void _today() {
    if (!_sc.hasClients || widget.tasks.isEmpty) return;
    _sc.jumpTo(max(0.0, _t2x(_nw, _s) - 200));
  }

  void _tick() {
    Future.delayed(const Duration(seconds: 180), () {
      if (mounted) { setState(() {}); _tick(); }
    });
  }

  @override
  void dispose() {
    _ac!.removeListener(_al ?? () {});
    _ac?.dispose(); _sc.dispose(); super.dispose();
  }

  // ═══ 核心缩放（简化版） ═══

  void _zoom(double target, {required double fromScale, required double fromOffset, required double focalX}) {
    final ns = target.clamp(_minS, _maxS);
    if (!_sc.hasClients) return;

    // 屏幕中心时间戳（基于起始快照，始终不变）
    final cx = fromOffset + focalX;
    final ct = (cx / (_dpm * fromScale) + _t0).round();

    // 直接跳转（无回调无延迟）
    final nOff = max(0.0, _t2x(ct, ns) - focalX);
    _sc.jumpTo(nOff);
    setState(() {
      _s = ns;
      _cachePpm = -1; // 清缓存
    });
  }

  // ═══ 捏合（手势穿透修复） ═══

  void _onScaleStart(ScaleStartDetails d) {
    _ps = _s;
    _po = _sc.hasClients ? _sc.offset : 0.0;
  }

  void _onScaleUpdate(ScaleUpdateDetails d, double vpw) {
    final f = 1.0 + (d.scale - 1.0) * 0.35;
    _zoom(_ps * f, fromScale: _ps, fromOffset: _po, focalX: vpw / 2);
  }

  // ═══ 按钮/双击（清理旧listener防跳回） ═══

  void _animZoom(double tgt) {
    final cl = tgt.clamp(_minS, _maxS);
    final fromS = _s;
    final fromO = _sc.hasClients ? _sc.offset : 0.0;
    final vw = (context.findRenderObject() as RenderBox?)?.size.width ?? 360.0;

    // 清理旧 listener（修复按钮缩放跳回）
    if (_al != null) _ac!.removeListener(_al!);

    _an = Tween(begin: _s, end: cl).animate(
        CurvedAnimation(parent: _ac!, curve: Curves.easeInOutCubic));
    _ac!..reset()..forward();

    _al = () => _zoom(_an!.value, fromScale: fromS, fromOffset: fromO, focalX: vw / 2);
    _an!.addListener(_al!);
  }

  void _dblTap(double vpw) {
    final fromS = _s, fromO = _sc.hasClients ? _sc.offset : 0.0;
    _zoom(1.0, fromScale: fromS, fromOffset: fromO, focalX: vpw / 2);
  }

  // ═══ 点击 ═══

  void _td(TapDownDetails d) => _tap = d.localPosition;
  void _tp() {
    final p = _tap; if (p == null || !_sc.hasClients) return; _tap = null;
    final tx = p.dx + _sc.offset, ty = p.dy;
    final b = context.findRenderObject() as RenderBox?;
    final vh = b?.size.height ?? 600, ay = vh / 2;
    final lr = _lr(vh); const lg = 3.0; final lh = _lh(vh, lr);
    for (final t in widget.tasks) {
      final a = lr.forTask(t.id); if (a == null) continue;
      final by = t.position != 'below'
          ? ay - (a.laneIndex + 1) * (lh + lg)
          : ay + a.laneIndex * (lh + lg) + _axH / 2;
      if (ty >= by && ty <= by + lh && tx >= a.xStart && tx <= a.xEnd) {
        widget.onTaskTap?.call(t); return;
      }
    }
  }

  // ═══ 泳道（缓存 + 仅在 scale/viewport 变时重算） ═══

  TimelineLaneResult _lr(double vh) {
    if (_cr != null && _crS == _s && _crH == vh) return _cr!;
    final pr = TimelineLaneEngine(pixelsPerMs: _ppm, laneHeight: 18, timeOriginMs: _t0)
        .compute(widget.tasks);
    final lh = _lh(vh, pr);
    _le = TimelineLaneEngine(pixelsPerMs: _ppm, laneHeight: lh, timeOriginMs: _t0);
    _cr = _le.compute(widget.tasks);
    _crS = _s; _crH = vh;
    return _cr!;
  }

  double _lh(double vh, TimelineLaneResult lr) {
    final t = lr.aboveLaneCount + lr.belowLaneCount + 1;
    return t > 0 ? ((vh - _axH) / t - 3.0).clamp(18.0, 48.0) : 48.0;
  }

  // ═══ 构建 ═══

  @override
  Widget build(BuildContext ctx) {
    final t = Theme.of(ctx), dk = t.brightness == Brightness.dark;
    if (widget.tasks.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(builder: (_, c) {
      final vw = c.maxWidth, vh = c.maxHeight;
      final lr = _lr(vh), lh = _lh(vh, lr);

      // totalWidth 缓存（仅在 _ppm 变化时重算）
      if (_cachePpm != _ppm) {
        _cacheTW = max((_t1 - _t0) * _ppm, vw);
        _cachePpm = _ppm;
      }
      final tw = _cacheTW;

      final sp = (_s * 100).round();
      final vd = vw / max(_ppm * 86400000, 1e-9);
      final hint = vd > 240 ? '年视图' : vd > 120 ? '半年视图'
          : vd > 60 ? '季视图' : vd > 30 ? '月视图'
          : vd > 14 ? '双周视图' : vd > 7 ? '周视图'
          : vd > 3 ? '半周视图' : '日视图';

      return Stack(children: [
        Positioned.fill(
          // 修复 3: translucent 让双指手势穿透到 GestureDetector
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTapDown: _td, onTap: _tp,
            onDoubleTap: () => _dblTap(vw),
            onScaleStart: _onScaleStart,
            onScaleUpdate: (d) => _onScaleUpdate(d, vw),
            child: RepaintBoundary(
              child: SingleChildScrollView(
                controller: _sc, scrollDirection: Axis.horizontal,
                physics: const ClampingScrollPhysics(), // 减少边缘开销
                child: SizedBox(width: tw, height: vh,
                  child: CustomPaint(
                    painter: TimelinePainter(
                      tasks: widget.tasks, laneResult: lr,
                      pixelsPerMs: _ppm, laneHeight: lh, laneGap: 3.0,
                      timeAxisTotal: _axH, timeOriginMs: _t0,
                      viewportWidth: vw, isDark: dk, nowMs: _nw,
                    ),
                    size: Size(tw, vh), isComplex: true,
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(left: 12, bottom: 12, child: _ctrls(t, sp, hint)),
      ]);
    });
  }

  Widget _ctrls(ThemeData t, int pct, String hint) => Container(
        decoration: BoxDecoration(
          color: t.colorScheme.surfaceContainerHighest.withOpacity(0.92),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1),
              blurRadius: 8, offset: const Offset(0, 2))],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          _Z(Icons.remove, () => _animZoom(_s / 1.5), t),
          GestureDetector(onTap: () => _animZoom(1.0),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('$pct%', style: t.textTheme.labelMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
                Text(hint, style: t.textTheme.labelSmall?.copyWith(
                    color: t.colorScheme.onSurfaceVariant, fontSize: 9)),
              ]),
            ),
          ),
          _Z(Icons.add, () => _animZoom(_s * 1.5), t),
        ]),
      );
}

class _Z extends StatelessWidget {
  final IconData i; final VoidCallback o; final ThemeData t;
  const _Z(this.i, this.o, this.t);
  @override
  Widget build(BuildContext c) => Material(color: Colors.transparent,
    child: InkWell(onTap: o, borderRadius: BorderRadius.circular(20),
      child: Padding(padding: const EdgeInsets.all(8),
        child: Icon(i, size: 20, color: t.colorScheme.onSurfaceVariant),
      ),
    ),
  );
}
