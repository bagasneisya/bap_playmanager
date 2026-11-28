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
              padding: const EdgeInsets.symmetric(
                horizontal: 17,
                vertical: 16,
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
                  const SizedBox(width: 8),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (identical(_entry, entry)) {
                        dismiss();
                      }
                    },
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(
                        CupertinoIcons.xmark,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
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

    _timer = Timer(
      const Duration(seconds: 4),
      () {
        if (identical(_entry, entry)) {
          dismiss();
        }
      },
    );
  }
}
