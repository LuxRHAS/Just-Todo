import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'services/rust_bridge.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 初始化Rust核心和数据库
  await RustBridge.initialize();

  runApp(
    const ProviderScope(
      child: TodoApp(),
    ),
  );
}
