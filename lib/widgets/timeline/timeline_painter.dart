import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/task.dart';
import 'task_bar_painter.dart';
import 'timeline_lane_engine.dart';

/// 时间线 CustomPainter — 精简版
///
/// 布局: 中央横轴, 上方/下方各堆叠紧凑横条, 无多余底色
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
  });

  DateFormat get _dateFormat => DateFormat('M/d');

  double _axisCenterY(Size size) => size.height / 2;
  int _canvasRightMs(Size size) => timeOriginMs + (size.width / pixelsPerMs).round();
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

  // ─── 日期刻度 + 中央横轴（仅绘制可见日期） ───

  void _drawDateGrid(Canvas canvas, Size size) {
    final axisY = _axisCenterY(size);
    final rightMs = _canvasRightMs(size);

    // 画布跨越天数，决定日期标签间隔
    final totalDays = (rightMs - timeOriginMs) / 86400000;
    final int labelInterval; // 每N天一个标签
    if (totalDays > 365) {
      labelInterval = 30; // 按月标
    } else if (totalDays > 90) {
      labelInterval = 7;  // 按周标
    } else if (totalDays > 30) {
      labelInterval = 3;  // 每3天
    } else {
      labelInterval = 1;  // 每天
    }

    final startDayMs = (timeOriginMs / 86400000).floor() * 86400000;
    final endDayMs = ((rightMs / 86400000).ceil() + 2) * 86400000;

    final gridPaint = Paint()..color = _outlineColor()..strokeWidth = 0.5;

    // 横轴主线
    final axisPaint = Paint()..color = _onSurface()..strokeWidth = 1.5;
    canvas.drawLine(Offset(0, axisY), Offset(size.width, axisY), axisPaint);

    for (int dayMs = startDayMs; dayMs <= endDayMs; dayMs += 86400000) {
      final dayIdx = (dayMs / 86400000).floor();
      if (dayIdx % labelInterval != 0) continue; // 跳过节拍

      final x = _toX(dayMs);
      if (x < -10 || x > size.width + 10) continue;

      final isMajor = (labelInterval >= 7 && dayIdx % (labelInterval * 4) == 0) ||
          (labelInterval < 7);

      // 刻度线
      canvas.drawLine(
        Offset(x, axisY - 4),
        Offset(x, axisY + 4),
        isMajor ? axisPaint : gridPaint,
      );

      // 日期标签
      final day = DateTime.fromMillisecondsSinceEpoch(dayMs, isUtc: true);
      final tp = TextPainter(
        text: TextSpan(
          text: _dateFormat.format(day.toLocal()),
          style: TextStyle(
            color: _onSurface(),
            fontSize: 10,
            fontWeight: isMajor ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      );
      tp.layout();
      tp.paint(canvas, Offset(x - tp.width / 2, axisY + 6));
    }
  }

  // ─── 任务条（紧凑横条） ───

  void _drawTaskBars(
      Canvas canvas, Size size, Map<int, LaneAssignment> laneMap, bool isAbove) {
    final axisY = _axisCenterY(size);
    for (final task in tasks) {
      final assignment = laneMap[task.id];
      if (assignment == null) continue;

      final y = isAbove
          ? axisY - (assignment.laneIndex + 1) * (laneHeight + laneGap)
          : axisY + assignment.laneIndex * (laneHeight + laneGap) + timeAxisTotal / 2;

      final barRect = Rect.fromLTWH(
        assignment.xStart,
        y,
        assignment.xEnd - assignment.xStart,
        laneHeight,
      );

      final color = _parseColor(task.color);
      // 极窄条时简化绘制
      if (laneHeight < 24) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(barRect, const Radius.circular(4)),
          Paint()..color = color,
        );
        // 小字号标题
        final tp = TextPainter(
          text: TextSpan(
            text: task.title,
            style: TextStyle(
              color: Colors.white,
              fontSize: max(9.0, laneHeight - 8),
              fontWeight: FontWeight.w500,
            ),
          ),
          maxLines: 1,
          ellipsis: '…',
          textDirection: ui.TextDirection.ltr,
        );
        tp.layout(maxWidth: barRect.width - 8);
        tp.paint(canvas, Offset(barRect.left + 4, barRect.center.dy - tp.height / 2));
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

    // 只画一个小指示线在轴线上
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
      Rect.fromCenter(center: Offset(nowX, axisY - 22), width: tp.width + 8, height: tp.height + 4),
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
        laneResult != oldDelegate.laneResult;
  }
}
