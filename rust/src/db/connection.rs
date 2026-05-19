use rusqlite::{Connection, Result};
use std::sync::{LazyLock, Mutex};

/// 全局数据库连接（线程安全）
static DB: LazyLock<Mutex<Option<Connection>>> = LazyLock::new(|| Mutex::new(None));

/// 初始化数据库连接
pub fn init(db_path: &str) -> Result<()> {
    let conn = Connection::open(db_path)?;

    // 启用外键约束和WAL模式
    conn.execute_batch("PRAGMA foreign_keys = ON; PRAGMA journal_mode = WAL;")?;

    let mut db = DB.lock().unwrap();
    *db = Some(conn);
    Ok(())
}

/// 获取数据库连接的锁
pub fn get() -> Result<std::sync::MutexGuard<'static, Option<Connection>>> {
    Ok(DB.lock().unwrap())
}

/// 执行数据库迁移
pub fn run_migrations() -> Result<()> {
    let guard = DB.lock().unwrap();
    let conn = guard.as_ref().expect("Database not initialized");
    super::migrations::run(conn)
}
