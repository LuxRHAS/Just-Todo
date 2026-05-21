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

  late final _ds = DateFormat('M/d');
  late final _dm = DateFormat('M月');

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

  // ═══ 月分界线（浅蓝）+ 年份分界线（浅红） ═══
  void _drawMonthLines(Canvas c, Size s) {
    final lm = timeOriginMs;
    final rm = timeOriginMs + (s.width / max(pixelsPerMs, 1e-9)).round();
    final mp = Paint()..color = const Color(0x3081D4FA)..strokeWidth = 1.0;
    final yp = Paint()..color = const Color(0x30E57373)..strokeWidth = 1.5;

    var m = DateTime.fromMillisecondsSinceEpoch(
        (lm / 86400000).floor() * 86400000, isUtc: true);
    final end = DateTime.fromMillisecondsSinceEpoch(
        ((rm / 86400000).ceil() + 2) * 86400000, isUtc: true);

    while (m.isBefore(end)) {
      final x = _x(m.millisecondsSinceEpoch);
      if (x >= -5 && x <= s.width + 5 && m.day == 1) {
        if (m.month == 1) {
          c.drawLine(Offset(x, 0), Offset(x, s.height), yp); // 年线红
        } else {
          c.drawLine(Offset(x, 0), Offset(x, s.height), mp); // 月线蓝
        }
      }
      m = DateTime(m.year, m.month + 1, 1, 0, 0, 0, 0, 0);
    }
  }

  // ═══ 周分界线（浅绿，仅月视图可见天数30-90时显示） ═══
  void _drawWeekLines(Canvas c, Size s) {
    final vd = viewportWidth / max(pixelsPerMs * 86400000, 1e-9);
    if (vd < 30 || vd > 90) return; // 仅在月视图范围

    final wp = Paint()..color = const Color(0x3081C784)..strokeWidth = 0.8;
    final lm = timeOriginMs;
    final rm = timeOriginMs + (s.width / max(pixelsPerMs, 1e-9)).round();

    // 找到一个最近的周一作为起点（ISO周一 = 4 - (weekday%7) 的偏移）
    var d = DateTime.fromMillisecondsSinceEpoch(
        (lm / 86400000).floor() * 86400000, isUtc: true);
    // 周一: weekday=1 (DateTime.monday=1)
    while (d.weekday != DateTime.monday) {
      d = d.add(const Duration(days: 1));
    }
    final end = DateTime.fromMillisecondsSinceEpoch(
        ((rm / 86400000).ceil() + 2) * 86400000, isUtc: true);

    while (d.isBefore(end)) {
      final x = _x(d.millisecondsSinceEpoch);
      if (x >= -5 && x <= s.width + 5) {
        c.drawLine(Offset(x, 0), Offset(x, s.height), wp);
      }
      d = d.add(const Duration(days: 7));
    }
  }

  // ═══ 横轴 ═══
  void _drawAxis(Canvas c, Size s) {
    final y = _ay(s);
    c.drawLine(Offset(0, y), Offset(s.width, y),
        Paint()..color = _on()..strokeWidth = 1.5);
  }

  // ═══ 修复 2: 防重叠日期标签 ═══
  void _drawDateLabels(Canvas c, Size s) {
    final vd = viewportWidth / max(pixelsPerMs * 86400000, 1e-9);

    int step, tick; bool mLabel; int fontSize;
    if (vd > 240)       { step = 30; tick = 10; mLabel = true;  fontSize = 9; }
    else if (vd > 120)  { step = 14; tick = 7;  mLabel = true;  fontSize = 9; }
    else if (vd > 60)   { step = 7;  tick = 1;  mLabel = false; fontSize = 10; }
    else if (vd > 30)   { step = 3;  tick = 1;  mLabel = false; fontSize = 10; }
    else if (vd > 14)   { step = 2;  tick = 1;  mLabel = false; fontSize = 10; }
    else if (vd > 7)    { step = 1;  tick = 1;  mLabel = false; fontSize = 10; }
    else if (vd > 3)    { step = 1;  tick = -1; mLabel = false; fontSize = 11; }
    else                { step = 1;  tick = -1; mLabel = false; fontSize = 11; }

    final lm = timeOriginMs;
    final rm = timeOriginMs + (s.width / max(pixelsPerMs, 1e-9)).round();
    final sd = (lm / 86400000).floor() * 86400000;
    final ed = ((rm / 86400000).ceil() + 2) * 86400000;

    final gP = Paint()..color = _ol()..strokeWidth = 0.5;
    final aP = Paint()..color = _on()..strokeWidth = 1.2;
    final ay = _ay(s);

    // 反重叠：记录上次标签右边缘，跳过太近的标签
    double lastLabelR = -1e6;

    for (int dm = sd; dm <= ed; dm += 86400000) {
      final d = DateTime.fromMillisecondsSinceEpoch(dm, isUtc: true);
      final dom = d.toLocal().day;
      final isL = dom % step == 0 || (mLabel && dom == 1);
      final isT = tick > 0 && dom % tick == 0;
      if (!isL && !isT) continue;

      final x = _x(dm);
      if (x < -10 || x > s.width + 10) continue;

      final tl = isL ? 8.0 : 4.0;
      c.drawLine(Offset(x, ay - tl), Offset(x, ay + tl), isL ? aP : gP);

      if (!isL) continue;

      final lbl = (mLabel && dom == 1) ? _dm.format(d.toLocal()) : _ds.format(d.toLocal());
      final tp = TextPainter(
        text: TextSpan(text: lbl, style: TextStyle(color: _on(),
            fontSize: fontSize.toDouble(),
            fontWeight: (mLabel && dom == 1) ? FontWeight.w700 : FontWeight.w500)),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      final lx = x - tp.width / 2;

      // 防重叠：如果与上个标签重叠则跳过
      if (lx < lastLabelR + 4) continue;
      lastLabelR = lx + tp.width;

      tp.paint(c, Offset(lx, ay + 8));
    }
  }

  // ═══ 任务条 ═══

  void _drawBars(Canvas c, Size s, Map<int, LaneAssignment> m, bool up) {
    final ay = _ay(s);
    for (final t in tasks) {
      final a = m[t.id]; if (a == null) continue;
      final y = up ? ay - (a.laneIndex + 1) * (laneHeight + laneGap)
          : ay + a.laneIndex * (laneHeight + laneGap) + timeAxisTotal / 2;
      final r = Rect.fromLTWH(a.xStart, y, a.xEnd - a.xStart, laneHeight);
      final col = _pc(t.color);

      if (laneHeight < 22) {
        c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(4)),
            Paint()..color = col);
        final fz = max(8.0, laneHeight - 10);
        final tp = TextPainter(text: TextSpan(text: t.title, style: TextStyle(
            color: Colors.white, fontSize: fz, fontWeight: FontWeight.w500)),
            maxLines: 1, ellipsis: '\u2026', textDirection: ui.TextDirection.ltr)
          ..layout(maxWidth: r.width - 6);
        tp.paint(c, Offset(r.left + 3, r.center.dy - tp.height / 2));
      } else {
        TaskBarPainter(task: t, rect: r, color: col,
            textColor: Colors.white, isDark: isDark).paint(c);
      }
    }
  }

  // ═══ 今天 ═══

  void _drawNow(Canvas c, Size s) {
    final x = _x(nowMs);
    if (x < -20 || x > s.width + 20) return;
    final ay = _ay(s), p = Paint()..color = Colors.red..strokeWidth = 2;
    c.drawLine(Offset(x, ay - 16), Offset(x, ay + 16), p);
    final tp = TextPainter(text: const TextSpan(text: '今天', style: TextStyle(
        color: Colors.red, fontSize: 10, fontWeight: FontWeight.bold)),
        textDirection: ui.TextDirection.ltr)..layout();
    c.drawRect(Rect.fromCenter(center: Offset(x, ay - 24),
        width: tp.width + 8, height: tp.height + 4),
        Paint()..color = Colors.red.withOpacity(0.12));
    tp.paint(c, Offset(x - tp.width / 2, ay - 24 - tp.height / 2));
  }

  Color _pc(String h) {
    h = h.replaceFirst('#', '');
    if (h.length == 6) h = 'FF$h';
    return Color(int.parse(h, radix: 16));
  }

  @override
  bool shouldRepaint(TimelinePainter oldDelegate) =>
      pixelsPerMs != oldDelegate.pixelsPerMs || nowMs != oldDelegate.nowMs ||
      laneHeight != oldDelegate.laneHeight || laneResult != oldDelegate.laneResult ||
      viewportWidth != oldDelegate.viewportWidth;
}
