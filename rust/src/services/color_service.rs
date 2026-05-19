use rand::Rng;

/// Material Design 3 调色板 — 从中随机选取颜色
const MATERIAL_COLORS: &[(&str, &str)] = &[
    ("红", "#E53935"),
    ("粉", "#D81B60"),
    ("紫", "#8E24AA"),
    ("深紫", "#5E35B1"),
    ("靛蓝", "#3949AB"),
    ("蓝", "#1E88E5"),
    ("青", "#00ACC1"),
    ("绿", "#43A047"),
    ("橙", "#FB8C00"),
    ("深橙", "#F4511E"),
    ("棕", "#6D4C41"),
    ("蓝灰", "#546E7A"),
];

/// 生成随机 Material 颜色（返回 hex 字符串）
/// 避免与已使用的颜色重复
pub fn generate_random_color(used_colors: &[String]) -> String {
    let mut rng = rand::thread_rng();

    // 过滤掉最近使用的颜色
    let available: Vec<&&str> = MATERIAL_COLORS
        .iter()
        .map(|(_, hex)| hex)
        .filter(|hex| !used_colors.contains(&hex.to_string()))
        .collect();

    if available.is_empty() {
        // 所有颜色都用过了，随机选一个
        let idx = rng.gen_range(0..MATERIAL_COLORS.len());
        MATERIAL_COLORS[idx].1.to_string()
    } else {
        let idx = rng.gen_range(0..available.len());
        available[idx].to_string()
    }
}

/// 获取颜色对应的中文名称
pub fn get_color_name(hex: &str) -> &str {
    MATERIAL_COLORS
        .iter()
        .find(|(_, h)| *h == hex)
        .map(|(name, _)| *name)
        .unwrap_or("自定义")
}
