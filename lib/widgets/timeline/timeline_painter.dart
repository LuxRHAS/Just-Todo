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
    required this.tasks,
    required this.laneResult,
    required this.pixelsPerMs,
    required this.laneHeight,
    this.laneGap = 4.0,
    this.timeAxisTotal = 40.0,
    this.timeOriginMs = 0,
    required this.isDark,
    required this.nowMs,
    this.viewportWidth = 360.0,
  });

  // 预初始化 text painter 减少重复分配
  late final DateFormat _dateShort = DateFormat('M/d');
  late final DateFormat _dateMonth = DateFormat('M月');

  double _axisY(Size size) => size.height / 2;
  double _x(int ms) => (ms - timeOriginMs) * pixelsPerMs;

  @override
  void paint(Canvas canvas, Size size) {
    _drawAxis(canvas, size);
    _drawDateLabels(canvas, size);
    _drawTaskBars(canvas, size, laneResult.above, true);
    _drawTaskBars(canvas, size, laneResult.below, false);
    _drawNow(canvas, size);
  }

  Color _onS() => isDark ? Colors.white70 : Colors.black54;
  Color _olC() => isDark ? Colors.white30 : Colors.black26;

  // ─── 横轴 ───
  void _drawAxis(Canvas canvas, Size size) {
    final y = _axisY(size);
    canvas.drawLine(
      Offset(0, y), Offset(size.width, y),
      Paint()..color = _onS()..strokeWidth = 1.5,
    );
  }

  // ─── 日期标签：8 档精细自适应 ───
  void _drawDateLabels(Canvas canvas, Size size) {
    final visibleDays = viewportWidth / max(pixelsPerMs * 86400000, 1e-9);

    // 8 档体系
    final int labelStep;
    final int tickStep;
    final bool showMonthLabel;

    if (visibleDays > 240)       { labelStep = 30; tickStep = 10; showMonthLabel = true; }
    else if (visibleDays > 120)  { labelStep = 14; tickStep = 7;  showMonthLabel = true; }
    else if (visibleDays > 60)   { labelStep = 7;  tickStep = 1;  showMonthLabel = false; }
    else if (visibleDays > 30)   { labelStep = 3;  tickStep = 1;  showMonthLabel = false; }
    else if (visibleDays > 14)   { labelStep = 2;  tickStep = 1;  showMonthLabel = false; }
    else if (visibleDays > 7)    { labelStep = 1;  tickStep = 1;  showMonthLabel = false; }
    else if (visibleDays > 3)    { labelStep = 1;  tickStep = -1; showMonthLabel = false; }
    else                         { labelStep = 1;  tickStep = -1; showMonthLabel = false; }

    final leftMs = timeOriginMs;
    final rightMs = timeOriginMs + (size.width / max(pixelsPerMs, 1e-9)).round();
    final startDayMs = (leftMs / 86400000).floor() * 86400000;
    final endDayMs = ((rightMs / 86400000).ceil() + 2) * 86400000;

    final gridP = Paint()..color = _olC()..strokeWidth = 0.5;
    final axisP = Paint()..color = _onS()..strokeWidth = 1.2;
    final axisY = _axisY(size);

    for (int dayMs = startDayMs; dayMs <= endDayMs; dayMs += 86400000) {
      final day = DateTime.fromMillisecondsSinceEpoch(dayMs, isUtc: true);
      final dom = day.toLocal().day; // day of month

      // 判断是否该画
      final isLabel = dom % labelStep == 0 ||
          (showMonthLabel && dom == 1);
      final isTick = tickStep > 0 && dom % tickStep == 0;

      if (!isLabel && !isTick) continue;

      final x = _x(dayMs);
      if (x < -10 || x > size.width + 10) continue;

      // 刻度线
      final tl = isLabel ? 8.0 : 4.0;
      canvas.drawLine(Offset(x, axisY - tl), Offset(x, axisY + tl),
          isLabel ? axisP : gridP);

      if (!isLabel) continue;

      // 标签
      final label = (showMonthLabel && dom == 1)
          ? _dateMonth.format(day.toLocal())
          : _dateShort.format(day.toLocal());

      final tp = TextPainter(
        text: TextSpan(text: label, style: TextStyle(
            color: _onS(), fontSize: 10,
            fontWeight: showMonthLabel && dom == 1 ? FontWeight.w700 : FontWeight.w500)),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x - tp.width / 2, axisY + 8));
    }
  }

  // ─── 任务条 ───

  void _drawTaskBars(Canvas canvas, Size size,
      Map<int, LaneAssignment> laneMap, bool isAbove) {
    final axisY = _axisY(size);
    for (final task in tasks) {
      final a = laneMap[task.id];
      if (a == null) continue;

      final y = isAbove
          ? axisY - (a.laneIndex + 1) * (laneHeight + laneGap)
          : axisY + a.laneIndex * (laneHeight + laneGap) + timeAxisTotal / 2;

      final rect = Rect.fromLTWH(a.xStart, y, a.xEnd - a.xStart, laneHeight);
      final c = _parseColor(task.color);

      if (laneHeight < 22) {
        canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(4)),
            Paint()..color = c);
        final tp = TextPainter(
          text: TextSpan(text: task.title, style: TextStyle(
              color: Colors.white, fontSize: max(8.0, laneHeight - 10),
              fontWeight: FontWeight.w500)),
          maxLines: 1, ellipsis: '\u2026', textDirection: ui.TextDirection.ltr,
        )..layout(maxWidth: rect.width - 6);
        tp.paint(canvas, Offset(rect.left + 3, rect.center.dy - tp.height / 2));
      } else {
        TaskBarPainter(task: task, rect: rect, color: c,
            textColor: Colors.white, isDark: isDark).paint(canvas);
      }
    }
  }

  // ─── "今天" ───

  void _drawNow(Canvas canvas, Size size) {
    final x = _x(nowMs);
    if (x < -20 || x > size.width + 20) return;
    final ay = _axisY(size);
    final p = Paint()..color = Colors.red..strokeWidth = 2;
    canvas.drawLine(Offset(x, ay - 16), Offset(x, ay + 16), p);
    final tp = TextPainter(
      text: const TextSpan(text: '今天', style: TextStyle(
          color: Colors.red, fontSize: 10, fontWeight: FontWeight.bold)),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    canvas.drawRect(
      Rect.fromCenter(center: Offset(x, ay - 24), width: tp.width + 8, height: tp.height + 4),
      Paint()..color = Colors.red.withOpacity(0.12),
    );
    tp.paint(canvas, Offset(x - tp.width / 2, ay - 24 - tp.height / 2));
  }

  Color _parseColor(String hex) {
    hex = hex.replaceFirst('#', '');
    if (hex.length == 6) hex = 'FF$hex';
    return Color(int.parse(hex, radix: 16));
  }

  @override
  bool shouldRepaint(TimelinePainter oldDelegate) =>
      pixelsPerMs != oldDelegate.pixelsPerMs || nowMs != oldDelegate.nowMs ||
      laneHeight != oldDelegate.laneHeight || laneResult != oldDelegate.laneResult ||
      viewportWidth != oldDelegate.viewportWidth;
}
