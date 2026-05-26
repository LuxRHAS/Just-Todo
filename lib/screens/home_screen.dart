import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../models/task.dart';
import '../providers/task_provider.dart';
import '../widgets/timeline/timeline_view.dart';
import 'calendar_import_dialog.dart';
import 'create_task_screen.dart';
import 'task_detail_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _isListView = false;

  @override
  Widget build(BuildContext context) {
    final timelineAsync = ref.watch(timelineTasksProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isListView ? '列表' : '时间线'),
        actions: [
          IconButton(
            icon: const Icon(Icons.calendar_month),
            tooltip: '从日历导入',
            onPressed: () => _importFromCalendar(context),
          ),
          IconButton(
            icon: Icon(_isListView ? Icons.timeline : Icons.list_alt),
            tooltip: _isListView ? '时间线视图' : '列表视图',
            onPressed: () => setState(() => _isListView = !_isListView),
          ),
        ],
      ),
      body: _isListView
          ? _buildListView(theme, timelineAsync)
          : _buildTimelineView(theme, timelineAsync),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _navigateToCreate(context),
        icon: const Icon(Icons.add),
        label: const Text('新建'),
      ),
    );
  }

  Widget _buildTimelineView(
      ThemeData theme, AsyncValue<List<TimelineTask>> async) {
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => _buildError(theme, error.toString()),
      data: (tasks) {
        if (tasks.isEmpty) return _buildEmpty(theme);
        return TimelineView(
          tasks: tasks,
          onTaskTap: (task) => _navigateToDetail(context, task.id),
        );
      },
    );
  }

  Widget _buildListView(ThemeData theme, AsyncValue<List<TimelineTask>> async) {
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => _buildError(theme, error.toString()),
      data: (tasks) {
        if (tasks.isEmpty) return _buildEmpty(theme);
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(timelineTasksProvider),
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            itemCount: tasks.length,
            itemBuilder: (context, index) {
              final task = tasks[index];
              return _TaskListCard(
                task: task,
                onTap: () => _navigateToDetail(context, task.id),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildEmpty(ThemeData theme) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.event_note, size: 72, color: theme.colorScheme.outline),
          const SizedBox(height: 16),
          Text(
            '还没有任务',
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '点击右下角按钮创建第一个任务',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => _navigateToCreate(context),
            icon: const Icon(Icons.add),
            label: const Text('创建任务'),
          ),
        ],
      ),
    );
  }

  Widget _buildError(ThemeData theme, String error) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline, size: 48, color: theme.colorScheme.error),
          const SizedBox(height: 16),
          Text('加载失败', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => ref.invalidate(timelineTasksProvider),
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }

  void _navigateToCreate(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreateTaskScreen()),
    );
  }

  void _navigateToDetail(BuildContext context, int taskId) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TaskDetailScreen(taskId: taskId)),
    );
  }

  Future<void> _importFromCalendar(BuildContext context) async {
    final result = await showDialog<List<ImportedEvent>>(
      context: context,
      builder: (_) => const CalendarImportDialog(),
    );

    if (result == null || result.isEmpty) return;

    // 为每个选中事件创建任务
    for (final imported in result) {
      final detail = {
        'event_at': imported.startTime.millisecondsSinceEpoch,
      };
      try {
        await ref.read(taskControllerProvider.notifier).createTask(
              title: imported.title,
              description: imported.description ?? '',
              taskType: TaskType.singleEvent,
              detailJson: jsonEncode(detail),
              position: 'above',
            );
      } catch (_) {
        // 忽略单条失败，继续导入其他的
      }
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已导入 ${result.length} 个事件')),
      );
    }
  }
}

/// 列表视图的任务卡片
class _TaskListCard extends StatelessWidget {
  final TimelineTask task;
  final VoidCallback onTap;

  const _TaskListCard({required this.task, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    IconData typeIcon;
    switch (task.taskType) {
      case TaskType.singleEvent:
        typeIcon = Icons.event;
        break;
      case TaskType.recurringPlan:
        typeIcon = Icons.repeat;
        break;
      case TaskType.deadline:
        typeIcon = Icons.timer;
        break;
    }

    final color = Color(int.parse(task.color.replaceFirst('#', 'FF'), radix: 16));
    final dateStr = _formatDate(task);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              // 颜色条 + 图标
              Container(
                width: 4,
                height: 48,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 12),
              Icon(typeIcon, color: color, size: 24),
              const SizedBox(width: 12),
              // 标题和日期
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      dateStr,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (task.intervalDesc != null)
                      Text(
                        task.intervalDesc!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: color,
                        ),
                      ),
                  ],
                ),
              ),
              // 类型标签
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  task.taskType.label,
                  style: theme.textTheme.labelSmall?.copyWith(color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(TimelineTask task) {
    final fmt = DateFormat('MM/dd HH:mm');
    switch (task.taskType) {
      case TaskType.singleEvent:
        if (task.eventAt != null) {
          return fmt.format(
              DateTime.fromMillisecondsSinceEpoch(task.eventAt!));
        }
        return '';
      case TaskType.deadline:
        if (task.deadlineAt != null) {
          final diff = task.deadlineAt! -
              DateTime.now().millisecondsSinceEpoch;
          final days = (diff / 86400000).ceil();
          if (days > 0) {
            return '截止: ${fmt.format(DateTime.fromMillisecondsSinceEpoch(task.deadlineAt!))} (剩余$days天)';
          } else if (days == 0) {
            return '今天截止!';
          } else {
            return '已过期';
          }
        }
        return '';
      case TaskType.recurringPlan:
        return task.intervalDesc ?? '';
    }
  }
}
