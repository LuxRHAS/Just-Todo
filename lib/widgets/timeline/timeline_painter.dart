import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/task.dart';
import 'task_bar_painter.dart';
import 'timeline_lane_engine.dart';

/// 时间线 CustomPainter
///
/// 使用全局时间原点 (timeOriginMs) 计算所有坐标。
/// 画布宽度 = (全局最晚时间 - timeOriginMs) * pixelsPerMs。
class TimelinePainter extends CustomPainter {
  final List<TimelineTask> tasks;
  final Map<int, LaneAssignment> laneMap;
  final double pixelsPerMs;
  final double laneHeight;
  final double laneGap;
  final double timeAxisHeight;
  final double laneAreaTopOffset;
  final int timeOriginMs;
  final bool isDark;
  final int nowMs;

  TimelinePainter({
    required this.tasks,
    required this.laneMap,
    required this.pixelsPerMs,
    required this.laneHeight,
    this.laneGap = 6.0,
    this.timeAxisHeight = 50.0,
    this.laneAreaTopOffset = 0.0,
    this.timeOriginMs = 0,
    required this.isDark,
    required this.nowMs,
  });

  DateFormat get _dateFormat => DateFormat('M/d');

  int get numLanes {
    if (laneMap.isEmpty) return 1;
    return laneMap.values.map((l) => l.laneIndex).reduce(max) + 1;
  }

  /// 时间戳 → X 坐标
  double _toX(int timestampMs) =>
      (timestampMs - timeOriginMs) * pixelsPerMs;

  /// 画布左端对应的时间戳
  int get _canvasLeftMs => timeOriginMs;

  /// 画布右端对应的时间戳
  int _canvasRightMs(Size size) =>
      timeOriginMs + (size.width / pixelsPerMs).round();

  double _laneAreaTop(Size size) => laneAreaTopOffset + 4;
  double _laneAreaBottom(Size size) => size.height - timeAxisHeight;

  @override
  void paint(Canvas canvas, Size size) {
    _drawLaneBackgrounds(canvas, size);
    _drawDateGrid(canvas, size);
    _drawTaskBars(canvas, size);
    _drawNowIndicator(canvas, size);
    _drawTimeAxis(canvas, size);
  }

  Color _outlineColor() => isDark ? Colors.white12 : Colors.black12;
  Color _onSurface() => isDark ? Colors.white70 : Colors.black54;

  // ─── 泳道交替背景 ───

  void _drawLaneBackgrounds(Canvas canvas, Size size) {
    final bottom = _laneAreaBottom(size);
    for (int i = 0; i < numLanes; i++) {
      if (i % 2 == 0) continue;
      final y = _laneAreaTop(size) + i * (laneHeight + laneGap);
      final h = (y + laneHeight > bottom) ? max(0.0, bottom - y) : laneHeight;
      if (h <= 0) continue;
      canvas.drawRect(
        Rect.fromLTWH(0, y, size.width, h),
        Paint()..color = _outlineColor().withOpacity(0.3),
      );
    }
  }

  // ─── 日期网格 ───

  void _drawDateGrid(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = _outlineColor()
      ..strokeWidth = 0.5;

    // 基于全局画布范围计算可见日期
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

    final areaTop = _laneAreaTop(size);
    final areaBottom = _laneAreaBottom(size);
    final axisY = areaBottom + 4;

    var day = startDay;
    while (day.isBefore(endDay)) {
      final x = _toX(day.millisecondsSinceEpoch);
      if (x < -10 || x > size.width + 10) {
        day = day.add(const Duration(days: 1));
        continue;
      }

      canvas.drawLine(Offset(x, areaTop), Offset(x, axisY), gridPaint);

      final tp = TextPainter(
        text: TextSpan(
          text: _dateFormat.format(day.toLocal()),
          style: TextStyle(
              color: _onSurface(), fontSize: 10, fontWeight: FontWeight.w500),
        ),
        textDirection: ui.TextDirection.ltr,
      );
      tp.layout();
      tp.paint(canvas, Offset(x - tp.width / 2, axisY + 6));

      day = day.add(const Duration(days: 1));
    }
  }

  // ─── 任务条 ───

  void _drawTaskBars(Canvas canvas, Size size) {
    final bottom = _laneAreaBottom(size);
    for (final task in tasks) {
      final assignment = laneMap[task.id];
      if (assignment == null) continue;

      final y = _laneAreaTop(size) + assignment.laneIndex * (laneHeight + laneGap);
      if (y >= bottom) continue;

      final barHeight =
          (y + laneHeight > bottom) ? max(12.0, bottom - y) : laneHeight;

      // 使用引擎已计算的坐标（引擎用 pixelsPerMs 计算）
      final barRect = Rect.fromLTWH(
        assignment.xStart,
        y,
        assignment.xEnd - assignment.xStart,
        barHeight,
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

    final areaTop = _laneAreaTop(size);
    final areaBottom = _laneAreaBottom(size);

    final linePaint = Paint()
      ..color = Colors.red
      ..strokeWidth = 2;
    canvas.drawLine(Offset(nowX, areaTop), Offset(nowX, areaBottom), linePaint);

    final tp = TextPainter(
      text: const TextSpan(
        text: '今天',
        style: TextStyle(
            color: Colors.red, fontSize: 11, fontWeight: FontWeight.bold),
      ),
      textDirection: ui.TextDirection.ltr,
    );
    tp.layout();

    final labelY = max(0.0, areaTop - 20);
    canvas.drawRect(
      Rect.fromCenter(
          center: Offset(nowX, labelY),
          width: tp.width + 10,
          height: tp.height + 6),
      Paint()..color = Colors.red.withOpacity(0.15),
    );
    tp.paint(canvas, Offset(nowX - tp.width / 2, labelY - tp.height / 2));
  }

  // ─── 时间轴 ───

  void _drawTimeAxis(Canvas canvas, Size size) {
    final axisY = _laneAreaBottom(size) + 4;
    canvas.drawLine(
      Offset(0, axisY),
      Offset(size.width, axisY),
      Paint()
        ..color = _onSurface()
        ..strokeWidth = 1.5,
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
        nowMs != oldDelegate.nowMs ||
        laneHeight != oldDelegate.laneHeight ||
        timeOriginMs != oldDelegate.timeOriginMs;
  }
}
