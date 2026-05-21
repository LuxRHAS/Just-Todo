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
  final double viewportWidth; // 屏幕可视宽度 (px)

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

  DateFormat get _dateShort => DateFormat('M/d');
  DateFormat get _dateMonth => DateFormat('M月');

  double _axisCenterY(Size size) => size.height / 2;
  double _toX(int ms) => (ms - timeOriginMs) * pixelsPerMs;

  @override
  void paint(Canvas canvas, Size size) {
    _drawDateGrid(canvas, size);
    _drawTaskBars(canvas, size, laneResult.above, true);
    _drawTaskBars(canvas, size, laneResult.below, false);
    _drawNowIndicator(canvas, size);
  }

  Color _onSurface() => isDark ? Colors.white70 : Colors.black54;
  Color _outlineColor() => isDark ? Colors.white30 : Colors.black26;

  // ─── 日期刻度 — 基于可视窗口天数自适应间隔 ───

  void _drawDateGrid(Canvas canvas, Size size) {
    final axisY = _axisCenterY(size);

    // 修复 1: 基于可视窗口天数(viewportWidth/pixelsPerMs) 而非全画布
    final visibleDays = viewportWidth / (pixelsPerMs * 86400000);

    final int labelInterval;
    final int minorInterval;
    final bool showMonth;

    if (visibleDays > 180) {
      labelInterval = 30; minorInterval = 7; showMonth = true;
    } else if (visibleDays > 60) {
      labelInterval = 7;  minorInterval = 1; showMonth = false;
    } else if (visibleDays > 14) {
      labelInterval = 2;  minorInterval = 1; showMonth = false;
    } else {
      labelInterval = 1;  minorInterval = 1; showMonth = false;
    }

    // 画布时间范围
    final leftMs = timeOriginMs;
    final rightMs = timeOriginMs + (size.width / pixelsPerMs).round();
    final startDayMs = (leftMs / 86400000).floor() * 86400000;
    final endDayMs = ((rightMs / 86400000).ceil() + 2) * 86400000;

    final gridPaint = Paint()..color = _outlineColor()..strokeWidth = 0.5;
    final axisPaint = Paint()..color = _onSurface()..strokeWidth = 1.5;

    // 中央横轴主线
    canvas.drawLine(Offset(0, axisY), Offset(size.width, axisY), axisPaint);

    for (int dayMs = startDayMs; dayMs <= endDayMs; dayMs += 86400000) {
      final day = DateTime.fromMillisecondsSinceEpoch(dayMs, isUtc: true);
      final dayOfMonth = day.toLocal().day;

      final isMajor = dayOfMonth % labelInterval == 0;
      final isMinor = dayOfMonth % minorInterval == 0;
      if (!isMajor && !isMinor) continue;

      final x = _toX(dayMs);
      if (x < -10 || x > size.width + 10) continue;

      if (isMajor) {
        canvas.drawLine(Offset(x, axisY - 8), Offset(x, axisY + 8), axisPaint);
      } else {
        canvas.drawLine(Offset(x, axisY - 4), Offset(x, axisY + 4), gridPaint);
      }

      if (isMajor) {
        final label = showMonth && dayOfMonth == 1
            ? _dateMonth.format(day.toLocal())
            : _dateShort.format(day.toLocal());

        final tp = TextPainter(
          text: TextSpan(
            text: label,
            style: TextStyle(
              color: _onSurface(), fontSize: 10,
              fontWeight: showMonth && dayOfMonth == 1
                  ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          textDirection: ui.TextDirection.ltr,
        );
        tp.layout();
        tp.paint(canvas, Offset(x - tp.width / 2, axisY + 8));
      }
    }
  }

  // ─── 任务条 ───

  void _drawTaskBars(Canvas canvas, Size size,
      Map<int, LaneAssignment> laneMap, bool isAbove) {
    final axisY = _axisCenterY(size);
    for (final task in tasks) {
      final assignment = laneMap[task.id];
      if (assignment == null) continue;

      final y = isAbove
          ? axisY - (assignment.laneIndex + 1) * (laneHeight + laneGap)
          : axisY + assignment.laneIndex * (laneHeight + laneGap) +
              timeAxisTotal / 2;

      final barRect = Rect.fromLTWH(
        assignment.xStart, y,
        assignment.xEnd - assignment.xStart, laneHeight,
      );

      final color = _parseColor(task.color);
      if (laneHeight < 24) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(barRect, const Radius.circular(4)),
          Paint()..color = color,
        );
        final tp = TextPainter(
          text: TextSpan(
            text: task.title,
            style: TextStyle(
              color: Colors.white,
              fontSize: max(9.0, laneHeight - 8),
              fontWeight: FontWeight.w500,
            ),
          ),
          maxLines: 1, ellipsis: '\u2026',
          textDirection: ui.TextDirection.ltr,
        );
        tp.layout(maxWidth: barRect.width - 8);
        tp.paint(canvas,
            Offset(barRect.left + 4, barRect.center.dy - tp.height / 2));
      } else {
        final painter = TaskBarPainter(
          task: task, rect: barRect, color: color,
          textColor: Colors.white, isDark: isDark,
        );
        painter.paint(canvas);
      }
    }
  }

  // ─── "今天"指示器 ───

  void _drawNowIndicator(Canvas canvas, Size size) {
    final nowX = _toX(nowMs);
    if (nowX < -20 || nowX > size.width + 20) return;

    final axisY = _axisCenterY(size);
    final linePaint = Paint()..color = Colors.red..strokeWidth = 2;
    canvas.drawLine(Offset(nowX, axisY - 14), Offset(nowX, axisY + 14), linePaint);

    final tp = TextPainter(
      text: const TextSpan(
        text: '今天',
        style: TextStyle(color: Colors.red, fontSize: 10, fontWeight: FontWeight.bold),
      ),
      textDirection: ui.TextDirection.ltr,
    );
    tp.layout();
    canvas.drawRect(
      Rect.fromCenter(
          center: Offset(nowX, axisY - 22), width: tp.width + 8, height: tp.height + 4),
      Paint()..color = Colors.red.withOpacity(0.12),
    );
    tp.paint(canvas, Offset(nowX - tp.width / 2, axisY - 22 - tp.height / 2));
  }

  Color _parseColor(String hex) {
    hex = hex.replaceFirst('#', '');
    if (hex.length == 6) hex = 'FF$hex';
    return Color(int.parse(hex, radix: 16));
  }

  @override
  bool shouldRepaint(covariant TimelinePainter oldDelegate) {
    return pixelsPerMs != oldDelegate.pixelsPerMs ||
        nowMs != oldDelegate.nowMs ||
        laneHeight != oldDelegate.laneHeight ||
        laneResult != oldDelegate.laneResult ||
        viewportWidth != oldDelegate.viewportWidth;
  }
}
