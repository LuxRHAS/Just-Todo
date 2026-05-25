import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../models/task.dart';
import '../providers/task_provider.dart';

class CreateTaskScreen extends ConsumerStatefulWidget {
  const CreateTaskScreen({super.key});

  @override
  ConsumerState<CreateTaskScreen> createState() => _CreateTaskScreenState();
}

class _CreateTaskScreenState extends ConsumerState<CreateTaskScreen> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  TaskType _selectedType = TaskType.singleEvent;
  String _position = 'above'; // 堆叠位置: above=横轴上方, below=横轴下方

  // 单次事件字段
  DateTime _eventDate = DateTime.now().add(const Duration(hours: 1));
  TimeOfDay _eventTime = TimeOfDay.fromDateTime(DateTime.now().add(const Duration(hours: 1)));
  bool _setReminder = false;
  DateTime _reminderDate = DateTime.now();
  TimeOfDay _reminderTime = const TimeOfDay(hour: 9, minute: 0);

  // 长期计划字段
  String _intervalType = 'daily';
  int _intervalValue = 1;
  DateTime _planStartDate = DateTime.now();
  DateTime _planEndDate = DateTime.now().add(const Duration(days: 365)); // 默认1年，必须有结束日期

  // 截止日期字段
  DateTime _deadlineDate = DateTime.now().add(const Duration(days: 7));
  TimeOfDay _deadlineTime = const TimeOfDay(hour: 23, minute: 59);
  bool _setDeadlineReminder = false;
  DateTime _deadlineReminderDate = DateTime.now().add(const Duration(days: 6));
  TimeOfDay _deadlineReminderTime = const TimeOfDay(hour: 9, minute: 0);

  bool _isSaving = false;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  int _combineDateTime(DateTime date, TimeOfDay time) {
    final combined = DateTime(
      date.year, date.month, date.day,
      time.hour, time.minute,
    );
    return combined.millisecondsSinceEpoch;
  }

  Future<void> _save() async {
    if (_titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入任务标题')),
      );
      return;
    }

    setState(() => _isSaving = true);

    String detailJson;
    switch (_selectedType) {
      case TaskType.singleEvent:
        final detail = {
          'event_at': _combineDateTime(_eventDate, _eventTime),
          'reminder_at':
              _setReminder ? _combineDateTime(_reminderDate, _reminderTime) : null,
        };
        detailJson = jsonEncode(detail);
        break;

      case TaskType.recurringPlan:
        final detail = {
          'interval_type': _intervalType,
          'interval_value': _intervalValue,
          'start_at': _planStartDate.millisecondsSinceEpoch,
          'end_at': _planEndDate.millisecondsSinceEpoch, // 长期任务必须有结束日期
        };
        detailJson = jsonEncode(detail);
        break;

      case TaskType.deadline:
        final detail = {
          'deadline_at': _combineDateTime(_deadlineDate, _deadlineTime),
          'reminder_at': _setDeadlineReminder
              ? _combineDateTime(_deadlineReminderDate, _deadlineReminderTime)
              : null,
        };
        detailJson = jsonEncode(detail);
        break;
    }

    try {
      await ref.read(taskControllerProvider.notifier).createTask(
            title: _titleController.text.trim(),
            description: _descriptionController.text.trim(),
            taskType: _selectedType,
            detailJson: detailJson,
            position: _position,
          );

      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('创建失败: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _pickDate(DateTime current, Function(DateTime) onPicked) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      builder: (context, child) {
        return Localizations.override(
          context: context,
          locale: const Locale('zh', 'CN'),
          child: child!,
        );
      },
    );
    if (picked != null) onPicked(picked);
  }

  Future<void> _pickTime(TimeOfDay current, Function(TimeOfDay) onPicked) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: current,
      builder: (context, child) {
        return Localizations.override(
          context: context,
          locale: const Locale('zh', 'CN'),
          child: child!,
        );
      },
    );
    if (picked != null) onPicked(picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateFormat = DateFormat('yyyy-MM-dd');
    final timeFormat = DateFormat('HH:mm');

    return Scaffold(
      appBar: AppBar(
        title: const Text('创建任务'),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : _save,
            child: _isSaving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('保存'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: '任务标题',
                hintText: '输入任务标题...',
                prefixIcon: Icon(Icons.edit_note),
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 16),

            // 描述
            TextField(
              controller: _descriptionController,
              decoration: const InputDecoration(
                labelText: '任务描述（可选）',
                hintText: '添加描述...',
                prefixIcon: Icon(Icons.description),
              ),
              maxLines: 3,
              textInputAction: TextInputAction.newline,
            ),
            const SizedBox(height: 24),

            // 任务类型选择
            Text('任务类型', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Row(
              children: TaskType.values.map((type) {
                final isSelected = _selectedType == type;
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

                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      selected: isSelected,
                      showCheckmark: false,
                      avatar: Icon(
                        icon,
                        size: 18,
                        color: isSelected
                            ? theme.colorScheme.onPrimaryContainer
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      label: Text(type.label),
                      onSelected: (_) => setState(() => _selectedType = type),
                      selectedColor: theme.colorScheme.primaryContainer,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),

            // 堆叠位置
            Text('堆叠位置', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    selected: _position == 'above',
                    showCheckmark: false,
                    avatar: Icon(Icons.vertical_align_top, size: 18,
                        color: _position == 'above'
                            ? theme.colorScheme.onPrimaryContainer
                            : theme.colorScheme.onSurfaceVariant),
                    label: const Text('横轴上方'),
                    onSelected: (_) => setState(() => _position = 'above'),
                    selectedColor: theme.colorScheme.primaryContainer,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    selected: _position == 'below',
                    showCheckmark: false,
                    avatar: Icon(Icons.vertical_align_bottom, size: 18,
                        color: _position == 'below'
                            ? theme.colorScheme.onPrimaryContainer
                            : theme.colorScheme.onSurfaceVariant),
                    label: const Text('横轴下方'),
                    onSelected: (_) => setState(() => _position = 'below'),
                    selectedColor: theme.colorScheme.primaryContainer,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // 类型相关表单
            _buildTypeForm(theme, dateFormat, timeFormat),

            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeForm(ThemeData theme, DateFormat dateFormat, DateFormat timeFormat) {
    switch (_selectedType) {
      case TaskType.singleEvent:
        return _buildSingleEventForm(theme, dateFormat, timeFormat);
      case TaskType.recurringPlan:
        return _buildRecurringPlanForm(theme, dateFormat);
      case TaskType.deadline:
        return _buildDeadlineForm(theme, dateFormat, timeFormat);
    }
  }

  Widget _buildSingleEventForm(
      ThemeData theme, DateFormat dateFormat, DateFormat timeFormat) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 事件时间
        Text('事件时间', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pickDate(_eventDate, (d) => setState(() => _eventDate = d)),
                icon: const Icon(Icons.calendar_today, size: 18),
                label: Text(dateFormat.format(_eventDate)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pickTime(_eventTime, (t) => setState(() => _eventTime = t)),
                icon: const Icon(Icons.access_time, size: 18),
                label: Text(_eventTime.format(context)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // 提醒开关
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('设置提醒'),
          subtitle: const Text('在事件发生前提醒'),
          value: _setReminder,
          onChanged: (v) => setState(() => _setReminder = v),
        ),
        if (_setReminder) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickDate(
                      _reminderDate, (d) => setState(() => _reminderDate = d)),
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text(dateFormat.format(_reminderDate)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickTime(
                      _reminderTime, (t) => setState(() => _reminderTime = t)),
                  icon: const Icon(Icons.access_time, size: 18),
                  label: Text(_reminderTime.format(context)),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildRecurringPlanForm(ThemeData theme, DateFormat dateFormat) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 间隔类型
        Text('重复间隔', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                value: _intervalType,
                decoration: const InputDecoration(
                  labelText: '间隔类型',
                ),
                items: const [
                  DropdownMenuItem(value: 'daily', child: Text('每天')),
                  DropdownMenuItem(value: 'weekly', child: Text('每周')),
                  DropdownMenuItem(value: 'monthly', child: Text('每月')),
                ],
                onChanged: (v) => setState(() => _intervalType = v!),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 80,
              child: TextField(
                decoration: const InputDecoration(labelText: '间隔'),
                keyboardType: TextInputType.number,
                onChanged: (v) {
                  final val = int.tryParse(v);
                  if (val != null && val > 0) {
                    setState(() => _intervalValue = val);
                  }
                },
                controller: TextEditingController(text: '$_intervalValue'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // 开始日期
        Text('开始日期', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () =>
              _pickDate(_planStartDate, (d) => setState(() => _planStartDate = d)),
          icon: const Icon(Icons.calendar_today, size: 18),
          label: Text(dateFormat.format(_planStartDate)),
        ),
        const SizedBox(height: 16),

        // 结束日期（必填）
        Text('结束日期', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () =>
              _pickDate(_planEndDate, (d) => setState(() => _planEndDate = d)),
          icon: const Icon(Icons.calendar_today, size: 18),
          label: Text(dateFormat.format(_planEndDate)),
        ),
      ],
    );
  }

  Widget _buildDeadlineForm(
      ThemeData theme, DateFormat dateFormat, DateFormat timeFormat) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 截止日期时间
        Text('截止时间', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pickDate(
                    _deadlineDate, (d) => setState(() => _deadlineDate = d)),
                icon: const Icon(Icons.calendar_today, size: 18),
                label: Text(dateFormat.format(_deadlineDate)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pickTime(
                    _deadlineTime, (t) => setState(() => _deadlineTime = t)),
                icon: const Icon(Icons.access_time, size: 18),
                label: Text(_deadlineTime.format(context)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // 提前提醒
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('提前提醒'),
          subtitle: const Text('在截止时间前提醒'),
          value: _setDeadlineReminder,
          onChanged: (v) => setState(() => _setDeadlineReminder = v),
        ),
        if (_setDeadlineReminder) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickDate(_deadlineReminderDate,
                      (d) => setState(() => _deadlineReminderDate = d)),
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text(dateFormat.format(_deadlineReminderDate)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickTime(_deadlineReminderTime,
                      (t) => setState(() => _deadlineReminderTime = t)),
                  icon: const Icon(Icons.access_time, size: 18),
                  label: Text(_deadlineReminderTime.format(context)),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
