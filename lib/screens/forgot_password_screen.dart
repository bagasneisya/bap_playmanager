import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_colors.dart';
import '../services/supabase_services.dart';
import '../widgets/top_alert.dart';
import 'reset_password_screen.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final TextEditingController emailController = TextEditingController();

  bool isLoading = false;

  @override
  void dispose() {
    emailController.dispose();
    super.dispose();
  }

  // Menampilkan notifikasi error.
  void _showError(String message) {
    if (!mounted) return;
    TopAlert.error(context, message);
  }

  // Memeriksa format email.
  bool _isValidEmail(String email) {
    return RegExp(
      r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
    ).hasMatch(email);
  }

  // Mengirim OTP pemulihan password melalui Supabase.
  Future<void> sendResetRequest() async {
    if (isLoading) return;

    final email = emailController.text.trim();

    if (email.isEmpty) {
      _showError('Masukkan alamat email terlebih dahulu.');
      return;
    }

    if (!_isValidEmail(email)) {
      _showError('Masukkan alamat email yang valid.');
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      await SupabaseService.sendPasswordResetOtp(
        email: email,
      );

      if (!mounted) return;

      // Membuka halaman verifikasi OTP.
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ResetPasswordScreen(
            email: email,
          ),
        ),
      );
    } on AuthException catch (error) {
      if (!mounted) return;

      final message = error.message.toLowerCase();

      if (message.contains('security purposes') ||
          message.contains('after') ||
          message.contains('rate limit')) {
        _showError(
          'Tunggu sebentar sebelum meminta kode OTP lagi.',
        );
      } else {
        // Membaca pesan error dari server jika berbentuk JSON.
        final rawMessage = error.message;
        String serverMessage = rawMessage;
        String? serverCode;

        try {
          final decoded = jsonDecode(rawMessage);

          if (decoded is Map<String, dynamic>) {
            serverMessage = decoded['message']?.toString() ?? rawMessage;
            serverCode = decoded['code']?.toString();
          }
        } catch (_) {
          // Jika bukan JSON, gunakan pesan asli.
        }

        debugPrint('Password recovery error code: $serverCode');
        debugPrint('Password recovery error: $serverMessage');

        if (serverCode == 'unexpected_failure' ||
            serverMessage.toLowerCase().contains(
                  'sending recovery email',
                )) {
          _showError(
            'Supabase gagal mengirim email OTP. Periksa pengaturan '
            'SMTP dan template Reset Password di Supabase.',
          );
        } else {
          _showError('Gagal mengirim OTP: $serverMessage');
        }
      }
    } catch (error, stackTrace) {
      debugPrint('Send OTP Error: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        _showError(
          'Tidak dapat mengirim kode OTP. '
          'Periksa koneksi dan pengaturan email.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  // Mengatur tampilan input email.
  InputDecoration inputDecoration({
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        color: AppColors.muted,
        fontSize: 14,
      ),
      prefixIcon: Icon(
        icon,
        color: AppColors.muted,
        size: 20,
      ),
      filled: true,
      fillColor: AppColors.surfaceLight,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 17,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: AppColors.border,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: AppColors.primary,
          width: 1.5,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: 26,
            vertical: 20,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Tombol kembali di bagian atas.
              IconButton(
                onPressed: isLoading ? null : () => Navigator.pop(context),
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: AppColors.text,
                ),
                padding: EdgeInsets.zero,
                alignment: Alignment.centerLeft,
              ),

              const SizedBox(height: 42),

              // Logo disamakan dengan ukuran logo halaman Login.
              Center(
                child: Image.asset(
                  'assets/img/logo1.png',
                  width: 180,
                  height: 180,
                  fit: BoxFit.contain,
                ),
              ),

              const SizedBox(height: 24),

              // Judul halaman.
              const Text(
                'Lupa Password?',
                style: TextStyle(
                  color: AppColors.text,
                  fontSize: 27,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 12),

              const Text(
                'Masukkan alamat email akun Admin atau Kasir. '
                'Kami akan mengirimkan kode OTP untuk '
                'membuat password baru.',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 14,
                  height: 1.6,
                ),
              ),

              const SizedBox(height: 34),

              // Label email.
              const Text(
                'Alamat Email',
                style: TextStyle(
                  color: AppColors.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),

              const SizedBox(height: 10),

              // Input email.
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                autocorrect: false,
                enableSuggestions: false,
                enabled: !isLoading,
                onSubmitted: (_) {
                  if (!isLoading) {
                    sendResetRequest();
                  }
                },
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 14,
                ),
                decoration: inputDecoration(
                  hint: 'Masukkan email terdaftar',
                  icon: Icons.email_outlined,
                ),
              ),

              const SizedBox(height: 26),

              // Tombol kirim OTP.
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: isLoading ? null : sendResetRequest,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                        AppColors.primary.withValues(alpha: 0.5),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: isLoading
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          'Kirim Kode OTP',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),

              const SizedBox(height: 28),

              const Center(
                child: Text(
                  'Kode verifikasi akan dikirim ke email akun Anda.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // Tombol kembali ke Login yang dibuat lebih jelas.
              SizedBox(
                width: double.infinity,
                height: 52,
                child: OutlinedButton.icon(
                  onPressed: isLoading ? null : () => Navigator.pop(context),
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    size: 18,
                  ),
                  label: const Text(
                    'Kembali ke Login',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.text,
                    side: const BorderSide(
                      color: AppColors.border,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
