import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_colors.dart';
import '../widgets/ios_widgets.dart';
import '../widgets/password_strength.dart';
import '../services/supabase_services.dart';
import '../widgets/top_alert.dart';
import 'login_screen.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final TextEditingController passwordController = TextEditingController();
  final TextEditingController confirmController = TextEditingController();

  bool isLoading = false;
  bool showPassword = false;
  bool showConfirm = false;

  @override
  void dispose() {
    passwordController.dispose();
    confirmController.dispose();
    super.dispose();
  }

  void _error(String message) {
    if (mounted) TopAlert.error(context, message);
  }

  Future<void> _savePassword() async {
    if (isLoading) return;
    final password = passwordController.text;
    final confirmation = confirmController.text;

    if (password.length < 8) {
      _error('Password baru minimal 8 karakter.');
      return;
    }
    if (password != confirmation) {
      _error('Konfirmasi password tidak sama.');
      return;
    }
    if (SupabaseService.client.auth.currentSession == null) {
      _error('Sesi pemulihan tidak aktif. Silakan minta kode OTP baru.');
      return;
    }

    setState(() => isLoading = true);
    try {
      await SupabaseService.updatePassword(newPassword: password);
      await SupabaseService.signOutAfterPasswordReset();

      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => IosAlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(CupertinoIcons.checkmark_circle, color: AppColors.success, size: 38),
              ),
              const SizedBox(height: 20),
              const Text(
                'Password Berhasil Diubah',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.text, fontSize: 19, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              const Text(
                'Password baru berhasil disimpan. Silakan login kembali menggunakan password baru.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.5),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute<void>(
                        builder: (_) => const LoginScreen(),
                      ),
                      (route) => false,
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  ),
                  child: const Text('Kembali ke Login', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      );
    } on AuthException catch (e) {
      if (mounted) _error('Password tidak dapat diperbarui: ${e.message}');
    } catch (e) {
      if (mounted) _error('Terjadi kesalahan saat mengubah password: $e');
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  InputDecoration _decoration(String hint, bool visible, VoidCallback toggle) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: AppColors.muted, fontSize: 14),
      prefixIcon: const Icon(CupertinoIcons.lock, color: AppColors.muted, size: 20),
      suffixIcon: IconButton(
        onPressed: isLoading ? null : toggle,
        icon: Icon(visible ? CupertinoIcons.eye_slash : CupertinoIcons.eye, color: AppColors.muted, size: 20),
      ),
      filled: true,
      fillColor: AppColors.surfaceLight,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: AppColors.border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconButton(
                onPressed: isLoading ? null : () => Navigator.pop(context),
                icon: const Icon(CupertinoIcons.back, color: AppColors.text),
                padding: EdgeInsets.zero,
                alignment: Alignment.centerLeft,
              ),
              const SizedBox(height: 8),
              // Logo sama besar dengan logo halaman Login (180 x 180).
              Center(
                child: Image.asset(
                  'assets/img/logo1.png',
                  width: 180,
                  height: 180,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 20),
              const Text('Buat Password Baru', style: TextStyle(color: AppColors.text, fontSize: 26, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              const Text(
                'Kode OTP berhasil diverifikasi. Sekarang buat password baru untuk akun Anda.',
                style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.6),
              ),
              const SizedBox(height: 30),
              const Text('Password Baru', style: TextStyle(color: AppColors.text, fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              TextField(
                controller: passwordController,
                enabled: !isLoading,
                obscureText: !showPassword,
                textInputAction: TextInputAction.next,
                decoration: _decoration('Masukkan password baru', showPassword, () => setState(() => showPassword = !showPassword)),
                style: const TextStyle(color: AppColors.text, fontSize: 14),
              ),
              PasswordStrengthMeter(controller: passwordController),
              const SizedBox(height: 20),
              const Text('Konfirmasi Password', style: TextStyle(color: AppColors.text, fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              TextField(
                controller: confirmController,
                enabled: !isLoading,
                obscureText: !showConfirm,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _savePassword(),
                decoration: _decoration('Masukkan ulang password baru', showConfirm, () => setState(() => showConfirm = !showConfirm)),
                style: const TextStyle(color: AppColors.text, fontSize: 14),
              ),
              const SizedBox(height: 14),
              const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(CupertinoIcons.info, color: AppColors.cyan, size: 17),
                  SizedBox(width: 8),
                  Expanded(child: Text('Password harus terdiri dari minimal 8 karakter.', style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.5))),
                ],
              ),
              const SizedBox(height: 30),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: isLoading ? null : _savePassword,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.5),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  ),
                  child: isLoading
                      ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator.adaptive(valueColor: AlwaysStoppedAnimation<Color>(Colors.white), strokeWidth: 2))
                      : const Text('Simpan Password Baru', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
