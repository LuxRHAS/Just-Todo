import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../models/task.dart';
import '../providers/task_provider.dart';
import '../services/calendar_service.dart';

class TaskDetailScreen extends ConsumerStatefulWidget {
  final int taskId;

  const TaskDetailScreen({super.key, required this.taskId});

  @override
  ConsumerState<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends ConsumerState<TaskDetailScreen> {
  bool _isEditing = false;
  late TextEditingController _titleController;
  late TextEditingController _descriptionController;
  final _dateFormat = DateFormat('yyyy年MM月dd日 HH:mm');

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
    _descriptionController = TextEditingController();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allTasks = ref.watch(allTasksProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? '编辑任务' : '任务详情'),
        actions: [
          if (!_isEditing) ...[
            IconButton(
              icon: const Icon(Icons.edit),
              tooltip: '编辑',
              onPressed: () {
                final task = _findTask(allTasks);
                if (task != null) {
                  _titleController.text = task.title;
                  _descriptionController.text = task.description;
                  setState(() => _isEditing = true);
                }
              },
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: '删除',
              onPressed: () => _confirmDelete(),
            ),
          ],
          if (_isEditing)
            TextButton(
              onPressed: () => _saveEdit(allTasks),
              child: const Text('保存'),
            ),
        ],
      ),
      body: allTasks.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败: $e')),
        data: (tasks) {
          final task = tasks.where((t) => t.id == widget.taskId).firstOrNull;
          if (task == null) {
            return const Center(child: Text('任务不存在'));
          }

          if (_isEditing) {
            return _buildEditForm(theme);
          }

          return _buildDetailView(theme, task);
        },
      ),
    );
  }

  Task? _findTask(AsyncValue<List<Task>> allTasks) {
    return allTasks.whenOrNull(
      data: (tasks) => tasks.where((t) => t.id == widget.taskId).firstOrNull,
    );
  }

  Widget _buildDetailView(ThemeData theme, Task task) {
    final color = _parseColor(task.color);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 颜色条
          Container(
            height: 4,
            width: double.infinity,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),

          // 标题
          Text(
            task.title,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              decoration: task.completed ? TextDecoration.lineThrough : null,
            ),
          ),
          const SizedBox(height: 8),

          // 类型标签
          Row(
            children: [
              _buildTypeChip(theme, task.taskType),
              if (task.completed)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Chip(
                    avatar: const Icon(Icons.check_circle, size: 18),
                    label: Text(
                      '已完成 ${task.completedAt != null ? _dateFormat.format(DateTime.fromMillisecondsSinceEpoch(task.completedAt!)) : ''}',
                    ),
                    backgroundColor: Colors.green.shade100,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),

          // 描述
          if (task.description.isNotEmpty) ...[
            Text('描述', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(task.description, style: theme.textTheme.bodyMedium),
            ),
            const SizedBox(height: 16),
          ],

          // 时间信息
          Text('时间信息', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          _buildTimeInfo(theme, task),

          const SizedBox(height: 24),

          // 操作按钮
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () {
                    ref.read(taskControllerProvider.notifier).toggleComplete(task);
                    Navigator.pop(context);
                  },
                  icon: Icon(task.completed ? Icons.refresh : Icons.check),
                  label: Text(task.completed ? '取消完成' : '标记完成'),
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        task.completed ? theme.colorScheme.outline : theme.colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),

          // 导入到系统日历（仅单次事件）
          if (task.taskType == TaskType.singleEvent) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _addToCalendar(task),
              icon: const Icon(Icons.calendar_month),
              label: const Text('导入到系统日历'),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _addToCalendar(Task task) async {
    final raw = await ref.read(taskDetailProvider(task.id).future);
    if (raw == null) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('无法读取任务详情')));
      return;
    }
    final detailStr = raw['detail_json'] as String?;
    if (detailStr == null || detailStr.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('无法读取事件时间')));
      return;
    }
    final detail = jsonDecode(detailStr) as Map<String, dynamic>;
    final eventAtMs = detail['event_at'] as int?;
    if (eventAtMs == null) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('无法读取事件时间')));
      return;
    }
    final eventTime = DateTime.fromMillisecondsSinceEpoch(eventAtMs);
    final calendarService = CalendarService();
    final success = await calendarService.addToCalendar(
      title: task.title,
      startTime: eventTime,
      endTime: eventTime.add(const Duration(hours: 1)),
      description: task.description,
      reminderMinutes: 15,
    );
    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已添加到系统日历（提前15分钟提醒）')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('添加失败，请检查日历权限')));
    }
  }

  Widget _buildEditForm(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _titleController,
            decoration: const InputDecoration(
              labelText: '任务标题',
              prefixIcon: Icon(Icons.edit_note),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _descriptionController,
            decoration: const InputDecoration(
              labelText: '任务描述',
              prefixIcon: Icon(Icons.description),
            ),
            maxLines: 3,
          ),
        ],
      ),
    );
  }

  Future<void> _saveEdit(AsyncValue<List<Task>> allTasks) async {
    final task = _findTask(allTasks);
    if (task == null) return;

    await ref.read(taskControllerProvider.notifier).updateTask(
          id: task.id,
          title: _titleController.text.trim(),
          description: _descriptionController.text.trim(),
          completed: task.completed,
        );

    if (mounted) {
      setState(() => _isEditing = false);
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认删除'),
        content: const Text('删除后无法恢复，确定要删除这个任务吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final success =
          await ref.read(taskControllerProvider.notifier).deleteTask(widget.taskId);
      if (success && mounted) {
        Navigator.pop(context);
      }
    }
  }

  Widget _buildTypeChip(ThemeData theme, TaskType type) {
    IconData icon;
    switch (type) {
      case TaskType.singleEvent:
        icon = Icons.event;
        break;
      case TaskType.recurringPlan:
        icon = Icons.repeat;
        break;
      case TaskType.deadline:
        icon = Icons.timer;
        break;
    }

    return Chip(
      avatar: Icon(icon, size: 18),
      label: Text(type.label),
      backgroundColor: theme.colorScheme.secondaryContainer,
    );
  }

  Widget _buildTimeInfo(ThemeData theme, Task task) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.access_time, size: 16, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Text(
                '创建时间: ${_dateFormat.format(DateTime.fromMillisecondsSinceEpoch(task.createdAt))}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(Icons.update, size: 16, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Text(
                '更新时间: ${_dateFormat.format(DateTime.fromMillisecondsSinceEpoch(task.updatedAt))}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Color _parseColor(String hex) {
    hex = hex.replaceFirst('#', '');
    if (hex.length == 6) hex = 'FF$hex';
    return Color(int.parse(hex, radix: 16));
  }
}
