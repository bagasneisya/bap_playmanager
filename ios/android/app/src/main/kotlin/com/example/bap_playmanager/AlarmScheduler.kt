package com.example.bap_playmanager

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import org.json.JSONObject

/**
 * Menyimpan dan menjadwalkan alarm rental langsung melalui AlarmManager Android.
 *
 * Jadwal disimpan di SharedPreferences agar bisa dipulihkan setelah reboot.
 * Alarm menggunakan setAlarmClock (RTC_WAKEUP exact alarm) supaya tetap
 * dapat dipicu ketika layar mati/Doze, selama izin exact alarm tersedia.
 */
internal object AlarmScheduler {
    const val EXTRA_ALARM_ID = "bap_alarm_id"
    const val EXTRA_ALARM_TITLE = "bap_alarm_title"
    const val EXTRA_ALARM_BODY = "bap_alarm_body"
    const val EXTRA_TRIGGER_AT = "bap_alarm_trigger_at"

    const val ACTION_FIRE_PREFIX =
        "com.example.bap_playmanager.action.FIRE_ALARM."
    const val ACTION_STOP = "com.example.bap_playmanager.action.STOP_ALARM"
    const val ACTION_STOP_ALL =
        "com.example.bap_playmanager.action.STOP_ALL_ALARMS"

    private const val TAG = "BapAlarmScheduler"
    private const val PREFS_NAME = "bap_native_alarm_schedules"
    private const val KEY_PREFIX = "alarm_"

    data class AlarmData(
        val id: Int,
        val title: String,
        val body: String,
        val triggerAtMillis: Long,
    ) {
        fun toJson(): String = JSONObject()
            .put("id", id)
            .put("title", title)
            .put("body", body)
            .put("triggerAtMillis", triggerAtMillis)
            .toString()

        companion object {
            fun fromJson(value: String): AlarmData? {
                return try {
                    val json = JSONObject(value)
                    AlarmData(
                        id = json.getInt("id"),
                        title = json.optString("title", "Waktu sewa habis"),
                        body = json.optString("body", "Periksa penyewaan."),
                        triggerAtMillis = json.getLong("triggerAtMillis"),
                    )
                } catch (error: Exception) {
                    Log.e(TAG, "Data alarm tersimpan tidak valid.", error)
                    null
                }
            }
        }
    }

    fun canScheduleExactAlarms(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        return manager.canScheduleExactAlarms()
    }

    fun schedule(
        context: Context,
        data: AlarmData,
        requireExact: Boolean,
    ) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val exactAllowed = canScheduleExactAlarms(context)

        if (requireExact && !exactAllowed) {
            throw SecurityException(
                "Izin Alarm & pengingat belum aktif. Aktifkan Alarms & reminders."
            )
        }

        // Simpan lebih dahulu supaya alarm dapat dipulihkan setelah reboot.
        save(context, data)

        val pendingIntent = alarmPendingIntent(context, data)

        try {
            if (exactAllowed) {
                // AlarmClockInfo adalah alarm pengguna yang sangat terlihat
                // oleh sistem dan tetap diprioritaskan selama Doze/screen-off.
                // Ini juga memberi pengecualian start foreground service
                // ketika AlarmReceiver dipanggil oleh AlarmManager.
                val showIntent = Intent(context, MainActivity::class.java).apply {
                    action = "com.example.bap_playmanager.action.OPEN_ALARM"
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP
                    putExtra(EXTRA_ALARM_ID, data.id)
                }

                val showPendingIntent = PendingIntent.getActivity(
                    context,
                    data.id xor 0x20000000,
                    showIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )

                val alarmClockInfo = AlarmManager.AlarmClockInfo(
                    data.triggerAtMillis,
                    showPendingIntent,
                )

                manager.setAlarmClock(
                    alarmClockInfo,
                    pendingIntent,
                )
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                // Cadangan setelah reboot jika izin exact alarm dicabut.
                // Mode ini bisa terlambat; aplikasi meminta izin exact untuk
                // jadwal normal agar waktu rental tetap akurat.
                manager.setAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    data.triggerAtMillis,
                    pendingIntent,
                )
            } else {
                manager.set(
                    AlarmManager.RTC_WAKEUP,
                    data.triggerAtMillis,
                    pendingIntent,
                )
            }

            Log.i(
                TAG,
                "Alarm ${data.id} dijadwalkan pada ${data.triggerAtMillis}; exact=$exactAllowed"
            )
        } catch (error: Exception) {
            // Jangan tinggalkan record palsu jika AlarmManager menolak jadwal.
            removeSaved(context, data.id)
            throw error
        }
    }

    fun cancel(context: Context, id: Int) {
        cancelPendingIntentForReceiver(context, id)
        removeSaved(context, id)

        // Receiver eksplisit menghentikan alarm yang mungkin sudah mulai berbunyi.
        val stopIntent = Intent(context, StopAlarmReceiver::class.java).apply {
            action = ACTION_STOP
            putExtra(EXTRA_ALARM_ID, id)
        }
        context.sendBroadcast(stopIntent)

        Log.i(TAG, "Alarm $id dibatalkan.")
    }

    fun cancelAll(context: Context) {
        val ids = getAll(context).map { it.id }
        ids.forEach { id ->
            cancelPendingIntentForReceiver(context, id)
            removeSaved(context, id)
        }

        val stopIntent = Intent(context, StopAlarmReceiver::class.java).apply {
            action = ACTION_STOP_ALL
        }
        context.sendBroadcast(stopIntent)

        Log.i(TAG, "Semua alarm native dibatalkan: ${ids.size}.")
    }

    /**
     * Hapus jadwal future yang tidak lagi berhubungan dengan transaksi aktif.
     * Alarm yang waktunya sudah tiba dipertahankan sampai pengguna menekan
     * Matikan Alarm, supaya suara tidak berhenti hanya karena dashboard reload.
     */
    fun retainScheduledAlarms(context: Context, keepIds: Set<Int>) {
        val now = System.currentTimeMillis()
        getAll(context).forEach { data ->
            val isKept = keepIds.contains(data.id)
            val alreadyDue = data.triggerAtMillis <= now

            if (!isKept && !alreadyDue) {
                cancel(context, data.id)
            }
        }
    }

    fun getAll(context: Context): List<AlarmData> {
        val preferences = context.getSharedPreferences(
            PREFS_NAME,
            Context.MODE_PRIVATE,
        )

        return preferences.all
            .filterKeys { it.startsWith(KEY_PREFIX) }
            .values
            .mapNotNull { value ->
                (value as? String)?.let { AlarmData.fromJson(it) }
            }
    }

    fun getAlarm(context: Context, id: Int): AlarmData? {
        val value = context.getSharedPreferences(
            PREFS_NAME,
            Context.MODE_PRIVATE,
        ).getString(key(id), null) ?: return null

        return AlarmData.fromJson(value)
    }

    fun markTriggered(context: Context, id: Int) {
        // Record sengaja tidak dihapus ketika alarm mulai berbunyi.
        // Dengan demikian, alarm yang belum dimatikan bisa dipulihkan setelah reboot.
        val data = getAlarm(context, id) ?: return
        save(context, data)
    }

    fun removeSaved(context: Context, id: Int) {
        context.getSharedPreferences(
            PREFS_NAME,
            Context.MODE_PRIVATE,
        ).edit().remove(key(id)).apply()
    }

    /**
     * Dipanggil ketika Android selesai boot atau aplikasi diperbarui.
     * Alarm yang waktunya sudah lewat dijadwalkan ulang sebentar lagi agar
     * AlarmReceiver dapat memulai layanan bunyi setelah perangkat siap.
     */
    fun restoreAfterBoot(context: Context) {
        val now = System.currentTimeMillis()
        val alarms = getAll(context)

        alarms.forEach { saved ->
            val targetTime = if (saved.triggerAtMillis <= now) {
                now + 2_000L
            } else {
                saved.triggerAtMillis
            }

            val restored = saved.copy(triggerAtMillis = targetTime)

            try {
                // Setelah reboot, jika izin exact dicabut, jadwal inexact tetap
                // dicoba sebagai cadangan. AlarmReceiver akan mencatat kegagalan
                // service secara eksplisit apabila Android membatasi background start.
                schedule(
                    context = context,
                    data = restored,
                    requireExact = false,
                )
            } catch (error: Exception) {
                Log.e(TAG, "Gagal memulihkan alarm ${saved.id}.", error)
            }
        }

        Log.i(TAG, "Pemulihan alarm selesai: ${alarms.size} jadwal.")
    }

    private fun save(context: Context, data: AlarmData) {
        context.getSharedPreferences(
            PREFS_NAME,
            Context.MODE_PRIVATE,
        ).edit().putString(key(data.id), data.toJson()).apply()
    }

    private fun key(id: Int): String = "$KEY_PREFIX$id"

    fun cancelPendingIntentForReceiver(context: Context, id: Int) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, AlarmReceiver::class.java).apply {
            action = "$ACTION_FIRE_PREFIX$id"
        }

        val pendingIntent = PendingIntent.getBroadcast(
            context,
            id,
            intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        )

        if (pendingIntent != null) {
            manager.cancel(pendingIntent)
            pendingIntent.cancel()
        }
    }

    private fun alarmPendingIntent(
        context: Context,
        data: AlarmData,
    ): PendingIntent {
        val intent = Intent(context, AlarmReceiver::class.java).apply {
            action = "$ACTION_FIRE_PREFIX${data.id}"
            putExtra(EXTRA_ALARM_ID, data.id)
            putExtra(EXTRA_ALARM_TITLE, data.title)
            putExtra(EXTRA_ALARM_BODY, data.body)
            putExtra(EXTRA_TRIGGER_AT, data.triggerAtMillis)
        }

        return PendingIntent.getBroadcast(
            context,
            data.id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
