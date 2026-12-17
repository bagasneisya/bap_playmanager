/// Format tampilan waktu, durasi, dan rupiah.
class Fmt {
  Fmt._();

  static String _two(int v) => v.toString().padLeft(2, '0');

  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
  ];

  static const List<String> _days = [
    'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu',
  ];

  static DateTime _wib(DateTime t) =>
      t.toUtc().add(const Duration(hours: 7));

  /// Contoh: 09.13 WIB
  static String clockWib(DateTime t) {
    final w = _wib(t);
    return '${_two(w.hour)}.${_two(w.minute)} WIB';
  }

  /// Contoh: 25 Nov 2026
  static String date(DateTime t) {
    final w = _wib(t);
    return '${w.day} ${_months[w.month - 1]} ${w.year}';
  }

  /// Contoh: 25 Nov 2026 · 09.13 WIB
  static String dateTime(DateTime t) => '${date(t)} · ${clockWib(t)}';

  /// Contoh: Rabu, 25 Nov 2026
  static String dayDate(DateTime t) {
    final w = _wib(t);
    return '${_days[w.weekday - 1]}, ${date(t)}';
  }

  /// Contoh: 01:23:45
  static String countdown(Duration d) {
    if (d.isNegative) d = Duration.zero;
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    return '${_two(h)}:${_two(m)}:${_two(s)}';
  }

  /// Contoh: Rp120.000
  static String rupiah(num value) {
    final text = value.round().toString().replaceAllMapped(
          RegExp(r'\B(?=(\d{3})+(?!\d))'),
          (_) => '.',
        );
    return 'Rp$text';
  }
}
