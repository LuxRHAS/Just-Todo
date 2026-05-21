import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/task.dart';
import 'task_bar_painter.dart';
import 'timeline_lane_engine.dart';

/// 时间线 CustomPainter — 中央横轴版
///
/// 布局:
/// ┌─────────────────────┐
/// │  上方泳道区域        │  ← above tasks
/// │  ═══ 横轴 ═══       │  ← 日期标记 + 底线
/// │  下方泳道区域        │  ← below tasks
/// └─────────────────────┘
class TimelinePainter extends CustomPainter {
  final List<TimelineTask> tasks;
  final TimelineLaneResult laneResult;
  final double pixelsPerMs;
  final double laneHeight;
  final double laneGap;
  final double timeAxisTotal; // 横轴占用高度（日期标签+线+间距）
  final int timeOriginMs;
  final bool isDark;
  final int nowMs;

  TimelinePainter({
    required this.tasks,
    required this.laneResult,
    required this.pixelsPerMs,
    required this.laneHeight,
    this.laneGap = 6.0,
    this.timeAxisTotal = 54.0,
    this.timeOriginMs = 0,
    required this.isDark,
    required this.nowMs,
  });

  DateFormat get _dateFormat => DateFormat('M/d');

  /// 横轴中心 Y（整个画布的垂直中点）
  double _axisCenterY(Size size) => size.height / 2;

  int get _canvasLeftMs => timeOriginMs;
  int _canvasRightMs(Size size) =>
      timeOriginMs + (size.width / pixelsPerMs).round();

  double _toX(int ms) => (ms - timeOriginMs) * pixelsPerMs;

  @override
  void paint(Canvas canvas, Size size) {
    _drawAboveLanes(canvas, size);
    _drawBelowLanes(canvas, size);
    _drawDateGrid(canvas, size);
    _drawTaskBars(canvas, size, laneResult.above, true);
    _drawTaskBars(canvas, size, laneResult.below, false);
    _drawNowIndicator(canvas, size);
  }

  Color _outlineColor() => isDark ? Colors.white12 : Colors.black12;
  Color _onSurface() => isDark ? Colors.white70 : Colors.black54;

  // ─── 上方泳道背景 ───
  void _drawAboveLanes(Canvas canvas, Size size) {
    final axisY = _axisCenterY(size);
    for (int i = 0; i < laneResult.aboveLaneCount; i++) {
      final y = axisY - (i + 1) * (laneHeight + laneGap) - 2;
      if (i % 2 == 0) {
        canvas.drawRect(
          Rect.fromLTWH(0, y, size.width, laneHeight),
          Paint()..color = _outlineColor().withOpacity(0.3),
        );
      }
    }
  }

  // ─── 下方泳道背景 ───
  void _drawBelowLanes(Canvas canvas, Size size) {
    final axisY = _axisCenterY(size);
    for (int i = 0; i < laneResult.belowLaneCount; i++) {
      final y = axisY + i * (laneHeight + laneGap) + timeAxisTotal / 2 + 2;
      if (i % 2 == 0) {
        canvas.drawRect(
          Rect.fromLTWH(0, y, size.width, laneHeight),
          Paint()..color = _outlineColor().withOpacity(0.3),
        );
      }
    }
  }

  // ─── 日期网格 + 中央横轴 ───
  void _drawDateGrid(Canvas canvas, Size size) {
    final axisY = _axisCenterY(size);
    final leftMs = _canvasLeftMs;
    final rightMs = _canvasRightMs(size);

    final startDay = DateTime.fromMillisecondsSinceEpoch(
      (leftMs / 86400000).floor() * 86400000,
      isUtc: true,
    );
    final endDay = DateTime.fromMillisecondsSinceEpoch(
      ((rightMs / 86400000).ceil() + 2) * 86400000,
      isUtc: true,
    );

    final gridPaint = Paint()
      ..color = _outlineColor()
      ..strokeWidth = 0.5;

    // 横轴主线
    canvas.drawLine(
      Offset(0, axisY),
      Offset(size.width, axisY),
      Paint()
        ..color = _onSurface()
        ..strokeWidth = 1.5,
    );

    var day = startDay;
    while (day.isBefore(endDay)) {
      final x = _toX(day.millisecondsSinceEpoch);
      if (x < -10 || x > size.width + 10) {
        day = day.add(const Duration(days: 1));
        continue;
      }

      // 短刻度线
      canvas.drawLine(
        Offset(x, axisY - 6),
        Offset(x, axisY + 6),
        gridPaint,
      );

      // 日期标签（横轴下方）
      final tp = TextPainter(
        text: TextSpan(
          text: _dateFormat.format(day.toLocal()),
          style: TextStyle(
            color: _onSurface(),
            fontSize: 10,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      );
      tp.layout();
      tp.paint(canvas, Offset(x - tp.width / 2, axisY + 8));

      day = day.add(const Duration(days: 1));
    }
  }

  // ─── 任务条 ───
  void _drawTaskBars(
      Canvas canvas, Size size, Map<int, LaneAssignment> laneMap, bool isAbove) {
    final axisY = _axisCenterY(size);

    for (final task in tasks) {
      final assignment = laneMap[task.id];
      if (assignment == null) continue;

      final y = isAbove
          ? axisY - (assignment.laneIndex + 1) * (laneHeight + laneGap) - 2
          : axisY + assignment.laneIndex * (laneHeight + laneGap) +
              timeAxisTotal / 2 + 2;

      final barRect = Rect.fromLTWH(
        assignment.xStart,
        y,
        assignment.xEnd - assignment.xStart,
        laneHeight,
      );

      final color = _parseColor(task.color);
      final painter = TaskBarPainter(
        task: task,
        rect: barRect,
        color: color,
        textColor: Colors.white,
        isDark: isDark,
      );
      painter.paint(canvas);
    }
  }

  // ─── "今天"指示器 ───
  void _drawNowIndicator(Canvas canvas, Size size) {
    final nowX = _toX(nowMs);
    if (nowX < -20 || nowX > size.width + 20) return;

    final axisY = _axisCenterY(size);

    final linePaint = Paint()
      ..color = Colors.red
      ..strokeWidth = 2;

    // 从上方区域底到下方区域顶
    final topY = laneResult.aboveLaneCount > 0
        ? axisY - laneResult.aboveLaneCount * (laneHeight + laneGap) - 2
        : axisY - 20;
    final bottomY = laneResult.belowLaneCount > 0
        ? axisY + laneResult.belowLaneCount * (laneHeight + laneGap) +
            timeAxisTotal / 2 + 2 + laneHeight
        : axisY + 20;

    canvas.drawLine(Offset(nowX, topY), Offset(nowX, bottomY), linePaint);

    // 标签（横轴上方）
    final tp = TextPainter(
      text: const TextSpan(
        text: '今天',
        style: TextStyle(
          color: Colors.red,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
    );
    tp.layout();
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(nowX, topY - 12),
        width: tp.width + 10,
        height: tp.height + 6,
      ),
      Paint()..color = Colors.red.withOpacity(0.15),
    );
    tp.paint(canvas, Offset(nowX - tp.width / 2, topY - tp.height / 2 - 12));
  }

  Color _parseColor(String hex) {
    hex = hex.replaceFirst('#', '');
    if (hex.length == 6) hex = 'FF$hex';
    return Color(int.parse(hex, radix: 16));
  }

  @override
  bool shouldRepaint(covariant TimelinePainter oldDelegate) {
    return tasks != oldDelegate.tasks ||
        laneResult != oldDelegate.laneResult ||
        pixelsPerMs != oldDelegate.pixelsPerMs ||
        nowMs != oldDelegate.nowMs ||
        laneHeight != oldDelegate.laneHeight ||
        timeOriginMs != oldDelegate.timeOriginMs;
  }
}
