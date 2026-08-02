package gg.ignitevr.spark_mini

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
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
            } else if (call.method == "launchReplayViewer") {
                val filePath = call.argument<String>("filePath")
                val pkg = "com.EchoVRCommunity.ReplayViewer"
                try {
                    val intent = packageManager.getLaunchIntentForPackage(pkg) ?: Intent(Intent.ACTION_VIEW)
                    intent.setPackage(pkg)
                    if (filePath != null) {
                        val file = File(filePath)
                        if (file.exists()) {
                            val uri = FileProvider.getUriForFile(
                                this,
                                "${applicationContext.packageName}.provider",
                                file
                            )
                            intent.setDataAndType(uri, "*/*")
                            intent.putExtra("filePath", filePath)
                            intent.putExtra("_vr_cl_args", filePath)
                            intent.addFlags(
                                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_ACTIVITY_NEW_TASK or
                                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                                Intent.FLAG_ACTIVITY_CLEAR_TASK
                            )
                        }
                    }
                    startActivity(intent)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("ERROR", "Could not launch VR Replay Viewer: ${e.message}", null)
                }
            } else if (call.method == "isReplayViewerInstalled") {
                val pkg = "com.EchoVRCommunity.ReplayViewer"
                try {
                    packageManager.getPackageInfo(pkg, 0)
                    result.success(true)
                } catch (e: Exception) {
                    result.success(false)
                }
            } else if (call.method == "hasStoragePermission") {
                var hasPerm = false
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    hasPerm = Environment.isExternalStorageManager() ||
                            (ContextCompat.checkSelfPermission(this, Manifest.permission.WRITE_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED &&
                             ContextCompat.checkSelfPermission(this, Manifest.permission.READ_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED)
                } else {
                    hasPerm = (ContextCompat.checkSelfPermission(this, Manifest.permission.WRITE_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED &&
                               ContextCompat.checkSelfPermission(this, Manifest.permission.READ_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED)
                }
                result.success(hasPerm)
            } else if (call.method == "requestStoragePermission") {
                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && !Environment.isExternalStorageManager()) {
                        try {
                            val intent = Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION)
                            intent.setData(Uri.parse("package:$packageName"))
                            startActivity(intent)
                        } catch (e: Exception) {
                            try {
                                val intent = Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION)
                                startActivity(intent)
                            } catch (e2: Exception) {
                                ActivityCompat.requestPermissions(
                                    this,
                                    arrayOf(
                                        Manifest.permission.WRITE_EXTERNAL_STORAGE,
                                        Manifest.permission.READ_EXTERNAL_STORAGE
                                    ),
                                    1001
                                )
                            }
                        }
                    } else {
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(
                                Manifest.permission.WRITE_EXTERNAL_STORAGE,
                                Manifest.permission.READ_EXTERNAL_STORAGE
                            ),
                            1001
                        )
                    }
                    result.success(true)
                } catch (e: Exception) {
                    result.error("ERROR", "Could not request storage permission: ${e.message}", null)
                }
            } else if (call.method == "hasReplayViewerStoragePermission") {
                val pkg = "com.EchoVRCommunity.ReplayViewer"
                try {
                    val readPerm = packageManager.checkPermission(Manifest.permission.READ_EXTERNAL_STORAGE, pkg) == PackageManager.PERMISSION_GRANTED
                    val writePerm = packageManager.checkPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE, pkg) == PackageManager.PERMISSION_GRANTED
                    var hasPerm = readPerm && writePerm
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                        try {
                            val appOps = getSystemService(APP_OPS_SERVICE) as android.app.AppOpsManager
                            val uid = packageManager.getPackageInfo(pkg, 0).applicationInfo.uid
                            val mode = appOps.unsafeCheckOpNoThrow(
                                "android:manage_external_storage",
                                uid,
                                pkg
                            )
                            if (mode == android.app.AppOpsManager.MODE_ALLOWED) {
                                hasPerm = true
                            }
                        } catch (e: Exception) {
                            // ignore
                        }
                    }
                    result.success(hasPerm)
                } catch (e: Exception) {
                    result.success(false)
                }
            } else if (call.method == "requestReplayViewerStoragePermission") {
                val pkg = "com.EchoVRCommunity.ReplayViewer"
                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                        try {
                            val intent = Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION)
                            intent.setData(Uri.parse("package:$pkg"))
                            startActivity(intent)
                        } catch (e: Exception) {
                            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                            intent.setData(Uri.parse("package:$pkg"))
                            startActivity(intent)
                        }
                    } else {
                        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                        intent.setData(Uri.parse("package:$pkg"))
                        startActivity(intent)
                    }
                    result.success(true)
                } catch (e: Exception) {
                    result.error("ERROR", "Could not open settings for $pkg: ${e.message}", null)
                }
            } else {
                result.notImplemented()
            }
        }
    }
}
