import 'package:device_calendar/device_calendar.dart';
import 'package:permission_handler/permission_handler.dart';

/// 系统日历服务
/// 支持：读取日历事件、创建带提醒的日历事件
class CalendarService {
  final DeviceCalendarPlugin _calendarPlugin = DeviceCalendarPlugin();

  /// 请求日历读写权限（兼容旧版Android）
  Future<bool> requestPermissions() async {
    // 先尝试日历完全权限（Android 12+）
    var status = await Permission.calendarFullAccess.request();
    if (status.isGranted) return true;

    // 降级为普通日历权限（Android 6-11）
    if (status.isDenied) {
      // ignore: deprecated_member_use
      status = await Permission.calendar.request();
      return status.isGranted;
    }

    return false;
  }

  /// 检查日历权限状态
  Future<bool> hasPermissions() async {
    final full = await Permission.calendarFullAccess.status;
    if (full.isGranted) return true;
    // ignore: deprecated_member_use
    final basic = await Permission.calendar.status;
    return basic.isGranted;
  }

  /// 获取所有可用的日历账户
  Future<List<Calendar>> getCalendars() async {
    final hasAccess = await hasPermissions();
    if (!hasAccess) return [];

    final Result<List<Calendar>> result;
    try {
      result = await _calendarPlugin.retrieveCalendars();
    } catch (e) {
      return [];
    }

    if (!result.isSuccess || result.data == null) return [];
    // 过滤掉 id 或 name 为空的无效日历
    return result.data!.where((c) => c.id != null && c.id!.isNotEmpty).toList();
  }

  /// 从指定日历读取事件
  Future<List<Event>> getEventsFromCalendar(
    String calendarId, {
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    if (calendarId.isEmpty) return [];

    final hasAccess = await hasPermissions();
    if (!hasAccess) return [];

    final start = startDate ?? DateTime.now().subtract(const Duration(days: 30));
    final end = endDate ?? DateTime.now().add(const Duration(days: 365));

    final Result<List<Event>> result;
    try {
      result = await _calendarPlugin.retrieveEvents(
        calendarId,
        RetrieveEventsParams(startDate: start, endDate: end),
      );
    } catch (e) {
      return [];
    }

    if (!result.isSuccess || result.data == null) return [];
    return result.data!.where((e) => e.title != null && e.title!.isNotEmpty).toList()
      ..sort((a, b) => (a.start?.compareTo(b.start ?? DateTime(1970)) ?? 0));
  }

  /// 将任务添加到系统日历并设置提醒
  Future<bool> addToCalendar({
    required String title,
    required DateTime startTime,
    DateTime? endTime,
    String? description,
    int? reminderMinutes,
  }) async {
    final hasAccess = await hasPermissions();
    if (!hasAccess) {
      final granted = await requestPermissions();
      if (!granted) return false;
    }

    // 获取日历
    final calendars = await getCalendars();
    if (calendars.isEmpty) return false;

    // 优先选择默认日历
    final defaultCalendar = calendars.firstWhere(
      (c) => c.isDefault ?? false,
      orElse: () => calendars.first,
    );

    if (defaultCalendar.id == null) return false;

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
}
