package com.example.todo_app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "todo_app/rust"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "createTask" -> {
                    // TODO: 集成 flutter_rust_bridge 后连接到 Rust FFI
                    result.success("{}")
                }
                "getAllTasks" -> {
                    result.success("[]")
                }
                "getTaskDetail" -> {
                    result.success("null")
                }
                "updateTask" -> {
                    result.success("null")
                }
                "deleteTask" -> {
                    result.success(false)
                }
                "getTimelineTasks" -> {
                    result.success("[]")
                }
                "generateRandomColor" -> {
                    val defaults = arrayOf(
                        "#E53935", "#D81B60", "#8E24AA", "#5E35B1",
                        "#3949AB", "#1E88E5", "#00ACC1", "#43A047",
                        "#FB8C00", "#F4511E"
                    )
                    result.success(defaults[(System.currentTimeMillis() % defaults.size).toInt()])
                }
                else -> result.notImplemented()
            }
        }
    }
}
