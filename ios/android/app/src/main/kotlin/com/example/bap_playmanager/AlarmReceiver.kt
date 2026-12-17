package com.example.bap_playmanager

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import android.util.Log
import android.graphics.drawable.Icon

/**
 * Dipanggil oleh AlarmManager ketika waktu rental habis.
 * Pemutaran utama dilakukan AlarmRingingService.
 *
 * Jika Android menolak start foreground service, fallback tetap menampilkan
 * notifikasi dengan resource alarm.mp3 dan getaran.
 */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent == null) return

        val id = intent.getIntExtra(AlarmScheduler.EXTRA_ALARM_ID, -1)
        if (id < 0) {
            Log.e("BapAlarmReceiver", "ID alarm tidak valid.")
            return
        }

        val title = intent.getStringExtra(AlarmScheduler.EXTRA_ALARM_TITLE)
            ?: "Waktu sewa telah habis!"
        val body = intent.getStringExtra(AlarmScheduler.EXTRA_ALARM_BODY)
            ?: "Silakan periksa penyewaan."

        val triggerAt = intent.getLongExtra(
            AlarmScheduler.EXTRA_TRIGGER_AT,
            System.currentTimeMillis(),
        )

        val data = AlarmScheduler.AlarmData(
            id = id,
            title = title,
            body = body,
            triggerAtMillis = triggerAt,
        )

        AlarmScheduler.markTriggered(context, id)

        // Notifikasi status rental aktif diganti dengan notifikasi alarm akhir.
        val notificationManager = context.getSystemService(
            Context.NOTIFICATION_SERVICE,
        ) as NotificationManager
        notificationManager.cancel(-id - 1)

        try {
            AlarmRingingService.start(context, data)
        } catch (error: Exception) {
            Log.e(
                "BapAlarmReceiver",
                "Android menolak memulai layanan alarm untuk $id.",
                error,
            )
            AlarmFallbackNotifier.show(context, data)
        }
    }
}

internal object AlarmFallbackNotifier {
    // Channel v2 sengaja baru. Android tidak mengubah suara channel lama
    // setelah channel dibuat, jadi channel lama yang mungkin Silent tidak dipakai.
    private const val CHANNEL_ID = "bap_alarm_fallback_mp3_v2"
    private const val CHANNEL_NAME = "Alarm Penyewaan BAP (Cadangan)"

    // Pisahkan ID notifikasi fallback dari notifikasi foreground service.
    // Saat Matikan Alarm ditekan, keduanya dibatalkan.
    fun notificationId(alarmId: Int): Int = alarmId xor 0x10000000

    fun cancel(context: Context, alarmId: Int) {
        val manager = context.getSystemService(
            Context.NOTIFICATION_SERVICE,
        ) as NotificationManager
        manager.cancel(notificationId(alarmId))
    }

    fun show(context: Context, data: AlarmScheduler.AlarmData) {
        val manager = context.getSystemService(
            Context.NOTIFICATION_SERVICE,
        ) as NotificationManager

        val soundUri = Uri.parse(
            "android.resource://${context.packageName}/${R.raw.alarm}",
        )

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val attributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()

            val channel = NotificationChannel(
                CHANNEL_ID,
                CHANNEL_NAME,
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "Cadangan suara dan getaran alarm BAP."
                setSound(soundUri, attributes)
                enableVibration(true)
                vibrationPattern = longArrayOf(
                    0L, 850L, 350L, 850L, 350L, 1200L,
                )
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setShowBadge(false)
            }

            manager.createNotificationChannel(channel)
        }

        val stopIntent = Intent(context, StopAlarmReceiver::class.java).apply {
            action = AlarmScheduler.ACTION_STOP
            putExtra(AlarmScheduler.EXTRA_ALARM_ID, data.id)
            putExtra(
                StopAlarmReceiver.EXTRA_FALLBACK_NOTIFICATION_ID,
                notificationId(data.id),
            )
        }

        val stopPendingIntent = PendingIntent.getBroadcast(
            context,
            data.id xor 0x40000000,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val openIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
        }

        val openPendingIntent = PendingIntent.getActivity(
            context,
            data.id xor 0x20000000,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val action = Notification.Action.Builder(
            Icon.createWithResource(context, R.drawable.ic_stat_bap_alarm),
            "Matikan Alarm",
            stopPendingIntent,
        ).build()

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            Notification.Builder(context)
                .setSound(soundUri)
                .setVibrate(longArrayOf(0L, 850L, 350L, 850L, 350L, 1200L))
        }

        val notification = builder
            .setSmallIcon(R.drawable.ic_stat_bap_alarm)
            .setContentTitle(data.title)
            .setContentText(data.body)
            .setStyle(Notification.BigTextStyle().bigText(data.body))
            .setCategory(Notification.CATEGORY_ALARM)
            .setPriority(Notification.PRIORITY_MAX)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setWhen(data.triggerAtMillis)
            .setShowWhen(true)
            .setOngoing(true)
            .setAutoCancel(false)
            .setContentIntent(openPendingIntent)
            .setFullScreenIntent(openPendingIntent, true)
            .addAction(action)
            .build()
            .apply {
                flags = flags or
                    Notification.FLAG_INSISTENT or
                    Notification.FLAG_ONGOING_EVENT
            }

        manager.notify(notificationId(data.id), notification)
    }
}
