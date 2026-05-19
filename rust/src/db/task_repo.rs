use rusqlite::{params, Result};
use crate::models::task::*;

use super::connection;

/// 创建任务（含详情）
pub fn create_task(req: &CreateTaskRequest) -> Result<Task> {
    let guard = connection::get()?;
    let conn = guard.as_ref().expect("Database not initialized");
    let now = chrono::Utc::now().timestamp_millis();

    conn.execute(
        "INSERT INTO tasks (title, description, task_type, color, created_at, updated_at, completed)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, 0)",
        params![req.title, req.description, req.task_type.as_str(), req.color, now, now],
    )?;

    let task_id = conn.last_insert_rowid();

    // 根据类型插入详情
    match req.task_type {
        TaskType::SingleEvent => {
            let detail: SingleEventDetail = serde_json::from_str(&req.detail_json)
                .map_err(|e| rusqlite::Error::ToSqlConversionFailure(Box::new(e)))?;
            conn.execute(
                "INSERT INTO single_event_details (task_id, event_at, reminder_at) VALUES (?1, ?2, ?3)",
                params![task_id, detail.event_at, detail.reminder_at],
            )?;
        }
        TaskType::RecurringPlan => {
            let detail: RecurringPlanDetail = serde_json::from_str(&req.detail_json)
                .map_err(|e| rusqlite::Error::ToSqlConversionFailure(Box::new(e)))?;
            conn.execute(
                "INSERT INTO recurring_plan_details (task_id, interval_type, interval_value, start_at, end_at)
                 VALUES (?1, ?2, ?3, ?4, ?5)",
                params![task_id, detail.interval_type.as_str(), detail.interval_value, detail.start_at, detail.end_at],
            )?;
        }
        TaskType::Deadline => {
            let detail: DeadlineDetail = serde_json::from_str(&req.detail_json)
                .map_err(|e| rusqlite::Error::ToSqlConversionFailure(Box::new(e)))?;
            conn.execute(
                "INSERT INTO deadline_details (task_id, deadline_at, reminder_at) VALUES (?1, ?2, ?3)",
                params![task_id, detail.deadline_at, detail.reminder_at],
            )?;
        }
    }

    Ok(Task {
        id: task_id,
        title: req.title.clone(),
        description: req.description.clone(),
        task_type: req.task_type,
        color: req.color.clone(),
        created_at: now,
        updated_at: now,
        completed: false,
        completed_at: None,
    })
}

/// 获取所有任务（未完成）
pub fn get_all_tasks(include_completed: bool) -> Result<Vec<Task>> {
    let guard = connection::get()?;
    let conn = guard.as_ref().expect("Database not initialized");

    let sql = if include_completed {
        "SELECT id, title, description, task_type, color, created_at, updated_at, completed, completed_at
         FROM tasks ORDER BY created_at DESC"
    } else {
        "SELECT id, title, description, task_type, color, created_at, updated_at, completed, completed_at
         FROM tasks WHERE completed = 0 ORDER BY created_at DESC"
    };

    let mut stmt = conn.prepare(sql)?;
    let tasks = stmt.query_map([], |row| {
        let task_type_str: String = row.get(3)?;
        Ok(Task {
            id: row.get(0)?,
            title: row.get(1)?,
            description: row.get(2)?,
            task_type: TaskType::from_str(&task_type_str).unwrap_or(TaskType::SingleEvent),
            color: row.get(4)?,
            created_at: row.get(5)?,
            updated_at: row.get(6)?,
            completed: row.get::<_, i32>(7)? != 0,
            completed_at: row.get(8)?,
        })
    })?;

    tasks.collect()
}

/// 获取单个任务
pub fn get_task(id: i64) -> Result<Option<Task>> {
    let guard = connection::get()?;
    let conn = guard.as_ref().expect("Database not initialized");

    let mut stmt = conn.prepare(
        "SELECT id, title, description, task_type, color, created_at, updated_at, completed, completed_at
         FROM tasks WHERE id = ?1"
    )?;

    let mut rows = stmt.query_map(params![id], |row| {
        let task_type_str: String = row.get(3)?;
        Ok(Task {
            id: row.get(0)?,
            title: row.get(1)?,
            description: row.get(2)?,
            task_type: TaskType::from_str(&task_type_str).unwrap_or(TaskType::SingleEvent),
            color: row.get(4)?,
            created_at: row.get(5)?,
            updated_at: row.get(6)?,
            completed: row.get::<_, i32>(7)? != 0,
            completed_at: row.get(8)?,
        })
    })?;

    match rows.next() {
        Some(result) => Ok(Some(result?)),
        None => Ok(None),
    }
}

/// 更新任务基本信息
pub fn update_task(id: i64, title: &str, description: &str, completed: bool) -> Result<Option<Task>> {
    let guard = connection::get()?;
    let conn = guard.as_ref().expect("Database not initialized");
    let now = chrono::Utc::now().timestamp_millis();
    let completed_at = if completed { Some(now) } else { None };

    let affected = conn.execute(
        "UPDATE tasks SET title = ?1, description = ?2, completed = ?3, completed_at = ?4, updated_at = ?5
         WHERE id = ?6",
        params![title, description, completed as i32, completed_at, now, id],
    )?;

    if affected > 0 {
        get_task(id)
    } else {
        Ok(None)
    }
}

/// 删除任务（级联删除详情）
pub fn delete_task(id: i64) -> Result<bool> {
    let guard = connection::get()?;
    let conn = guard.as_ref().expect("Database not initialized");

    let affected = conn.execute("DELETE FROM tasks WHERE id = ?1", params![id])?;
    Ok(affected > 0)
}

/// 获取任务详情
pub fn get_task_detail(task_id: i64, task_type: &TaskType) -> Result<Option<TaskDetail>> {
    let guard = connection::get()?;
    let conn = guard.as_ref().expect("Database not initialized");

    match task_type {
        TaskType::SingleEvent => {
            let mut stmt = conn.prepare(
                "SELECT id, task_id, event_at, reminder_at FROM single_event_details WHERE task_id = ?1"
            )?;
            let mut rows = stmt.query_map(params![task_id], |row| {
                Ok(SingleEventDetail {
                    id: row.get(0)?,
                    task_id: row.get(1)?,
                    event_at: row.get(2)?,
                    reminder_at: row.get(3)?,
                })
            })?;
            match rows.next() {
                Some(result) => Ok(Some(TaskDetail::SingleEvent(result?))),
                None => Ok(None),
            }
        }
        TaskType::RecurringPlan => {
            let mut stmt = conn.prepare(
                "SELECT id, task_id, interval_type, interval_value, start_at, end_at, last_reminded_at
                 FROM recurring_plan_details WHERE task_id = ?1"
            )?;
            let mut rows = stmt.query_map(params![task_id], |row| {
                let interval_str: String = row.get(2)?;
                Ok(RecurringPlanDetail {
                    id: row.get(0)?,
                    task_id: row.get(1)?,
                    interval_type: RecurringInterval::from_str(&interval_str).unwrap_or(RecurringInterval::Daily),
                    interval_value: row.get(3)?,
                    start_at: row.get(4)?,
                    end_at: row.get(5)?,
                    last_reminded_at: row.get(6)?,
                })
            })?;
            match rows.next() {
                Some(result) => Ok(Some(TaskDetail::RecurringPlan(result?))),
                None => Ok(None),
            }
        }
        TaskType::Deadline => {
            let mut stmt = conn.prepare(
                "SELECT id, task_id, deadline_at, reminder_at FROM deadline_details WHERE task_id = ?1"
            )?;
            let mut rows = stmt.query_map(params![task_id], |row| {
                Ok(DeadlineDetail {
                    id: row.get(0)?,
                    task_id: row.get(1)?,
                    deadline_at: row.get(2)?,
                    reminder_at: row.get(3)?,
                })
            })?;
            match rows.next() {
                Some(result) => Ok(Some(TaskDetail::Deadline(result?))),
                None => Ok(None),
            }
        }
    }
}

/// 获取所有任务的时间线数据
pub fn get_timeline_tasks() -> Result<Vec<TimelineTask>> {
    let guard = connection::get()?;
    let conn = guard.as_ref().expect("Database not initialized");
    let now = chrono::Utc::now().timestamp_millis();

    let mut result = Vec::new();

    // 查询所有未完成任务
    let mut stmt = conn.prepare(
        "SELECT id, title, task_type, color, completed FROM tasks WHERE completed = 0"
    )?;

    let tasks: Vec<(i64, String, String, String, bool)> = stmt.query_map([], |row| {
        Ok((
            row.get(0)?,
            row.get(1)?,
            row.get(2)?,
            row.get(3)?,
            row.get::<_, i32>(4)? != 0,
        ))
    })?.filter_map(|r| r.ok()).collect();

    for (id, title, task_type_str, color, completed) in tasks {
        let task_type = TaskType::from_str(&task_type_str).unwrap_or(TaskType::SingleEvent);

        let timeline = match task_type {
            TaskType::SingleEvent => {
                let detail = conn.query_row(
                    "SELECT event_at FROM single_event_details WHERE task_id = ?1",
                    params![id],
                    |row| row.get::<_, i64>(0),
                ).ok();

                detail.map(|event_at| TimelineTask {
                    id,
                    title: title.clone(),
                    task_type,
                    color: color.clone(),
                    completed,
                    timeline_start: event_at - 3_600_000, // 事件前1小时
                    timeline_end: event_at + 3_600_000,    // 事件后1小时
                    event_at: Some(event_at),
                    deadline_at: None,
                    interval_desc: None,
                })
            }
            TaskType::RecurringPlan => {
                let detail = conn.query_row(
                    "SELECT start_at, end_at, interval_type, interval_value FROM recurring_plan_details WHERE task_id = ?1",
                    params![id],
                    |row| {
                        Ok((
                            row.get::<_, i64>(0)?,
                            row.get::<_, Option<i64>>(1)?,
                            row.get::<_, String>(2)?,
                            row.get::<_, i32>(3)?,
                        ))
                    },
                ).ok();

                detail.map(|(start_at, end_at, interval_str, interval_val)| {
                    let end = end_at.unwrap_or(now + 30 * 24 * 3_600_000); // 默认30天
                    let interval_desc = format!("每{} {}", interval_val,
                        match interval_str.as_str() {
                            "daily" => "天",
                            "weekly" => "周",
                            "monthly" => "月",
                            _ => "天",
                        }
                    );
                    TimelineTask {
                        id,
                        title: title.clone(),
                        task_type,
                        color: color.clone(),
                        completed,
                        timeline_start: start_at,
                        timeline_end: end,
                        event_at: None,
                        deadline_at: None,
                        interval_desc: Some(interval_desc),
                    }
                })
            }
            TaskType::Deadline => {
                let detail = conn.query_row(
                    "SELECT deadline_at FROM deadline_details WHERE task_id = ?1",
                    params![id],
                    |row| row.get::<_, i64>(0),
                ).ok();

                detail.map(|deadline_at| TimelineTask {
                    id,
                    title: title.clone(),
                    task_type,
                    color: color.clone(),
                    completed,
                    timeline_start: now,
                    timeline_end: deadline_at,
                    event_at: None,
                    deadline_at: Some(deadline_at),
                    interval_desc: None,
                })
            }
        };

        if let Some(t) = timeline {
            result.push(t);
        }
    }

    Ok(result)
}
