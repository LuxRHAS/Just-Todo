import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/task.dart';
import '../services/rust_bridge.dart';

/// 时间线任务列表（自动刷新）
final timelineTasksProvider = FutureProvider<List<TimelineTask>>((ref) async {
  final data = await RustBridge.getTimelineTasks();
  return data.map((json) => TimelineTask.fromJson(json)).toList();
});

/// 所有任务列表
final allTasksProvider = FutureProvider<List<Task>>((ref) async {
  final data = await RustBridge.getAllTasks(includeCompleted: true);
  return data.map((json) => Task.fromJson(json)).toList();
});

/// 当前查看的任务详情
final currentTaskProvider = StateProvider<TaskWithDetail?>((ref) => null);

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
  }) async {
    state = const AsyncValue.loading();
    try {
      await RustBridge.createTask(
        title: title,
        description: description,
        taskType: taskType.apiValue,
        detailJson: detailJson,
      );
      state = const AsyncValue.data(null);
      // 刷新列表
      _ref.invalidate(timelineTasksProvider);
      _ref.invalidate(allTasksProvider);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// 删除任务
  Future<bool> deleteTask(int taskId) async {
    try {
      final success = await RustBridge.deleteTask(taskId);
      if (success) {
        _ref.invalidate(timelineTasksProvider);
        _ref.invalidate(allTasksProvider);
      }
      return success;
    } catch (e) {
      return false;
    }
  }

  /// 切换完成状态
  Future<void> toggleComplete(Task task) async {
    try {
      await RustBridge.updateTask(
        id: task.id,
        title: task.title,
        description: task.description,
        completed: !task.completed,
      );
      _ref.invalidate(timelineTasksProvider);
      _ref.invalidate(allTasksProvider);
    } catch (e) {
      // 处理错误
    }
  }

  /// 更新任务
  Future<void> updateTask({
    required int id,
    required String title,
    required String description,
    required bool completed,
  }) async {
    try {
      await RustBridge.updateTask(
        id: id,
        title: title,
        description: description,
        completed: completed,
      );
      _ref.invalidate(timelineTasksProvider);
      _ref.invalidate(allTasksProvider);
    } catch (e) {
      // 处理错误
    }
  }
}

final taskControllerProvider =
    StateNotifierProvider<TaskController, AsyncValue<void>>((ref) {
  return TaskController(ref);
});
