import 'package:device_calendar/device_calendar.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/calendar_service.dart';

/// 日历导入对话框
/// 显示系统日历中的事件，供用户选择后导入为"单次事件"
class CalendarImportDialog extends StatefulWidget {
  const CalendarImportDialog({super.key});

  @override
  State<CalendarImportDialog> createState() => _CalendarImportDialogState();
}

class _CalendarImportDialogState extends State<CalendarImportDialog> {
  final CalendarService _calendarService = CalendarService();
  final DateFormat _dateFormat = DateFormat('MM/dd HH:mm');

  bool _loading = true;
  bool _permissionDenied = false;
  List<Event> _events = [];
  final Set<String> _selectedIds = {};
  Calendar? _selectedCalendar;

  @override
  void initState() {
    super.initState();
    _loadCalendars();
  }

  Future<void> _loadCalendars() async {
    final granted = await _calendarService.requestPermissions();
    if (!granted) {
      setState(() {
        _loading = false;
        _permissionDenied = true;
      });
      return;
    }

    final calendar = await _calendarService.pickCalendar(context);
    if (calendar == null) {
      setState(() => _loading = false);
      return;
    }

    _selectedCalendar = calendar;
    final events = await _calendarService.getEventsFromCalendar(calendar.id!);
    setState(() {
      _loading = false;
      _events = events.where((e) => e.title != null && !e.title!.isEmpty).toList()
        ..sort((a, b) => (a.start?.compareTo(b.start ?? DateTime(1970)) ?? 0));
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500, maxHeight: 600),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 标题栏
              Row(
                children: [
                  const Icon(Icons.import_contacts),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text('从日历导入', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const Divider(),
              const SizedBox(height: 8),

              // 内容区
              Expanded(child: _buildBody()),

              // 底部按钮
              if (_selectedIds.isNotEmpty) ...[
                const Divider(),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () => Navigator.pop(context, _getSelectedEvents()),
                  child: Text('导入 ${_selectedIds.length} 个事件'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_permissionDenied) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.calendar_today, size: 48, color: Colors.grey),
            const SizedBox(height: 16),
            const Text('需要日历权限才能导入事件', textAlign: TextAlign.center),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => _loadCalendars(),
              child: const Text('授予权限'),
            ),
          ],
        ),
      );
    }

    if (_events.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.event_available, size: 48, color: Colors.grey),
            const SizedBox(height: 16),
            const Text('所选日历中没有找到事件', textAlign: TextAlign.center),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => _loadCalendars(),
              child: const Text('重新选择日历'),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_selectedCalendar != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: Color(_selectedCalendar!.color ?? 0xFF2196F3),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _selectedCalendar!.name ?? '',
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _loadCalendars,
                  icon: const Icon(Icons.swap_horiz, size: 18),
                  label: const Text('切换日历'),
                ),
              ],
            ),
          ),
        const Text('选择要导入的事件：', style: TextStyle(fontSize: 13, color: Colors.grey)),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.builder(
            itemCount: _events.length,
            itemBuilder: (context, index) {
              final event = _events[index];
              final id = event.eventId ?? '';
              final isSelected = _selectedIds.contains(id);
              final start = event.start ?? DateTime.now();

              return CheckboxListTile(
                value: isSelected,
                onChanged: (_) {
                  setState(() {
                    if (isSelected) {
                      _selectedIds.remove(id);
                    } else {
                      _selectedIds.add(id);
                    }
                  });
                },
                title: Text(
                  event.title ?? '(无标题)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  _dateFormat.format(start),
                  style: const TextStyle(fontSize: 12),
                ),
                dense: true,
              );
            },
          ),
        ),
      ],
    );
  }

  List<ImportedEvent> _getSelectedEvents() {
    return _events
        .where((e) => _selectedIds.contains(e.eventId))
        .map((e) => ImportedEvent(
              title: e.title ?? '',
              description: e.description,
              startTime: e.start ?? DateTime.now(),
              endTime: e.end ?? e.start?.add(const Duration(hours: 1)) ?? DateTime.now(),
            ))
        .toList();
  }
}

/// 导入的事件数据结构
class ImportedEvent {
  final String title;
  final String? description;
  final DateTime startTime;
  final DateTime endTime;

  ImportedEvent({
    required this.title,
    this.description,
    required this.startTime,
    required this.endTime,
  });
}
