package io.github.royjin.gqekproxy

import android.Manifest
import android.app.DownloadManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import java.io.File
import java.util.zip.ZipFile

/// Keys shared between the activity, the download receiver and the Flutter side.
object UpdatePrefs {
    const val NAME = "gqek_update"
    const val KEY_ID = "download_id"
    const val KEY_VERSION = "download_version"
    const val KEY_FILE = "download_file"
    const val EXTRA_INSTALL_FILE = "gqek_install_file"
}

/// An APK is a ZIP; a truncated or preallocated file fails to open.
fun isCompleteApk(file: File): Boolean {
    if (!file.isFile || file.length() <= 0L) return false
    return try {
        ZipFile(file).use { archive -> archive.size() > 0 }
    } catch (_: Exception) {
        false
    }
}

/// Posts the "update ready" notification once the silent download finishes, so
/// the progress itself never shows up in the notification shade.
class UpdateDownloadReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != DownloadManager.ACTION_DOWNLOAD_COMPLETE) return
        val id = intent.getLongExtra(DownloadManager.EXTRA_DOWNLOAD_ID, -1L)
        if (id < 0) return
        val prefs = context.getSharedPreferences(UpdatePrefs.NAME, Context.MODE_PRIVATE)
        if (prefs.getLong(UpdatePrefs.KEY_ID, -1L) != id) return
        val fileName = prefs.getString(UpdatePrefs.KEY_FILE, "").orEmpty()
        if (fileName.isEmpty()) return
        if (!isFinished(context, id, fileName)) return
        notifyReady(context, fileName)
    }

    /// Hidden downloads drop their database row once they finish, so a valid
    /// APK on disk counts as success as well.
    private fun isFinished(context: Context, id: Long, fileName: String): Boolean {
        val manager = context.getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        val status = try {
            manager.query(DownloadManager.Query().setFilterById(id))?.use { cursor ->
                if (cursor.moveToFirst()) {
                    cursor.getInt(cursor.getColumnIndex(DownloadManager.COLUMN_STATUS))
                } else {
                    -1
                }
            } ?: -1
        } catch (_: Exception) {
            -1
        }
        if (status >= 0) return status == DownloadManager.STATUS_SUCCESSFUL
        val dir = context.getExternalFilesDir(null) ?: return false
        return isCompleteApk(File(File(dir, "update"), fileName))
    }

    private fun notifyReady(context: Context, fileName: String) {
        if (!canNotify(context)) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            manager.getNotificationChannel(CHANNEL_ID) == null
        ) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    "应用更新",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ),
            )
        }

        val intent = Intent(context, MainActivity::class.java).apply {
            putExtra(UpdatePrefs.EXTRA_INSTALL_FILE, fileName)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_IMMUTABLE
            } else {
                0
            }
        val pending = PendingIntent.getActivity(context, 0, intent, pendingFlags)

        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.stat_sys_download_done)
            .setContentTitle("新版本已准备好")
            .setContentText("点击立即安装更新")
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setAutoCancel(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(pending)
            .build()

        try {
            NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
            // Notifications were revoked between the check and the post.
        }
    }

    private fun canNotify(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
    }

    private companion object {
        const val CHANNEL_ID = "gqek_update_ready"
        const val NOTIFICATION_ID = 20250
    }
}
