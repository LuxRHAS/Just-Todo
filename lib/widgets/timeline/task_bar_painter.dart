import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../models/task.dart';

/// 任务条形状绘制器
///
/// 根据任务类型绘制不同形状的任务条
class TaskBarPainter {
  final TimelineTask task;
  final Rect rect;
  final Color color;
  final Color textColor;
  final bool isDark;

  TaskBarPainter({
    required this.task,
    required this.rect,
    required this.color,
    required this.textColor,
    this.isDark = false,
  });

  void paint(Canvas canvas) {
    switch (task.taskType) {
      case TaskType.singleEvent:
        _paintSingleEvent(canvas);
        break;
      case TaskType.recurringPlan:
        _paintRecurringPlan(canvas);
        break;
      case TaskType.deadline:
        _paintDeadline(canvas);
        break;
    }
  }

  /// 绘制单次事件 - 胶囊形状
  void _paintSingleEvent(Canvas canvas) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final rrect = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(20),
    );
    canvas.drawRRect(rrect, paint);

    // 内圈装饰点
    final dotPaint = Paint()
      ..color = textColor.withOpacity(0.3)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(
      Offset(rect.left + 16, rect.center.dy),
      4,
      dotPaint,
    );

    // 标题文字
    _drawTitle(canvas, offsetX: 28);
  }

  /// 绘制长期计划 - 分段虚线边框
  void _paintRecurringPlan(Canvas canvas) {
    final bgPaint = Paint()
      ..color = color.withOpacity(0.15)
      ..style = PaintingStyle.fill;
    final borderPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    final rrect = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(12),
    );
    canvas.drawRRect(rrect, bgPaint);

    // 虚线效果 - 在上方画虚线
    _drawDashedBorder(canvas, rrect, borderPaint);

    // 重复图标
    final iconPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    _drawRepeatIcon(canvas, Offset(rect.left + 16, rect.top + 12), iconPaint);

    // 标题文字
    _drawTitle(canvas, offsetX: 36);
  }

  /// 绘制截止日期 - 箭头形状
  void _paintDeadline(Canvas canvas) {
    const arrowWidth = 16.0;
    final bgRect = Rect.fromLTWH(
      rect.left,
      rect.top,
      rect.width - arrowWidth,
      rect.height,
    );

    final path = Path();

    // 主体（圆角矩形左侧）
    final bodyRRect = RRect.fromRectAndRadius(
      bgRect,
      const Radius.circular(12),
    );

    // 箭头（三角形右侧）
    path.addRRect(bodyRRect);
    path.moveTo(rect.right - arrowWidth, rect.top);
    path.lineTo(rect.right, rect.center.dy);
    path.lineTo(rect.right - arrowWidth, rect.bottom);
    path.close();

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, paint);

    // 标题文字
    _drawTitle(canvas, offsetX: 16);
  }

  /// 绘制虚线边框
  void _drawDashedBorder(Canvas canvas, RRect rrect, Paint paint) {
    final path = Path()..addRRect(rrect);
    final metrics = path.computeMetrics();

    for (final metric in metrics) {
      double distance = 0;
      while (distance < metric.length) {
        const dashLength = 6.0;
        final end = (distance + dashLength).clamp(0.0, metric.length);
        final extractPath = metric.extractPath(distance, end);
        canvas.drawPath(extractPath, paint);
        distance += dashLength + 4; // 6px dash, 4px gap
      }
    }
  }

  /// 绘制重复图标
  void _drawRepeatIcon(Canvas canvas, Offset offset, Paint paint) {
    final path = Path()
      ..moveTo(offset.dx, offset.dy + 8)
      ..lineTo(offset.dx + 8, offset.dy)
      ..lineTo(offset.dx + 16, offset.dy + 8)
      ..moveTo(offset.dx + 16, offset.dy + 4)
      ..arcTo(
        Rect.fromCircle(center: Offset(offset.dx + 8, offset.dy + 4), radius: 8),
        0,
        3.14 * 1.5,
        false,
      );
    canvas.drawPath(path, paint..style = PaintingStyle.stroke..strokeWidth = 2);
  }

  /// 绘制标题文字
  void _drawTitle(Canvas canvas, {double offsetX = 16}) {
    Color titleColor;
    if (isDark) {
      // 暗色主题：使用对比色确保可读性
      titleColor = _contrastTextColor(color);
    } else {
      // 亮色主题：统一使用黑色（与列表视图一致）
      titleColor = Colors.black87;
    }
    final textPainter = TextPainter(
      text: TextSpan(
        text: task.title,
        style: TextStyle(
          color: titleColor,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      maxLines: 1,
      ellipsis: '...',
      textDirection: ui.TextDirection.ltr,
    );

    final maxWidth = rect.width - offsetX - 8;
    textPainter.layout(maxWidth: maxWidth > 0 ? maxWidth : 40);
    textPainter.paint(
      canvas,
      Offset(rect.left + offsetX, rect.center.dy - textPainter.height / 2),
    );
  }

  /// 计算对比度文字颜色
  Color _contrastTextColor(Color bg) {
    final luminance = bg.computeLuminance();
    return luminance > 0.5 ? Colors.black87 : Colors.white;
  }
}
