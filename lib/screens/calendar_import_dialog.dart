import 'package:device_calendar/device_calendar.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import '../services/calendar_service.dart';

/// 日历导入对话框
class CalendarImportDialog extends StatefulWidget {
  const CalendarImportDialog({super.key});

  @override
  State<CalendarImportDialog> createState() => _CalendarImportDialogState();
}

class _CalendarImportDialogState extends State<CalendarImportDialog> {
  final CalendarService _calendarService = CalendarService();
  final DateFormat _dateFormat = DateFormat('MM/dd HH:mm');

  // 状态：loading / calendars(选择日历) / events(选择事件) / denied / empty
  String _phase = 'loading'; // loading | calendars | events | denied | empty
  List<Calendar> _calendars = [];
  List<Event> _events = [];
  final Set<String> _selectedIds = {};
  Calendar? _selectedCalendar;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    // 请求权限
    final granted = await _calendarService.requestPermissions();
    if (!granted) {
      setState(() => _phase = 'denied');
      return;
    }

    // 获取日历列表
    final calendars = await _calendarService.getCalendars();
    if (calendars.isEmpty) {
      setState(() {
        _phase = 'empty';
        _errorMessage = '未找到可用的日历账户';
      });
      return;
    }

    // 只有一个日历直接加载事件，否则让用户选择
    if (calendars.length == 1) {
      _selectedCalendar = calendars.first;
      setState(() {
        _calendars = calendars;
        _phase = 'loading';
      });
      await _loadEvents(calendars.first);
    } else {
      setState(() {
        _calendars = calendars;
        _phase = 'calendars';
      });
    }
  }

  Future<void> _selectCalendar(Calendar calendar) async {
    _selectedCalendar = calendar;
    setState(() => _phase = 'loading');
    await _loadEvents(calendar);
  }

  Future<void> _loadEvents(Calendar calendar) async {
    if (calendar.id == null || calendar.id!.isEmpty) {
      setState(() {
        _phase = 'empty';
        _errorMessage = '所选日历无效';
      });
      return;
    }

    final events = await _calendarService.getEventsFromCalendar(calendar.id!);
    setState(() {
      _events = events;
      _phase = events.isEmpty ? 'empty' : 'events';
      if (events.isEmpty) _errorMessage = '所选日历中没有找到事件';
    });
  }

  void _toggleSelect(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _selectAll() {
    setState(() {
      _selectedIds.addAll(_events.map((e) => e.eventId ?? '').where((id) => id.isNotEmpty));
    });
  }

  void _deselectAll() => setState(() => _selectedIds.clear());

  void _goBackToCalendars() {
    setState(() {
      _phase = 'calendars';
      _events = [];
      _selectedIds.clear();
    });
  }

  List<ImportedEvent> _getSelectedEvents() {
    return _events
        .where((e) => _selectedIds.contains(e.eventId ?? ''))
        .map((e) => ImportedEvent(
              title: e.title ?? '',
              description: e.description,
              startTime: e.start ?? DateTime.now(),
              endTime: e.end ?? e.start?.add(const Duration(hours: 1)) ?? DateTime.now(),
            ))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 600),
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
                  Expanded(
                    child: Text(
                      _phase == 'calendars'
                          ? '选择日历'
                          : _phase == 'events'
                              ? '选择事件'
                              : '从日历导入',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (_phase == 'events')
                    IconButton(
                      icon: const Icon(Icons.arrow_back),
                      onPressed: _goBackToCalendars,
                      tooltip: '返回选择日历',
                    ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const Divider(),
              Expanded(child: _buildBody()),
              // 底部按钮
              if (_selectedIds.isNotEmpty && _phase == 'events') ...[
                const Divider(),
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
    switch (_phase) {
      case 'loading':
        return const Center(child: CircularProgressIndicator());

      case 'denied':
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.calendar_today, size: 48, color: Colors.grey),
              const SizedBox(height: 16),
              const Text('需要日历权限才能导入事件', textAlign: TextAlign.center),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () async {
                  await openAppSettings();
                },
                child: const Text('打开系统设置'),
              ),
            ],
          ),
        );

      case 'empty':
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.event_available, size: 48, color: Colors.grey),
              const SizedBox(height: 16),
              Text(
                _errorMessage ?? '没有找到可导入的事件',
                textAlign: TextAlign.center,
              ),
              if (_calendars.length > 1) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _goBackToCalendars,
                  child: const Text('重新选择日历'),
                ),
              ],
            ],
          ),
        );

      case 'calendars':
        return ListView.builder(
          itemCount: _calendars.length,
          itemBuilder: (context, index) {
            final cal = _calendars[index];
            final name = (cal.name ?? '').isNotEmpty ? cal.name! : '未知日历';
            return ListTile(
              leading: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: Color(cal.color ?? 0xFF2196F3),
                  shape: BoxShape.circle,
                ),
              ),
              title: Text(name),
              subtitle: cal.isDefault == true ? const Text('默认日历') : null,
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _selectCalendar(cal),
            );
          },
        );

      case 'events':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 日历信息 + 日期范围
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
                    Expanded(
                      child: Text(
                        _selectedCalendar!.name ?? '',
                        style: const TextStyle(fontWeight: FontWeight.w500),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_events.isNotEmpty) ...[
                      TextButton(
                        onPressed: _selectAll,
                        child: const Text('全选'),
                      ),
                      TextButton(
                        onPressed: _deselectAll,
                        child: const Text('取消'),
                      ),
                    ],
                  ],
                ),
              ),
            const Text('选择要导入的事件：',
                style: TextStyle(fontSize: 13, color: Colors.grey)),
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
                    onChanged: (_) => _toggleSelect(id),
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
                    controlAffinity: ListTileControlAffinity.leading,
                  );
                },
              ),
            ),
          ],
        );

      default:
        return const SizedBox();
    }
  }
}

/// 导入的事件数据结构（公开类）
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
