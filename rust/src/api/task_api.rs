use crate::models::task::*;
use crate::services::{color_service, task_service};

/// 初始化数据库
pub fn init_database(db_path: String) -> Result<(), String> {
    crate::db::connection::init(&db_path).map_err(|e| e.to_string())?;
    crate::db::connection::run_migrations().map_err(|e| e.to_string())?;
    Ok(())
}

/// 创建任务
/// detail_json: 根据task_type传入对应详情的JSON字符串
pub fn create_task(
    title: String,
    description: String,
    task_type: String,
    detail_json: String,
) -> Result<String, String> {
    let tt = TaskType::from_str(&task_type)
        .ok_or_else(|| format!("无效的任务类型: {}", task_type))?;

    let result = task_service::create_task(title, description, tt, detail_json)?;
    serde_json::to_string(&result).map_err(|e| e.to_string())
}

/// 获取所有任务（JSON）
pub fn get_all_tasks(include_completed: bool) -> Result<String, String> {
    let tasks = task_service::get_all_tasks(include_completed)?;
    serde_json::to_string(&tasks).map_err(|e| e.to_string())
}

/// 获取单个任务详情（JSON）
pub fn get_task_detail(task_id: i64) -> Result<String, String> {
    let result = task_service::get_task_with_detail(task_id)?;
    serde_json::to_string(&result).map_err(|e| e.to_string())
}

/// 更新任务
pub fn update_task(
    id: i64,
    title: String,
    description: String,
    completed: bool,
) -> Result<String, String> {
    let result = task_service::update_task(id, title, description, completed)?;
    serde_json::to_string(&result).map_err(|e| e.to_string())
}

/// 删除任务
pub fn delete_task(id: i64) -> Result<bool, String> {
    task_service::delete_task(id)
}

/// 生成随机颜色
pub fn generate_random_color(used_colors_json: String) -> Result<String, String> {
    let used_colors: Vec<String> = serde_json::from_str(&used_colors_json).unwrap_or_default();
    Ok(color_service::generate_random_color(&used_colors))
}

/// 获取时间线数据（JSON）
pub fn get_timeline_tasks() -> Result<String, String> {
    let tasks = task_service::get_timeline_tasks()?;
    serde_json::to_string(&tasks).map_err(|e| e.to_string())
}
