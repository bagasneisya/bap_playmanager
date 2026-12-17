import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Standar tampilan halaman Admin.
/// Dipakai oleh Keuangan Rental, Riwayat Keuangan, Data PS, dan Akun Admin
/// agar ukuran font, ketebalan, dan jarak antarelemen konsisten.
class PageStyle {
  PageStyle._();

  // ---------------------------------------------------------
  // JARAK
  // ---------------------------------------------------------

  /// Padding kiri/kanan halaman.
  static const double horizontalPadding = 20;

  /// Jarak antara judul dan subtitle.
  static const double titleSubtitleGap = 4;

  /// Jarak antara header halaman dan konten pertama.
  static const double headerBottomGap = 14;

  /// Jarak antarbagian/kartu.
  static const double sectionGap = 16;

  /// Jarak antara label dan kolom isian.
  static const double labelGap = 6;

  // ---------------------------------------------------------
  // TEKS
  // ---------------------------------------------------------

  /// Judul halaman.
  static const TextStyle title = TextStyle(
    color: AppColors.text,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.3,
  );

  /// Subtitle halaman.
  static const TextStyle subtitle = TextStyle(
    color: AppColors.muted,
    fontSize: 12,
    fontWeight: FontWeight.w400,
  );

  /// Judul bagian/kartu.
  static const TextStyle sectionTitle = TextStyle(
    color: AppColors.text,
    fontSize: 14,
    fontWeight: FontWeight.w700,
  );

  /// Teks isi.
  static const TextStyle body = TextStyle(
    color: AppColors.text,
    fontSize: 12,
    fontWeight: FontWeight.w400,
  );

  /// Label kolom isian.
  static const TextStyle label = TextStyle(
    color: AppColors.muted,
    fontSize: 11,
    fontWeight: FontWeight.w600,
  );

  /// Keterangan / catatan kecil.
  static const TextStyle caption = TextStyle(
    color: AppColors.muted,
    fontSize: 10,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );

  /// Teks tombol.
  static const TextStyle button = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
  );
}
