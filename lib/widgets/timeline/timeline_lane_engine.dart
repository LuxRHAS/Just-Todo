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
/// 计算每个任务条在时间线上的位置和泳道。
/// X 坐标相对于 timeOriginMs 计算。
class TimelineLaneEngine {
  final double pixelsPerMs;
  final double laneHeight;
  final int timeOriginMs;

  TimelineLaneEngine({
    this.pixelsPerMs = 0.000008,
    this.laneHeight = 52.0,
    this.timeOriginMs = 0,
  });

  /// 时间戳 → 相对 X 坐标
  double _x(int ms) => (ms - timeOriginMs) * pixelsPerMs;

  /// 计算所有任务的泳道分配和坐标
  Map<int, LaneAssignment> compute(List<TimelineTask> tasks) {
    final sorted = List<TimelineTask>.from(tasks)
      ..sort((a, b) => a.timelineStart.compareTo(b.timelineStart));

    final List<double> laneEnds = [];
    final Map<int, LaneAssignment> result = {};

    for (final task in sorted) {
      double xStart, xEnd;

      switch (task.taskType) {
        case TaskType.singleEvent:
          final eventMs = task.eventAt ?? task.timelineStart;
          const halfWidth = 40.0;
          xStart = _x(eventMs) - halfWidth;
          xEnd = _x(eventMs) + halfWidth;
          break;
        case TaskType.recurringPlan:
          xStart = _x(task.timelineStart);
          xEnd = _x(task.timelineEnd);
          if (xEnd - xStart < 80) xEnd = xStart + 80;
          break;
        case TaskType.deadline:
          xStart = _x(task.timelineStart);
          xEnd = _x(task.timelineEnd);
          if (xEnd - xStart < 120) xEnd = xStart + 120;
          break;
      }

      // 贪心泳道分配
      int laneIndex = 0;
      for (int i = 0; i < laneEnds.length; i++) {
        if (laneEnds[i] <= xStart + 4) {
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
