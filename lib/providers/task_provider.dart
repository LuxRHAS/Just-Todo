import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/task.dart';
import '../repositories/task_repository.dart';

final _repo = TaskRepository();

/// 时间线任务列表
final timelineTasksProvider = FutureProvider<List<TimelineTask>>((ref) async {
  final data = await _repo.getTimelineTasks();
  return data.map((json) => TimelineTask.fromJson(json)).toList();
});

/// 所有任务列表
final allTasksProvider = FutureProvider<List<Task>>((ref) async {
  final data = await _repo.getAllTasks(includeCompleted: true);
  return data.map((json) => Task.fromJson(json)).toList();
});

/// 当前查看的任务详情
final currentTaskProvider = StateProvider<TaskWithDetail?>((ref) => null);

/// 单个任务原始数据（含 detail_json）
final taskDetailProvider = FutureProvider.family<Map<String, dynamic>?, int>((ref, taskId) async {
  return await _repo.getTask(taskId);
});

/// 任务操作控制器
class TaskController extends StateNotifier<AsyncValue<void>> {
  final Ref _ref;

  TaskController(this._ref) : super(const AsyncValue.data(null));

  /// 创建任务
  Future<void> createTask({
    required String title,
    required String description,
    required TaskType taskType,
    required String detailJson,
    String position = 'above',
  }) async {
    state = const AsyncValue.loading();
    try {
      await _repo.createTask(
        title: title,
        description: description,
        taskType: taskType.apiValue,
        detailJson: detailJson,
        position: position,
      );
      state = const AsyncValue.data(null);
      _ref.invalidate(timelineTasksProvider);
      _ref.invalidate(allTasksProvider);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// 删除任务
  Future<bool> deleteTask(int taskId) async {
    final success = await _repo.deleteTask(taskId);
    if (success) {
      _ref.invalidate(timelineTasksProvider);
      _ref.invalidate(allTasksProvider);
    }
    return success;
  }

  /// 切换完成状态
  Future<void> toggleComplete(Task task) async {
    await _repo.updateTask(
      id: task.id,
      title: task.title,
      description: task.description,
      completed: !task.completed,
    );
    _ref.invalidate(timelineTasksProvider);
    _ref.invalidate(allTasksProvider);
  }

  /// 更新任务
  Future<void> updateTask({
    required int id,
    required String title,
    required String description,
    required bool completed,
  }) async {
    await _repo.updateTask(
      id: id,
      title: title,
      description: description,
      completed: completed,
    );
    _ref.invalidate(timelineTasksProvider);
    _ref.invalidate(allTasksProvider);
  }
}

final taskControllerProvider =
    StateNotifierProvider<TaskController, AsyncValue<void>>((ref) {
  return TaskController(ref);
});
