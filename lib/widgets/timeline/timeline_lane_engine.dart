import 'dart:math' as math;
import '../../models/task.dart';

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

/// 泳道分配结果：上方和下方各自独立
class TimelineLaneResult {
  final Map<int, LaneAssignment> above;
  final Map<int, LaneAssignment> below;
  final int aboveLaneCount;
  final int belowLaneCount;

  TimelineLaneResult({
    required this.above,
    required this.below,
    required this.aboveLaneCount,
    required this.belowLaneCount,
  });

  LaneAssignment? forTask(int id) => above[id] ?? below[id];
}

/// 时间线泳道引擎
///
/// 上方和下方各自独立的贪心泳道分配。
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

  double _x(int ms) => (ms - timeOriginMs) * pixelsPerMs;

  TimelineLaneResult compute(List<TimelineTask> tasks) {
    final aboveTasks = tasks.where((t) => t.position != 'below').toList();
    final belowTasks = tasks.where((t) => t.position == 'below').toList();

    aboveTasks.sort((a, b) => a.timelineStart.compareTo(b.timelineStart));
    belowTasks.sort((a, b) => a.timelineStart.compareTo(b.timelineStart));

    final above = _computeGroup(aboveTasks);
    final below = _computeGroup(belowTasks);

    return TimelineLaneResult(
      above: above.assignments,
      below: below.assignments,
      aboveLaneCount: above.laneCount,
      belowLaneCount: below.laneCount,
    );
  }

  _GroupResult _computeGroup(List<TimelineTask> tasks) {
    final List<double> laneEnds = [];
    final Map<int, LaneAssignment> result = {};
    int laneCount = 0;

    for (final task in tasks) {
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
          // 无结束时间(timelineEnd=null)时条延伸到画布右边缘
          final endMs = task.timelineEnd;
          xEnd = endMs != null ? _x(endMs) : double.maxFinite;
          if (xEnd - xStart < 80) xEnd = xStart + 80;
          break;
        case TaskType.deadline:
          xStart = _x(task.timelineStart);
          final endMs = task.timelineEnd;
          xEnd = endMs != null ? _x(endMs) : double.maxFinite;
          if (xEnd - xStart < 120) xEnd = xStart + 120;
          break;
      }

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
      laneCount = math.max(laneCount, laneEnds.length);

      result[task.id] = LaneAssignment(
        taskId: task.id,
        laneIndex: laneIndex,
        xStart: xStart,
        xEnd: xEnd,
      );
    }

    return _GroupResult(result, laneCount == 0 ? 0 : laneCount);
  }
}

class _GroupResult {
  final Map<int, LaneAssignment> assignments;
  final int laneCount;
  _GroupResult(this.assignments, this.laneCount);
}
