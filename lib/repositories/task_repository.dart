import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

/// 本地任务仓库 — JSON文件持久化
/// 替代未连通的Rust FFI桥接，后续接上FFI后只需切换数据源
class TaskRepository {
  static final TaskRepository _instance = TaskRepository._();
  factory TaskRepository() => _instance;
  TaskRepository._();

  Map<int, Map<String, dynamic>> _tasks = {};
  int _nextId = 1;
  bool _loaded = false;

  /// 获取存储文件路径
  Future<File> _getFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/todos.json');
  }

  /// 加载数据
  Future<void> load() async {
    if (_loaded) return;
    try {
      final file = await _getFile();
      if (await file.exists()) {
        final content = await file.readAsString();
        final data = jsonDecode(content) as Map<String, dynamic>;
        _nextId = data['nextId'] as int? ?? 1;
        final tasksJson = data['tasks'] as Map<String, dynamic>? ?? {};
        _tasks = tasksJson.map((k, v) => MapEntry(int.parse(k), v as Map<String, dynamic>));
        _loaded = true;
      }
    } catch (_) {
      _tasks = {};
      _nextId = 1;
      _loaded = true;
    }
  }

  /// 保存数据
  Future<void> _save() async {
    final file = await _getFile();
    final data = {
      'nextId': _nextId,
      'tasks': _tasks.map((k, v) => MapEntry(k.toString(), v)),
    };
    await file.writeAsString(jsonEncode(data));
  }

  /// 生成随机Material颜色
  String _generateColor() {
    const colors = [
      '#E53935', '#D81B60', '#8E24AA', '#5E35B1',
      '#3949AB', '#1E88E5', '#00ACC1', '#43A047',
      '#FB8C00', '#F4511E', '#6D4C41', '#546E7A',
    ];
    final used = _tasks.values.map((t) => t['color'] as String).toSet();
    for (final c in colors) {
      if (!used.contains(c)) return c;
    }
    return colors[DateTime.now().millisecond % colors.length];
  }

  /// 创建任务
  Future<Map<String, dynamic>> createTask({
    required String title,
    String description = '',
    required String taskType,
    required String detailJson,
    String position = 'above',
  }) async {
    await load();
    final id = _nextId++;
    final now = DateTime.now().millisecondsSinceEpoch;
    final color = _generateColor();

    final task = {
      'id': id,
      'title': title,
      'description': description,
      'task_type': taskType,
      'color': color,
      'created_at': now,
      'updated_at': now,
      'completed': false,
      'completed_at': null,
      'detail_json': detailJson,
      'position': position,
    };

    _tasks[id] = task;
    await _save();
    return task;
  }

  /// 获取所有任务
  Future<List<Map<String, dynamic>>> getAllTasks({bool includeCompleted = false}) async {
    await load();
    final all = _tasks.values.toList();
    if (!includeCompleted) {
      all.removeWhere((t) => t['completed'] == true);
    }
    all.sort((a, b) => (b['created_at'] as int).compareTo(a['created_at'] as int));
    return all;
  }

  /// 获取单个任务
  Future<Map<String, dynamic>?> getTask(int id) async {
    await load();
    return _tasks[id];
  }

  /// 获取任务+详情
  Future<Map<String, dynamic>?> getTaskWithDetail(int id) async {
    await load();
    final task = _tasks[id];
    if (task == null) return null;

    final detailJson = task['detail_json'] as String?;
    Map<String, dynamic> detail;
    final taskType = task['task_type'] as String;

    if (detailJson != null && detailJson.isNotEmpty) {
      detail = jsonDecode(detailJson) as Map<String, dynamic>;
    } else {
      detail = {};
    }

    // 添加 type 字段
    switch (taskType) {
      case 'single_event':
        detail['type'] = 'single_event';
        detail['id'] = id;
        detail['task_id'] = id;
        break;
      case 'recurring_plan':
        detail['type'] = 'recurring_plan';
        detail['id'] = id;
        detail['task_id'] = id;
        break;
      case 'deadline':
        detail['type'] = 'deadline';
        detail['id'] = id;
        detail['task_id'] = id;
        break;
    }

    return {
      'task': task,
      'detail': detail,
    };
  }

  /// 更新任务
  Future<Map<String, dynamic>?> updateTask({
    required int id,
    required String title,
    required String description,
    required bool completed,
  }) async {
    await load();
    final task = _tasks[id];
    if (task == null) return null;

    final now = DateTime.now().millisecondsSinceEpoch;
    task['title'] = title;
    task['description'] = description;
    task['completed'] = completed;
    task['completed_at'] = completed ? now : null;
    task['updated_at'] = now;

    await _save();
    return task;
  }

  /// 删除任务
  Future<bool> deleteTask(int id) async {
    await load();
    final removed = _tasks.remove(id) != null;
    if (removed) await _save();
    return removed;
  }

  /// 获取时间线数据
  Future<List<Map<String, dynamic>>> getTimelineTasks() async {
    await load();
    final now = DateTime.now().millisecondsSinceEpoch;
    final result = <Map<String, dynamic>>[];

    for (final task in _tasks.values) {
      if (task['completed'] == true) continue;

      final taskType = task['task_type'] as String;
      final detailJson = task['detail_json'] as String?;
      Map<String, dynamic> detail = {};
      if (detailJson != null && detailJson.isNotEmpty) {
        detail = jsonDecode(detailJson) as Map<String, dynamic>;
      }

      switch (taskType) {
        case 'single_event':
          final eventAt = detail['event_at'] as int? ?? now;
          result.add({
            'id': task['id'],
            'title': task['title'],
            'task_type': taskType,
            'color': task['color'],
            'completed': false,
            'timeline_start': eventAt - 3600000,
            'timeline_end': eventAt + 3600000,
            'event_at': eventAt,
            'deadline_at': null,
            'interval_desc': null,
            'position': task['position'] ?? 'above',
          });
          break;

        case 'recurring_plan':
          final startAt = detail['start_at'] as int? ?? now;
          final endAt = detail['end_at'] as int?;
          final intervalType = detail['interval_type'] as String? ?? 'daily';
          final intervalValue = detail['interval_value'] as int? ?? 1;
          final end = endAt ?? (now + 180 * 86400000); // 无结束时间则贯穿180天
          final unit = {'daily': '天', 'weekly': '周', 'monthly': '月'}[intervalType] ?? '天';
          final desc = intervalValue == 1
              ? {'daily': '每天', 'weekly': '每周', 'monthly': '每月'}[intervalType] ?? '每天'
              : '每$intervalValue$unit';
          result.add({
            'id': task['id'],
            'title': task['title'],
            'task_type': taskType,
            'color': task['color'],
            'completed': false,
            'timeline_start': startAt,
            'timeline_end': end,
            'event_at': null,
            'deadline_at': null,
            'interval_desc': desc,
            'position': task['position'] ?? 'above',
          });
          break;

        case 'deadline':
          final deadlineAt = detail['deadline_at'] as int? ?? now;
          result.add({
            'id': task['id'],
            'title': task['title'],
            'task_type': taskType,
            'color': task['color'],
            'completed': false,
            'timeline_start': now,
            'timeline_end': deadlineAt,
            'event_at': null,
            'deadline_at': deadlineAt,
            'interval_desc': null,
            'position': task['position'] ?? 'above',
          });
          break;
      }
    }

    return result;
  }

  /// 清空所有数据（调试用）
  Future<void> clear() async {
    _tasks = {};
    _nextId = 1;
    await _save();
  }
}
