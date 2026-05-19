use rusqlite::{Connection, Result};

const MIGRATIONS: &[&str] = &[
    // V1: 初始Schema
    "CREATE TABLE IF NOT EXISTS tasks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        task_type TEXT NOT NULL CHECK(task_type IN ('single_event','recurring_plan','deadline')),
        color TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        completed INTEGER NOT NULL DEFAULT 0,
        completed_at INTEGER
    );",

    "CREATE TABLE IF NOT EXISTS single_event_details (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id INTEGER NOT NULL UNIQUE,
        event_at INTEGER NOT NULL,
        reminder_at INTEGER,
        FOREIGN KEY (task_id) REFERENCES tasks(id) ON DELETE CASCADE
    );",

    "CREATE TABLE IF NOT EXISTS recurring_plan_details (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id INTEGER NOT NULL UNIQUE,
        interval_type TEXT NOT NULL CHECK(interval_type IN ('daily','weekly','monthly')),
        interval_value INTEGER NOT NULL DEFAULT 1,
        start_at INTEGER NOT NULL,
        end_at INTEGER,
        last_reminded_at INTEGER,
        FOREIGN KEY (task_id) REFERENCES tasks(id) ON DELETE CASCADE
    );",

    "CREATE TABLE IF NOT EXISTS deadline_details (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id INTEGER NOT NULL UNIQUE,
        deadline_at INTEGER NOT NULL,
        reminder_at INTEGER,
        FOREIGN KEY (task_id) REFERENCES tasks(id) ON DELETE CASCADE
    );",

    // 索引
    "CREATE INDEX IF NOT EXISTS idx_tasks_type ON tasks(task_type);",
    "CREATE INDEX IF NOT EXISTS idx_tasks_completed ON tasks(completed);",
    "CREATE INDEX IF NOT EXISTS idx_single_event_at ON single_event_details(event_at);",
    "CREATE INDEX IF NOT EXISTS idx_deadline_at ON deadline_details(deadline_at);",
    "CREATE INDEX IF NOT EXISTS idx_recurring_start ON recurring_plan_details(start_at);",
];

pub fn run(conn: &Connection) -> Result<()> {
    // 创建迁移版本表
    conn.execute(
        "CREATE TABLE IF NOT EXISTS _migrations (
            version INTEGER PRIMARY KEY,
            applied_at INTEGER NOT NULL
        );",
        [],
    )?;

    for (i, migration) in MIGRATIONS.iter().enumerate() {
        let version = (i + 1) as i64;
        let count: i64 = conn.query_row(
            "SELECT COUNT(*) FROM _migrations WHERE version = ?1",
            [version],
            |row| row.get(0),
        )?;

        if count == 0 {
            conn.execute(migration, [])?;
            let now = chrono::Utc::now().timestamp_millis();
            conn.execute(
                "INSERT INTO _migrations (version, applied_at) VALUES (?1, ?2)",
                rusqlite::params![version, now],
            )?;
        }
    }

    Ok(())
}
