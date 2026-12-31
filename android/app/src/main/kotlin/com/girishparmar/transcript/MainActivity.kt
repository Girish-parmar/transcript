package com.girishparmar.transcript

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val fileSaver = FileSaver(this)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "transcript/save_file")
            .setMethodCallHandler(fileSaver)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "transcript/background_work")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> try {
                        WorkService.start(
                            applicationContext,
                            recording = call.argument<String>("kind") == "recording",
                            text = call.argument<String>("text") ?: "",
                        )
                        askToShowNotifications()
                        result.success(null)
                    } catch (error: RuntimeException) {
                        // Android refuses when the app is not on screen.
                        result.error("refused", error.message, null)
                    }
                    "stop" -> {
                        WorkService.stop(applicationContext)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!fileSaver.onActivityResult(requestCode, resultCode, data)) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    // The work runs either way. Without this, Android 13 and later hide the
    // notification. Android stops asking by itself after two refusals.
    private fun askToShowNotifications() {
        val permission = Manifest.permission.POST_NOTIFICATIONS
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(permission), 0)
        }
    }
}
