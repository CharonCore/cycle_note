// android/app/src/main/kotlin/com/yueji/note/MainActivity.kt
//
// 原生侧做两件事：
//   1) com.yueji.note/update —— 把"安装 APK"交给系统
//   2) com.yueji.note/backup —— 用 SAF 让用户自己选位置保存/读取备份 ZIP
//
// 为什么备份走 SAF 而不是直接写 App 目录：
//   getApplicationDocumentsDirectory() 在 Android 上是 App 私有目录，
//   用户在文件管理器里看不到，卸载 App 会被一起删掉 —— 那是"假备份"。
//   SAF（Storage Access Framework）让用户指定位置（下载/网盘/外置 SD），
//   文件归用户所有，卸载 App 不会丢失。
//
// 为什么用 startActivityForResult 而不是 registerForActivityResult：
//   本项目的 FlutterActivity 在当前依赖组合下拿不到
//   androidx.activity 的 Activity Result API（编译报 Unresolved reference）。
//   经典 startActivityForResult 虽然被标记 deprecated，但在所有 Android 版本
//   上都稳定可用，且不引入额外依赖 —— 对两个一次性系统对话框足够。
//
// 为什么不用 file_picker：
//   该项目在 AGP 9 / Gradle 9.1 下 file_picker 11.x 的 Kotlin 源没被编译，
//   registrant 找不到插件类。自己写 Kotlin 比钉死一个版本更可控。

package com.yueji.note

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {

    private val updateChannelName = "com.yueji.note/update"
    private val backupChannelName = "com.yueji.note/backup"

    companion object {
        private const val REQ_SAVE_ZIP = 1001
        private const val REQ_PICK_ZIP = 1002
    }

    // ---- SAF 保存 ----
    private var pendingSaveResult: MethodChannel.Result? = null
    private var pendingSaveBytes: ByteArray? = null

    // ---- SAF 读取 ----
    private var pendingPickResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        registerUpdateChannel(flutterEngine)
        registerBackupChannel(flutterEngine)
    }

    // ---------------- 更新通道 ----------------

    private fun registerUpdateChannel(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, updateChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstall" -> result.success(canInstallPackages())

                    "openInstallSettings" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                startActivity(
                                    Intent(
                                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                        Uri.parse("package:$packageName"),
                                    ),
                                )
                            }
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("settings_failed", e.message, null)
                        }
                    }

                    "install" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("bad_args", "缺少 path", null)
                            return@setMethodCallHandler
                        }
                        try {
                            installApk(File(path))
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("install_failed", e.message, null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    // ---------------- 备份通道 ----------------

    private fun registerBackupChannel(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, backupChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // 弹「保存到...」对话框
                    "saveZip" -> {
                        val fileName = call.argument<String>("fileName")
                        val bytes = call.argument<ByteArray>("bytes")
                        if (fileName.isNullOrBlank() || bytes == null) {
                            result.error("bad_args", "缺少 fileName 或 bytes", null)
                            return@setMethodCallHandler
                        }
                        // 同一时间只允许一个待处理请求
                        if (pendingSaveResult != null) {
                            result.error("busy", "已有保存操作在进行中", null)
                            return@setMethodCallHandler
                        }
                        pendingSaveResult = result
                        pendingSaveBytes = bytes
                        try {
                            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "application/zip"
                                putExtra(Intent.EXTRA_TITLE, fileName)
                            }
                            startActivityForResult(intent, REQ_SAVE_ZIP)
                        } catch (e: Exception) {
                            pendingSaveResult = null
                            pendingSaveBytes = null
                            result.error("launch_failed", e.message, null)
                        }
                    }

                    // 弹「选择文件」对话框
                    "pickZip" -> {
                        if (pendingPickResult != null) {
                            result.error("busy", "已有选择操作在进行中", null)
                            return@setMethodCallHandler
                        }
                        pendingPickResult = result
                        try {
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                // 部分机型对单一 MIME 过滤过严，放宽类型
                                type = "*/*"
                                putExtra(
                                    Intent.EXTRA_MIME_TYPES,
                                    arrayOf("application/zip", "application/octet-stream"),
                                )
                            }
                            startActivityForResult(intent, REQ_PICK_ZIP)
                        } catch (e: Exception) {
                            pendingPickResult = null
                            result.error("launch_failed", e.message, null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("SAF 只需要一次性回调，用经典 API 保持兼容性")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)

        val uri: Uri? = data?.data

        when (requestCode) {
            REQ_SAVE_ZIP -> {
                val result = pendingSaveResult
                val bytes = pendingSaveBytes
                pendingSaveResult = null
                pendingSaveBytes = null
                if (result == null) return

                if (resultCode != Activity.RESULT_OK || uri == null || bytes == null) {
                    result.success(null) // 用户取消
                    return
                }
                try {
                    contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                    result.success(uri.toString())
                } catch (e: Exception) {
                    result.error("write_failed", e.message, null)
                }
            }

            REQ_PICK_ZIP -> {
                val result = pendingPickResult
                pendingPickResult = null
                if (result == null) return

                if (resultCode != Activity.RESULT_OK || uri == null) {
                    result.success(null) // 用户取消
                    return
                }
                try {
                    val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() }
                    if (bytes == null) {
                        result.error("read_failed", "无法读取所选文件", null)
                    } else {
                        result.success(bytes)
                    }
                } catch (e: Exception) {
                    result.error("read_failed", e.message, null)
                }
            }
        }
    }

    private fun canInstallPackages(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            packageManager.canRequestPackageInstalls()
        } else {
            true
        }

    private fun installApk(apk: File) {
        require(apk.exists()) { "APK 不存在：${apk.absolutePath}" }
        val uri: Uri = FileProvider.getUriForFile(
            this,
            "$packageName.fileprovider",
            apk,
        )
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }
}
