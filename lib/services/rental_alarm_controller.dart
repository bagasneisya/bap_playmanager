import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'alarm_services.dart';

/// Satu rental yang sedang berlangsung.
class RentalItem {
  final int id;
  final String kode;
  final String nama;
  final String nomorPs;
  final String jenisPs;
  final int durasiJam;
  final DateTime mulai;
  final DateTime selesai;
  final DateTime? dijedaPada;

  const RentalItem({
    required this.id,
    required this.kode,
    required this.nama,
    required this.nomorPs,
    required this.jenisPs,
    required this.durasiJam,
    required this.mulai,
    required this.selesai,
    required this.dijedaPada,
  });

  bool get paused => dijedaPada != null;

  /// Sisa waktu. Saat dijeda, sisa waktu dibekukan pada saat jeda dimulai.
  Duration remaining(DateTime now) {
    final reference = paused ? dijedaPada! : now;
    return selesai.difference(reference);
  }

  /// Perkiraan waktu selesai. Saat dijeda, waktu jeda tidak dihitung:
  /// jika dilanjutkan sekarang, rental selesai pada waktu ini.
  DateTime estimatedEnd(DateTime now) {
    if (!paused) return selesai;
    return selesai.add(now.difference(dijedaPada!));
  }

  /// Kunci unik per waktu selesai, agar alarm bisa berbunyi lagi
  /// setelah rental dilanjutkan dan waktu selesainya berubah.
  String get alarmKey => '$id@${selesai.millisecondsSinceEpoch}';
}

/// Mengelola daftar rental berlangsung, timer, jeda/lanjut,
/// dan mendeteksi rental yang waktunya habis.
class RentalAlarmController extends ChangeNotifier {
  RentalAlarmController._();

  static final RentalAlarmController instance = RentalAlarmController._();

  static const String _prefsKey = 'announced_rental_alarms';
  static const String _testItemsPrefsKey = 'bap_test_rental_alarms';

  SupabaseClient get _supabase => Supabase.instance.client;

  List<RentalItem> items = [];
  bool loading = false;
  String? errorMessage;

  /// ID transaksi yang sedang diproses jeda/lanjut.
  final Set<int> busyIds = {};

  // Rental uji (lokal, tanpa database) untuk mencoba alarm.
  static const int _testBaseId = 2000000000;
  int _testCounter = 0;
  final List<RentalItem> _testItems = [];

  bool isTest(RentalItem item) => item.id >= _testBaseId;

  Timer? _ticker;
  Timer? _debounce;
  DateTime? _lastExpirySweep;
  bool _expirySweepRunning = false;
  StreamSubscription<List<Map<String, dynamic>>>? _subscription;

  final Set<String> _announced = {};
  bool _started = false;

  final StreamController<RentalItem> _finishedController =
      StreamController<RentalItem>.broadcast();

  /// Dipancarkan sekali ketika waktu sebuah rental habis.
  Stream<RentalItem> get onFinished => _finishedController.stream;

  // =========================================================
  // MULAI / BERHENTI
  // =========================================================

  Future<void> start() async {
    if (_started) {
      await reload();
      return;
    }

    _started = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      _announced
        ..clear()
        ..addAll(prefs.getStringList(_prefsKey) ?? const []);

      // Alarm tes harus tetap memiliki data popup setelah proses aplikasi
      // dibuat ulang oleh Android (misalnya setelah layar sleep).
      _restoreTestItems(prefs);
    } catch (error) {
      debugPrint('Gagal membaca data alarm tersimpan: $error');
    }

    // Hindari RPC penyelesaian transaksi berjalan bersamaan dengan pemuatan
    // awal. reload() perlu membaca transaksi yang masih Berlangsung terlebih
    // dahulu agar data popup tidak hilang sebelum Flutter memproses alarm.
    _lastExpirySweep = DateTime.now();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());

    try {
      _subscription = _supabase
          .from('transaksi')
          .stream(primaryKey: ['id'])
          .eq('status', 'Berlangsung')
          .listen(
            (_) => _scheduleReload(),
            onError: (error) {
              debugPrint('Stream rental berlangsung error: $error');
            },
          );
    } catch (error) {
      debugPrint('Gagal membuka stream rental: $error');
    }

    await reload();
  }

  Future<void> stop() async {
    _started = false;

    _ticker?.cancel();
    _ticker = null;

    _debounce?.cancel();
    _debounce = null;

    await _subscription?.cancel();
    _subscription = null;

    items = [];
    busyIds.clear();
    notifyListeners();
  }

  void _scheduleReload() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), reload);
  }

  // =========================================================
  // MENYELESAIKAN RENTAL KEDALUWARSA DAN MELEPAS UNIT PS
  // =========================================================

  Future<int> _completeExpiredRentals() async {
    if (_supabase.auth.currentUser == null || _expirySweepRunning) return 0;
    _expirySweepRunning = true;
    _lastExpirySweep = DateTime.now();
    try {
      final result = await _supabase.rpc('selesaikan_transaksi_kedaluwarsa');
      if (result is num) return result.toInt();
      return int.tryParse(result?.toString() ?? '') ?? 0;
    } catch (error) {
      // Tetap muat daftar alarm jika RPC belum dipasang pada Supabase.
      debugPrint('Sinkronisasi penyelesaian rental belum tersedia: $error');
      return 0;
    } finally {
      _expirySweepRunning = false;
    }
  }

  // =========================================================
  // MEMUAT DATA
  // =========================================================

  Future<void> reload() async {
    if (_supabase.auth.currentUser == null) return;

    loading = true;
    errorMessage = null;
    notifyListeners();

    try {
      // PENTING: ambil transaksi Berlangsung sebelum RPC mengubah transaksi
      // yang sudah lewat waktunya menjadi Selesai. Jika RPC dijalankan dulu,
      // transaksi tersebut tidak lagi ditemukan dan popup alarm hilang.
      final rows = await _supabase.from('transaksi').select('''
            id,
            kode_transaksi,
            waktu_mulai,
            waktu_selesai,
            durasi_jam,
            alarm_dijeda_pada,
            pelanggan(nama),
            ps(nomor, jenis)
          ''').eq('status', 'Berlangsung').order('waktu_selesai');

      items = [
        ...List<Map<String, dynamic>>.from(rows)
            .map(_parse)
            .whereType<RentalItem>(),
        ..._testItems,
      ];

      // Jadwalkan/pulihkan alarm dari snapshot data yang baru dimuat.
      await _syncDeviceNotifications(items);

      // Baru setelah data transaksi tersimpan di memori dan alarm native
      // tersinkron, tandai transaksi yang waktunya habis sebagai Selesai.
      // Data di `items` tetap tersedia untuk memunculkan popup Flutter.
      await _completeExpiredRentals();
    } catch (error) {
      debugPrint('Gagal memuat rental berlangsung: $error');
      errorMessage = 'Gagal memuat rental berlangsung.';
    } finally {
      loading = false;
      notifyListeners();
    }

    _checkFinished();
  }

  // =========================================================
  // PENYIMPANAN ALARM TES
  // =========================================================

  void _restoreTestItems(SharedPreferences preferences) {
    _testItems.clear();

    final savedItems =
        preferences.getStringList(_testItemsPrefsKey) ?? const <String>[];

    for (final raw in savedItems) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map<String, dynamic>) continue;

        final id = (decoded['id'] as num?)?.toInt();
        if (id == null || id < _testBaseId) continue;

        final item = RentalItem(
          id: id,
          kode: decoded['kode']?.toString() ?? 'TES-${id - _testBaseId}',
          nama: decoded['nama']?.toString() ?? 'Pelanggan Uji',
          nomorPs: decoded['nomorPs']?.toString() ?? 'PS TES',
          jenisPs: decoded['jenisPs']?.toString() ?? 'Simulasi',
          durasiJam: (decoded['durasiJam'] as num?)?.toInt() ?? 0,
          mulai: DateTime.parse(decoded['mulai'].toString()).toLocal(),
          selesai: DateTime.parse(decoded['selesai'].toString()).toLocal(),
          dijedaPada: decoded['dijedaPada'] == null
              ? null
              : DateTime.parse(decoded['dijedaPada'].toString()).toLocal(),
        );

        _testItems.add(item);
        final counter = id - _testBaseId;
        if (counter > _testCounter) _testCounter = counter;
      } catch (error) {
        debugPrint('Data alarm tes tersimpan dilewati karena tidak valid: $error');
      }
    }
  }

  Future<void> _persistTestItems() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final values = _testItems
          .map(
            (item) => jsonEncode({
              'id': item.id,
              'kode': item.kode,
              'nama': item.nama,
              'nomorPs': item.nomorPs,
              'jenisPs': item.jenisPs,
              'durasiJam': item.durasiJam,
              'mulai': item.mulai.toIso8601String(),
              'selesai': item.selesai.toIso8601String(),
              'dijedaPada': item.dijedaPada?.toIso8601String(),
            }),
          )
          .toList(growable: false);

      await preferences.setStringList(_testItemsPrefsKey, values);
    } catch (error) {
      debugPrint('Gagal menyimpan data alarm tes: $error');
    }
  }

  RentalItem? _parse(Map<String, dynamic> row) {
    final selesaiRaw = row['waktu_selesai'];
    final mulaiRaw = row['waktu_mulai'];

    if (selesaiRaw == null || mulaiRaw == null) return null;

    final pelanggan = row['pelanggan'];
    final ps = row['ps'];

    String pick(dynamic map, String key, String fallback) {
      if (map is Map && map[key] != null) return map[key].toString();
      return fallback;
    }

    final pausedRaw = row['alarm_dijeda_pada'];

    return RentalItem(
      id: (row['id'] as num).toInt(),
      kode: row['kode_transaksi']?.toString() ?? '-',
      nama: pick(pelanggan, 'nama', 'Pelanggan'),
      nomorPs: pick(ps, 'nomor', 'PS'),
      jenisPs: pick(ps, 'jenis', '-'),
      durasiJam: (row['durasi_jam'] as num?)?.toInt() ?? 0,
      mulai: DateTime.parse(mulaiRaw.toString()).toLocal(),
      selesai: DateTime.parse(selesaiRaw.toString()).toLocal(),
      dijedaPada: pausedRaw == null
          ? null
          : DateTime.parse(pausedRaw.toString()).toLocal(),
    );
  }

  /// Menyamakan jadwal notifikasi Android dengan transaksi yang masih aktif.
  /// Error per transaksi dicatat, tetapi tidak menggagalkan pemuatan dashboard.
  Future<void> _syncDeviceNotifications(List<RentalItem> rentals) async {
    final now = DateTime.now();
    final keepAlarmIds = <int>{};

    for (final item in rentals) {
      try {
        if (item.paused) {
          await AlarmService.instance.cancelAlarm(item.id);
          continue;
        }

        // Alarm yang waktunya sudah tiba mungkin sudah memulai foreground
        // service native. Pertahankan sampai tombol Matikan Alarm ditekan.
        if (item.remaining(now) <= Duration.zero) {
          keepAlarmIds.add(item.id);
          continue;
        }

        await AlarmService.instance.scheduleAlarm(
          transaksiId: item.id,
          namaPelanggan: item.nama,
          nomorPs: item.nomorPs,
          jenisPs: item.jenisPs,
          durasiJam: item.durasiJam,
          waktuMulai: item.mulai,
          waktuSelesai: item.selesai,
        );

        keepAlarmIds.add(item.id);
      } catch (error) {
        debugPrint(
          'Gagal sinkronkan alarm native transaksi ${item.id}: $error',
        );
      }
    }

    // Hapus hanya jadwal masa depan yang sudah tidak memiliki transaksi aktif.
    // Alarm yang telah jatuh tempo tetap disimpan hingga dimatikan pengguna.
    await AlarmService.instance.retainScheduledAlarms(keepAlarmIds);
  }

  // =========================================================
  // TIMER
  // =========================================================

  void _tick() {
    final now = DateTime.now();
    final lastSweep = _lastExpirySweep;
    if (!_expirySweepRunning &&
        (lastSweep == null || now.difference(lastSweep).inSeconds >= 30)) {
      _completeExpiredRentals().then((finishedCount) {
        if (finishedCount > 0) _scheduleReload();
      });
    }

    if (items.isEmpty) return;
    notifyListeners();
    _checkFinished();
  }

  void _checkFinished() {
    final now = DateTime.now();

    for (final item in items) {
      if (item.paused) continue;
      if (item.remaining(now) > Duration.zero) continue;
      if (_announced.contains(item.alarmKey)) continue;

      _announced.add(item.alarmKey);
      _persistAnnounced();

      _finishedController.add(item);
    }
  }

  Future<void> _persistAnnounced() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Simpan 200 terakhir saja agar tidak membengkak.
      final list = _announced.toList();
      final trimmed =
          list.length > 200 ? list.sublist(list.length - 200) : list;

      await prefs.setStringList(_prefsKey, trimmed);
    } catch (error) {
      debugPrint('Gagal menyimpan riwayat alarm: $error');
    }
  }

  // =========================================================
  // AKSI
  // =========================================================

  /// Mematikan suara alarm dari popup "Rental selesai".
  Future<void> stopRinging(RentalItem item) async {
    await AlarmService.instance.stopAlarm(item.id);

    // Rental uji dihapus setelah alarmnya dimatikan.
    if (isTest(item)) {
      _testItems.removeWhere((e) => e.id == item.id);
      await _persistTestItems();
      items = items.where((e) => e.id != item.id).toList();
      notifyListeners();
    }
  }

  /// Membuat rental uji yang selesai dalam [seconds] detik.
  /// Tidak memakai database, sehingga alarm, popup, serta jeda/lanjut
  /// bisa dicoba tanpa membuat transaksi.
  Future<void> addTestRental({int seconds = 20}) async {
    await AlarmService.instance.requestPermissions();

    // Hindari memakai kembali ID alarm tes yang masih tersimpan.
    do {
      _testCounter++;
    } while (_testItems.any((item) => item.id == _testBaseId + _testCounter));

    final now = DateTime.now();

    final item = RentalItem(
      id: _testBaseId + _testCounter,
      kode: 'TES-$_testCounter',
      nama: 'Pelanggan Uji',
      nomorPs: 'PS TES',
      jenisPs: 'Simulasi',
      durasiJam: 0,
      mulai: now,
      selesai: now.add(Duration(seconds: seconds)),
      dijedaPada: null,
    );

    // Jadwalkan notifikasi sistem terlebih dahulu. Jika izin Android belum
    // tersedia, rental uji tidak ditampilkan sebagai alarm yang berhasil.
    await AlarmService.instance.scheduleAlarm(
      transaksiId: item.id,
      namaPelanggan: item.nama,
      nomorPs: item.nomorPs,
      jenisPs: item.jenisPs,
      durasiJam: item.durasiJam,
      waktuMulai: item.mulai,
      waktuSelesai: item.selesai,
      requireExact: true,
    );

    _testItems.add(item);
    await _persistTestItems();
    items = [...items, item];
    notifyListeners();
  }

  void _replaceTest(RentalItem updated) {
    final index = _testItems.indexWhere((e) => e.id == updated.id);
    if (index == -1) return;

    _testItems[index] = updated;
    unawaited(_persistTestItems());
    items = items.map((e) => e.id == updated.id ? updated : e).toList();
    notifyListeners();
  }

  Future<void> pause(RentalItem item) async {
    if (busyIds.contains(item.id)) return;

    if (isTest(item)) {
      await AlarmService.instance.cancelAlarm(item.id);

      _replaceTest(
        RentalItem(
          id: item.id,
          kode: item.kode,
          nama: item.nama,
          nomorPs: item.nomorPs,
          jenisPs: item.jenisPs,
          durasiJam: item.durasiJam,
          mulai: item.mulai,
          selesai: item.selesai,
          dijedaPada: DateTime.now(),
        ),
      );
      return;
    }

    busyIds.add(item.id);
    notifyListeners();

    try {
      await AlarmService.instance.pauseTransactionAlarm(
        transaksiId: item.id,
      );
      await reload();
    } finally {
      busyIds.remove(item.id);
      notifyListeners();
    }
  }

  Future<bool> resume(RentalItem item) async {
    if (busyIds.contains(item.id)) return false;

    if (isTest(item) && item.dijedaPada != null) {
      // Waktu jeda tidak dihitung: waktu selesai bergeser sebesar lama jeda.
      final newEnd = item.selesai.add(
        DateTime.now().difference(item.dijedaPada!),
      );

      // Jadwalkan ulang lebih dahulu. Jika Android menolak jadwal, kartu
      // tetap berstatus Dijeda sehingga pengguna masih bisa mencoba lagi.
      await AlarmService.instance.scheduleAlarm(
        transaksiId: item.id,
        namaPelanggan: item.nama,
        nomorPs: item.nomorPs,
        jenisPs: item.jenisPs,
        durasiJam: item.durasiJam,
        waktuMulai: item.mulai,
        waktuSelesai: newEnd,
        requireExact: true,
      );

      _replaceTest(
        RentalItem(
          id: item.id,
          kode: item.kode,
          nama: item.nama,
          nomorPs: item.nomorPs,
          jenisPs: item.jenisPs,
          durasiJam: item.durasiJam,
          mulai: item.mulai,
          selesai: newEnd,
          dijedaPada: null,
        ),
      );
      return true;
    }

    busyIds.add(item.id);
    notifyListeners();

    var localAlarmScheduled = false;
    try {
      final result = await AlarmService.instance.resumeTransactionAlarm(
        transaksiId: item.id,
        namaPelanggan: item.nama,
        nomorPs: item.nomorPs,
      );
      localAlarmScheduled = result['local_alarm_scheduled'] != false;
      await reload();
      return localAlarmScheduled;
    } finally {
      busyIds.remove(item.id);
      notifyListeners();
    }
  }
}
