/// 任务类型（与Rust侧对应）
enum TaskType {
  singleEvent,
  recurringPlan,
  deadline;

  String get label {
    switch (this) {
      case TaskType.singleEvent:
        return '单次事件';
      case TaskType.recurringPlan:
        return '长期计划';
      case TaskType.deadline:
        return '截止日期';
    }
  }

  String get apiValue {
    switch (this) {
      case TaskType.singleEvent:
        return 'single_event';
      case TaskType.recurringPlan:
        return 'recurring_plan';
      case TaskType.deadline:
        return 'deadline';
    }
  }

  static TaskType fromApi(String value) {
    switch (value) {
      case 'single_event':
        return TaskType.singleEvent;
      case 'recurring_plan':
        return TaskType.recurringPlan;
      case 'deadline':
        return TaskType.deadline;
      default:
        return TaskType.singleEvent;
    }
  }
}

/// 核心任务模型
class Task {
  final int id;
  final String title;
  final String description;
  final TaskType taskType;
  final String color;
  final int createdAt;
  final int updatedAt;
  final bool completed;
  final int? completedAt;

  Task({
    required this.id,
    required this.title,
    this.description = '',
    required this.taskType,
    required this.color,
    required this.createdAt,
    required this.updatedAt,
    this.completed = false,
    this.completedAt,
  });

  factory Task.fromJson(Map<String, dynamic> json) {
    return Task(
      id: json['id'] as int,
      title: json['title'] as String,
      description: json['description'] as String? ?? '',
      taskType: TaskType.fromApi(json['task_type'] as String),
      color: json['color'] as String,
      createdAt: json['created_at'] as int,
      updatedAt: json['updated_at'] as int,
      completed: json['completed'] as bool,
      completedAt: json['completed_at'] as int?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'task_type': taskType.apiValue,
        'color': color,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'completed': completed,
        'completed_at': completedAt,
      };
}

/// 单次事件详情
class SingleEventDetail {
  final int id;
  final int taskId;
  final int eventAt;
  final int? reminderAt;

  SingleEventDetail({
    required this.id,
    required this.taskId,
    required this.eventAt,
    this.reminderAt,
  });

  factory SingleEventDetail.fromJson(Map<String, dynamic> json) {
    return SingleEventDetail(
      id: json['id'] as int,
      taskId: json['task_id'] as int,
      eventAt: json['event_at'] as int,
      reminderAt: json['reminder_at'] as int?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'task_id': taskId,
        'event_at': eventAt,
        'reminder_at': reminderAt,
      };
}

/// 长期计划详情
class RecurringPlanDetail {
  final int id;
  final int taskId;
  final String intervalType; // daily, weekly, monthly
  final int intervalValue;
  final int startAt;
  final int? endAt;
  final int? lastRemindedAt;

  RecurringPlanDetail({
    required this.id,
    required this.taskId,
    required this.intervalType,
    this.intervalValue = 1,
    required this.startAt,
    this.endAt,
    this.lastRemindedAt,
  });

  factory RecurringPlanDetail.fromJson(Map<String, dynamic> json) {
    return RecurringPlanDetail(
      id: json['id'] as int,
      taskId: json['task_id'] as int,
      intervalType: json['interval_type'] as String,
      intervalValue: json['interval_value'] as int? ?? 1,
      startAt: json['start_at'] as int,
      endAt: json['end_at'] as int?,
      lastRemindedAt: json['last_reminded_at'] as int?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'task_id': taskId,
        'interval_type': intervalType,
        'interval_value': intervalValue,
        'start_at': startAt,
        'end_at': endAt,
        'last_reminded_at': lastRemindedAt,
      };
}

/// 截止日期详情
class DeadlineDetail {
  final int id;
  final int taskId;
  final int deadlineAt;
  final int? reminderAt;

  DeadlineDetail({
    required this.id,
    required this.taskId,
    required this.deadlineAt,
    this.reminderAt,
  });

  factory DeadlineDetail.fromJson(Map<String, dynamic> json) {
    return DeadlineDetail(
      id: json['id'] as int,
      taskId: json['task_id'] as int,
      deadlineAt: json['deadline_at'] as int,
      reminderAt: json['reminder_at'] as int?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'task_id': taskId,
        'deadline_at': deadlineAt,
        'reminder_at': reminderAt,
      };
}

/// 任务+详情
class TaskWithDetail {
  final Task task;
  final dynamic detail; // SingleEventDetail | RecurringPlanDetail | DeadlineDetail

  TaskWithDetail({required this.task, required this.detail});

  factory TaskWithDetail.fromJson(Map<String, dynamic> json) {
    final task = Task.fromJson(json['task'] as Map<String, dynamic>);
    final detailJson = json['detail'] as Map<String, dynamic>;
    final detailType = detailJson['type'] as String;

    dynamic detail;
    switch (detailType) {
      case 'single_event':
        detail = SingleEventDetail.fromJson(detailJson);
        break;
      case 'recurring_plan':
        detail = RecurringPlanDetail.fromJson(detailJson);
        break;
      case 'deadline':
        detail = DeadlineDetail.fromJson(detailJson);
        break;
      default:
        detail = detailJson;
    }

    return TaskWithDetail(task: task, detail: detail);
  }
}

/// 时间线展示任务条
class TimelineTask {
  final int id;
  final String title;
  final TaskType taskType;
  final String color;
  final bool completed;
  final int timelineStart;
  final int? timelineEnd; // null = 无结束时间，贯穿时间线
  final int? eventAt;
  final int? deadlineAt;
  final String? intervalDesc;
  final String position; // "above" | "below"

  TimelineTask({
    required this.id,
    required this.title,
    required this.taskType,
    required this.color,
    required this.completed,
    required this.timelineStart,
    required this.timelineEnd,
    this.eventAt,
    this.deadlineAt,
    this.intervalDesc,
    this.position = 'above',
  });

  factory TimelineTask.fromJson(Map<String, dynamic> json) {
    return TimelineTask(
      id: json['id'] as int,
      title: json['title'] as String,
      taskType: TaskType.fromApi(json['task_type'] as String),
      color: json['color'] as String,
      completed: json['completed'] as bool,
    timelineStart: json['timeline_start'] as int,
    timelineEnd: json['timeline_end'] as int?,
      eventAt: json['event_at'] as int?,
      deadlineAt: json['deadline_at'] as int?,
      intervalDesc: json['interval_desc'] as String?,
      position: json['position'] as String? ?? 'above',
    );
  }
}
