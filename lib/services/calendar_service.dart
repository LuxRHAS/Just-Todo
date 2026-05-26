import 'package:device_calendar/device_calendar.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

/// 系统日历服务
/// 支持：读取日历事件、创建带提醒的日历事件
class CalendarService {
  final DeviceCalendarPlugin _calendarPlugin = DeviceCalendarPlugin();

  /// 请求日历读写权限
  Future<bool> requestPermissions() async {
    final status = await Permission.calendarFullAccess.request();
    return status.isGranted;
  }

  /// 检查日历权限状态
  Future<bool> hasPermissions() async {
    final status = await Permission.calendarFullAccess.status;
    return status.isGranted;
  }

  /// 获取所有可用的日历账户
  Future<List<Calendar>> getCalendars() async {
    final hasAccess = await hasPermissions();
    if (!hasAccess) return [];

    final result = await _calendarPlugin.retrieveCalendars();
    if (result.isSuccess && result.data != null) {
      return result.data!;
    }
    return [];
  }

  /// 从指定日历读取事件
  Future<List<Event>> getEventsFromCalendar(
    String calendarId, {
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final hasAccess = await hasPermissions();
    if (!hasAccess) return [];

    final start = startDate ?? DateTime.now().subtract(const Duration(days: 30));
    final end = endDate ?? DateTime.now().add(const Duration(days: 365));

    final result = await _calendarPlugin.retrieveEvents(
      calendarId,
      RetrieveEventsParams(startDate: start, endDate: end),
    );

    if (result.isSuccess && result.data != null) {
      return result.data!;
    }
    return [];
  }

  /// 将任务添加到系统日历并设置提醒
  /// [title] 事件标题
  /// [startTime] 开始时间
  /// [endTime] 结束时间（可选，默认1小时）
  /// [description] 事件描述
  /// [reminderMinutes] 提醒提前分钟数（如15、60），传null则不设提醒
  /// 返回是否成功
  Future<bool> addToCalendar({
    required String title,
    required DateTime startTime,
    DateTime? endTime,
    String? description,
    int? reminderMinutes,
  }) async {
    final hasAccess = await hasPermissions();
    if (!hasAccess) return false;

    // 获取默认日历
    final calendars = await getCalendars();
    if (calendars.isEmpty) return false;

    // 优先选择用户主日历（通常isDefault为true）
    final defaultCalendar = calendars.firstWhere(
      (c) => c.isDefault ?? false,
      orElse: () => calendars.first,
    );

    final end = endTime ?? startTime.add(const Duration(hours: 1));

    final event = Event(
      defaultCalendar.id,
      title: title,
      description: description,
      start: TZDateTime.from(startTime, local),
      end: TZDateTime.from(end, local),
    );

    // 设置提醒
    if (reminderMinutes != null && reminderMinutes > 0) {
      event.reminders = [Reminder(minutes: reminderMinutes)];
    }

    final result = await _calendarPlugin.createOrUpdateEvent(event);
    return result?.isSuccess ?? false;
  }

  /// 显示日历选择对话框，返回用户选择的日历
  Future<Calendar?> pickCalendar(BuildContext context) async {
    final calendars = await getCalendars();
    if (calendars.isEmpty) return null;

    if (calendars.length == 1) return calendars.first;

    return showDialog<Calendar>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('选择日历'),
        children: calendars.map((cal) {
          return SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, cal),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: Color(cal.color ?? 0xFF2196F3),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(cal.name ?? '未知日历')),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
