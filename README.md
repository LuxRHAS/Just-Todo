# 待办清单 (Todo App)

基于 **Rust + Flutter** 架构的 Android 待办应用，遵循 **Material Design 3** 设计规范。

## 技术栈

| 层级 | 技术 |
|------|------|
| 核心逻辑 | Rust (flutter_rust_bridge v2.9) |
| 数据库 | SQLite (rusqlite, Rust侧管理) |
| UI 框架 | Flutter + Material Design 3 |
| 状态管理 | Riverpod |

## 功能特性

- ✅ **单次事件**：一次性任务，可设置提醒时间
- ✅ **长期计划**：重复任务（每天/每周/每月），可设开始结束日期
- ✅ **截止日期**：带截止时间的任务，可设置提前提醒
- ✅ **时间线视图**：横向无限滚动的 Gantt 式时间线
- ✅ **三种任务条形状**：胶囊(单次) / 分段虚线(计划) / 箭头(截止)
- ✅ **随机Material配色**：每个任务分配随机颜色
- ✅ **深浅色主题**：自动跟随系统

## 项目结构

```
todo_app/
├── rust/                    # Rust核心库
│   ├── Cargo.toml
│   └── src/
│       ├── lib.rs
│       ├── api/task_api.rs  # FFI导出API
│       ├── db/              # 数据库层
│       ├── models/task.rs   # 数据模型
│       └── services/        # 业务逻辑
├── lib/                     # Flutter前端
│   ├── main.dart
│   ├── app.dart
│   ├── theme/app_theme.dart
│   ├── models/task.dart
│   ├── providers/           # Riverpod状态管理
│   ├── services/            # Rust桥接
│   ├── screens/             # 页面
│   └── widgets/
│       └── timeline/        # 时间线组件
├── android/                 # Android构建配置
└── pubspec.yaml
```

## 环境准备

### 1. 安装 Flutter SDK
```bash
# macOS
cd ~/development
git clone https://github.com/flutter/flutter.git -b stable
export PATH="$PATH:$HOME/development/flutter/bin"

# 验证
flutter doctor
```

### 2. 安装 Rust Android 目标
```bash
rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android i686-linux-android
```

### 3. 安装 Android SDK (通过 Android Studio)
- 下载并安装 [Android Studio](https://developer.android.com/studio)
- SDK Manager 中安装 Android SDK Platform 34+
- 安装 NDK (Side by side) 27.0+
- 设置 ANDROID_HOME 环境变量

### 4. 安装 flutter_rust_bridge
```bash
cargo install flutter_rust_bridge_codegen
```

## 构建步骤

### 1. 获取 Flutter 依赖
```bash
cd todo_app
flutter pub get
```

### 2. 生成 Rust FFI 绑定
```bash
flutter_rust_bridge_codegen generate
```

### 3. 运行（开发模式）
```bash
flutter run
```

### 4. 构建 APK
```bash
flutter build apk --release
```

## Rust 核心验证

Rust 代码可独立编译验证：
```bash
cd rust
cargo build
cargo test
```

## 待完成

- [ ] flutter_rust_bridge FFI 集成（代码已就绪，需 codegen）
- [ ] 本地通知提醒功能（android_alarm_manager）
- [ ] 缩放/平移手势
- [ ] 列表视图切换
- [ ] 云端同步（架构已预留）
