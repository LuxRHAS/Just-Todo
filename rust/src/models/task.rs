use serde::{Deserialize, Serialize};

/// 任务类型
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum TaskType {
    #[serde(rename = "single_event")]
    SingleEvent,
    #[serde(rename = "recurring_plan")]
    RecurringPlan,
    #[serde(rename = "deadline")]
    Deadline,
}

impl TaskType {
    pub fn as_str(&self) -> &'static str {
        match self {
            TaskType::SingleEvent => "single_event",
            TaskType::RecurringPlan => "recurring_plan",
            TaskType::Deadline => "deadline",
        }
    }

    pub fn from_str(s: &str) -> Option<Self> {
        match s {
            "single_event" => Some(TaskType::SingleEvent),
            "recurring_plan" => Some(TaskType::RecurringPlan),
            "deadline" => Some(TaskType::Deadline),
            _ => None,
        }
    }
}

/// 长期计划间隔类型
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum RecurringInterval {
    #[serde(rename = "daily")]
    Daily,
    #[serde(rename = "weekly")]
    Weekly,
    #[serde(rename = "monthly")]
    Monthly,
}

impl RecurringInterval {
    pub fn as_str(&self) -> &'static str {
        match self {
            RecurringInterval::Daily => "daily",
            RecurringInterval::Weekly => "weekly",
            RecurringInterval::Monthly => "monthly",
        }
    }

    pub fn from_str(s: &str) -> Option<Self> {
        match s {
            "daily" => Some(RecurringInterval::Daily),
            "weekly" => Some(RecurringInterval::Weekly),
            "monthly" => Some(RecurringInterval::Monthly),
            _ => None,
        }
    }
}

/// 核心任务模型
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Task {
    pub id: i64,
    pub title: String,
    pub description: String,
    pub task_type: TaskType,
    pub color: String,
    pub created_at: i64,
    pub updated_at: i64,
    pub completed: bool,
    pub completed_at: Option<i64>,
}

/// 单次事件详情
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SingleEventDetail {
    pub id: i64,
    pub task_id: i64,
    pub event_at: i64,
    pub reminder_at: Option<i64>,
}

/// 长期计划详情
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RecurringPlanDetail {
    pub id: i64,
    pub task_id: i64,
    pub interval_type: RecurringInterval,
    pub interval_value: i32,
    pub start_at: i64,
    pub end_at: Option<i64>,
    pub last_reminded_at: Option<i64>,
}

/// 截止日期详情
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DeadlineDetail {
    pub id: i64,
    pub task_id: i64,
    pub deadline_at: i64,
    pub reminder_at: Option<i64>,
}

/// 统一的任务详情枚举
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(tag = "type")]
pub enum TaskDetail {
    #[serde(rename = "single_event")]
    SingleEvent(SingleEventDetail),
    #[serde(rename = "recurring_plan")]
    RecurringPlan(RecurringPlanDetail),
    #[serde(rename = "deadline")]
    Deadline(DeadlineDetail),
}

/// 完整任务信息（Task + 对应详情）
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TaskWithDetail {
    pub task: Task,
    pub detail: TaskDetail,
}

/// 创建任务的请求参数
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CreateTaskRequest {
    pub title: String,
    pub description: String,
    pub task_type: TaskType,
    pub color: String,
    /// JSON字符串，根据task_type解析为对应的Detail
    pub detail_json: String,
}

/// 用于时间线展示的任务条信息
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TimelineTask {
    pub id: i64,
    pub title: String,
    pub task_type: TaskType,
    pub color: String,
    pub completed: bool,
    /// 在时间线上的起始时间戳(毫秒)
    pub timeline_start: i64,
    /// 在时间线上的结束时间戳(毫秒)
    pub timeline_end: i64,
    /// 事件发生时间（单次事件用）
    pub event_at: Option<i64>,
    /// 截止时间（截止日期用）
    pub deadline_at: Option<i64>,
    /// 间隔类型描述（长期计划用）
    pub interval_desc: Option<String>,
}
