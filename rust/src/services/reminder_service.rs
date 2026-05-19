use crate::models::task::*;

/// 计算下次提醒时间
/// 
/// 返回 Unix 时间戳（毫秒），如果不需要提醒则返回 None
pub fn calculate_next_reminder(detail: &TaskDetail) -> Option<i64> {
    match detail {
        TaskDetail::SingleEvent(d) => {
            // 单次事件：在事件时间或提醒时间触发
            d.reminder_at.or(Some(d.event_at))
        }
        TaskDetail::Deadline(d) => {
            // 截止日期：在提醒时间或截止时间触发
            d.reminder_at.or(Some(d.deadline_at))
        }
        TaskDetail::RecurringPlan(d) => {
            // 长期计划：根据间隔计算下次提醒
            let now = chrono::Utc::now().timestamp_millis();
            let last = d.last_reminded_at.unwrap_or(d.start_at);

            let interval_ms = match d.interval_type {
                RecurringInterval::Daily => d.interval_value as i64 * 24 * 3_600_000,
                RecurringInterval::Weekly => d.interval_value as i64 * 7 * 24 * 3_600_000,
                RecurringInterval::Monthly => d.interval_value as i64 * 30 * 24 * 3_600_000,
            };

            let next = last + interval_ms;

            // 检查是否过期
            if next < now {
                // 从 now 开始计算下一个提醒
                let elapsed = now - d.start_at;
                let periods = elapsed / interval_ms + 1;
                let next_from_now = d.start_at + periods * interval_ms;

                // 检查是否超过结束时间
                if let Some(end) = d.end_at {
                    if next_from_now > end {
                        return None;
                    }
                }
                Some(next_from_now)
            } else {
                // 检查是否超过结束时间
                if let Some(end) = d.end_at {
                    if next > end {
                        return None;
                    }
                }
                Some(next)
            }
        }
    }
}

/// 获取长期计划的间隔描述文本
pub fn get_interval_desc(interval_type: &RecurringInterval, interval_value: i32) -> String {
    match (interval_type, interval_value) {
        (RecurringInterval::Daily, 1) => "每天".to_string(),
        (RecurringInterval::Daily, n) => format!("每{}天", n),
        (RecurringInterval::Weekly, 1) => "每周".to_string(),
        (RecurringInterval::Weekly, n) => format!("每{}周", n),
        (RecurringInterval::Monthly, 1) => "每月".to_string(),
        (RecurringInterval::Monthly, n) => format!("每{}月", n),
    }
}
