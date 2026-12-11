package com.ganesh.habitflow

import android.content.ContentValues
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Bridge for saving web-generated files (backup JSON / PDF / CSV exports).
        // Blob downloads do not work inside an Android WebView, so the page sends
        // base64 content here and we write it to the public Downloads collection
        // via MediaStore (API 29+, no storage permission) or the app-specific
        // external downloads dir on older versions.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "habitflow/files")
            .setMethodCallHandler { call, result ->
                if (call.method != "saveToDownloads") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val filename = (call.argument<String>("filename") ?: "habitflow-file")
                    .replace(Regex("[^A-Za-z0-9._-]"), "_")
                val mime = call.argument<String>("mime") ?: "application/octet-stream"
                val b64 = call.argument<String>("contentBase64") ?: ""
                Thread {
                    try {
                        val bytes = Base64.decode(b64, Base64.NO_WRAP)
                        val savedPath: String
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                            val values = ContentValues().apply {
                                put(MediaStore.Downloads.DISPLAY_NAME, filename)
                                put(MediaStore.Downloads.MIME_TYPE, mime)
                                put(
                                    MediaStore.Downloads.RELATIVE_PATH,
                                    Environment.DIRECTORY_DOWNLOADS + "/HabitFlow"
                                )
                                put(MediaStore.Downloads.IS_PENDING, 1)
                            }
                            val uri = contentResolver.insert(
                                MediaStore.Downloads.EXTERNAL_CONTENT_URI, values
                            ) ?: throw IllegalStateException("MediaStore insert failed")
                            contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                                ?: throw IllegalStateException("Could not open output stream")
                            values.clear()
                            values.put(MediaStore.Downloads.IS_PENDING, 0)
                            contentResolver.update(uri, values, null, null)
                            savedPath = "Downloads/HabitFlow/$filename"
                        } else {
                            val dir = getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS)
                                ?: File(filesDir, "Download")
                            dir.mkdirs()
                            val out = File(dir, filename)
                            out.writeBytes(bytes)
                            savedPath = out.absolutePath
                        }
                        Handler(Looper.getMainLooper()).post {
                            try { result.success(savedPath) } catch (_: Exception) { /* engine detached */ }
                        }
                    } catch (e: Exception) {
                        Handler(Looper.getMainLooper()).post {
                            try { result.error("SAVE_FAILED", e.message, null) } catch (_: Exception) { /* engine detached */ }
                        }
                    }
                }.start()
            }
    }
}
