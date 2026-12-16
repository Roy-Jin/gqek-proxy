package io.github.royjin.gqekproxy

import android.app.DownloadManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.util.Log
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val channelName = "gqek/update"
    private val appChannelName = "gqek/app"
    private var downloadId: Long = -1

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, appChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "moveToBackground" -> {
                        moveTaskToBack(true)
                        result.success(null)
                    }
                    "shareText" -> {
                        val text = call.argument<String>("text").orEmpty()
                        if (text.isBlank()) {
                            result.error("bad_args", "text is required", null)
                        } else {
                            try {
                                val title = call.argument<String>("title") ?: "分享本软件"
                                shareText(text, title)
                                result.success(null)
                            } catch (error: Exception) {
                                Log.e("Share", "shareText failed", error)
                                result.error(
                                    "share_failed",
                                    error.message ?: "share failed",
                                    null,
                                )
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "supportedAbis" -> result.success(Build.SUPPORTED_ABIS.toList())
                    "startDownload" -> {
                        val url = call.argument<String>("url")
                        val fileName = call.argument<String>("fileName")
                        val version = call.argument<String>("version").orEmpty()
                        if (url.isNullOrBlank() || fileName.isNullOrBlank()) {
                            result.error("bad_args", "url and fileName are required", null)
                        } else {
                            try {
                                result.success(startDownload(url, fileName, version))
                            } catch (error: Exception) {
                                Log.e("UpdateDownload", "startDownload failed", error)
                                result.error(
                                    "download_failed",
                                    "${error.javaClass.simpleName}: ${error.message}",
                                    null,
                                )
                            }
                        }
                    }
                    "downloadProgress" -> result.success(downloadProgress())
                    "requestNotificationPermission" -> {
                        requestNotificationPermission()
                        result.success(null)
                    }
                    "cancelDownload" -> {
                        cancelDownload()
                        result.success(null)
                    }
                    "clearDownloads" -> {
                        // Count before cancelling: removing the task may delete
                        // the file it owns, so the count must come from disk.
                        val removed = countApks()
                        cancelDownload()
                        deleteApks()
                        result.success(removed)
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

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleInstallIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleInstallIntent(intent)
    }

    /// Install directly when the user taps the "update ready" notification.
    private fun handleInstallIntent(intent: Intent?) {
        val fileName = intent?.getStringExtra(UpdatePrefs.EXTRA_INSTALL_FILE) ?: return
        intent.removeExtra(UpdatePrefs.EXTRA_INSTALL_FILE)
        if (fileName.isBlank()) return
        if (installDownloaded(fileName) == "permission_required") {
            android.widget.Toast.makeText(
                this,
                "请允许安装未知应用后，在应用内点击安装",
                android.widget.Toast.LENGTH_LONG,
            ).show()
        }
    }

    private fun shareText(text: String, title: String) {
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, text)
        }
        startActivity(Intent.createChooser(send, title))
    }

    private fun prefs() =
        getSharedPreferences(UpdatePrefs.NAME, Context.MODE_PRIVATE)

    private fun updateDir(): File {
        val dir = File(getExternalFilesDir(null), "update")
        if (!dir.exists()) dir.mkdirs()
        return dir
    }

    /// Number of APK files waiting in the update directory.
    private fun countApks(): Int =
        updateDir().listFiles { file ->
            file.isFile && file.name.endsWith(".apk", ignoreCase = true)
        }?.size ?: 0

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

    /// Drops the stored download id/version/file name.
    private fun clearTracked() {
        downloadId = -1
        prefs().edit()
            .remove(UpdatePrefs.KEY_ID)
            .remove(UpdatePrefs.KEY_VERSION)
            .remove(UpdatePrefs.KEY_FILE)
            .apply()
    }

    /// Re-attaches to a download from an earlier session. A finished APK is
    /// kept so the app can still offer to install it; a failed one is removed.
    private fun cleanupStaleDownloads() {
        val storedId = prefs().getLong(UpdatePrefs.KEY_ID, -1L)
        if (storedId < 0) {
            deleteApks()
            return
        }
        downloadId = storedId
        when (downloadStatus(storedId)) {
            DownloadManager.STATUS_PENDING,
            DownloadManager.STATUS_RUNNING,
            DownloadManager.STATUS_PAUSED -> Unit
            DownloadManager.STATUS_SUCCESSFUL -> {
                val fileName = prefs().getString(UpdatePrefs.KEY_FILE, "").orEmpty()
                if (!isCompleteApk(File(updateDir(), fileName))) {
                    clearTracked()
                }
            }
            else -> {
                // Hidden downloads drop their database row once they finish,
                // so a valid APK on disk still counts as a finished download.
                val fileName = prefs().getString(UpdatePrefs.KEY_FILE, "").orEmpty()
                if (isCompleteApk(File(updateDir(), fileName))) return
                clearTracked()
                deleteApks()
            }
        }
    }

    private fun downloadStatus(id: Long): Int {
        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        val cursor = manager.query(DownloadManager.Query().setFilterById(id))
            ?: return -1
        cursor.use {
            if (!it.moveToFirst()) return -1
            val statusIndex = it.getColumnIndex(DownloadManager.COLUMN_STATUS)
            if (statusIndex < 0) return -1
            return it.getInt(statusIndex)
        }
    }

    private fun startDownload(url: String, fileName: String, version: String): Long {
        cancelDownload()
        deleteApks()

        val request = DownloadManager.Request(Uri.parse(url))
            .setTitle("赣青二课代理平台")
            .setDescription(fileName)
            .setMimeType("application/vnd.android.package-archive")
            // Nothing in the shade while downloading; the completion notice is
            // posted by UpdateDownloadReceiver instead.
            .setNotificationVisibility(DownloadManager.Request.VISIBILITY_HIDDEN)
            .setDestinationInExternalFilesDir(this, null, "update/$fileName")
            .setAllowedOverMetered(true)
            .setAllowedOverRoaming(false)

        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        downloadId = manager.enqueue(request)
        prefs().edit()
            .putLong(UpdatePrefs.KEY_ID, downloadId)
            .putString(UpdatePrefs.KEY_VERSION, version)
            .putString(UpdatePrefs.KEY_FILE, fileName)
            .apply()
        return downloadId
    }

    private fun currentDownloadId(): Long {
        if (downloadId >= 0) return downloadId
        val storedId = prefs().getLong(UpdatePrefs.KEY_ID, -1L)
        if (storedId >= 0) downloadId = storedId
        return downloadId
    }

    private fun downloadProgress(): Map<String, Any?> {
        val id = currentDownloadId()
        if (id < 0) return idleProgress()
        val fileName = prefs().getString(UpdatePrefs.KEY_FILE, "").orEmpty()
        val version = prefs().getString(UpdatePrefs.KEY_VERSION, "").orEmpty()
        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        return try {
            manager.query(DownloadManager.Query().setFilterById(id)).use { cursor ->
                if (cursor == null || !cursor.moveToFirst()) {
                    // Hidden downloads are removed from the database once they
                    // finish, so the finished file is the success signal.
                    completedFromFile(fileName, version)
                } else {
                    val statusIndex = cursor.getColumnIndex(DownloadManager.COLUMN_STATUS)
                    val downloadedIndex =
                        cursor.getColumnIndex(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR)
                    val totalIndex =
                        cursor.getColumnIndex(DownloadManager.COLUMN_TOTAL_SIZE_BYTES)
                    if (statusIndex < 0) {
                        idleProgress()
                    } else {
                        mapOf(
                            "status" to cursor.getInt(statusIndex),
                            "downloaded" to
                                if (downloadedIndex >= 0) cursor.getLong(downloadedIndex) else 0L,
                            "total" to
                                if (totalIndex >= 0) cursor.getLong(totalIndex) else 0L,
                            "fileName" to fileName,
                            "version" to version,
                        )
                    }
                }
            }
        } catch (error: Exception) {
            Log.e("UpdateDownload", "downloadProgress failed", error)
            idleProgress()
        }
    }

    /// Treats an existing target APK as a finished download.
    private fun completedFromFile(
        fileName: String,
        version: String,
    ): Map<String, Any?> {
        if (fileName.isEmpty()) return idleProgress()
        val file = File(updateDir(), fileName)
        if (!isCompleteApk(file)) return idleProgress()
        val size = file.length()
        return mapOf(
            "status" to DownloadManager.STATUS_SUCCESSFUL,
            "downloaded" to size,
            "total" to size,
            "fileName" to fileName,
            "version" to version,
        )
    }

    private fun idleProgress(): Map<String, Any?> =
        mapOf("status" to -1, "downloaded" to 0L, "total" to 0L, "fileName" to "", "version" to "")

    private fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) !=
            android.content.pm.PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(
                arrayOf(android.Manifest.permission.POST_NOTIFICATIONS),
                7301,
            )
        }
    }

    private fun cancelDownload() {
        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        val ids = mutableListOf<Long>()
        if (downloadId >= 0) ids.add(downloadId)
        val storedId = prefs().getLong(UpdatePrefs.KEY_ID, -1L)
        if (storedId >= 0 && storedId != downloadId) ids.add(storedId)
        if (ids.isNotEmpty()) manager.remove(*ids.toLongArray())
        clearTracked()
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
