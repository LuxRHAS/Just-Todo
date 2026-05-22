import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/task.dart';
import 'task_bar_painter.dart';
import 'timeline_lane_engine.dart';

class TimelinePainter extends CustomPainter {
  final List<TimelineTask> tasks;
  final TimelineLaneResult laneResult;
  final double pixelsPerMs;
  final double laneHeight;
  final double laneGap;
  final double timeAxisTotal;
  final int timeOriginMs;
  final bool isDark;
  final int nowMs;
  final double viewportWidth;

  TimelinePainter({
    required this.tasks, required this.laneResult,
    required this.pixelsPerMs, required this.laneHeight,
    this.laneGap = 4.0, this.timeAxisTotal = 40.0, this.timeOriginMs = 0,
    required this.isDark, required this.nowMs, this.viewportWidth = 360.0,
  });

  static final _ds = DateFormat('M/d');
  static final _dm = DateFormat('M月');
  static final _todayTP = TextPainter(
    text: const TextSpan(text: '今天', style: TextStyle(
        color: Colors.red, fontSize: 10, fontWeight: FontWeight.bold)),
    textDirection: ui.TextDirection.ltr,
  )..layout();

  double _ay(Size s) => s.height / 2;
  double _x(int ms) => (ms - timeOriginMs) * pixelsPerMs;

  @override
  void paint(Canvas canvas, Size size) {
    _drawMonthLines(canvas, size);
    _drawWeekLines(canvas, size);
    _drawAxis(canvas, size);
    _drawDateLabels(canvas, size);
    _drawBars(canvas, size, laneResult.above, true);
    _drawBars(canvas, size, laneResult.below, false);
    _drawNow(canvas, size);
  }

  Color _on() => isDark ? Colors.white70 : Colors.black54;
  Color _ol() => isDark ? Colors.white.withOpacity(0.2) : Colors.black.withOpacity(0.2);

  void _drawMonthLines(Canvas c, Size s) {
    final lm = timeOriginMs;
    final rm = timeOriginMs + (s.width / max(pixelsPerMs, 1e-9)).round();
    final mp = Paint()..color = const Color(0x3081D4FA)..strokeWidth = 1.0;
    final yp = Paint()..color = const Color(0x30E57373)..strokeWidth = 1.5;

    var m = DateTime.fromMillisecondsSinceEpoch((lm / 86400000).floor() * 86400000, isUtc: true);
    final end = DateTime.fromMillisecondsSinceEpoch(((rm / 86400000).ceil() + 2) * 86400000, isUtc: true);

    while (m.isBefore(end)) {
      if (m.day == 1) {
        final x = _x(m.millisecondsSinceEpoch);
        if (x >= -5 && x <= s.width + 5) {
          c.drawLine(Offset(x, 0), Offset(x, s.height), m.month == 1 ? yp : mp);
        }
      }
      m = DateTime(m.year, m.month + 1, 1, 0, 0, 0, 0, 0);
    }
  }

  void _drawWeekLines(Canvas c, Size s) {
    final vd = viewportWidth / max(pixelsPerMs * 86400000, 1e-9);
    if (vd > 90) return;

    final wp = Paint()..color = const Color(0x3081C784)..strokeWidth = 0.8;
    var d = DateTime.fromMillisecondsSinceEpoch((timeOriginMs / 86400000).floor() * 86400000, isUtc: true);
    while (d.weekday != DateTime.monday) { d = d.add(const Duration(days: 1)); }
    final end = DateTime.fromMillisecondsSinceEpoch(
        ((timeOriginMs + (s.width / max(pixelsPerMs, 1e-9)).round()) / 86400000).ceil() * 86400000, isUtc: true);

    while (d.isBefore(end)) {
      final x = _x(d.millisecondsSinceEpoch);
      if (x >= -5 && x <= s.width + 5) c.drawLine(Offset(x, 0), Offset(x, s.height), wp);
      d = d.add(const Duration(days: 7));
    }
  }

  void _drawAxis(Canvas c, Size s) {
    c.drawLine(Offset(0, _ay(s)), Offset(s.width, _ay(s)),
        Paint()..color = _on()..strokeWidth = 1.5);
  }

  // TextPainter 缓存池（避免每次paint重复创建）
  final _tpCache = <String, TextPainter>{};

  TextPainter _getTP(String text, double fs, {bool bold = false}) {
    final key = '$text:${_on().value}:$fs:${bold ? 1 : 0}';
    var tp = _tpCache[key];
    if (tp != null) return tp;
    tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(
        color: _on(), fontSize: fs,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    if (_tpCache.length > 200) _tpCache.clear(); // 防内存膨胀
    _tpCache[key] = tp;
    return tp;
  }

  void _drawDateLabels(Canvas c, Size s) {
    final vd = viewportWidth / max(pixelsPerMs * 86400000, 1e-9);
    int step, tick; bool mL; int fz;
    if (vd > 240)       { step = 30; tick = 10; mL = true;  fz = 9; }
    else if (vd > 120)  { step = 14; tick = 7;  mL = true;  fz = 9; }
    else if (vd > 60)   { step = 7;  tick = 1;  mL = false; fz = 10; }
    else if (vd > 30)   { step = 3;  tick = 1;  mL = false; fz = 10; }
    else if (vd > 14)   { step = 2;  tick = 1;  mL = false; fz = 10; }
    else if (vd > 7)    { step = 1;  tick = 1;  mL = false; fz = 10; }
    else if (vd > 3)    { step = 1;  tick = -1; mL = false; fz = 11; }
    else                { step = 1;  tick = -1; mL = false; fz = 11; }

    final sd = (timeOriginMs / 86400000).floor() * 86400000;
    final ep = timeOriginMs + (s.width / max(pixelsPerMs, 1e-9)).round();
    final ed = ((ep / 86400000).ceil() + 2) * 86400000;

    final gP = Paint()..color = _ol()..strokeWidth = 0.5;
    final aP = Paint()..color = _on()..strokeWidth = 1.2;
    final ay = _ay(s);
    double lastR = -1e6;

    for (int dm = sd; dm <= ed; dm += 86400000) {
      final d = DateTime.fromMillisecondsSinceEpoch(dm, isUtc: true);
      final dom = d.toLocal().day;
      final isL = dom % step == 0 || (mL && dom == 1);
      final isT = tick > 0 && dom % tick == 0;
      if (!isL && !isT) continue;

      final x = _x(dm);
      if (x < -10 || x > s.width + 10) continue;

      c.drawLine(Offset(x, ay - (isL ? 8.0 : 4.0)),
          Offset(x, ay + (isL ? 8.0 : 4.0)), isL ? aP : gP);
      if (!isL) continue;

      final lbl = (mL && dom == 1) ? _dm.format(d.toLocal()) : _ds.format(d.toLocal());
      final tp = _getTP(lbl, fz.toDouble(), bold: mL && dom == 1);
      final lx = x - tp.width / 2;
      if (lx < lastR + 4) continue;
      lastR = lx + tp.width;
      tp.paint(c, Offset(lx, ay + 8));
    }
  }

  void _drawBars(Canvas c, Size s, Map<int, LaneAssignment> m, bool up) {
    final ay = _ay(s);
    for (final t in tasks) {
      final a = m[t.id]; if (a == null) continue;
      // 跳过完全在画布外的条（减少绘制开销）
      if (a.xEnd < 0 || a.xStart > s.width) continue;
      final y = up ? ay - (a.laneIndex + 1) * (laneHeight + laneGap)
          : ay + a.laneIndex * (laneHeight + laneGap) + timeAxisTotal / 2;
      // 无结束时间时条延伸到画布右边缘
      final xEnd = a.xEnd.isFinite ? a.xEnd : s.width;
      final r = Rect.fromLTWH(a.xStart, y, xEnd - a.xStart, laneHeight);
      final col = _pc(t.color);

      if (laneHeight < 22) {
        c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(4)), Paint()..color = col);
        final fs = max(8.0, laneHeight - 10);
        final tp = _getTP(t.title, fs);
        if (tp.width + 6 < r.width) {
          tp.paint(c, Offset(r.left + 3, r.center.dy - tp.height / 2));
        }
      } else {
        TaskBarPainter(task: t, rect: r, color: col, textColor: Colors.white, isDark: isDark).paint(c);
      }
    }
  }

  void _drawNow(Canvas c, Size s) {
    final x = _x(nowMs);
    if (x < -20 || x > s.width + 20) return;
    final ay = _ay(s);
    c.drawLine(Offset(x, ay - 16), Offset(x, ay + 16), Paint()..color = Colors.red..strokeWidth = 2);
    c.drawRect(Rect.fromCenter(center: Offset(x, ay - 24), width: _todayTP.width + 8, height: _todayTP.height + 4),
        Paint()..color = Colors.red.withOpacity(0.12));
    _todayTP.paint(c, Offset(x - _todayTP.width / 2, ay - 24 - _todayTP.height / 2));
  }

  Color _pc(String h) {
    h = h.replaceFirst('#', ''); if (h.length == 6) h = 'FF$h';
    return Color(int.parse(h, radix: 16));
  }

  @override
  bool shouldRepaint(TimelinePainter oldDelegate) {
    // 滚动时不重绘（scrollOffset不在参数中，由GPU compositing处理）
    // 主题变化时必须重绘（isDark影响文字颜色）
    return pixelsPerMs != oldDelegate.pixelsPerMs ||
        nowMs != oldDelegate.nowMs ||
        laneHeight != oldDelegate.laneHeight ||
        laneResult != oldDelegate.laneResult ||
        viewportWidth != oldDelegate.viewportWidth ||
        timeOriginMs != oldDelegate.timeOriginMs ||
        isDark != oldDelegate.isDark;
  }
}
