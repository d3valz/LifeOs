package com.example.life_os

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "life_os/storage")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "databasePath" -> result.success(File(noBackupFilesDir, "life_os.sqlite").path)
                    else -> result.notImplemented()
                }
            }
    }
}