import '../../models/task.dart';

/// 泳道分配结果
class LaneAssignment {
  final int taskId;
  final int laneIndex;
  final double xStart;
  final double xEnd;

  LaneAssignment({
    required this.taskId,
    required this.laneIndex,
    required this.xStart,
    required this.xEnd,
  });
}

/// 时间线泳道引擎
/// 
/// 负责计算每个任务条在时间线上的位置和泳道
class TimelineLaneEngine {
  /// 像素/毫秒的缩放比例
  final double pixelsPerMs;

  /// 泳道高度（像素）
  final double laneHeight;

  TimelineLaneEngine({
    this.pixelsPerMs = 0.000008, // ~100px per day
    this.laneHeight = 52.0,
  });

  /// 计算所有任务的泳道分配和坐标
  Map<int, LaneAssignment> compute(List<TimelineTask> tasks) {
    // 按时开始时间的升序排列
    final sorted = List<TimelineTask>.from(tasks)
      ..sort((a, b) => a.timelineStart.compareTo(b.timelineStart));

    // 每条泳道的最后结束坐标（像素）
    final List<double> laneEnds = [];
    final Map<int, LaneAssignment> result = {};

    for (final task in sorted) {
      double xStart, xEnd;

      switch (task.taskType) {
        case TaskType.singleEvent:
          // 单次事件：在事件时间点居中显示
          final eventMs = task.eventAt ?? task.timelineStart;
          const halfWidth = 40.0; // 半宽40px，总宽80px
          xStart = eventMs * pixelsPerMs - halfWidth;
          xEnd = eventMs * pixelsPerMs + halfWidth;
          break;
        case TaskType.recurringPlan:
          // 长期计划：从开始到结束
          xStart = task.timelineStart * pixelsPerMs;
          xEnd = task.timelineEnd * pixelsPerMs;
          // 最小宽度80px
          if (xEnd - xStart < 80) xEnd = xStart + 80;
          break;
        case TaskType.deadline:
          // 截止日期：从当前时间到截止时间
          xStart = task.timelineStart * pixelsPerMs;
          xEnd = task.timelineEnd * pixelsPerMs;
          // 最小宽度120px（留空间给箭头）
          if (xEnd - xStart < 120) xEnd = xStart + 120;
          break;
      }

      // 贪心泳道分配
      int laneIndex = 0;
      for (int i = 0; i < laneEnds.length; i++) {
        if (laneEnds[i] <= xStart + 4) {
          // 这个泳道空闲（留4px间隙）
          laneIndex = i;
          break;
        }
        laneIndex = i + 1;
      }

      if (laneIndex >= laneEnds.length) {
        laneEnds.add(xEnd);
      } else {
        laneEnds[laneIndex] = xEnd;
      }

      result[task.id] = LaneAssignment(
        taskId: task.id,
        laneIndex: laneIndex,
        xStart: xStart,
        xEnd: xEnd,
      );
    }

    return result;
  }
}
