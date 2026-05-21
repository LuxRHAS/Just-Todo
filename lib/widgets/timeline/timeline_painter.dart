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
  // P1: 视口左边界(px) → 仅初次绘制时用于裁剪
  final double scrollOffset;

  TimelinePainter({
    required this.tasks, required this.laneResult,
    required this.pixelsPerMs, required this.laneHeight,
    this.laneGap = 4.0, this.timeAxisTotal = 40.0, this.timeOriginMs = 0,
    required this.isDark, required this.nowMs, this.viewportWidth = 360.0,
    this.scrollOffset = 0,
  });

  static final _ds = DateFormat('M/d');
  static final _dm = DateFormat('M月');

  // P2: 预分配 TextPainter（复用避免重复构造）
  static final _todayTP = TextPainter(
    text: const TextSpan(text: '今天', style: TextStyle(
        color: Colors.red, fontSize: 10, fontWeight: FontWeight.bold)),
    textDirection: ui.TextDirection.ltr,
  )..layout();

  double _ay(Size s) => s.height / 2;
  double _x(int ms) => (ms - timeOriginMs) * pixelsPerMs;

  @override
  void paint(Canvas canvas, Size size) {
    // 裁剪绘制范围（只影响首次画笔，滚动时不重绘）
    final buf = viewportWidth;
    final clipL = max(0.0, scrollOffset - buf);
    final clipR = min(size.width, scrollOffset + viewportWidth + buf);

    _drawMonthLines(canvas, size, clipL, clipR);
    _drawWeekLines(canvas, size, clipL, clipR);
    _drawAxis(canvas, size);
    _drawDateLabels(canvas, size, clipL, clipR);
    _drawBars(canvas, size, laneResult.above, true, clipL, clipR);
    _drawBars(canvas, size, laneResult.below, false, clipL, clipR);
    _drawNow(canvas, size);
  }

  Color _on() => isDark ? Colors.white70 : Colors.black54;
  Color _ol() => isDark ? Colors.white.withOpacity(0.2) : Colors.black.withOpacity(0.2);

  void _drawMonthLines(Canvas c, Size s, double clipL, double clipR) {
    final lm = timeOriginMs;
    final rm = timeOriginMs + (s.width / max(pixelsPerMs, 1e-9)).round();
    final mp = Paint()..color = const Color(0x3081D4FA)..strokeWidth = 1.0;
    final yp = Paint()..color = const Color(0x30E57373)..strokeWidth = 1.5;

    var m = DateTime.fromMillisecondsSinceEpoch((lm / 86400000).floor() * 86400000, isUtc: true);
    final end = DateTime.fromMillisecondsSinceEpoch(((rm / 86400000).ceil() + 2) * 86400000, isUtc: true);

    while (m.isBefore(end)) {
      if (m.day == 1) {
        final x = _x(m.millisecondsSinceEpoch);
        if (x >= clipL - 5 && x <= clipR + 5) {
          c.drawLine(Offset(x, 0), Offset(x, s.height), m.month == 1 ? yp : mp);
        }
      }
      m = DateTime(m.year, m.month + 1, 1, 0, 0, 0, 0, 0);
    }
  }

  void _drawWeekLines(Canvas c, Size s, double clipL, double clipR) {
    final vd = viewportWidth / max(pixelsPerMs * 86400000, 1e-9);
    if (vd > 90) return;

    final wp = Paint()..color = const Color(0x3081C784)..strokeWidth = 0.8;
    var d = DateTime.fromMillisecondsSinceEpoch((timeOriginMs / 86400000).floor() * 86400000, isUtc: true);
    while (d.weekday != DateTime.monday) d = d.add(const Duration(days: 1));
    final end = DateTime.fromMillisecondsSinceEpoch(
        ((timeOriginMs + (s.width / max(pixelsPerMs, 1e-9)).round()) / 86400000).ceil() * 86400000, isUtc: true);

    while (d.isBefore(end)) {
      final x = _x(d.millisecondsSinceEpoch);
      if (x >= clipL - 5 && x <= clipR + 5) {
        c.drawLine(Offset(x, 0), Offset(x, s.height), wp);
      }
      d = d.add(const Duration(days: 7));
    }
  }

  void _drawAxis(Canvas c, Size s) {
    c.drawLine(Offset(0, _ay(s)), Offset(s.width, _ay(s)),
        Paint()..color = _on()..strokeWidth = 1.5);
  }

  void _drawDateLabels(Canvas c, Size s, double clipL, double clipR) {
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

    // P2: 复用 TextPainter
    final ts = TextStyle(color: _on(), fontSize: fz.toDouble(), fontWeight: FontWeight.w500);
    final tsB = TextStyle(color: _on(), fontSize: fz.toDouble(), fontWeight: FontWeight.w700);

    for (int dm = sd; dm <= ed; dm += 86400000) {
      final d = DateTime.fromMillisecondsSinceEpoch(dm, isUtc: true);
      final actualDom = d.toLocal().day;
      final isL = actualDom % step == 0 || (mL && actualDom == 1);
      final isT = tick > 0 && actualDom % tick == 0;
      if (!isL && !isT) continue;

      final x = _x(dm);
      if (x < clipL - 10 || x > clipR + 10) continue;

      final tl = isL ? 8.0 : 4.0;
      c.drawLine(Offset(x, ay - tl), Offset(x, ay + tl), isL ? aP : gP);
      if (!isL) continue;

      final lbl = (mL && actualDom == 1) ? _dm.format(d.toLocal()) : _ds.format(d.toLocal());
      final tp = TextPainter(
        text: TextSpan(text: lbl, style: (mL && actualDom == 1) ? tsB : ts),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      final lx = x - tp.width / 2;
      if (lx < lastR + 4) continue;
      lastR = lx + tp.width;
      tp.paint(c, Offset(lx, ay + 8));
    }
  }

  void _drawBars(Canvas c, Size s, Map<int, LaneAssignment> m, bool up,
      double clipL, double clipR) {
    final ay = _ay(s);
    for (final t in tasks) {
      final a = m[t.id]; if (a == null) continue;
      // 跳过完全不可见的条（视口裁剪）
      if (a.xEnd < clipL || a.xStart > clipR) continue;

      final y = up ? ay - (a.laneIndex + 1) * (laneHeight + laneGap)
          : ay + a.laneIndex * (laneHeight + laneGap) + timeAxisTotal / 2;
      final r = Rect.fromLTWH(a.xStart, y, a.xEnd - a.xStart, laneHeight);
      final col = _pc(t.color);

      if (laneHeight < 22) {
        c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(4)), Paint()..color = col);
        final tp = TextPainter(text: TextSpan(text: t.title, style: TextStyle(
            color: Colors.white, fontSize: max(8.0, laneHeight - 10), fontWeight: FontWeight.w500)),
            maxLines: 1, ellipsis: '\u2026', textDirection: ui.TextDirection.ltr)
          ..layout(maxWidth: r.width - 6);
        tp.paint(c, Offset(r.left + 3, r.center.dy - tp.height / 2));
      } else {
        TaskBarPainter(task: t, rect: r, color: col, textColor: Colors.white, isDark: isDark)
            .paint(c);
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

  // P0: shouldRepaint 不检查 scrollOffset → 滚动时缓存有效
  @override
  bool shouldRepaint(TimelinePainter oldDelegate) =>
      pixelsPerMs != oldDelegate.pixelsPerMs || nowMs != oldDelegate.nowMs ||
      laneHeight != oldDelegate.laneHeight || laneResult != oldDelegate.laneResult ||
      viewportWidth != oldDelegate.viewportWidth;
}
