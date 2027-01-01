package com.hiddenbox.galleryvault

import android.app.AlarmManager
import android.app.KeyguardManager
import android.app.PendingIntent
import android.app.WallpaperManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.util.Calendar
import java.util.concurrent.Executors

/**
 * Main entry activity extending FlutterFragmentActivity for Android BiometricPrompt
 * and exposing native security, wallpaper, and launcher-icon alias controls.
 */
class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val CHANNEL = "com.hiddenbox.galleryvault/native"
        private val ALIASES = listOf(
            "DefaultAlias",
            "CalculatorAlias",
            "NotesAlias",
            "WeatherAlias",
            "CalendarAlias",
            "FilesAlias"
        )
    }

    private val ioExecutor = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setSecureFlag" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        runOnUiThread {
                            if (enabled) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            }
                            result.success(true)
                        }
                    }

                    "setWallpaper" -> {
                        val path = call.argument<String>("filePath")
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_PATH", "File path is required", null)
                            return@setMethodCallHandler
                        }
                        ioExecutor.execute {
                            try {
                                val file = File(path)
                                if (!file.exists()) {
                                    runOnUiThread {
                                        result.error("NOT_FOUND", "Image file does not exist", null)
                                    }
                                    return@execute
                                }
                                val wallpaperManager = WallpaperManager.getInstance(applicationContext)
                                FileInputStream(file).use { stream ->
                                    wallpaperManager.setStream(stream)
                                }
                                runOnUiThread { result.success(true) }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error("WALLPAPER_ERROR", e.message, null)
                                }
                            }
                        }
                    }

                    "setAppIcon" -> {
                        val aliasName = call.argument<String>("aliasName") ?: "DefaultAlias"
                        if (!ALIASES.contains(aliasName)) {
                            result.error("INVALID_ALIAS", "Unknown launcher alias: $aliasName", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val pm = applicationContext.packageManager
                            // Enable the target alias FIRST so the launcher never sees zero active entry points
                            val targetComponent = ComponentName(
                                applicationContext,
                                "$packageName.$aliasName"
                            )
                            pm.setComponentEnabledSetting(
                                targetComponent,
                                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                                PackageManager.DONT_KILL_APP
                            )
                            for (alias in ALIASES) {
                                if (alias == aliasName) continue
                                val componentName = ComponentName(
                                    applicationContext,
                                    "$packageName.$alias"
                                )
                                pm.setComponentEnabledSetting(
                                    componentName,
                                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                                    PackageManager.DONT_KILL_APP
                                )
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("ICON_ERROR", e.message, null)
                        }
                    }

                    "getActiveAppIcon" -> {
                        try {
                            val pm = applicationContext.packageManager
                            var active = "DefaultAlias"
                            for (alias in ALIASES) {
                                val componentName = ComponentName(
                                    applicationContext,
                                    "$packageName.$alias"
                                )
                                val state = pm.getComponentEnabledSetting(componentName)
                                if (state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED) {
                                    active = alias
                                    break
                                }
                            }
                            result.success(active)
                        } catch (e: Exception) {
                            result.success("DefaultAlias")
                        }
                    }

                    "isDeviceSecure" -> {
                        val km = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
                        val secure = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            km?.isDeviceSecure ?: false
                        } else {
                            km?.isKeyguardSecure ?: false
                        }
                        result.success(secure)
                    }

                    "scheduleDailyNotifications" -> {
                        scheduleDailyNotifications()
                        result.success(true)
                    }

                    "cancelDailyNotifications" -> {
                        cancelDailyNotifications()
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun scheduleDailyNotifications() {
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        scheduleDailySlot(
            alarmManager = alarmManager,
            id = 1001,
            hour = 10,
            minute = 0,
            title = "Protect Your Private Moments",
            body = "Keep sensitive photos, videos, and documents locked safely in HiddenBox."
        )
        scheduleDailySlot(
            alarmManager = alarmManager,
            id = 1002,
            hour = 20,
            minute = 0,
            title = "Daily Vault Check",
            body = "Organize your gallery and hide private media with AES-256 encryption."
        )
    }

    private fun scheduleDailySlot(
        alarmManager: AlarmManager,
        id: Int,
        hour: Int,
        minute: Int,
        title: String,
        body: String
    ) {
        val intent = Intent(applicationContext, DailyNotificationReceiver::class.java).apply {
            putExtra(DailyNotificationReceiver.EXTRA_ID, id)
            putExtra(DailyNotificationReceiver.EXTRA_TITLE, title)
            putExtra(DailyNotificationReceiver.EXTRA_BODY, body)
        }
        val pending = PendingIntent.getBroadcast(
            applicationContext,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val cal = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0)
            if (timeInMillis <= System.currentTimeMillis()) {
                add(Calendar.DAY_OF_YEAR, 1)
            }
        }
        alarmManager.setInexactRepeating(
            AlarmManager.RTC_WAKEUP,
            cal.timeInMillis,
            AlarmManager.INTERVAL_DAY,
            pending
        )
    }

    private fun cancelDailyNotifications() {
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        for (id in listOf(1001, 1002)) {
            val intent = Intent(applicationContext, DailyNotificationReceiver::class.java)
            val pending = PendingIntent.getBroadcast(
                applicationContext,
                id,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            alarmManager.cancel(pending)
        }
    }

    override fun onDestroy() {
        ioExecutor.shutdown()
        super.onDestroy()
    }
}
