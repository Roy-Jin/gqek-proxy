package io.github.royjin.gqekproxy

import android.app.DownloadManager
import android.content.Context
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
    private val channelName = "gqek/update"
    private var downloadId: Long = -1

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "supportedAbis" -> result.success(Build.SUPPORTED_ABIS.toList())
                    "startDownload" -> {
                        val url = call.argument<String>("url")
                        val fileName = call.argument<String>("fileName")
                        if (url.isNullOrBlank() || fileName.isNullOrBlank()) {
                            result.error("bad_args", "url and fileName are required", null)
                        } else {
                            try {
                                result.success(startDownload(url, fileName))
                            } catch (error: Exception) {
                                result.error("download_failed", error.message, null)
                            }
                        }
                    }
                    "downloadProgress" -> result.success(downloadProgress())
                    "cancelDownload" -> {
                        cancelDownload()
                        result.success(null)
                    }
                    "installDownloaded" -> {
                        val fileName = call.argument<String>("fileName").orEmpty()
                        result.success(installDownloaded(fileName))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun updateDir(): File {
        val dir = File(getExternalFilesDir(null), "update")
        if (!dir.exists()) dir.mkdirs()
        return dir
    }

    private fun startDownload(url: String, fileName: String): Long {
        cancelDownload()
        val target = File(updateDir(), fileName)
        if (target.exists()) target.delete()

        val request = DownloadManager.Request(Uri.parse(url))
            .setTitle("赣青二课代理平台")
            .setDescription(fileName)
            .setMimeType("application/vnd.android.package-archive")
            .setNotificationVisibility(
                DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED
            )
            .setDestinationInExternalFilesDir(this, null, "update/$fileName")
            .setAllowedOverMetered(true)
            .setAllowedOverRoaming(false)

        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        downloadId = manager.enqueue(request)
        return downloadId
    }

    private fun downloadProgress(): Map<String, Any?> {
        if (downloadId < 0) return idleProgress()
        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        manager.query(DownloadManager.Query().setFilterById(downloadId)).use { cursor ->
            if (cursor == null || !cursor.moveToFirst()) return idleProgress()
            val statusIndex = cursor.getColumnIndex(DownloadManager.COLUMN_STATUS)
            val downloadedIndex =
                cursor.getColumnIndex(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR)
            val totalIndex = cursor.getColumnIndex(DownloadManager.COLUMN_TOTAL_SIZE_BYTES)
            if (statusIndex < 0) return idleProgress()
            return mapOf(
                "status" to cursor.getInt(statusIndex),
                "downloaded" to if (downloadedIndex >= 0) cursor.getLong(downloadedIndex) else 0L,
                "total" to if (totalIndex >= 0) cursor.getLong(totalIndex) else 0L,
            )
        }
    }

    private fun idleProgress(): Map<String, Any?> =
        mapOf("status" to -1, "downloaded" to 0L, "total" to 0L)

    private fun cancelDownload() {
        if (downloadId < 0) return
        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        manager.remove(downloadId)
        downloadId = -1
    }

    private fun installDownloaded(fileName: String): String? {
        if (fileName.isBlank()) return "missing_file"
        val file = File(updateDir(), fileName)
        if (!file.exists()) return "file_not_found"

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName")
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            return "permission_required"
        }

        return try {
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            null
        } catch (error: Exception) {
            error.message ?: "install_failed"
        }
    }
}
