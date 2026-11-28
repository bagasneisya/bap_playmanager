import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

// Dipanggil saat tombol aksi notifikasi ditekan ketika aplikasi ditutup.
// Tombol "Matikan Alarm" sudah membatalkan notifikasi (cancelNotification),
// jadi tidak ada proses tambahan yang diperlukan di sini.
@pragma('vm:entry-point')
void bapNotificationBackgroundHandler(NotificationResponse response) {}

class AlarmService {
  AlarmService._();

  static final AlarmService instance = AlarmService._();

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  SupabaseClient get _supabase => Supabase.instance.client;

  // Channel notifikasi lama tidak bisa diubah setelah dibuat, sehingga
  // dipakai id baru agar suara alarm.mp3 dan pengaturan terbaru berlaku.
  static const String _legacyChannelId = 'bap_alarm_channel';
  static const String _channelId = 'bap_alarm_channel_v2';
  static const String _channelName = 'Alarm Penyewaan BAP';
  static const String _channelDescription =
      'Pengingat waktu selesai penyewaan PlayStation.';

  // Identitas khusus notifikasi alarm BAP.
  static const String _alarmPayloadPrefix = 'bap_alarm:';

  bool _initialized = false;
  bool _syncStarted = false;
  bool _syncStarting = false;

  // Token FCM dan ID pengguna yang terdaftar pada perangkat ini.
  String? _registeredToken;
  String? _registeredUserId;

  StreamSubscription<List<Map<String, dynamic>>>? _realtimeSubscription;
  StreamSubscription<String>? _tokenRefreshSubscription;
  StreamSubscription<RemoteMessage>? _foregroundMessageSubscription;

  // =========================================================
  // 1. INISIALISASI ALARM LOKAL
  // =========================================================

  Future<void> initialize() async {
    if (_initialized) return;

    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    const initializationSettings = InitializationSettings(
      android: androidSettings,
    );

    await _notifications.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: (_) {},
      onDidReceiveBackgroundNotificationResponse:
          bapNotificationBackgroundHandler,
    );

    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      _channelId,
      _channelName,
      description: _channelDescription,
      importance: Importance.max,
      playSound: true,
      sound: RawResourceAndroidNotificationSound('alarm'),
      enableVibration: true,
      audioAttributesUsage: AudioAttributesUsage.alarm,
    );

    final androidPlugin = _notifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    await androidPlugin?.deleteNotificationChannel(_legacyChannelId);
    await androidPlugin?.createNotificationChannel(channel);

    _initialized = true;
  }

  // =========================================================
  // 2. MEMINTA IZIN NOTIFIKASI DAN ALARM
  // =========================================================

  Future<void> requestPermissions() async {
    await initialize();

    final androidPlugin = _notifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    await androidPlugin?.requestNotificationsPermission();
    await androidPlugin?.requestExactAlarmsPermission();

    await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
  }

  // =========================================================
  // 3. MEMULAI SINKRONISASI KHUSUS KASIR
  // =========================================================

  Future<void> startKasirAlarmSync() async {
    await initialize();

    if (_syncStarted || _syncStarting) {
      debugPrint(
        'Alarm Sync: proses sudah berjalan atau sedang dimulai.',
      );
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

      final profile = await _supabase
          .from('profiles')
          .select('role')
          .eq('id', userId)
          .maybeSingle();

      // Pastikan sesi masih milik pengguna yang sama.
      if (_supabase.auth.currentUser?.id != userId) {
        debugPrint('Alarm Sync: sesi berubah saat proses login.');
        return;
      }

      if (profile == null || profile['role'] != 'kasir') {
        debugPrint('Alarm Sync: pengguna bukan Kasir.');
        return;
      }

      await requestPermissions();

      // Periksa kembali sesi setelah meminta izin.
      if (_supabase.auth.currentUser?.id != userId) {
        debugPrint('Alarm Sync: pengguna sudah logout.');
        return;
      }

      await _registerDeviceToken(userId);

      // Jangan melanjutkan jika sesi berubah.
      if (_supabase.auth.currentUser?.id != userId) {
        debugPrint('Alarm Sync: sesi berubah setelah pendaftaran token.');
        return;
      }

      // Dipertahankan sementara karena backend BAP masih menargetkan
      // perangkat menggunakan FCM registration token, bukan Firebase Installation ID.
      _tokenRefreshSubscription =
          // ignore: deprecated_member_use
          FirebaseMessaging.instance.onTokenRefresh.listen(
        (newToken) async {
          try {
            if (_supabase.auth.currentUser?.id != userId) return;

            await _saveDeviceToken(
              userId: userId,
              token: newToken,
            );
          } catch (error) {
            debugPrint('Gagal memperbarui token FCM: $error');
          }
        },
      );

      await syncActiveTransactions();

      if (_supabase.auth.currentUser?.id != userId) {
        debugPrint('Alarm Sync: sesi berubah setelah sinkronisasi.');
        return;
      }

      _realtimeSubscription = _supabase
          .from('transaksi')
          .stream(primaryKey: ['id'])
          .eq('status', 'Berlangsung')
          .listen(
            (_) async {
              try {
                if (_supabase.auth.currentUser?.id != userId) return;

                await syncActiveTransactions();
              } catch (error) {
                debugPrint('Realtime Alarm Sync Error: $error');
              }
            },
            onError: (error) {
              debugPrint('Realtime Transaksi Error: $error');
            },
          );

      _foregroundMessageSubscription = FirebaseMessaging.onMessage.listen(
        (message) async {
          try {
            if (_supabase.auth.currentUser?.id != userId) return;

            await handleRemoteMessage(message);
          } catch (error, stackTrace) {
            debugPrint('Foreground FCM Error: $error');
            debugPrintStack(stackTrace: stackTrace);
          }
        },
      );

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
    // Dipertahankan sementara agar sesuai dengan kolom token dan Edge Function.
    // ignore: deprecated_member_use
    final token = await FirebaseMessaging.instance.getToken();

    if (token == null || token.isEmpty) {
      debugPrint('Token FCM belum tersedia.');
      return;
    }

    await _saveDeviceToken(
      userId: userId,
      token: token,
    );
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

    // Jika token berubah, nonaktifkan token lama
    // milik pengguna pada perangkat ini.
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

    // Daftarkan atau aktifkan token terbaru.
    await _supabase.from('alarm_perangkat').upsert(
      {
        'user_id': userId,
        'token': token,
        'platform': 'android',
        'aktif': true,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'user_id,token',
    );

    // Simpan identitas token dan pemiliknya.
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

    final transactions = await _supabase
        .from('transaksi')
        .select(
          'id, pelanggan_id, ps_id, waktu_selesai, '
          'alarm_dijeda_pada, status',
        )
        .eq('status', 'Berlangsung');

    if (transactions.isEmpty) {
      await _cancelInactiveAlarms({});
      debugPrint('Tidak ada transaksi yang sedang berlangsung.');
      return;
    }

    final pelangganIds = transactions
        .map((item) => item['pelanggan_id'] as int)
        .toSet()
        .toList();

    final psIds =
        transactions.map((item) => item['ps_id'] as int).toSet().toList();

    final pelangganData = await _supabase
        .from('pelanggan')
        .select('id, nama')
        .inFilter('id', pelangganIds);

    final psData =
        await _supabase.from('ps').select('id, nomor').inFilter('id', psIds);

    final pelangganMap = {
      for (final item in pelangganData)
        item['id'] as int: item['nama']?.toString() ?? 'Pelanggan',
    };

    final psMap = {
      for (final item in psData)
        item['id'] as int: item['nomor']?.toString() ?? 'PS',
    };

    final activeNotificationIds = <int>{};

    for (final transaction in transactions) {
      final transaksiId = transaction['id'] as int;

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

      final waktuSelesai = DateTime.parse(waktuSelesaiRaw.toString()).toLocal();

      if (!waktuSelesai.isAfter(DateTime.now())) {
        await cancelAlarm(transaksiId);
        continue;
      }

      await scheduleAlarm(
        transaksiId: transaksiId,
        namaPelanggan: namaPelanggan,
        nomorPs: nomorPs,
        waktuSelesai: waktuSelesai,
      );

      activeNotificationIds.add(_notificationId(transaksiId));
    }

    await _cancelInactiveAlarms(activeNotificationIds);

    debugPrint(
      'Sinkronisasi selesai: '
      '${activeNotificationIds.length} alarm aktif.',
    );
  }

  // =========================================================
  // 7. MEMBATALKAN ALARM BAP YANG TIDAK AKTIF
  // =========================================================

  Future<void> _cancelInactiveAlarms(
    Set<int> activeNotificationIds,
  ) async {
    final transactionData = await _supabase.from('transaksi').select('id');

    final knownTransactionIds =
        transactionData.map<int>((item) => item['id'] as int).toSet();

    final pending = await _notifications.pendingNotificationRequests();

    for (final notification in pending) {
      final payload = notification.payload ?? '';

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

      if (notification.id != legacyNotificationId) continue;

      if (!activeNotificationIds.contains(legacyNotificationId)) {
        await _notifications.cancel(notification.id);

        debugPrint(
          'Alarm lama transaksi $legacyTransactionId dibersihkan.',
        );
      }
    }
  }

  // =========================================================
  // 8. MENJADWALKAN ALARM LOKAL
  // =========================================================

  Future<void> scheduleAlarm({
    required int transaksiId,
    required String namaPelanggan,
    required String nomorPs,
    required DateTime waktuSelesai,
  }) async {
    await initialize();

    if (!waktuSelesai.isAfter(DateTime.now())) {
      await cancelAlarm(transaksiId);
      return;
    }

    final waktuAlarm = tz.TZDateTime.from(
      waktuSelesai,
      tz.local,
    );

    final androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      playSound: true,
      sound: const RawResourceAndroidNotificationSound('alarm'),
      enableVibration: true,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      visibility: NotificationVisibility.public,
      autoCancel: false,

      // Layar menyala dan notifikasi tampil penuh saat HP terkunci/tidur.
      fullScreenIntent: true,

      // FLAG_INSISTENT (4): suara alarm berulang sampai notifikasi
      // dimatikan lewat tombol atau popup "Matikan Alarm".
      additionalFlags: Int32List.fromList(<int>[4]),

      actions: const <AndroidNotificationAction>[
        AndroidNotificationAction(
          'stop_alarm',
          'Matikan Alarm',
          cancelNotification: true,
        ),
      ],
    );

    final notificationDetails = NotificationDetails(
      android: androidDetails,
    );

    await _notifications.zonedSchedule(
      _notificationId(transaksiId),
      'Waktu Sewa Telah Habis!',
      'Pelanggan: $namaPelanggan\n'
          'Unit PlayStation: $nomorPs\n'
          'Silakan periksa penyewaan.',
      waktuAlarm,
      notificationDetails,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      payload: '$_alarmPayloadPrefix$transaksiId',
    );
  }

  // =========================================================
  // 8B. MEMATIKAN ALARM YANG SEDANG BERBUNYI
  // =========================================================

  /// Menghentikan suara alarm (notifikasi) transaksi ini.
  Future<void> stopAlarm(int transaksiId) async {
    await initialize();
    await _notifications.cancel(_notificationId(transaksiId));
  }

  // =========================================================
  // 9. MEMBATALKAN SATU ALARM
  // =========================================================

  Future<void> cancelAlarm(int transaksiId) async {
    await initialize();

    final notificationId = _notificationId(transaksiId);
    final pending = await _notifications.pendingNotificationRequests();

    for (final notification in pending) {
      if (notification.id != notificationId) continue;

      final payload = notification.payload ?? '';

      final isNewBapAlarm = payload == '$_alarmPayloadPrefix$transaksiId';

      final isLegacyBapAlarm = payload == transaksiId.toString();

      if (isNewBapAlarm || isLegacyBapAlarm) {
        await _notifications.cancel(notification.id);

        debugPrint('Alarm transaksi $transaksiId dibatalkan.');
      }
    }
  }

  // =========================================================
  // 10. MEMPROSES PESAN FCM
  // =========================================================

  Future<void> handleRemoteMessage(
    RemoteMessage message,
  ) async {
    await initialize();

    final data = message.data;

    if (data['type'] != 'transaction_alarm') {
      debugPrint('Pesan FCM bukan pesan alarm transaksi.');
      return;
    }

    final action = data['action']?.toString();
    final transaksiId = int.tryParse(
      data['transaksi_id']?.toString() ?? '',
    );

    if (transaksiId == null) {
      debugPrint('ID transaksi tidak valid pada pesan FCM.');
      return;
    }

    // PERINTAH CANCEL
    if (action == 'cancel') {
      await cancelAlarm(transaksiId);
      debugPrint('Alarm transaksi $transaksiId dibatalkan dari FCM.');
      return;
    }

    // PERINTAH SCHEDULE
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
          debugPrint(
            'Payload alarm transaksi $transaksiId tidak lengkap. '
            'Alarm dibatalkan.',
          );
          return;
        }

        final waktuSelesai = DateTime.tryParse(
          waktuSelesaiRaw,
        )?.toLocal();

        if (waktuSelesai == null || !waktuSelesai.isAfter(DateTime.now())) {
          await cancelAlarm(transaksiId);
          debugPrint(
            'Waktu selesai transaksi $transaksiId tidak valid '
            'atau sudah lewat. Alarm dibatalkan.',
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
      } catch (error, stackTrace) {
        await cancelAlarm(transaksiId);
        debugPrint(
          'Gagal memproses alarm transaksi $transaksiId: $error',
        );
        debugPrintStack(stackTrace: stackTrace);
      }
      return;
    }

    debugPrint('Perintah FCM tidak dikenal: $action');
  }

  // 11. JEDA ALARM TRANSAKSI
  // =========================================================

  Future<Map<String, dynamic>> pauseTransactionAlarm({
    required int transaksiId,
  }) async {
    await initialize();

    final response = await _supabase.rpc(
      'jeda_alarm_transaksi',
      params: {
        'p_transaksi_id': transaksiId,
      },
    );

    final result = Map<String, dynamic>.from(response as Map);

    if (result['success'] != true) {
      throw Exception('Gagal menjeda alarm transaksi.');
    }

    await cancelAlarm(transaksiId);

    return result;
  }

  // =========================================================
  // 12. MELANJUTKAN ALARM TRANSAKSI
  // =========================================================

  Future<Map<String, dynamic>> resumeTransactionAlarm({
    required int transaksiId,
    required String namaPelanggan,
    required String nomorPs,
  }) async {
    await initialize();

    final response = await _supabase.rpc(
      'lanjutkan_alarm_transaksi',
      params: {
        'p_transaksi_id': transaksiId,
      },
    );

    final result = Map<String, dynamic>.from(response as Map);

    if (result['success'] != true) {
      throw Exception('Gagal melanjutkan alarm transaksi.');
    }

    final waktuSelesaiRaw = result['waktu_selesai_baru'];

    if (waktuSelesaiRaw == null) {
      throw Exception(
        'Waktu selesai baru tidak ditemukan dari Supabase.',
      );
    }

    final waktuSelesai = DateTime.parse(waktuSelesaiRaw.toString()).toLocal();

    await scheduleAlarm(
      transaksiId: transaksiId,
      namaPelanggan: namaPelanggan,
      nomorPs: nomorPs,
      waktuSelesai: waktuSelesai,
    );

    return result;
  }

  // =========================================================
  // 13. MENGHENTIKAN SINKRONISASI SAAT LOGOUT
  // =========================================================

  Future<void> stopKasirAlarmSync() async {
    // Simpan identitas sebelum membersihkan variabel.
    final userId = _registeredUserId ?? _supabase.auth.currentUser?.id;

    final token = _registeredToken;

    // Hentikan seluruh subscription perangkat ini.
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
        debugPrint(
          'Gagal menonaktifkan token FCM perangkat: $error',
        );
        debugPrintStack(stackTrace: stackTrace);
      }
    }

    // Bersihkan identitas token perangkat ini.
    _registeredToken = null;
    _registeredUserId = null;

    // Batalkan alarm BAP versi baru.
    final pending = await _notifications.pendingNotificationRequests();

    for (final notification in pending) {
      final payload = notification.payload ?? '';

      if (payload.startsWith(_alarmPayloadPrefix)) {
        await _notifications.cancel(notification.id);
        continue;
      }

      // Alarm BAP versi lama menggunakan payload angka.
      final legacyTransactionId = int.tryParse(payload);

      if (legacyTransactionId == null) continue;

      // Pengecekan transaksi lama mungkin gagal setelah logout
      // karena kebijakan RLS. Karena itu proses ini bersifat best effort.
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
          'Tidak dapat memeriksa alarm legacy $legacyTransactionId: $error',
        );
      }
    }

    debugPrint('Sinkronisasi alarm perangkat dihentikan.');
  }

  // =========================================================
  // 14. ID NOTIFIKASI
  // =========================================================

  int _notificationId(int transaksiId) {
    return transaksiId.abs() % 2147483647;
  }
}
