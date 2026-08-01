package gg.ignitevr.spark_mini

import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity: FlutterActivity() {
    private val CHANNEL = "gg.ignitevr.spark_mini/installer"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "installApk") {
                val filePath = call.argument<String>("filePath")
                if (filePath != null) {
                    val file = File(filePath)
                    if (file.exists()) {
                        try {
                            val uri = FileProvider.getUriForFile(
                                this,
                                "${applicationContext.packageName}.provider",
                                file
                            )
                            val intent = Intent(Intent.ACTION_INSTALL_PACKAGE)
                            intent.setData(uri)
                            intent.flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK
                            intent.putExtra(Intent.EXTRA_NOT_UNKNOWN_SOURCE, true)
                            intent.putExtra(Intent.EXTRA_RETURN_RESULT, true)
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("ERROR", "Could not launch installer: ${e.message}", null)
                        }
                    } else {
                        result.error("NOT_FOUND", "APK file not found at $filePath", null)
                    }
                } else {
                    result.error("INVALID_ARG", "FilePath was null", null)
                }
            } else {
                result.notImplemented()
            }
        }
    }
}
