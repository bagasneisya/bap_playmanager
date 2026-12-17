package com.example.bap_playmanager

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/**
 * Menangani tombol "Matikan Alarm" dari notifikasi native atau fallback.
 */
class StopAlarmReceiver : BroadcastReceiver() {
    companion object {
        const val EXTRA_FALLBACK_NOTIFICATION_ID = "bap_fallback_notification_id"
    }

    override fun onReceive(context: Context, intent: Intent?) {
        if (intent == null) return

        when (intent.action) {
            AlarmScheduler.ACTION_STOP -> {
                val id = intent.getIntExtra(
                    AlarmScheduler.EXTRA_ALARM_ID,
                    -1,
                )
                if (id < 0) return

                AlarmScheduler.cancelPendingIntentForReceiver(context, id)
                AlarmScheduler.removeSaved(context, id)

                val notificationManager =
                    context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                notificationManager.cancel(id)
                val fallbackId = intent.getIntExtra(
                    EXTRA_FALLBACK_NOTIFICATION_ID,
                    AlarmFallbackNotifier.notificationId(id),
                )
                notificationManager.cancel(fallbackId)

                AlarmRingingService.requestStop(context, id)

                // Tandai bahwa alarm dihentikan dari notifikasi. Saat aplikasi
                // kembali aktif, Flutter menutup dialog "Rental Telah Selesai"
                // yang terkait dengan ID ini.
                context.getSharedPreferences(
                    "bap_alarm_actions",
                    Context.MODE_PRIVATE,
                ).edit().putBoolean("stopped_$id", true).apply()

                Log.i("BapStopAlarmReceiver", "Alarm $id dimatikan pengguna.")
            }

            AlarmScheduler.ACTION_STOP_ALL -> {
                val notificationManager =
                    context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                notificationManager.cancelAll()
                AlarmRingingService.requestStopAll(context)
                Log.i("BapStopAlarmReceiver", "Semua alarm dihentikan.")
            }
        }
    }
}
