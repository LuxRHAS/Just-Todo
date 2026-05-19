import 'package:flutter/material.dart';

/// 日期时间选择按钮
class DateTimePickerButton extends StatelessWidget {
  final String label;
  final String value;
  final IconData? icon;
  final VoidCallback onTap;

  const DateTimePickerButton({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon ?? Icons.calendar_today, size: 18),
        label: Text(value),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}

/// 可选提醒开关
class ReminderToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final String title;
  final String? subtitle;

  const ReminderToggle({
    super.key,
    required this.value,
    required this.onChanged,
    this.title = '设置提醒',
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: subtitle != null ? Text(subtitle!) : null,
      value: value,
      onChanged: onChanged,
    );
  }
}

/// 间隔类型选择器
class RecurringIntervalSelector extends StatelessWidget {
  final String value;
  final ValueChanged<String?> onChanged;

  const RecurringIntervalSelector({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: DropdownButtonFormField<String>(
        value: value,
        decoration: const InputDecoration(
          labelText: '间隔类型',
          prefixIcon: Icon(Icons.repeat),
        ),
        items: const [
          DropdownMenuItem(value: 'daily', child: Text('每天')),
          DropdownMenuItem(value: 'weekly', child: Text('每周')),
          DropdownMenuItem(value: 'monthly', child: Text('每月')),
        ],
        onChanged: onChanged,
      ),
    );
  }
}
