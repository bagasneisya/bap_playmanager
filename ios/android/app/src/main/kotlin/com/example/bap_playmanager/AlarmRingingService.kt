package com.example.bap_playmanager

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log

/**
 * Foreground service yang benar-benar memutar alarm.mp3 dan getaran.
 *
 * Service ini dimulai oleh AlarmReceiver setelah AlarmManager memicu jadwal.
 * Karena service berjalan sebagai foreground mediaPlayback service, suara
 * tetap dapat diputar ketika Activity Flutter ditutup atau layar terkunci.
 */
class AlarmRingingService : Service() {

    companion object {
        private const val TAG = "BapAlarmRingingService"
        private const val CHANNEL_ID = "bap_alarm_foreground_service_v2"
        private const val CHANNEL_NAME = "Status Layanan Alarm BAP"
        private const val CHANNEL_DESCRIPTION =
            "Notifikasi status layanan; suara alarm diputar oleh layanan alarm BAP."

        const val ACTION_START =
            "com.example.bap_playmanager.action.START_RINGING"
        const val ACTION_STOP =
            "com.example.bap_playmanager.action.STOP_RINGING"
        const val ACTION_STOP_ALL =
            "com.example.bap_playmanager.action.STOP_ALL_RINGING"

        private const val EXTRA_ID = "bap_ring_id"
        private const val EXTRA_TITLE = "bap_ring_title"
        private const val EXTRA_BODY = "bap_ring_body"

        private val vibrationPattern = longArrayOf(
            0L,
            850L,
            350L,
            850L,
            350L,
            1200L,
        )

        internal fun start(context: Context, data: AlarmScheduler.AlarmData) {
            val intent = Intent(context, AlarmRingingService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_ID, data.id)
                putExtra(EXTRA_TITLE, data.title)
                putExtra(EXTRA_BODY, data.body)
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun requestStop(context: Context, id: Int) {
            val intent = Intent(context, AlarmRingingService::class.java).apply {
                action = ACTION_STOP
                putExtra(EXTRA_ID, id)
            }

            try {
                // Service sedang berjalan sebagai foreground ketika tombol
                // Stop dari notifikasi ditekan. Jika service sudah mati,
                // kegagalan start tidak boleh membuat aplikasi crash.
                context.startService(intent)
            } catch (error: Exception) {
                Log.w(TAG, "Tidak dapat mengirim perintah stop service.", error)
            }
        }

        fun requestStopAll(context: Context) {
            val intent = Intent(context, AlarmRingingService::class.java).apply {
                action = ACTION_STOP_ALL
            }

            try {
                context.startService(intent)
            } catch (error: Exception) {
                Log.w(TAG, "Tidak dapat mengirim perintah stop semua alarm.", error)
            }
        }

        fun ensureNotificationChannel(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return

            val manager = context.getSystemService(
                Context.NOTIFICATION_SERVICE,
            ) as NotificationManager

            // Channel foreground service sengaja silent. Suara MP3 diputar
            // langsung oleh MediaPlayer sehingga tidak terjadi suara ganda.
            val channel = NotificationChannel(
                CHANNEL_ID,
                CHANNEL_NAME,
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = CHANNEL_DESCRIPTION
                setSound(null, null)
                enableVibration(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }

            manager.createNotificationChannel(channel)
        }
    }

    private data class ActiveAlarm(
        val id: Int,
        val title: String,
        val body: String,
    )

    private val activeAlarms = linkedMapOf<Int, ActiveAlarm>()

    private var foregroundNotificationId: Int? = null
    private var foregroundStarted = false

    private var mediaPlayer: MediaPlayer? = null
    private var vibrator: Vibrator? = null
    private var wakeLock: PowerManager.WakeLock? = null

    private var audioManager: AudioManager? = null
    private var audioFocusRequest: Any? = null

    private val audioFocusListener = AudioManager.OnAudioFocusChangeListener { change ->
        when (change) {
            AudioManager.AUDIOFOCUS_GAIN -> {
                try {
                    val player = mediaPlayer
                    if (player != null && !player.isPlaying) {
                        player.start()
                    }
                } catch (error: Exception) {
                    Log.e(TAG, "Gagal melanjutkan pemutaran MP3.", error)
                }
            }

            AudioManager.AUDIOFOCUS_LOSS,
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
                // Fokus suara bisa berpindah ke panggilan atau sumber audio
                // sistem berprioritas lebih tinggi.
                try {
                    mediaPlayer?.pause()
                } catch (error: Exception) {
                    Log.w(TAG, "Gagal menjeda player saat audio focus hilang.", error)
                }
            }

            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> {
                // Alarm tetap dimainkan; sistem dapat mengatur prioritas audio.
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        ensureNotificationChannel(this)
    }

    override fun onStartCommand(
        intent: Intent?,
        flags: Int,
        startId: Int,
    ): Int {
        when (intent?.action) {
            ACTION_START -> {
                val id = intent.getIntExtra(EXTRA_ID, -1)
                if (id >= 0) {
                    val title = intent.getStringExtra(EXTRA_TITLE)
                        ?: "Waktu sewa telah habis!"
                    val body = intent.getStringExtra(EXTRA_BODY)
                        ?: "Silakan periksa penyewaan."

                    startAlarm(
                        ActiveAlarm(
                            id = id,
                            title = title,
                            body = body,
                        ),
                    )
                } else {
                    stopSelf(startId)
                }
            }

            ACTION_STOP -> {
                val id = intent.getIntExtra(EXTRA_ID, -1)
                if (id >= 0) stopOneAlarm(id)
                else stopSelf(startId)
            }

            ACTION_STOP_ALL -> stopAllAlarms()

            // START_STICKY: jika Android membuat ulang service setelah proses
            // dihentikan sistem, pulihkan alarm yang waktunya sudah tiba dan
            // record-nya belum dihapus oleh tombol Matikan Alarm.
            else -> restoreRingingAlarms(startId)
        }

        return START_STICKY
    }

    private fun startAlarm(alarm: ActiveAlarm) {
        activeAlarms[alarm.id] = alarm
        AlarmFallbackNotifier.cancel(this, alarm.id)
        val notification = buildNotification(alarm)

        if (!foregroundStarted) {
            foregroundNotificationId = alarm.id

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    alarm.id,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
                )
            } else {
                startForeground(alarm.id, notification)
            }

            foregroundStarted = true
        } else {
            val manager = getSystemService(
                Context.NOTIFICATION_SERVICE,
            ) as NotificationManager
            manager.notify(alarm.id, notification)
        }

        acquireWakeLock()
        startAudioLoop(alarm.id)
        startVibrationLoop()

        Log.i(TAG, "Alarm ${alarm.id} mulai berbunyi.")
    }

    private fun restoreRingingAlarms(startId: Int) {
        val now = System.currentTimeMillis()
        val dueAlarms = AlarmScheduler.getAll(this)
            .filter { it.triggerAtMillis <= now }

        if (dueAlarms.isEmpty()) {
            if (!foregroundStarted) stopSelf(startId)
            return
        }

        dueAlarms.forEach { data ->
            startAlarm(
                ActiveAlarm(
                    id = data.id,
                    title = data.title,
                    body = data.body,
                ),
            )
        }
    }

    private fun stopOneAlarm(id: Int) {
        activeAlarms.remove(id)

        val manager = getSystemService(
            Context.NOTIFICATION_SERVICE,
        ) as NotificationManager
        manager.cancel(id)
        AlarmFallbackNotifier.cancel(this, id)

        if (activeAlarms.isEmpty()) {
            stopAllAlarms()
            return
        }

        if (foregroundNotificationId == id) {
            val nextAlarm = activeAlarms.values.first()
            foregroundNotificationId = nextAlarm.id
            val notification = buildNotification(nextAlarm)

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    nextAlarm.id,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
                )
            } else {
                startForeground(nextAlarm.id, notification)
            }
        }

        Log.i(TAG, "Alarm $id dihentikan; alarm lain masih aktif.")
    }

    private fun stopAllAlarms() {
        activeAlarms.keys.toList().forEach { id ->
            val manager = getSystemService(
                Context.NOTIFICATION_SERVICE,
            ) as NotificationManager
            manager.cancel(id)
            AlarmFallbackNotifier.cancel(this, id)
        }

        activeAlarms.clear()
        stopAudioLoop()
        stopVibrationLoop()
        releaseWakeLock()

        if (foregroundStarted) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            foregroundStarted = false
            foregroundNotificationId = null
        }

        stopSelf()
        Log.i(TAG, "Semua suara dan getaran alarm dihentikan.")
    }

    private fun buildNotification(alarm: ActiveAlarm): Notification {
        val openAppIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("bap_alarm_transaction_id", alarm.id)
        }

        val openAppPendingIntent = PendingIntent.getActivity(
            this,
            alarm.id xor 0x20000000,
            openAppIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val stopIntent = Intent(this, StopAlarmReceiver::class.java).apply {
            action = AlarmScheduler.ACTION_STOP
            putExtra(AlarmScheduler.EXTRA_ALARM_ID, alarm.id)
        }

        val stopPendingIntent = PendingIntent.getBroadcast(
            this,
            alarm.id xor 0x40000000,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val stopAction = Notification.Action.Builder(
            Icon.createWithResource(this, R.drawable.ic_stat_bap_alarm),
            "Matikan Alarm",
            stopPendingIntent,
        ).build()

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            Notification.Builder(this)
        }

        return builder
            .setSmallIcon(R.drawable.ic_stat_bap_alarm)
            .setContentTitle(alarm.title)
            .setContentText(alarm.body)
            .setStyle(Notification.BigTextStyle().bigText(alarm.body))
            .setCategory(Notification.CATEGORY_ALARM)
            .setPriority(Notification.PRIORITY_MAX)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .setContentIntent(openAppPendingIntent)
            .setFullScreenIntent(openAppPendingIntent, true)
            .addAction(stopAction)
            .build()
            .apply {
                // FLAG_INSISTENT: Android mengulang suara notification.
                // Channel foreground sengaja silent karena MP3 diputar oleh
                // MediaPlayer di service. Flag ini tetap dipasang sebagai
                // perlindungan tambahan jika perangkat menggunakan fallback.
                flags = flags or Notification.FLAG_INSISTENT
            }
    }

    private fun startAudioLoop(alarmId: Int) {
        try {
            // Hindari memulai MediaPlayer kedua jika beberapa unit PS
            // selesai hampir bersamaan. Satu player loop melayani alarm aktif.
            if (mediaPlayer?.isPlaying == true) return

            val attributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()

            requestAudioFocus(attributes)

            // MediaPlayer.create(Context, rawResource, AudioAttributes, sessionId)
            // memuat resource raw langsung dan menyiapkan decoder. Ini lebih
            // aman daripada openRawResourceFd(), yang dapat gagal jika resource
            // disimpan terkompresi oleh proses packaging Android.
            val player = MediaPlayer.create(
                this,
                R.raw.alarm,
                attributes,
                0,
            ) ?: throw IllegalStateException(
                "Android tidak dapat membuka resource R.raw.alarm."
            )

            player.isLooping = true
            player.setOnErrorListener { failedPlayer, what, extra ->
                Log.e(
                    TAG,
                    "MediaPlayer mengalami error: what=$what extra=$extra",
                )

                try {
                    failedPlayer.release()
                } catch (_: Exception) {
                    // Player sudah gagal atau dilepas.
                }

                if (mediaPlayer === failedPlayer) {
                    mediaPlayer = null
                }

                showSoundFallback(alarmId)
                true
            }

            mediaPlayer = player
            player.start()

            val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            val alarmVolume = audioManager.getStreamVolume(AudioManager.STREAM_ALARM)
            val maxAlarmVolume = audioManager.getStreamMaxVolume(AudioManager.STREAM_ALARM)

            Log.i(
                TAG,
                "alarm.mp3 mulai diputar berulang. " +
                    "AlarmVolume=$alarmVolume/$maxAlarmVolume",
            )
        } catch (error: Exception) {
            Log.e(
                TAG,
                "Gagal memutar alarm.mp3 dari res/raw/alarm.mp3. " +
                    "Periksa resource audio dan volume Alarm Android.",
                error,
            )

            try {
                mediaPlayer?.release()
            } catch (_: Exception) {
                // Abaikan error saat cleanup.
            }
            mediaPlayer = null

            // Jika pemutar MP3 tidak dapat dimulai, Android tetap mencoba
            // membunyikan alarm melalui notification channel fallback baru.
            showSoundFallback(alarmId)
        }
    }

    private fun showSoundFallback(alarmId: Int) {
        val saved = AlarmScheduler.getAlarm(this, alarmId) ?: return
        try {
            AlarmFallbackNotifier.show(this, saved)
        } catch (error: Exception) {
            Log.e(TAG, "Gagal menampilkan notifikasi suara cadangan untuk $alarmId.", error)
        }
    }

    private fun requestAudioFocus(attributes: AudioAttributes) {
        val manager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        audioManager = manager

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val request = AudioFocusRequest.Builder(
                AudioManager.AUDIOFOCUS_GAIN,
            )
                .setAudioAttributes(attributes)
                .setAcceptsDelayedFocusGain(false)
                .setOnAudioFocusChangeListener(audioFocusListener)
                .build()

            audioFocusRequest = request
            val result = manager.requestAudioFocus(request)

            if (result != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) {
                Log.w(TAG, "Audio focus tidak diberikan (result=$result); MediaPlayer tetap dicoba.")
            } else {
                Log.i(TAG, "Audio focus berhasil diberikan.")
            }
        } else {
            @Suppress("DEPRECATION")
            val result = manager.requestAudioFocus(
                audioFocusListener,
                AudioManager.STREAM_ALARM,
                AudioManager.AUDIOFOCUS_GAIN,
            )

            Log.i(TAG, "Audio focus result=$result")
        }
    }

    private fun stopAudioLoop() {
        try {
            mediaPlayer?.stop()
        } catch (_: Exception) {
            // Player mungkin sudah berhenti.
        }

        try {
            mediaPlayer?.release()
        } catch (_: Exception) {
            // Tidak perlu menghentikan cleanup lainnya.
        }

        mediaPlayer = null

        val manager = audioManager
        if (manager != null) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                audioFocusRequest?.let {
                    manager.abandonAudioFocusRequest(it as AudioFocusRequest)
                }
            } else {
                @Suppress("DEPRECATION")
                manager.abandonAudioFocus(audioFocusListener)
            }
        }

        audioFocusRequest = null
        audioManager = null
    }

    private fun startVibrationLoop() {
        if (vibrator != null) return

        try {
            val targetVibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val manager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                manager.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            }

            if (!targetVibrator.hasVibrator()) return

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                targetVibrator.vibrate(
                    VibrationEffect.createWaveform(
                        vibrationPattern,
                        0,
                    ),
                )
            } else {
                @Suppress("DEPRECATION")
                targetVibrator.vibrate(
                    vibrationPattern,
                    0,
                )
            }

            vibrator = targetVibrator
        } catch (error: Exception) {
            Log.e(TAG, "Gagal memulai getaran alarm.", error)
        }
    }

    private fun stopVibrationLoop() {
        try {
            vibrator?.cancel()
        } catch (error: Exception) {
            Log.w(TAG, "Gagal menghentikan getaran.", error)
        }
        vibrator = null
    }

    private fun acquireWakeLock() {
        try {
            if (wakeLock?.isHeld == true) return

            val powerManager = getSystemService(
                Context.POWER_SERVICE,
            ) as PowerManager

            wakeLock = powerManager.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "BAPPlayManager:AlarmRinging",
            ).apply {
                setReferenceCounted(false)
                acquire()
            }
        } catch (error: Exception) {
            Log.e(TAG, "Gagal mengambil partial wake lock.", error)
        }
    }

    private fun releaseWakeLock() {
        try {
            wakeLock?.let {
                if (it.isHeld) it.release()
            }
        } catch (error: Exception) {
            Log.w(TAG, "Gagal melepas wake lock.", error)
        }
        wakeLock = null
    }

    override fun onDestroy() {
        stopAudioLoop()
        stopVibrationLoop()
        releaseWakeLock()
        activeAlarms.clear()
        foregroundStarted = false
        foregroundNotificationId = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
