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
    private val prefsName = "gqek_update"
    private val downloadIdKey = "download_id"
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
                    "clearDownloads" -> {
                        cancelDownload()
                        result.success(deleteApks())
                    }
                    "installDownloaded" -> {
                        val fileName = call.argument<String>("fileName").orEmpty()
                        result.success(installDownloaded(fileName))
                    }
                    else -> result.notImplemented()
                }
            }
        cleanupStaleDownloads()
    }

    private fun prefs() = getSharedPreferences(prefsName, Context.MODE_PRIVATE)

    private fun updateDir(): File {
        val dir = File(getExternalFilesDir(null), "update")
        if (!dir.exists()) dir.mkdirs()
        return dir
    }

    /// The update directory should only ever hold the current download.
    private fun deleteApks(): Int {
        val files = updateDir().listFiles { file ->
            file.isFile && file.name.endsWith(".apk", ignoreCase = true)
        } ?: return 0
        var deleted = 0
        for (file in files) {
            if (file.delete()) deleted++
        }
        return deleted
    }

    /// Removes leftovers from an earlier update; a running download is kept.
    private fun cleanupStaleDownloads() {
        val storedId = prefs().getLong(downloadIdKey, -1L)
        if (storedId >= 0) {
            if (isDownloadActive(storedId)) {
                downloadId = storedId
                return
            }
            prefs().edit().remove(downloadIdKey).apply()
        }
        deleteApks()
    }

    private fun isDownloadActive(id: Long): Boolean {
        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        val cursor = manager.query(DownloadManager.Query().setFilterById(id))
            ?: return false
        cursor.use {
            if (!it.moveToFirst()) return false
            val statusIndex = it.getColumnIndex(DownloadManager.COLUMN_STATUS)
            if (statusIndex < 0) return false
            return when (it.getInt(statusIndex)) {
                DownloadManager.STATUS_PENDING,
                DownloadManager.STATUS_RUNNING,
                DownloadManager.STATUS_PAUSED -> true
                else -> false
            }
        }
    }

    private fun startDownload(url: String, fileName: String): Long {
        cancelDownload()
        deleteApks()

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
        prefs().edit().putLong(downloadIdKey, downloadId).apply()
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
        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        val ids = mutableListOf<Long>()
        if (downloadId >= 0) ids.add(downloadId)
        val storedId = prefs().getLong(downloadIdKey, -1L)
        if (storedId >= 0 && storedId != downloadId) ids.add(storedId)
        if (ids.isNotEmpty()) manager.remove(*ids.toLongArray())
        downloadId = -1
        prefs().edit().remove(downloadIdKey).apply()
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
