package com.example.bap_playmanager

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.app.NotificationManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    companion object {
        private const val ALARM_CHANNEL =
            "com.example.bap_playmanager/native_alarm"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ALARM_CHANNEL,
        ).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "initialize" -> {
                        AlarmRingingService.ensureNotificationChannel(this)
                        result.success(true)
                    }

                    "scheduleAlarm" -> {
                        val id = call.argument<Number>("id")?.toInt()
                            ?: throw IllegalArgumentException("ID alarm tidak tersedia.")
                        val title = call.argument<String>("title")
                            ?: "Waktu sewa telah habis!"
                        val body = call.argument<String>("body")
                            ?: "Silakan periksa penyewaan."
                        val triggerAtMillis =
                            call.argument<Number>("triggerAtMillis")?.toLong()
                                ?: throw IllegalArgumentException("Waktu alarm tidak tersedia.")
                        val requireExact =
                            call.argument<Boolean>("requireExact") ?: true

                        AlarmScheduler.schedule(
                            context = this,
                            data = AlarmScheduler.AlarmData(
                                id = id,
                                title = title,
                                body = body,
                                triggerAtMillis = triggerAtMillis,
                            ),
                            requireExact = requireExact,
                        )
                        result.success(true)
                    }

                    "cancelAlarm", "stopAlarm" -> {
                        val id = call.argument<Number>("id")?.toInt()
                            ?: throw IllegalArgumentException("ID alarm tidak tersedia.")
                        AlarmScheduler.cancel(this, id)
                        result.success(true)
                    }

                    "retainScheduledAlarms" -> {
                        val rawIds = call.argument<List<Number>>("ids") ?: emptyList()
                        val ids = rawIds.map { it.toInt() }.toSet()
                        AlarmScheduler.retainScheduledAlarms(this, ids)
                        result.success(true)
                    }

                    "cancelAllAlarms" -> {
                        AlarmScheduler.cancelAll(this)
                        result.success(true)
                    }

                    "consumeStoppedAlarmIds" -> {
                        val prefs = getSharedPreferences(
                            "bap_alarm_actions",
                            Context.MODE_PRIVATE,
                        )
                        val stoppedIds = prefs.all
                            .filter { (key, value) ->
                                key.startsWith("stopped_") && value == true
                            }
                            .keys
                            .mapNotNull { it.removePrefix("stopped_").toIntOrNull() }

                        val editor = prefs.edit()
                        stoppedIds.forEach { id ->
                            editor.remove("stopped_$id")
                        }
                        editor.apply()
                        result.success(stoppedIds)
                    }

                    "canScheduleExactAlarms" -> {
                        result.success(
                            AlarmScheduler.canScheduleExactAlarms(this),
                        )
                    }

                    "openExactAlarmSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            val intent = Intent(
                                Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                                Uri.parse("package:$packageName"),
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                        }
                        result.success(true)
                    }

                    "canUseFullScreenIntent" -> {
                        val canUse = if (Build.VERSION.SDK_INT >= 34) {
                            val manager = getSystemService(
                                Context.NOTIFICATION_SERVICE,
                            ) as NotificationManager
                            manager.canUseFullScreenIntent()
                        } else {
                            true
                        }
                        result.success(canUse)
                    }

                    "openFullScreenIntentSettings" -> {
                        if (Build.VERSION.SDK_INT >= 34) {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                                Uri.parse("package:$packageName"),
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                        }
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            } catch (error: SecurityException) {
                result.error(
                    "ALARM_PERMISSION",
                    error.message ?: "Izin alarm Android belum tersedia.",
                    null,
                )
            } catch (error: Exception) {
                result.error(
                    "NATIVE_ALARM_ERROR",
                    error.message ?: "Operasi alarm Android gagal.",
                    null,
                )
            }
        }
    }
}
