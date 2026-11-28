import 'dart:async';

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
  final DateTime mulai;
  final DateTime selesai;
  final DateTime? dijedaPada;

  const RentalItem({
    required this.id,
    required this.kode,
    required this.nama,
    required this.nomorPs,
    required this.jenisPs,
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

  SupabaseClient get _supabase => Supabase.instance.client;

  List<RentalItem> items = [];
  bool loading = false;
  String? errorMessage;

  /// ID transaksi yang sedang diproses jeda/lanjut.
  final Set<int> busyIds = {};

  Timer? _ticker;
  Timer? _debounce;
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
    } catch (error) {
      debugPrint('Gagal membaca riwayat alarm: $error');
    }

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
  // MEMUAT DATA
  // =========================================================

  Future<void> reload() async {
    if (_supabase.auth.currentUser == null) return;

    loading = true;
    errorMessage = null;
    notifyListeners();

    try {
      final rows = await _supabase.from('transaksi').select('''
            id,
            kode_transaksi,
            waktu_mulai,
            waktu_selesai,
            alarm_dijeda_pada,
            pelanggan(nama),
            ps(nomor, jenis)
          ''').eq('status', 'Berlangsung').order('waktu_selesai');

      items = List<Map<String, dynamic>>.from(rows)
          .map(_parse)
          .whereType<RentalItem>()
          .toList();
    } catch (error) {
      debugPrint('Gagal memuat rental berlangsung: $error');
      errorMessage = 'Gagal memuat rental berlangsung.';
    } finally {
      loading = false;
      notifyListeners();
    }

    _checkFinished();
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
      mulai: DateTime.parse(mulaiRaw.toString()).toLocal(),
      selesai: DateTime.parse(selesaiRaw.toString()).toLocal(),
      dijedaPada: pausedRaw == null
          ? null
          : DateTime.parse(pausedRaw.toString()).toLocal(),
    );
  }

  // =========================================================
  // TIMER
  // =========================================================

  void _tick() {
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
  }

  Future<void> pause(RentalItem item) async {
    if (busyIds.contains(item.id)) return;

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

  Future<void> resume(RentalItem item) async {
    if (busyIds.contains(item.id)) return;

    busyIds.add(item.id);
    notifyListeners();

    try {
      await AlarmService.instance.resumeTransactionAlarm(
        transaksiId: item.id,
        namaPelanggan: item.nama,
        nomorPs: item.nomorPs,
      );
      await reload();
    } finally {
      busyIds.remove(item.id);
      notifyListeners();
    }
  }
}
