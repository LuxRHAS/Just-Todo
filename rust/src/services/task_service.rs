use crate::db;
use crate::models::task::*;
use crate::services::color_service;

/// 创建任务（包含颜色生成和详情处理）
pub fn create_task(
    title: String,
    description: String,
    task_type: TaskType,
    detail_json: String,
) -> Result<TaskWithDetail, String> {
    // 生成随机颜色
    let tasks = db::task_repo::get_all_tasks(false).map_err(|e| e.to_string())?;
    let used_colors: Vec<String> = tasks.iter().map(|t| t.color.clone()).collect();
    let color = color_service::generate_random_color(&used_colors);

    let req = CreateTaskRequest {
        title,
        description,
        task_type,
        color,
        detail_json,
    };

    let task = db::task_repo::create_task(&req).map_err(|e| e.to_string())?;
    let detail = db::task_repo::get_task_detail(task.id, &task.task_type)
        .map_err(|e| e.to_string())?
        .ok_or_else(|| "创建失败：无法获取详情".to_string())?;

    Ok(TaskWithDetail { task, detail })
}

/// 获取所有任务
pub fn get_all_tasks(include_completed: bool) -> Result<Vec<Task>, String> {
    db::task_repo::get_all_tasks(include_completed).map_err(|e| e.to_string())
}

/// 获取单个任务详情
pub fn get_task_with_detail(id: i64) -> Result<Option<TaskWithDetail>, String> {
    let task = db::task_repo::get_task(id).map_err(|e| e.to_string())?;
    match task {
        Some(t) => {
            let detail = db::task_repo::get_task_detail(t.id, &t.task_type)
                .map_err(|e| e.to_string())?;
            match detail {
                Some(d) => Ok(Some(TaskWithDetail { task: t, detail: d })),
                None => Ok(None),
            }
        }
        None => Ok(None),
    }
}

/// 更新任务
pub fn update_task(id: i64, title: String, description: String, completed: bool) -> Result<Option<Task>, String> {
    db::task_repo::update_task(id, &title, &description, completed).map_err(|e| e.to_string())
}

/// 删除任务
pub fn delete_task(id: i64) -> Result<bool, String> {
    db::task_repo::delete_task(id).map_err(|e| e.to_string())
}

/// 获取时间线数据
pub fn get_timeline_tasks() -> Result<Vec<TimelineTask>, String> {
    db::task_repo::get_timeline_tasks().map_err(|e| e.to_string())
}
