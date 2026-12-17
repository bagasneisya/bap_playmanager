import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// =========================================================
// HANDLER TOMBOL NOTIFIKASI SAAT APLIKASI TERTUTUP
// =========================================================

// Handler ini harus berupa fungsi top-level agar dapat dipanggil
// oleh flutter_local_notifications di background isolate.
//
// Tombol Matikan Alarm menggunakan cancelNotification: true.
// Karena itu, notifikasi akan dibatalkan oleh plugin ketika tombol ditekan.
@pragma('vm:entry-point')
void bapNotificationBackgroundHandler(NotificationResponse response) {
  debugPrint(
    'Aksi notifikasi background: '
    '${response.actionId ?? '-'}',
  );
}

// =========================================================
// ALARM SERVICE
// =========================================================

class AlarmService {
  AlarmService._();

  static final AlarmService instance = AlarmService._();

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  SupabaseClient get _supabase => Supabase.instance.client;

  // Native Android alarm bridge. MethodChannel ini diteruskan oleh MainActivity.kt.
  static const MethodChannel _nativeAlarmChannel = MethodChannel(
    'com.example.bap_playmanager/native_alarm',
  );

  // Channel lama dari versi notifikasi Flutter terdahulu.
  // Alarm baru sekarang dijalankan oleh AlarmRingingService.kt.
  static const List<String> _legacyChannelIds = [
    'bap_alarm_channel',
    'bap_alarm_channel_v2',
    'bap_alarm_channel_v3',
    'bap_alarm_channel_v4',
    'bap_alarm_channel_v5',
    'bap_alarm_channel_v6',
    'bap_alarm_fallback_v1',
    'bap_alarm_channel_v7',
    'bap_alarm_channel_v8_mp3',
    'bap_alarm_channel_v9_mp3',
    'bap_alarm_channel_v10_mp3',
    'bap_alarm_foreground_service_v1',
    'bap_alarm_fallback_mp3_v1',
  ];

  // ID aksi legacy untuk membersihkan notifikasi plugin versi lama.
  static const String _stopAlarmActionId = 'stop_alarm';

  // Payload khusus alarm BAP versi lama.
  static const String _alarmPayloadPrefix = 'bap_alarm:';
  static const String _rentalStatusIdsKey =
      'bap_rental_status_notification_ids';

  // =========================================================
  // HELPER PENYIMPANAN ID NOTIFIKASI RENTAL
  // SharedPreferences tidak menyediakan getIntList/setIntList.
  // ID disimpan sebagai StringList dan dikonversi ke int saat dibaca.
  // =========================================================

  List<int> _getSavedRentalStatusIds(SharedPreferences preferences) {
    final savedIds =
        preferences.getStringList(_rentalStatusIdsKey) ?? const <String>[];

    return savedIds
        .map((value) => int.tryParse(value))
        .whereType<int>()
        .toList();
  }

  Future<void> _saveRentalStatusIds(
    SharedPreferences preferences,
    List<int> ids,
  ) async {
    await preferences.setStringList(
      _rentalStatusIdsKey,
      ids.map((id) => id.toString()).toList(),
    );
  }

  // =========================================================
  // STATUS SERVICE
  // =========================================================

  bool _initialized = false;
  bool _syncStarted = false;
  bool _syncStarting = false;

  // Token FCM dan identitas pengguna pada perangkat ini.
  String? _registeredToken;
  String? _registeredUserId;

  // Subscription realtime dan FCM.
  StreamSubscription<List<Map<String, dynamic>>>? _realtimeSubscription;

  StreamSubscription<String>? _tokenRefreshSubscription;

  StreamSubscription<RemoteMessage>? _foregroundMessageSubscription;

  // =========================================================
  // 1. INISIALISASI ALARM LOKAL
  // =========================================================

  Future<void> initialize() async {
    if (_initialized) return;

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    const initializationSettings = InitializationSettings(
      android: androidSettings,
    );

    // Plugin tetap diinisialisasi untuk meminta izin dan membersihkan
    // jadwal notifikasi lokal dari versi lama.
    await _notifications.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: _handleNotificationResponse,
      onDidReceiveBackgroundNotificationResponse:
          bapNotificationBackgroundHandler,
    );

    final androidPlugin = _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    // Semua notifikasi alarm baru sekarang dikelola native AlarmManager.
    // Bersihkan notifikasi/jadwal flutter_local_notifications dari versi lama
    // agar tidak ada dua alarm yang berbunyi untuk satu transaksi.
    try {
      await _notifications.cancelAll();
    } catch (error) {
      debugPrint('Tidak dapat membersihkan alarm lokal versi lama: $error');
    }

    // Hapus channel notifikasi alarm lama yang pernah dibuat plugin.
    // Channel native baru dibuat oleh AlarmRingingService.kt.
    for (final channelId in _legacyChannelIds) {
      try {
        await androidPlugin?.deleteNotificationChannel(channelId);
      } catch (error) {
        debugPrint('Gagal menghapus channel lama $channelId: $error');
      }
    }

    // Membuat channel native untuk notifikasi foreground service.
    // Di background FCM, MainActivity tidak selalu tersedia; karena itu
    // MissingPluginException tidak boleh menggagalkan inisialisasi FCM.
    try {
      await _nativeAlarmChannel.invokeMethod<bool>('initialize');
    } on MissingPluginException {
      debugPrint(
        'Native alarm bridge belum tersedia pada isolate ini. '
        'Jadwal alarm utama dibuat dari aplikasi utama.',
      );
    } on PlatformException catch (error) {
      debugPrint('Gagal menginisialisasi native alarm: ${error.message}');
      rethrow;
    }

    _initialized = true;

    debugPrint(
      'Alarm Service siap menggunakan AlarmManager native, '
      'AlarmRingingService, dan alarm.mp3.',
    );
  }

  // =========================================================
  // 1B. MENANGANI TOMBOL NOTIFIKASI
  // =========================================================

  void _handleNotificationResponse(NotificationResponse response) {
    // Ketika tombol Matikan Alarm ditekan.
    if (response.actionId == _stopAlarmActionId && response.id != null) {
      // Batalkan notifikasi berdasarkan ID.
      //
      // unawaited digunakan karena callback plugin tidak menunggu
      // Future dari proses pembatalan.
      unawaited(_notifications.cancel(response.id!));

      debugPrint('Alarm dari notifikasi ${response.id} dimatikan.');

      return;
    }

    // Jika pengguna mengetuk isi notifikasi, aplikasi tetap dapat
    // dibuka sebagaimana perilaku notifikasi normal.
    debugPrint(
      'Notifikasi alarm dibuka: '
      '${response.payload ?? '-'}',
    );
  }

  // =========================================================
  // 2. MEMINTA IZIN NOTIFIKASI DAN ALARM ANDROID
  // =========================================================

  Future<void> requestPermissions() async {
    await initialize();

    final androidPlugin = _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    bool? notificationPermission;
    bool? exactAlarmPermission;
    bool? fullScreenPermission;

    // -------------------------------------------------------
    // IZIN NOTIFIKASI
    // -------------------------------------------------------

    try {
      notificationPermission = await androidPlugin
          ?.requestNotificationsPermission();
    } catch (error) {
      debugPrint('Permintaan izin notifikasi gagal: $error');
    }

    // -------------------------------------------------------
    // IZIN EXACT ALARM
    // -------------------------------------------------------

    try {
      exactAlarmPermission = await androidPlugin
          ?.requestExactAlarmsPermission();
    } catch (error) {
      debugPrint('Permintaan izin exact alarm gagal: $error');
    }

    // -------------------------------------------------------
    // IZIN FULL-SCREEN INTENT
    // -------------------------------------------------------

    // Izin ini diperlukan agar notifikasi kategori alarm dapat
    // menampilkan aktivitas layar penuh ketika HP terkunci.
    //
    // Jika izin tidak tersedia, notifikasi biasa masih dapat
    // muncul sesuai pengaturan Android.
    try {
      fullScreenPermission = await androidPlugin
          ?.requestFullScreenIntentPermission();
    } catch (error) {
      debugPrint('Permintaan izin full-screen intent gagal: $error');
    }

    // -------------------------------------------------------
    // MEMERIKSA STATUS IZIN
    // -------------------------------------------------------

    final notificationsEnabled = await androidPlugin?.areNotificationsEnabled();

    final exactAlarmsEnabled = await androidPlugin
        ?.canScheduleExactNotifications();

    bool? nativeExactAlarmEnabled;
    bool? nativeFullScreenEnabled;

    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        nativeExactAlarmEnabled = await _nativeAlarmChannel.invokeMethod<bool>(
          'canScheduleExactAlarms',
        );

        nativeFullScreenEnabled = await _nativeAlarmChannel.invokeMethod<bool>(
          'canUseFullScreenIntent',
        );

        // Jika exact alarm belum diizinkan, arahkan pengguna ke halaman
        // khusus "Alarms & reminders" Android.
        if (nativeExactAlarmEnabled == false) {
          await _nativeAlarmChannel.invokeMethod<void>(
            'openExactAlarmSettings',
          );
        }

        // Full-screen intent hanya untuk menampilkan layar alarm saat
        // perangkat terkunci. Suara dan getaran native tidak bergantung
        // pada izin ini.
        if (nativeFullScreenEnabled == false) {
          await _nativeAlarmChannel.invokeMethod<void>(
            'openFullScreenIntentSettings',
          );
        }
      } on MissingPluginException {
        debugPrint(
          'Native permission checker tidak tersedia pada isolate ini.',
        );
      } on PlatformException catch (error) {
        debugPrint(
          'Tidak dapat membuka pengaturan izin alarm Android: ${error.message}',
        );
      }
    }

    debugPrint(
      'Izin Alarm BAP:\n'
      'Notification Request: $notificationPermission\n'
      'Notification Enabled: $notificationsEnabled\n'
      'Exact Alarm Request: $exactAlarmPermission\n'
      'Exact Alarm Enabled (plugin): $exactAlarmsEnabled\n'
      'Exact Alarm Enabled (native): $nativeExactAlarmEnabled\n'
      'Full Screen Intent Request: $fullScreenPermission\n'
      'Full Screen Intent Enabled (native): $nativeFullScreenEnabled',
    );

    // -------------------------------------------------------
    // IZIN FIREBASE MESSAGING
    // -------------------------------------------------------

    // FCM merupakan jalur tambahan.
    // Penjadwalan alarm utama tetap menggunakan notifikasi lokal.
    try {
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (error) {
      debugPrint('Permintaan izin Firebase Messaging gagal: $error');
    }
  }

  // =========================================================
  // 3. MEMULAI SINKRONISASI KHUSUS KASIR
  // =========================================================

  Future<void> startKasirAlarmSync() async {
    await initialize();

    if (_syncStarted || _syncStarting) {
      debugPrint('Alarm Sync: proses sudah berjalan atau sedang dimulai.');
      return;
    }

    _syncStarting = true;

    try {
      final user = _supabase.auth.currentUser;

      if (user == null) {
        debugPrint('Alarm Sync: belum ada pengguna login.');
        return;
      }

      final userId = user.id;

      // Memeriksa role pengguna.
      final profile = await _supabase
          .from('profiles')
          .select('role')
          .eq('id', userId)
          .maybeSingle();

      // Pastikan sesi belum berubah.
      if (_supabase.auth.currentUser?.id != userId) {
        debugPrint('Alarm Sync: sesi berubah saat proses login.');
        return;
      }

      // Alarm transaksi hanya dijalankan oleh akun Kasir.
      if (profile == null || profile['role'] != 'kasir') {
        debugPrint('Alarm Sync: pengguna bukan Kasir.');
        return;
      }

      // Meminta izin Android.
      await requestPermissions();

      if (_supabase.auth.currentUser?.id != userId) {
        debugPrint('Alarm Sync: pengguna sudah logout.');
        return;
      }

      // Mendaftarkan token FCM.
      await _registerDeviceToken(userId);

      if (_supabase.auth.currentUser?.id != userId) {
        debugPrint('Alarm Sync: sesi berubah setelah pendaftaran token.');
        return;
      }

      // Sinkronisasi semua transaksi aktif dari Supabase.
      await syncActiveTransactions();

      if (_supabase.auth.currentUser?.id != userId) {
        debugPrint('Alarm Sync: sesi berubah setelah sinkronisasi.');
        return;
      }

      // -----------------------------------------------------
      // REALTIME SUPABASE
      // -----------------------------------------------------

      // Jika transaksi berubah, jadwalkan ulang alarm.
      _realtimeSubscription = _supabase
          .from('transaksi')
          .stream(primaryKey: ['id'])
          .eq('status', 'Berlangsung')
          .listen(
            (_) async {
              try {
                if (_supabase.auth.currentUser?.id != userId) {
                  return;
                }

                await syncActiveTransactions();
              } catch (error) {
                debugPrint('Realtime Alarm Sync Error: $error');
              }
            },
            onError: (error) {
              debugPrint('Realtime Transaksi Error: $error');
            },
          );

      // -----------------------------------------------------
      // FOREGROUND FCM
      // -----------------------------------------------------

      _foregroundMessageSubscription = FirebaseMessaging.onMessage.listen((
        message,
      ) async {
        try {
          if (_supabase.auth.currentUser?.id != userId) {
            return;
          }

          await handleRemoteMessage(message);
        } catch (error, stackTrace) {
          debugPrint('Foreground FCM Error: $error');

          debugPrintStack(stackTrace: stackTrace);
        }
      });

      // -----------------------------------------------------
      // TOKEN REFRESH
      // -----------------------------------------------------

      _tokenRefreshSubscription =
          // ignore: deprecated_member_use
          FirebaseMessaging.instance.onTokenRefresh.listen((newToken) async {
            try {
              if (_supabase.auth.currentUser?.id != userId) {
                return;
              }

              await _saveDeviceToken(userId: userId, token: newToken);
            } catch (error) {
              debugPrint('Gagal memperbarui token FCM: $error');
            }
          });

      _syncStarted = true;

      debugPrint('Sinkronisasi alarm Kasir berhasil dimulai.');
    } catch (error, stackTrace) {
      await _realtimeSubscription?.cancel();
      _realtimeSubscription = null;

      await _tokenRefreshSubscription?.cancel();
      _tokenRefreshSubscription = null;

      await _foregroundMessageSubscription?.cancel();
      _foregroundMessageSubscription = null;

      _syncStarted = false;

      debugPrint('Gagal memulai sinkronisasi alarm: $error');

      debugPrintStack(stackTrace: stackTrace);

      rethrow;
    } finally {
      _syncStarting = false;
    }
  }

  // =========================================================
  // 4. MENDAFTARKAN TOKEN FCM PERANGKAT
  // =========================================================

  Future<void> _registerDeviceToken(String userId) async {
    // ignore: deprecated_member_use
    final token = await FirebaseMessaging.instance.getToken();

    if (token == null || token.isEmpty) {
      debugPrint('Token FCM belum tersedia.');
      return;
    }

    await _saveDeviceToken(userId: userId, token: token);
  }

  // =========================================================
  // 5. MENYIMPAN DAN MEMPERBARUI TOKEN FCM
  // =========================================================

  Future<void> _saveDeviceToken({
    required String userId,
    required String token,
  }) async {
    final previousToken = _registeredToken;
    final previousUserId = _registeredUserId;

    // Nonaktifkan token lama jika token perangkat berubah.
    if (previousToken != null &&
        previousToken.isNotEmpty &&
        previousToken != token &&
        previousUserId == userId) {
      await _supabase
          .from('alarm_perangkat')
          .update({
            'aktif': false,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('user_id', userId)
          .eq('token', previousToken);

      debugPrint('Token FCM lama perangkat ini dinonaktifkan.');
    }

    // Menyimpan token terbaru.
    await _supabase.from('alarm_perangkat').upsert({
      'user_id': userId,
      'token': token,
      'platform': 'android',
      'aktif': true,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'user_id,token');

    _registeredToken = token;
    _registeredUserId = userId;

    debugPrint('Token FCM terbaru berhasil didaftarkan.');
  }

  // =========================================================
  // 6. SINKRONISASI SEMUA TRANSAKSI AKTIF
  // =========================================================

  Future<void> syncActiveTransactions() async {
    await initialize();

    final user = _supabase.auth.currentUser;

    if (user == null) return;

    // Ambil transaksi yang masih berlangsung.
    final transactions = await _supabase
        .from('transaksi')
        .select(
          'id, pelanggan_id, ps_id, waktu_mulai, waktu_selesai, durasi_jam, '
          'alarm_dijeda_pada, status',
        )
        .eq('status', 'Berlangsung');

    // Jika tidak ada transaksi aktif, bersihkan alarm yang tidak berlaku.
    if (transactions.isEmpty) {
      await _cancelInactiveAlarms({});
      debugPrint('Tidak ada transaksi yang sedang berlangsung.');
      return;
    }

    // Mengambil ID pelanggan dan PS.
    final pelangganIds = transactions
        .map((item) => item['pelanggan_id'] as int)
        .toSet()
        .toList();

    final psIds = transactions
        .map((item) => item['ps_id'] as int)
        .toSet()
        .toList();

    // Mengambil nama pelanggan.
    final pelangganData = await _supabase
        .from('pelanggan')
        .select('id, nama')
        .inFilter('id', pelangganIds);

    // Mengambil nomor dan jenis PS.
    final psData = await _supabase
        .from('ps')
        .select('id, nomor, jenis')
        .inFilter('id', psIds);

    final pelangganMap = {
      for (final item in pelangganData)
        item['id'] as int: item['nama']?.toString() ?? 'Pelanggan',
    };

    final psMap = {
      for (final item in psData)
        item['id'] as int: item['nomor']?.toString() ?? 'PS',
    };

    final psTypeMap = {
      for (final item in psData)
        item['id'] as int: item['jenis']?.toString() ?? '-',
    };

    final activeNotificationIds = <int>{};

    // Menjadwalkan alarm satu per satu.
    for (final transaction in transactions) {
      final transaksiId = transaction['id'] as int;

      // Transaksi yang dijeda tidak memiliki alarm aktif.
      if (transaction['alarm_dijeda_pada'] != null) {
        await cancelAlarm(transaksiId);
        continue;
      }

      final waktuSelesaiRaw = transaction['waktu_selesai'];

      if (waktuSelesaiRaw == null) {
        await cancelAlarm(transaksiId);
        continue;
      }

      final pelangganId = transaction['pelanggan_id'] as int;

      final psId = transaction['ps_id'] as int;

      final namaPelanggan = pelangganMap[pelangganId] ?? 'Pelanggan';

      final nomorPs = psMap[psId] ?? 'PS';
      final jenisPs = psTypeMap[psId] ?? '-';
      final waktuMulai = DateTime.parse(transaction['waktu_mulai'].toString())
          .toLocal();

      final waktuSelesai = DateTime.parse(waktuSelesaiRaw.toString()).toLocal();

      // Jika waktunya sudah lewat, jangan membatalkan record native.
      // AlarmManager mungkin sudah memulai AlarmRingingService, dan suara
      // harus tetap berjalan sampai Kasir menekan Matikan Alarm.
      if (!waktuSelesai.isAfter(DateTime.now())) {
        activeNotificationIds.add(_notificationId(transaksiId));
        continue;
      }

      await scheduleAlarm(
        transaksiId: transaksiId,
        namaPelanggan: namaPelanggan,
        nomorPs: nomorPs,
        jenisPs: jenisPs,
        durasiJam: (transaction['durasi_jam'] as num?)?.toInt() ?? 0,
        waktuMulai: waktuMulai,
        waktuSelesai: waktuSelesai,
      );

      activeNotificationIds.add(_notificationId(transaksiId));
    }

    // Batalkan alarm dari transaksi yang sudah tidak aktif.
    await _cancelInactiveAlarms(activeNotificationIds);

    debugPrint(
      'Sinkronisasi selesai: '
      '${activeNotificationIds.length} alarm aktif.',
    );
  }

  // =========================================================
  // 7. MEMBERSIHKAN ALARM YANG TIDAK AKTIF
  // =========================================================

  Future<void> _cancelInactiveAlarms(Set<int> activeNotificationIds) async {
    final transactionData = await _supabase.from('transaksi').select('id');

    final knownTransactionIds = transactionData
        .map<int>((item) => item['id'] as int)
        .toSet();

    final pending = await _notifications.pendingNotificationRequests();

    for (final notification in pending) {
      final payload = notification.payload ?? '';

      // Notifikasi informasi rental yang sudah tidak aktif.
      if (payload.startsWith('bap_rental:')) {
        final alarmId = int.tryParse(payload.substring('bap_rental:'.length));
        if (alarmId != null && !activeNotificationIds.contains(alarmId)) {
          await _notifications.cancel(notification.id);
        }
        continue;
      }

      // Alarm BAP versi baru.
      if (payload.startsWith(_alarmPayloadPrefix)) {
        if (!activeNotificationIds.contains(notification.id)) {
          await _notifications.cancel(notification.id);

          debugPrint(
            'Alarm BAP ${notification.id} yang tidak aktif dibatalkan.',
          );
        }

        continue;
      }

      // Alarm BAP versi lama menggunakan payload angka.
      final legacyTransactionId = int.tryParse(payload);

      if (legacyTransactionId == null) continue;

      if (!knownTransactionIds.contains(legacyTransactionId)) {
        continue;
      }

      final legacyNotificationId = _notificationId(legacyTransactionId);

      if (notification.id != legacyNotificationId) {
        continue;
      }

      if (!activeNotificationIds.contains(legacyNotificationId)) {
        await _notifications.cancel(notification.id);

        debugPrint('Alarm lama transaksi $legacyTransactionId dibersihkan.');
      }
    }
  }

  // =========================================================
  // 8. MENJADWALKAN ALARM
  // =========================================================

  Future<void> scheduleAlarm({
    required int transaksiId,
    required String namaPelanggan,
    required String nomorPs,
    required DateTime waktuSelesai,
    String jenisPs = '-',
    DateTime? waktuMulai,
    int? durasiJam,
    bool requireExact = true,
  }) async {
    await initialize();

    if (!waktuSelesai.isAfter(DateTime.now())) {
      await cancelAlarm(transaksiId);
      return;
    }

    if (defaultTargetPlatform != TargetPlatform.android) {
      throw UnsupportedError(
        'Native alarm BAP saat ini dikonfigurasi khusus untuk Android.',
      );
    }

    final androidPlugin = _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    final notificationsEnabled = await androidPlugin?.areNotificationsEnabled();

    if (notificationsEnabled == false) {
      throw StateError(
        'Izin notifikasi BAP PlayManager belum diaktifkan '
        'pada pengaturan HP.',
      );
    }

    final exactAlarmsEnabled = await androidPlugin
        ?.canScheduleExactNotifications();

    if (requireExact && exactAlarmsEnabled != true) {
      throw StateError(
        'Izin Alarm & pengingat (Alarms & reminders) belum aktif. '
        'Aktifkan izin tersebut untuk memastikan alarm berjalan tepat waktu.',
      );
    }

    final notificationId = _notificationId(transaksiId);
    final triggerAtMillis = waktuSelesai.toUtc().millisecondsSinceEpoch;
    final mulai = (waktuMulai ?? DateTime.now()).toLocal();
    final durasi = durasiJam ?? waktuSelesai.difference(mulai).inHours;

    try {
      final scheduled = await _nativeAlarmChannel.invokeMethod<bool>(
        'scheduleAlarm',
        {
          'id': notificationId,
          'title': 'Waktu Sewa Telah Habis!',
          'body':
              'Rental selesai untuk $namaPelanggan\n'
              'Nomor PS: $nomorPs · Tipe: $jenisPs\n'
              'Durasi: $durasi jam\n'
              'Mulai: ${_formatNotificationDateTime(mulai)}\n'
              'Berakhir: ${_formatNotificationDateTime(waktuSelesai)}',
          'triggerAtMillis': triggerAtMillis,
          'requireExact': requireExact,
        },
      );

      if (scheduled != true) {
        throw StateError(
          'Android tidak mengonfirmasi bahwa alarm berhasil dijadwalkan.',
        );
      }

      try {
        await _showRentalOngoingNotification(
          notificationId: notificationId,
          namaPelanggan: namaPelanggan,
          nomorPs: nomorPs,
          jenisPs: jenisPs,
          durasiJam: durasi,
          waktuMulai: mulai,
          waktuSelesai: waktuSelesai,
        );
      } catch (notificationError) {
        // Alarm akhir tetap dipertahankan jika notifikasi status gagal dibuat.
        debugPrint(
          'Gagal menampilkan notifikasi rental aktif: $notificationError',
        );
      }
    } on PlatformException catch (error) {
      throw StateError(error.message ?? 'Gagal menjadwalkan alarm Android.');
    } on MissingPluginException {
      throw StateError(
        'Native Alarm Bridge belum terhubung. '
        'Tutup dan buka ulang aplikasi setelah memasang APK terbaru.',
      );
    }

    debugPrint(
      'Alarm native transaksi $transaksiId berhasil dijadwalkan. '
      'ID=$notificationId, exact=$exactAlarmsEnabled, '
      'trigger=$triggerAtMillis.',
    );
  }

  /// Batalkan jadwal native yang tidak lagi diperlukan.
  ///
  /// Alarm yang sudah jatuh tempo dipertahankan sampai tombol Matikan Alarm
  /// ditekan. Android service tetap berjalan meskipun Flutter ditutup.
  Future<void> retainScheduledAlarms(Set<int> transaksiIds) async {
    await initialize();

    final ids = transaksiIds.map(_notificationId).toList(growable: false);

    try {
      await _nativeAlarmChannel.invokeMethod<void>('retainScheduledAlarms', {
        'ids': ids,
      });
    } on MissingPluginException {
      debugPrint(
        'Tidak dapat menyinkronkan jadwal native pada background isolate.',
      );
    }

    final preferences = await SharedPreferences.getInstance();
    final savedStatusIds = _getSavedRentalStatusIds(preferences);
    final activeIds = ids.toSet();
    final retainedStatusIds = <int>[];
    for (final statusId in savedStatusIds) {
      if (activeIds.contains(statusId)) {
        retainedStatusIds.add(statusId);
      } else {
        await _notifications.cancel(_rentalStatusNotificationId(statusId));
      }
    }
    await _saveRentalStatusIds(preferences, retainedStatusIds);
  }

  /// Membatalkan seluruh jadwal dan alarm yang sedang berbunyi.
  /// Dipakai ketika Kasir logout dari perangkat ini.
  Future<void> cancelAllScheduledAlarms() async {
    await initialize();

    try {
      await _nativeAlarmChannel.invokeMethod<void>('cancelAllAlarms');
    } on MissingPluginException {
      debugPrint('Native cancelAll tidak tersedia pada isolate ini.');
    }

    final preferences = await SharedPreferences.getInstance();
    final savedStatusIds = _getSavedRentalStatusIds(preferences);
    for (final statusId in savedStatusIds) {
      await _notifications.cancel(_rentalStatusNotificationId(statusId));
    }
    await preferences.remove(_rentalStatusIdsKey);
  }

  // =========================================================
  // 9. MEMATIKAN ALARM YANG SEDANG BERBUNYI
  // =========================================================

  Future<void> stopAlarm(int transaksiId) async {
    await initialize();

    final id = _notificationId(transaksiId);

    try {
      await _nativeAlarmChannel.invokeMethod<void>('stopAlarm', {'id': id});
    } on MissingPluginException {
      debugPrint('Native stop alarm tidak tersedia pada isolate ini.');
    }

    // Membersihkan notifikasi lokal versi lama jika masih tersisa.
    await _notifications.cancel(id);
    await _cancelRentalOngoingNotification(id);

    debugPrint(
      'Suara, getaran, service, dan notifikasi alarm '
      'transaksi $transaksiId dihentikan.',
    );
  }

  // =========================================================
  // 10. MEMBATALKAN SATU ALARM
  // =========================================================

  String _formatNotificationDateTime(DateTime value) {
    final local = value.toLocal();
    final date =
        '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/${local.year}';
    final time =
        '${local.hour.toString().padLeft(2, '0')}.'
        '${local.minute.toString().padLeft(2, '0')}';
    return '$date $time';
  }

  int _rentalStatusNotificationId(int notificationId) =>
      -notificationId.abs() - 1;

  Future<void> _showRentalOngoingNotification({
    required int notificationId,
    required String namaPelanggan,
    required String nomorPs,
    required String jenisPs,
    required int durasiJam,
    required DateTime waktuMulai,
    required DateTime waktuSelesai,
  }) async {
    final body =
        'Nama: $namaPelanggan\n'
        'Nomor PS: $nomorPs\n'
        'Tipe PS: $jenisPs\n'
        'Durasi berjalan: $durasiJam jam\n'
        'Waktu mulai: ${_formatNotificationDateTime(waktuMulai)}\n'
        'Waktu berakhir: ${_formatNotificationDateTime(waktuSelesai)}';

    final androidDetails = AndroidNotificationDetails(
      'bap_rental_running_v1',
      'Rental sedang berjalan',
      channelDescription: 'Informasi transaksi rental PlayStation aktif.',
      importance: Importance.low,
      priority: Priority.low,
      category: AndroidNotificationCategory.service,
      visibility: NotificationVisibility.public,
      ongoing: true,
      autoCancel: false,
      onlyAlertOnce: true,
      showWhen: false,
      styleInformation: BigTextStyleInformation(body),
    );

    await _notifications.show(
      _rentalStatusNotificationId(notificationId),
      'Rental sedang berjalan',
      body,
      NotificationDetails(android: androidDetails),
      payload: 'bap_rental:$notificationId',
    );

    final preferences = await SharedPreferences.getInstance();
    final ids = _getSavedRentalStatusIds(preferences);
    if (!ids.contains(notificationId)) {
      ids.add(notificationId);
      await _saveRentalStatusIds(preferences, ids);
    }
  }

  Future<void> _cancelRentalOngoingNotification(int notificationId) async {
    await _notifications.cancel(_rentalStatusNotificationId(notificationId));

    final preferences = await SharedPreferences.getInstance();
    final ids = _getSavedRentalStatusIds(preferences);
    ids.remove(notificationId);
    await _saveRentalStatusIds(preferences, ids);
  }

  Future<void> cancelAlarm(int transaksiId) async {
    await initialize();

    final id = _notificationId(transaksiId);

    try {
      await _nativeAlarmChannel.invokeMethod<void>('cancelAlarm', {'id': id});
    } on MissingPluginException {
      debugPrint('Native cancel alarm tidak tersedia pada isolate ini.');
    }

    await _notifications.cancel(id);
    await _cancelRentalOngoingNotification(id);

    debugPrint('Jadwal alarm transaksi $transaksiId dibatalkan.');
  }

  // =========================================================
  // 11. MEMPROSES PESAN FIREBASE CLOUD MESSAGING
  // =========================================================

  Future<void> handleRemoteMessage(RemoteMessage message) async {
    await initialize();

    final data = message.data;

    if (data['type'] != 'transaction_alarm') {
      debugPrint('Pesan FCM bukan pesan alarm transaksi.');
      return;
    }

    final action = data['action']?.toString();

    final transaksiId = int.tryParse(data['transaksi_id']?.toString() ?? '');

    if (transaksiId == null) {
      debugPrint('ID transaksi tidak valid pada pesan FCM.');
      return;
    }

    // -------------------------------------------------------
    // PERINTAH CANCEL
    // -------------------------------------------------------

    if (action == 'cancel') {
      await cancelAlarm(transaksiId);

      debugPrint('Alarm transaksi $transaksiId dibatalkan dari FCM.');

      return;
    }

    // -------------------------------------------------------
    // PERINTAH SCHEDULE
    // -------------------------------------------------------

    if (action == 'schedule') {
      try {
        final waktuSelesaiRaw = data['waktu_selesai']?.toString();

        final namaPelanggan = data['nama_pelanggan']?.toString();

        final nomorPs = data['nomor_ps']?.toString();

        if (waktuSelesaiRaw == null ||
            waktuSelesaiRaw.isEmpty ||
            namaPelanggan == null ||
            namaPelanggan.isEmpty ||
            nomorPs == null ||
            nomorPs.isEmpty) {
          await cancelAlarm(transaksiId);

          debugPrint('Payload alarm transaksi $transaksiId tidak lengkap.');

          return;
        }

        final waktuSelesai = DateTime.tryParse(waktuSelesaiRaw)?.toLocal();

        if (waktuSelesai == null || !waktuSelesai.isAfter(DateTime.now())) {
          await cancelAlarm(transaksiId);

          debugPrint(
            'Waktu selesai transaksi $transaksiId tidak valid '
            'atau sudah lewat.',
          );

          return;
        }

        await scheduleAlarm(
          transaksiId: transaksiId,
          namaPelanggan: namaPelanggan,
          nomorPs: nomorPs,
          waktuSelesai: waktuSelesai,
        );

        debugPrint(
          'Alarm transaksi $transaksiId berhasil dijadwalkan '
          'menggunakan data FCM.',
        );
      } on MissingPluginException {
        // FCM background isolate tidak memiliki MethodChannel MainActivity.
        // Jadwal utama transaksi sudah disimpan langsung oleh aplikasi utama
        // ketika transaksi dikonfirmasi; jangan membatalkan jadwal tersebut.
        debugPrint(
          'Native alarm bridge tidak tersedia pada FCM background isolate '
          'untuk transaksi $transaksiId. Jadwal lokal utama dipertahankan.',
        );
      } catch (error, stackTrace) {
        // Jangan membatalkan alarm yang sudah dijadwalkan sebelumnya hanya
        // karena pesan FCM tambahan gagal diproses.
        debugPrint(
          'Gagal memproses pesan alarm transaksi $transaksiId: $error',
        );

        debugPrintStack(stackTrace: stackTrace);
      }

      return;
    }

    debugPrint('Perintah FCM tidak dikenal: $action');
  }

  // =========================================================
  // 12. JEDA ALARM TRANSAKSI
  // =========================================================

  Future<Map<String, dynamic>> pauseTransactionAlarm({
    required int transaksiId,
  }) async {
    await initialize();

    // Mengubah status jeda pada Supabase.
    final response = await _supabase.rpc(
      'jeda_alarm_transaksi',
      params: {'p_transaksi_id': transaksiId},
    );

    final result = Map<String, dynamic>.from(response as Map);

    if (result['success'] != true) {
      throw Exception('Gagal menjeda alarm transaksi.');
    }

    // Batalkan jadwal notifikasi lokal karena transaksi dijeda.
    await cancelAlarm(transaksiId);

    return result;
  }

  // =========================================================
  // 13. MELANJUTKAN ALARM TRANSAKSI
  // =========================================================

  Future<Map<String, dynamic>> resumeTransactionAlarm({
    required int transaksiId,
    required String namaPelanggan,
    required String nomorPs,
  }) async {
    await initialize();

    // Perbarui waktu selesai dan status jeda di Supabase.
    final response = await _supabase.rpc(
      'lanjutkan_alarm_transaksi',
      params: {'p_transaksi_id': transaksiId},
    );

    final result = Map<String, dynamic>.from(response as Map);

    if (result['success'] != true) {
      throw Exception('Gagal melanjutkan alarm transaksi.');
    }

    final waktuSelesaiRaw = result['waktu_selesai_baru'];

    if (waktuSelesaiRaw == null) {
      throw Exception('Waktu selesai baru tidak ditemukan dari Supabase.');
    }

    final waktuSelesai = DateTime.parse(waktuSelesaiRaw.toString()).toLocal();

    try {
      // Jadwalkan ulang alarm pada waktu selesai terbaru.
      await scheduleAlarm(
        transaksiId: transaksiId,
        namaPelanggan: namaPelanggan,
        nomorPs: nomorPs,
        waktuSelesai: waktuSelesai,
      );

      result['local_alarm_scheduled'] = true;
    } catch (error, stackTrace) {
      // Perubahan status rental di Supabase sudah berhasil.
      // Kegagalan penjadwalan lokal tidak boleh membuat UI
      // menganggap transaksi masih dijeda.
      result['local_alarm_scheduled'] = false;
      result['local_alarm_error'] = error.toString();

      debugPrint('Jadwal alarm lokal gagal setelah rental dilanjutkan: $error');

      debugPrintStack(stackTrace: stackTrace);
    }

    return result;
  }

  // =========================================================
  // 14. MENGHENTIKAN SINKRONISASI SAAT LOGOUT
  // =========================================================

  Future<void> stopKasirAlarmSync() async {
    final userId = _registeredUserId ?? _supabase.auth.currentUser?.id;

    final token = _registeredToken;

    // Hentikan seluruh subscription.
    await _realtimeSubscription?.cancel();
    _realtimeSubscription = null;

    await _tokenRefreshSubscription?.cancel();
    _tokenRefreshSubscription = null;

    await _foregroundMessageSubscription?.cancel();
    _foregroundMessageSubscription = null;

    _syncStarted = false;

    // Nonaktifkan hanya token milik perangkat ini.
    if (userId != null && token != null) {
      try {
        await _supabase
            .from('alarm_perangkat')
            .update({
              'aktif': false,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('user_id', userId)
            .eq('token', token);

        debugPrint('Token FCM perangkat ini berhasil dinonaktifkan.');
      } catch (error, stackTrace) {
        debugPrint('Gagal menonaktifkan token FCM perangkat: $error');

        debugPrintStack(stackTrace: stackTrace);
      }
    }

    _registeredToken = null;
    _registeredUserId = null;

    // Membatalkan notifikasi BAP versi baru.
    final pending = await _notifications.pendingNotificationRequests();

    for (final notification in pending) {
      final payload = notification.payload ?? '';

      if (payload.startsWith(_alarmPayloadPrefix)) {
        await _notifications.cancel(notification.id);
        continue;
      }

      // Membersihkan alarm versi lama.
      final legacyTransactionId = int.tryParse(payload);

      if (legacyTransactionId == null) continue;

      try {
        final transactionData = await _supabase
            .from('transaksi')
            .select('id')
            .eq('id', legacyTransactionId)
            .maybeSingle();

        if (transactionData != null &&
            notification.id == _notificationId(legacyTransactionId)) {
          await _notifications.cancel(notification.id);
        }
      } catch (error) {
        debugPrint(
          'Tidak dapat memeriksa alarm legacy '
          '$legacyTransactionId: $error',
        );
      }
    }

    // Logout harus menonaktifkan alarm pada perangkat ini sesuai aturan BAP.
    try {
      await cancelAllScheduledAlarms();
    } catch (error, stackTrace) {
      debugPrint('Gagal membatalkan semua alarm native saat logout: $error');
      debugPrintStack(stackTrace: stackTrace);
    }

    // Hapus notifikasi Flutter lokal lama yang mungkin masih tersisa.
    try {
      await _notifications.cancelAll();
    } catch (error) {
      debugPrint('Gagal membersihkan notifikasi lama saat logout: $error');
    }

    debugPrint('Sinkronisasi alarm perangkat dihentikan.');
  }

  // =========================================================
  // 15. ID NOTIFIKASI
  // =========================================================

  int _notificationId(int transaksiId) {
    return transaksiId.abs() % 2147483647;
  }
}
