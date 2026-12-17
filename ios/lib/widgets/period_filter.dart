import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_colors.dart';
import 'ios_widgets.dart';

// =========================================================
// RENTANG PERIODE (HARI / MINGGU / BULAN / TAHUN)
// =========================================================

/// Menghitung rentang waktu sesuai periode yang dipilih,
/// dengan aturan yang sama seperti halaman Keuangan Rental.
class PeriodRange {
  PeriodRange._();

  static const String all = 'Semua';
  static const List<String> periods = ['Hari', 'Minggu', 'Bulan', 'Tahun'];

  static DateTime start(String period, DateTime date) {
    switch (period) {
      case 'Minggu':
        final day = DateTime(date.year, date.month, date.day);
        return day.subtract(Duration(days: day.weekday - 1));
      case 'Bulan':
        return DateTime(date.year, date.month);
      case 'Tahun':
        return DateTime(date.year);
      default:
        return DateTime(date.year, date.month, date.day);
    }
  }

  /// Batas akhir (eksklusif).
  static DateTime end(String period, DateTime date) {
    final from = start(period, date);

    switch (period) {
      case 'Minggu':
        return from.add(const Duration(days: 7));
      case 'Bulan':
        return DateTime(date.year, date.month + 1);
      case 'Tahun':
        return DateTime(date.year + 1);
      default:
        return from.add(const Duration(days: 1));
    }
  }

  /// Apakah [value] berada pada periode terpilih.
  /// Periode "Semua" selalu lolos.
  static bool contains(String period, DateTime date, dynamic value) {
    if (period == all) return true;
    if (value == null) return false;

    final parsed = DateTime.tryParse(value.toString())?.toLocal();

    if (parsed == null) return false;

    return !parsed.isBefore(start(period, date)) &&
        parsed.isBefore(end(period, date));
  }

  static String label(String period, DateTime date) {
    switch (period) {
      case 'Minggu':
        final first = start(period, date);
        final last = end(period, date).subtract(const Duration(days: 1));

        return '${first.day} ${kBulanPanjang[first.month - 1]}'
            ' - ${last.day} ${kBulanPanjang[last.month - 1]} ${last.year}';
      case 'Bulan':
        return '${kBulanPanjang[date.month - 1]} ${date.year}';
      case 'Tahun':
        return '${date.year}';
      case all:
        return 'Semua tanggal';
      default:
        return '${date.day} ${kBulanPanjang[date.month - 1]} ${date.year}';
    }
  }

  static String fullDate(DateTime date) {
    return '${kHari[date.weekday - 1]}, ${date.day} '
        '${kBulanPanjang[date.month - 1]} ${date.year}';
  }
}

// =========================================================
// BAR FILTER PERIODE + TANGGAL
// =========================================================

/// Pilihan Hari / Minggu / Bulan / Tahun lengkap dengan pemilih
/// tanggal, sama seperti di halaman Keuangan Rental.
class PeriodFilterBar extends StatelessWidget {
  final String period;
  final DateTime date;
  final bool allowAll;
  final ValueChanged<String> onPeriodChanged;
  final ValueChanged<DateTime> onDateChanged;

  const PeriodFilterBar({
    super.key,
    required this.period,
    required this.date,
    required this.onPeriodChanged,
    required this.onDateChanged,
    this.allowAll = true,
  });

  Future<void> _pickDate(BuildContext context) async {
    final today = DateTime.now();

    final picked = await showIosDatePicker(
      context,
      initialDate: date.isAfter(today) ? today : date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      title: 'Pilih Tanggal',
    );

    if (picked != null) {
      onDateChanged(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = [
      if (allowAll) PeriodRange.all,
      ...PeriodRange.periods,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IosSegmented(
          options: options,
          value: period,
          height: 38,
          fontSize: 11,
          onChanged: onPeriodChanged,
        ),
        if (period != PeriodRange.all) ...[
          const SizedBox(height: 10),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _pickDate(context),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 13,
              ),
              decoration: BoxDecoration(
                color: AppColors.surfaceLight,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const Icon(
                    CupertinoIcons.calendar,
                    color: AppColors.cyan,
                    size: 19,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      PeriodRange.label(period, date),
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Icon(
                    CupertinoIcons.chevron_down,
                    color: AppColors.muted,
                    size: 15,
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// =========================================================
// KOLOM TANGGAL DI POPUP (OTOMATIS HARI INI, TERKUNCI)
// =========================================================

/// Kolom tanggal untuk popup tambah pengeluaran / transfer saldo.
/// Tanggal otomatis hari ini dan TIDAK bisa diubah. Menampilkan minggu,
/// bulan, serta tahun tempat catatan itu akan masuk.
class ScheduleDateField extends StatelessWidget {
  final DateTime date;

  // Dipertahankan agar pemanggil lama tetap kompatibel; diabaikan
  // karena tanggal terkunci.
  final ValueChanged<DateTime>? onChanged;
  final bool enabled;

  const ScheduleDateField({
    super.key,
    required this.date,
    this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final weekStart = PeriodRange.start('Minggu', date);
    final weekEnd = PeriodRange.end('Minggu', date)
        .subtract(const Duration(days: 1));

    final weekLabel = '${weekStart.day} ${kBulanPendek[weekStart.month - 1]}'
        ' - ${weekEnd.day} ${kBulanPendek[weekEnd.month - 1]}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: 15,
            vertical: 14,
          ),
          decoration: BoxDecoration(
            color: AppColors.surfaceLight,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              const Icon(
                CupertinoIcons.calendar,
                color: AppColors.cyan,
                size: 19,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  PeriodRange.fullDate(date),
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Icon(
                CupertinoIcons.lock,
                color: AppColors.muted,
                size: 15,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Otomatis tercatat pada hari ini, minggu $weekLabel, '
          'bulan ${kBulanPanjang[date.month - 1]} ${date.year}, '
          'dan tahun ${date.year}. Tanggal tidak dapat diubah.',
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 11,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}

// =========================================================
// PENCATATAN TANGGAL (BACKDATE)
// =========================================================

class DateStamp {
  DateStamp._();

  static bool isToday(DateTime date) {
    final now = DateTime.now();

    return date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
  }

  /// Menggabungkan tanggal pilihan dengan jam saat ini.
  static DateTime combine(DateTime date) {
    final now = DateTime.now();

    return DateTime(
      date.year,
      date.month,
      date.day,
      now.hour,
      now.minute,
      now.second,
    );
  }

  static String iso(DateTime date) {
    return combine(date).toUtc().toIso8601String();
  }

  /// Untuk catatan yang disimpan lewat fungsi database (RPC):
  /// setelah tersimpan, kolom created_at baris terbaru diubah ke tanggal
  /// pilihan. Mengembalikan false bila gagal (mis. izin database).
  static Future<bool> applyToLatestRow(
    SupabaseClient supabase, {
    required String table,
    required Map<String, dynamic> match,
    required DateTime date,
  }) async {
    if (isToday(date)) return true;

    try {
      var query = supabase.from(table).select('id');

      match.forEach((key, value) {
        query = query.eq(key, value);
      });

      final row = await query
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (row == null) return false;

      await supabase
          .from(table)
          .update({'created_at': iso(date)}).eq('id', row['id']);

      return true;
    } catch (_) {
      return false;
    }
  }
}
