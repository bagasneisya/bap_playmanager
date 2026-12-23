import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_colors.dart';
import '../services/supabase_services.dart';
import '../widgets/top_alert.dart';
import 'change_password_screen.dart';

class ResetPasswordScreen extends StatefulWidget {
  final String email;

  const ResetPasswordScreen({
    super.key,
    required this.email,
  });

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  static const int _otpCodeLength = 6;
  // Controller untuk membaca kode OTP.
  final TextEditingController otpController = TextEditingController();

  bool isLoading = false;
  bool isResending = false;

  // Jeda sebelum pengguna dapat meminta OTP baru.
  int remainingSeconds = 60;
  Timer? resendTimer;

  @override
  void initState() {
    super.initState();
    _startResendCountdown();
  }

  @override
  void dispose() {
    resendTimer?.cancel();
    otpController.dispose();
    super.dispose();
  }

  // Menampilkan pesan kesalahan.
  void _showError(String message) {
    if (mounted) {
      TopAlert.error(context, message);
    }
  }

  // Menjalankan hitung mundur kirim ulang OTP.
  void _startResendCountdown() {
    resendTimer?.cancel();

    resendTimer = Timer.periodic(
      const Duration(seconds: 1),
      (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }

        if (remainingSeconds <= 1) {
          timer.cancel();
          setState(() => remainingSeconds = 0);
        } else {
          setState(() => remainingSeconds--);
        }
      },
    );
  }

  // Meminta Supabase mengirim ulang OTP.
  Future<void> _resendOtp() async {
    if (isLoading || isResending || remainingSeconds > 0) {
      return;
    }

    setState(() => isResending = true);

    try {
      await SupabaseService.sendPasswordResetOtp(
        email: widget.email,
      );

      if (!mounted) return;

      setState(() {
        isResending = false;
        remainingSeconds = 60;
      });

      _startResendCountdown();

      TopAlert.success(
        context,
        'Kode OTP berhasil diminta. Periksa email dan folder spam.',
      );
    } on AuthException catch (error) {
      if (!mounted) return;

      setState(() => isResending = false);

      _showError(
        'Gagal mengirim ulang OTP: ${error.message}',
      );
    } catch (error) {
      if (!mounted) return;

      setState(() => isResending = false);

      _showError(
        'Tidak dapat mengirim ulang OTP. '
        'Periksa koneksi dan konfigurasi email Supabase.',
      );

      debugPrint('Resend OTP error: $error');
    }
  }

  // Memeriksa 6 angka lalu memverifikasi OTP ke Supabase.
  Future<void> _verifyOtp() async {
    if (isLoading) return;

    final token = otpController.text.trim();

    // OTP harus tepat 6 angka.
    if (!RegExp(r'^\d{6}$').hasMatch(token)) {
      _showError(
        'Masukkan kode OTP yang terdiri dari 6 angka.',
      );
      return;
    }

    setState(() => isLoading = true);

    try {
      final response = await SupabaseService.verifyPasswordResetOtp(
        email: widget.email,
        token: token,
      );

      // Memastikan Supabase memberikan sesi pemulihan.
      if (response.user == null || response.session == null) {
        throw StateError(
          'Supabase tidak memberikan sesi pemulihan yang valid.',
        );
      }

      if (!mounted) return;

      // OTP valid, lanjut ke halaman password baru.
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => const ChangePasswordScreen(),
        ),
      );
    } on AuthException catch (error) {
      if (!mounted) return;

      final message = error.message.toLowerCase();

      if (message.contains('token') ||
          message.contains('otp') ||
          message.contains('expired')) {
        _showError(
          'Kode OTP salah atau sudah kedaluwarsa. '
          'Periksa kembali kode yang dikirim.',
        );
      } else {
        _showError(
          'Verifikasi OTP gagal: ${error.message}',
        );
      }
    } catch (error) {
      if (!mounted) return;

      _showError('Verifikasi OTP gagal: $error');
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 16,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 32,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: 460,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Tombol kembali ke halaman lupa password.
                        Align(
                          alignment: Alignment.centerLeft,
                          child: IconButton(
                            onPressed: isLoading || isResending
                                ? null
                                : () => Navigator.pop(context),
                            icon: const Icon(
                              CupertinoIcons.back,
                              color: AppColors.text,
                            ),
                            tooltip: 'Kembali',
                          ),
                        ),

                        const SizedBox(height: 8),

                        // Logo sama besar dengan logo halaman Login.
                        Center(
                          child: Image.asset(
                            'assets/img/logo1.png',
                            width: 180,
                            height: 180,
                            fit: BoxFit.contain,
                          ),
                        ),

                        const SizedBox(height: 20),

                        // Judul halaman OTP.
                        const Text(
                          'Verifikasi OTP',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.text,
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 10),

                        const Text(
                          'Masukkan 6 angka kode verifikasi '
                          'yang kami kirim ke alamat email berikut.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 13,
                            height: 1.6,
                          ),
                        ),

                        const SizedBox(height: 12),

                        // Menampilkan alamat email tujuan.
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceLight,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: AppColors.border,
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                CupertinoIcons.mail,
                                color: AppColors.muted,
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  widget.email,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: AppColors.text,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 28),

                        // Kartu input OTP.
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color:
                                AppColors.surfaceLight.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: AppColors.border,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'Kode OTP',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.text,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),

                              const SizedBox(height: 14),

                              // Satu angka satu kotak (6 digit).
                              _OtpBoxes(
                                controller: otpController,
                                length: _otpCodeLength,
                                enabled: !isLoading,
                                onSubmitted: _verifyOtp,
                              ),

                              const SizedBox(height: 4),

                              const Text(
                                'Kode terdiri dari 6 angka.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 18),

                        // Tombol untuk meminta OTP baru.
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Flexible(
                              child: Text(
                                'Belum menerima kode?',
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            TextButton(
                              onPressed: isLoading ||
                                      isResending ||
                                      remainingSeconds > 0
                                  ? null
                                  : _resendOtp,
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 8,
                                ),
                              ),
                              child: isResending
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator.adaptive(
strokeWidth: 2,
                                      ),
                                    )
                                  : Text(
                                      remainingSeconds > 0
                                          ? 'Kirim ulang '
                                              '(${remainingSeconds}s)'
                                          : 'Kirim ulang',
                                      style: TextStyle(
                                        color: remainingSeconds > 0
                                            ? AppColors.muted
                                            : AppColors.cyan,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 14),

                        // Tombol utama verifikasi OTP.
                        SizedBox(
                          width: double.infinity,
                          height: 54,
                          child: ElevatedButton(
                            onPressed: isLoading ? null : _verifyOtp,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor:
                                  AppColors.primary.withValues(
                                alpha: 0.5,
                              ),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                            ),
                            child: isLoading
                                ? const SizedBox(
                                    height: 22,
                                    width: 22,
                                    child: CircularProgressIndicator.adaptive(
                                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text(
                                    'Verifikasi OTP',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                        ),

                        const SizedBox(height: 24),

                        const Text(
                          'BAP PlayManager • Keamanan Akun',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Kolom OTP: satu angka per kotak. Di belakangnya ada kolom teks
/// transparan yang menerima ketikan (termasuk tempel kode dari keyboard).
class _OtpBoxes extends StatefulWidget {
  final TextEditingController controller;
  final int length;
  final bool enabled;
  final VoidCallback? onSubmitted;

  const _OtpBoxes({
    required this.controller,
    required this.length,
    required this.enabled,
    this.onSubmitted,
  });

  @override
  State<_OtpBoxes> createState() => _OtpBoxesState();
}

class _OtpBoxesState extends State<_OtpBoxes> {
  final FocusNode focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
    focusNode.addListener(_refresh);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    focusNode.removeListener(_refresh);
    focusNode.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.controller.text;
    final focused = focusNode.hasFocus;

    // Kotak aktif = posisi angka berikutnya (atau kotak terakhir jika penuh).
    final activeIndex =
        text.length >= widget.length ? widget.length - 1 : text.length;

    const gap = 8.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 300.0;
        final boxWidth = ((availableWidth - gap * (widget.length - 1)) /
                widget.length)
            .clamp(30.0, 48.0)
            .toDouble();
        final rowWidth = boxWidth * widget.length +
            gap * (widget.length - 1);

        return Center(
          child: SizedBox(
            width: rowWidth,
            height: 54,
            child: Stack(
              children: [
              IgnorePointer(
                child: Row(
                  children: List.generate(widget.length, (index) {
                    final hasDigit = index < text.length;
                    final active = focused && index == activeIndex;

                    return Padding(
                      padding: EdgeInsets.only(
                        right: index == widget.length - 1 ? 0 : gap,
                      ),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        width: boxWidth,
                        height: 54,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: active
                                ? AppColors.cyan
                                : hasDigit
                                    ? AppColors.primary.withValues(alpha: 0.7)
                                    : AppColors.border,
                            width: active ? 2 : 1,
                          ),
                        ),
                        child: Text(
                          hasDigit ? text[index] : '',
                          style: const TextStyle(
                            color: AppColors.text,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),

              // Kolom input transparan yang menutupi semua kotak.
              Positioned.fill(
                child: TextField(
                  controller: widget.controller,
                  focusNode: focusNode,
                  enabled: widget.enabled,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(widget.length),
                  ],
                  onSubmitted: (_) => widget.onSubmitted?.call(),
                  enableInteractiveSelection: false,
                  showCursor: false,
                  cursorColor: Colors.transparent,
                  style: const TextStyle(color: Colors.transparent),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    counterText: '',
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
            ],
            ),
          ),
        );
      },
    );
  }
}
