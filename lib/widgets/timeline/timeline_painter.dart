import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/task.dart';
import 'task_bar_painter.dart';
import 'timeline_lane_engine.dart';

/// 时间线 CustomPainter
class TimelinePainter extends CustomPainter {
  final List<TimelineTask> tasks;
  final Map<int, LaneAssignment> laneMap;
  final double pixelsPerMs;
  final double laneHeight;
  final double viewportLeftMs;
  final double viewportRightMs;
  final bool isDark;
  final int nowMs;

  TimelinePainter({
    required this.tasks,
    required this.laneMap,
    required this.pixelsPerMs,
    required this.laneHeight,
    required this.viewportLeftMs,
    required this.viewportRightMs,
    required this.isDark,
    required this.nowMs,
  });

  double get _timeAxisHeight => 50.0;
  double get _topPadding => 20.0;
  double get _laneGap => 8.0;
  DateFormat get _dateFormat => DateFormat('M/d');

  int get numLanes {
    if (laneMap.isEmpty) return 1;
    return laneMap.values.map((l) => l.laneIndex).reduce(max) + 1;
  }

  @override
  void paint(Canvas canvas, Size size) {
    _drawBackground(canvas, size);
    _drawDateGrid(canvas, size);
    _drawTaskBars(canvas, size);
    _drawNowIndicator(canvas, size);
  }

  Color _outlineColor() => isDark ? Colors.white12 : Colors.black12;
  Color _onSurface() => isDark ? Colors.white70 : Colors.black54;

  void _drawBackground(Canvas canvas, Size size) {
    // 交替泳道背景
    for (int i = 0; i < numLanes; i++) {
      if (i % 2 == 0) continue;
      final y = _topPadding + i * (laneHeight + _laneGap);
      final rect = Rect.fromLTWH(0, y, size.width, laneHeight);
      canvas.drawRect(
        rect,
        Paint()..color = _outlineColor().withOpacity(0.3),
      );
    }
  }

  void _drawDateGrid(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = _outlineColor()
      ..strokeWidth = 0.5;

    // 计算可见日期范围
    final startDay = DateTime.fromMillisecondsSinceEpoch(
      (viewportLeftMs / 86400000).floor() * 86400000,
      isUtc: true,
    );
    final endDay = DateTime.fromMillisecondsSinceEpoch(
      ((viewportRightMs / 86400000).ceil() + 1) * 86400000,
      isUtc: true,
    );

    final areaTop = _topPadding;
    final areaBottom = _topPadding + numLanes * (laneHeight + _laneGap);

    // 绘制日期分隔线
    var day = startDay;
    while (day.isBefore(endDay)) {
      final x = day.millisecondsSinceEpoch * pixelsPerMs;

      // 垂直线
      canvas.drawLine(
        Offset(x, areaTop),
        Offset(x, areaBottom),
        gridPaint,
      );

      // 日期标签（在时间轴上）
      final textPainter = TextPainter(
        text: TextSpan(
          text: _dateFormat.format(day.toLocal()),
          style: TextStyle(
            color: _onSurface(),
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(x - textPainter.width / 2, size.height - _timeAxisHeight + 28),
      );

      day = day.add(const Duration(days: 1));
    }

    // 时间轴底线
    final axisY = size.height - _timeAxisHeight;
    canvas.drawLine(
      Offset(0, axisY),
      Offset(size.width, axisY),
      Paint()
        ..color = _onSurface()
        ..strokeWidth = 1.5,
    );
  }

  void _drawTaskBars(Canvas canvas, Size size) {
    for (final task in tasks) {
      final assignment = laneMap[task.id];
      if (assignment == null) continue;

      final y = _topPadding + assignment.laneIndex * (laneHeight + _laneGap);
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

  void _drawNowIndicator(Canvas canvas, Size size) {
    final nowX = nowMs * pixelsPerMs;
    final areaTop = _topPadding;
    final areaBottom = _topPadding + numLanes * (laneHeight + _laneGap);

    // 当前时间指示线
    final linePaint = Paint()
      ..color = Colors.red
      ..strokeWidth = 2;

    canvas.drawLine(
      Offset(nowX, areaTop),
      Offset(nowX, areaBottom),
      linePaint,
    );

    // "今天"标签
    final textPainter = TextPainter(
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
    textPainter.layout();
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(nowX, areaTop - 12),
        width: textPainter.width + 10,
        height: textPainter.height + 6,
      ),
      Paint()..color = Colors.red.withOpacity(0.15),
    );
    textPainter.paint(
      canvas,
      Offset(nowX - textPainter.width / 2, areaTop - 15),
    );
  }

  Color _parseColor(String hex) {
    hex = hex.replaceFirst('#', '');
    if (hex.length == 6) hex = 'FF$hex';
    return Color(int.parse(hex, radix: 16));
  }

  @override
  bool shouldRepaint(covariant TimelinePainter oldDelegate) {
    return tasks != oldDelegate.tasks ||
        laneMap != oldDelegate.laneMap ||
        pixelsPerMs != oldDelegate.pixelsPerMs ||
        nowMs != oldDelegate.nowMs;
  }
}
