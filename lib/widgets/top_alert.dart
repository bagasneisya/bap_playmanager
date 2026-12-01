import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/app_colors.dart';

class TopAlert {
  TopAlert._();

  static OverlayEntry? _entry;
  static Timer? _timer;

  static const Color _errorColor = Color(0xFFEF3027);

  // =========================================================
  // NOTIFIKASI GAGAL
  // =========================================================

  static void error(
    BuildContext context,
    String message,
  ) {
    _show(
      context,
      message,
      backgroundColor: _errorColor,
      icon: CupertinoIcons.exclamationmark_circle,
    );
  }

  // =========================================================
  // NOTIFIKASI BERHASIL
  // =========================================================

  static void success(
    BuildContext context,
    String message,
  ) {
    _show(
      context,
      message,
      backgroundColor: AppColors.primary,
      icon: CupertinoIcons.checkmark_circle,
    );
  }

  // =========================================================
  // NOTIFIKASI OTOMATIS (BIRU = BERHASIL, MERAH = GAGAL/PERINGATAN)
  // =========================================================

  static void auto(
    BuildContext context,
    String message,
  ) {
    final text = message.toLowerCase();

    const successWords = [
      'berhasil',
      'tersimpan',
      'diperbarui',
      'dihapus',
      'dijadwalkan',
      'dijeda',
      'dilanjutkan',
      'dikirim',
    ];

    const failWords = [
      'gagal',
      'tidak',
      'belum',
      'wajib',
      'salah',
      'harus',
      'pilih ',
      'isi ',
      'masukkan',
      'error',
      'kesalahan',
    ];

    final isSuccess = successWords.any(text.contains) &&
        !failWords.any(text.contains);

    if (isSuccess) {
      success(context, message);
    } else {
      error(context, message);
    }
  }

  // =========================================================
  // NOTIFIKASI UMUM
  // =========================================================

  static void show(
    BuildContext context,
    String message,
  ) {
    error(context, message);
  }

  // =========================================================
  // KOMPATIBILITAS DENGAN SNACKBAR LAMA
  // =========================================================

  static void showSnackBar(
    BuildContext context,
    SnackBar snackBar,
  ) {
    final content = snackBar.content;

    String message;

    if (content is Text && content.data != null) {
      message = content.data!;
    } else {
      message = 'Terjadi kesalahan. Silakan coba lagi.';
    }

    error(context, message);
  }

  // =========================================================
  // TUTUP NOTIFIKASI
  // =========================================================

  static void dismiss() {
    _timer?.cancel();
    _timer = null;

    final oldEntry = _entry;
    _entry = null;

    if (oldEntry != null && oldEntry.mounted) {
      oldEntry.remove();
    }
  }

  // =========================================================
  // TAMPILKAN NOTIFIKASI
  // =========================================================

  static void _show(
    BuildContext context,
    String message, {
    required Color backgroundColor,
    required IconData icon,
  }) {
    if (!context.mounted) return;

    // Pastikan hanya ada satu notifikasi aktif. Notifikasi sebelumnya dan
    // timer-nya dibersihkan sebelum notifikasi baru ditampilkan.
    dismiss();

    final overlay = Overlay.maybeOf(
      context,
      rootOverlay: true,
    );

    if (overlay == null) return;

    late final OverlayEntry entry;

    entry = OverlayEntry(
      builder: (overlayContext) {
        final topPadding = MediaQuery.of(overlayContext).viewPadding.top;

        return Positioned(
          top: topPadding + 12,
          left: 16,
          right: 16,
          child: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.only(
                left: 17,
                top: 14,
                right: 8,
                bottom: 14,
              ),
              decoration: BoxDecoration(
                color: backgroundColor,
                borderRadius: BorderRadius.circular(18),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black38,
                    blurRadius: 15,
                    offset: Offset(0, 5),
                  ),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    color: Colors.white,
                    size: 25,
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Text(
                      message,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 4),
                  // IconButton menyediakan area sentuh yang cukup besar dan
                  // menerima aksi tekan secara konsisten pada OverlayEntry.
                  IconButton(
                    tooltip: 'Tutup notifikasi',
                    onPressed: dismiss,
                    icon: const Icon(
                      CupertinoIcons.xmark,
                      color: Colors.white,
                      size: 22,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 44,
                      height: 44,
                    ),
                    visualDensity: VisualDensity.standard,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    _entry = entry;
    overlay.insert(entry);

    // Auto-dismiss tetap aktif walaupun pengguna tidak menekan tombol X.
    _timer = Timer(const Duration(seconds: 4), () {
      if (identical(_entry, entry)) {
        dismiss();
      }
    });
  }
}
