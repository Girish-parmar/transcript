package com.girishparmar.transcript

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import kotlin.concurrent.thread

/** Lets the user choose where to save a file. Needs no storage permission. */
class FileSaver(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private var result: MethodChannel.Result? = null
    private var bytes: ByteArray? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "save") return result.notImplemented()
        if (this.result != null) return result.error("busy", null, null)
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(call.argument("mimeType"))
            .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQUEST)
            this.result = result
            bytes = call.argument("bytes")
        } catch (error: ActivityNotFoundException) {
            result.error("unavailable", error.message, null)
        }
    }

    /** Returns false if the result belongs to something else. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST) return false
        val result = this.result ?: return true
        val bytes = this.bytes
        this.result = null
        this.bytes = null
        val target = data?.data
        if (resultCode != Activity.RESULT_OK || target == null || bytes == null) {
            result.success(false)
            return true
        }
        // The chosen place can be slow, for example a cloud drive.
        thread {
            val error = try {
                val stream = activity.contentResolver.openOutputStream(target, "wt")
                    ?: throw IOException("Cannot open the file")
                stream.use { it.write(bytes) }
                null
            } catch (error: IOException) {
                error
            } catch (error: SecurityException) {
                error
            }
            Handler(Looper.getMainLooper()).post {
                if (error == null) result.success(true)
                else result.error("failed", error.message, null)
            }
        }
        return true
    }

    private companion object {
        const val REQUEST = 7301
    }
}
