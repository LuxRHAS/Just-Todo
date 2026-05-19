import 'dart:convert';
import 'package:flutter/services.dart';

/// Rust 核心桥接层
/// 
/// 当 flutter_rust_bridge 集成完成后，将替换为自动生成的绑定。
/// 当前使用 MethodChannel 作为临时桥接方案。
class RustBridge {
  static const _channel = MethodChannel('todo_app/rust');

  /// 初始化数据库
  static Future<void> initialize() async {
    try {
      // TODO: 实际集成 flutter_rust_bridge 后替换为 FFI 调用
      // await api.initDatabase(dbPath: dbPath);
    } catch (e) {
      // 首次启动可能数据库还未创建，忽略
    }
  }

  /// 创建任务
  static Future<Map<String, dynamic>> createTask({
    required String title,
    required String description,
    required String taskType,
    required String detailJson,
  }) async {
    try {
      final result = await _channel.invokeMethod('createTask', {
        'title': title,
        'description': description,
        'taskType': taskType,
        'detailJson': detailJson,
      });
      return jsonDecode(result as String) as Map<String, dynamic>;
    } catch (e) {
      throw Exception('创建任务失败: $e');
    }
  }

  /// 获取所有任务
  static Future<List<Map<String, dynamic>>> getAllTasks({
    bool includeCompleted = false,
  }) async {
    try {
      final result = await _channel.invokeMethod('getAllTasks', {
        'includeCompleted': includeCompleted,
      });
      final list = jsonDecode(result as String) as List<dynamic>;
      return list.cast<Map<String, dynamic>>();
    } catch (e) {
      return [];
    }
  }

  /// 获取任务详情
  static Future<Map<String, dynamic>?> getTaskDetail(int taskId) async {
    try {
      final result = await _channel.invokeMethod('getTaskDetail', {
        'taskId': taskId,
      });
      final parsed = jsonDecode(result as String);
      if (parsed == null) return null;
      return parsed as Map<String, dynamic>;
    } catch (e) {
      return null;
    }
  }

  /// 更新任务
  static Future<Map<String, dynamic>?> updateTask({
    required int id,
    required String title,
    required String description,
    required bool completed,
  }) async {
    try {
      final result = await _channel.invokeMethod('updateTask', {
        'id': id,
        'title': title,
        'description': description,
        'completed': completed,
      });
      final parsed = jsonDecode(result as String);
      if (parsed == null) return null;
      return parsed as Map<String, dynamic>;
    } catch (e) {
      return null;
    }
  }

  /// 删除任务
  static Future<bool> deleteTask(int taskId) async {
    try {
      final result = await _channel.invokeMethod('deleteTask', {
        'taskId': taskId,
      });
      return result as bool;
    } catch (e) {
      return false;
    }
  }

  /// 生成随机颜色
  static Future<String> generateRandomColor({
    List<String> usedColors = const [],
  }) async {
    try {
      return await _channel.invokeMethod('generateRandomColor', {
        'usedColors': usedColors,
      }) as String;
    } catch (e) {
      // 失败时返回默认颜色
      const defaults = [
        '#E53935', '#D81B60', '#8E24AA', '#5E35B1',
        '#3949AB', '#1E88E5', '#00ACC1', '#43A047',
        '#FB8C00', '#F4511E',
      ];
      return defaults[DateTime.now().millisecond % defaults.length];
    }
  }

  /// 获取时间线数据
  static Future<List<Map<String, dynamic>>> getTimelineTasks() async {
    try {
      final result = await _channel.invokeMethod('getTimelineTasks');
      final list = jsonDecode(result as String) as List<dynamic>;
      return list.cast<Map<String, dynamic>>();
    } catch (e) {
      return [];
    }
  }
}
