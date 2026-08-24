package com.evanemran.pocket_llm

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.pm.PackageManager
import android.os.Build
import android.os.StatFs
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private companion object {
        const val CHANNEL = "pocket_llm/device"
        const val DOWNLOAD_CHANNEL_ID = "model_downloads"
        const val DOWNLOAD_NOTIFICATION_ID = 1001
        const val NOTIFICATION_PERMISSION_REQUEST = 1001
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ensureDownloadChannel()

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "freeSpaceBytes" -> result.success(freeSpaceBytes())
                    "totalMemoryBytes" -> result.success(totalMemoryBytes())
                    "requestNotifications" -> {
                        requestNotificationPermission()
                        result.success(true)
                    }
                    "showDownloadProgress" -> {
                        val name = call.argument<String>("name") ?: "model"
                        val percent = call.argument<Int>("percent") ?: 0
                        showDownloadProgress(name, percent)
                        result.success(true)
                    }
                    "finishDownload" -> {
                        val name = call.argument<String>("name") ?: "model"
                        val success = call.argument<Boolean>("success") ?: false
                        finishDownload(name, success)
                        result.success(true)
                    }
                    "cancelDownloadNotification" -> {
                        NotificationManagerCompat.from(this)
                            .cancel(DOWNLOAD_NOTIFICATION_ID)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun ensureDownloadChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(DOWNLOAD_CHANNEL_ID) != null) return
        manager.createNotificationChannel(
            NotificationChannel(
                DOWNLOAD_CHANNEL_ID,
                "Model downloads",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Progress while a language model is downloading"
                setShowBadge(false)
            },
        )
    }

    private fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        if (ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            NOTIFICATION_PERMISSION_REQUEST,
        )
    }

    private fun canNotify(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun showDownloadProgress(name: String, percent: Int) {
        if (!canNotify()) return
        val clamped = percent.coerceIn(0, 100)
        val indeterminate = clamped <= 0
        notify(
            NotificationCompat.Builder(this, DOWNLOAD_CHANNEL_ID)
                .setSmallIcon(android.R.drawable.stat_sys_download)
                .setContentTitle("Downloading $name")
                .setContentText("$clamped%")
                .setProgress(100, clamped, indeterminate)
                .setOnlyAlertOnce(true)
                .setOngoing(true)
                .setSilent(true)
                .setContentIntent(openAppIntent())
                .setCategory(NotificationCompat.CATEGORY_PROGRESS),
        )
    }

    private fun finishDownload(name: String, success: Boolean) {
        if (!canNotify()) return
        val builder = NotificationCompat.Builder(this, DOWNLOAD_CHANNEL_ID)
            .setSmallIcon(
                if (success) android.R.drawable.stat_sys_download_done
                else android.R.drawable.stat_notify_error,
            )
            .setContentTitle(if (success) "$name downloaded" else "Download failed")
            .setContentText(
                if (success) "The model is ready to use"
                else "Could not download $name",
            )
            .setProgress(0, 0, false)
            .setOngoing(false)
            .setAutoCancel(true)
            .setContentIntent(openAppIntent())
        notify(builder)
    }

    private fun notify(builder: NotificationCompat.Builder) {
        try {
            NotificationManagerCompat.from(this)
                .notify(DOWNLOAD_NOTIFICATION_ID, builder.build())
        } catch (_: SecurityException) {
            // Permission was withdrawn between the check and the post.
        }
    }

    private fun openAppIntent(): PendingIntent {
        val launch = packageManager.getLaunchIntentForPackage(packageName)
        return PendingIntent.getActivity(
            this,
            0,
            launch,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    /** Bytes available to this app on the volume holding its private files. */
    private fun freeSpaceBytes(): Long =
        try {
            val stat = StatFs(filesDir.absolutePath)
            stat.availableBlocksLong * stat.blockSizeLong
        } catch (e: Throwable) {
            -1L
        }

    /** Total physical RAM, used to warn before loading a model that won't fit. */
    private fun totalMemoryBytes(): Long =
        try {
            val info = android.app.ActivityManager.MemoryInfo()
            val am = getSystemService(ACTIVITY_SERVICE) as android.app.ActivityManager
            am.getMemoryInfo(info)
            info.totalMem
        } catch (e: Throwable) {
            -1L
        }
}
