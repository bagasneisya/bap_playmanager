package com.example.bap_playmanager

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/**
 * Memulihkan AlarmManager setelah perangkat selesai boot atau APK diperbarui.
 *
 * Android membatalkan alarm AlarmManager ketika perangkat dimatikan/reboot.
 * Data jadwal BAP disimpan di SharedPreferences agar bisa dipasang kembali.
 */
class AlarmBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return

        when (action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            AlarmReceiverActions.ACTION_QUICKBOOT_POWERON,
            AlarmReceiverActions.ACTION_HTC_QUICKBOOT_POWERON,
            "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED" -> {
                try {
                    AlarmScheduler.restoreAfterBoot(context)
                } catch (error: Exception) {
                    Log.e(
                        "BapAlarmBootReceiver",
                        "Gagal memulihkan jadwal alarm.",
                        error,
                    )
                }
            }
        }
    }
}

internal object AlarmReceiverActions {
    const val ACTION_QUICKBOOT_POWERON = "android.intent.action.QUICKBOOT_POWERON"
    const val ACTION_HTC_QUICKBOOT_POWERON =
        "com.htc.intent.action.QUICKBOOT_POWERON"
}
