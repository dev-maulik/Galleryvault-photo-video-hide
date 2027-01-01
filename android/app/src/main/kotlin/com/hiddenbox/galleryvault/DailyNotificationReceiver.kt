package com.hiddenbox.galleryvault

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat

/**
 * Displays scheduled daily local privacy reminders without any third-party push SDK.
 */
class DailyNotificationReceiver : BroadcastReceiver() {
    companion object {
        const val CHANNEL_ID = "hiddenbox_daily_reminders"
        const val EXTRA_ID = "notification_id"
        const val EXTRA_TITLE = "notification_title"
        const val EXTRA_BODY = "notification_body"
    }

    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(EXTRA_ID, 1001)
        val title = intent.getStringExtra(EXTRA_TITLE) ?: "HiddenBox Vault"
        val body = intent.getStringExtra(EXTRA_BODY)
            ?: "Keep your private photos and videos safely encrypted."

        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                ?: return

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Daily Privacy Reminders",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "Automated daily reminders for your Private Vault"
            }
            manager.createNotificationChannel(channel)
        }

        val launchIntent = context.packageManager
            .getLaunchIntentForPackage(context.packageName)
            ?.apply { flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP }

        val contentIntent = launchIntent?.let {
            PendingIntent.getActivity(
                context,
                id,
                it,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }

        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .apply {
                if (contentIntent != null) setContentIntent(contentIntent)
            }
            .build()

        manager.notify(id, notification)
    }
}
