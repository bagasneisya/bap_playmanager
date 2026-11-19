import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../services/supabase_services.dart';
import 'forgot_password_screen.dart';
import 'admin/admin_navigation.dart';
import 'kasir/kasir_navigation.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  String selectedRole = 'Admin';
  bool isPasswordVisible = false;
  bool isLoading = false;

  final TextEditingController emailController =
      TextEditingController(text: 'admin.bap@gmail.com');

  final TextEditingController passwordController = TextEditingController();

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.surfaceLight,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // Mengganti pilihan role dan email akun.
  Widget _roleButton(String role) {
    final selected = selectedRole == role;

    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            selectedRole = role;
            emailController.text =
                role == 'Admin' ? 'admin.bap@gmail.com' : 'kasir.bap@gmail.com';
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            role,
            style: TextStyle(
              color: selected ? Colors.white : AppColors.muted,
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(String text) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.text,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      suffixIcon: suffixIcon,
    );
  }

  Widget _decorationLines() {
    return SizedBox(
      width: 230,
      height: 170,
      child: Stack(
        children: List.generate(7, (index) {
          return Positioned(
            left: index * 24.0,
            child: Container(
              width: 1,
              height: 170,
              color: const Color(0xFF10243B).withValues(alpha: 0.65),
            ),
          );
        }),
      ),
    );
  }

  // PROSES LOGIN SUPABASE
  Future<void> _login() async {
    if (isLoading) return;

    final email = emailController.text.trim();
    final password = passwordController.text;

    if (email.isEmpty) {
      _showMessage('Email wajib diisi.');
      return;
    }

    if (password.isEmpty) {
      _showMessage('Password wajib diisi.');
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      // 1. Login menggunakan email dan password.
      await SupabaseService.login(
        email: email,
        password: password,
      );

      // 2. Mengambil profil pengguna dari tabel profiles.
      final profile = await SupabaseService.getUserProfile();

      if (!mounted) return;

      // 3. Memastikan profil tersedia.
      if (profile == null) {
        await SupabaseService.logout();

        _showMessage(
          'Profil akun tidak ditemukan. Hubungi Admin.',
        );

        return;
      }

      // 4. Membaca role dari database.
      final String databaseRole =
          profile['role']?.toString().toLowerCase() ?? '';

      // 5. Memeriksa kecocokan role dengan pilihan login.
      final String selectedRoleValue = selectedRole.toLowerCase();

      if (databaseRole != selectedRoleValue) {
        await SupabaseService.logout();

        _showMessage(
          'Akun ini bukan akun $selectedRole. '
          'Silakan pilih role yang sesuai.',
        );

        return;
      }

      if (!mounted) return;

      // 6. Mengarahkan pengguna sesuai role.
      if (databaseRole == 'admin') {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (context) => const AdminNavigation(),
          ),
          (route) => false,
        );
      } else if (databaseRole == 'kasir') {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (context) => const KasirNavigation(),
          ),
          (route) => false,
        );
      } else {
        await SupabaseService.logout();

        _showMessage(
          'Role akun tidak dikenali.',
        );
      }
    } catch (error) {
      debugPrint('Login Error: $error');

      _showMessage(
        'Login gagal. Periksa email, password, '
        'dan koneksi internet.',
      );
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  // MEMBUKA HALAMAN LUPA PASSWORD
  void _openForgotPassword() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const ForgotPasswordScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: AppColors.background,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: AppColors.background,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Stack(
          children: [
            Positioned(
              top: -65,
              left: -75,
              child: Transform.rotate(
                angle: -0.55,
                child: _decorationLines(),
              ),
            ),
            Positioned(
              bottom: -75,
              right: -85,
              child: Transform.rotate(
                angle: -0.55,
                child: _decorationLines(),
              ),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 30,
                      vertical: 12,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight - 24,
                      ),
                      child: IntrinsicHeight(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: 32),
                            Center(
                              child: Image.asset(
                                'assets/img/logo1.png',
                                width: 180,
                                height: 180,
                                fit: BoxFit.contain,
                              ),
                            ),
                            const SizedBox(height: 27),
                            const Text(
                              'Selamat Datang',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.text,
                                fontSize: 25,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 7),
                            const Text(
                              'Masuk untuk mulai mengelola rental.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 29),
                            _label('Masuk sebagai'),
                            const SizedBox(height: 10),
                            Container(
                              height: 43,
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppColors.border,
                                ),
                              ),
                              child: Row(
                                children: [
                                  _roleButton('Admin'),
                                  _roleButton('Kasir'),
                                ],
                              ),
                            ),
                            const SizedBox(height: 19),
                            _label('Email'),
                            const SizedBox(height: 8),
                            TextField(
                              controller: emailController,
                              keyboardType: TextInputType.emailAddress,
                              style: const TextStyle(
                                color: AppColors.text,
                                fontSize: 13,
                              ),
                              decoration: _inputDecoration(
                                hint: 'Masukkan email',
                                suffixIcon: const Icon(
                                  Icons.person_outline_rounded,
                                  color: AppColors.muted,
                                  size: 19,
                                ),
                              ),
                            ),
                            const SizedBox(height: 17),
                            _label('Password'),
                            const SizedBox(height: 8),
                            TextField(
                              controller: passwordController,
                              obscureText: !isPasswordVisible,
                              onSubmitted: (_) => _login(),
                              style: const TextStyle(
                                color: AppColors.text,
                                fontSize: 13,
                              ),
                              decoration: _inputDecoration(
                                hint: 'Masukkan password',
                                suffixIcon: IconButton(
                                  onPressed: () {
                                    setState(() {
                                      isPasswordVisible = !isPasswordVisible;
                                    });
                                  },
                                  icon: Icon(
                                    isPasswordVisible
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    color: AppColors.muted,
                                    size: 19,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: _openForgotPassword,
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: const Text(
                                  'Lupa password?',
                                  style: TextStyle(
                                    color: AppColors.cyan,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 21),
                            SizedBox(
                              height: 47,
                              child: ElevatedButton(
                                onPressed: isLoading ? null : _login,
                                child: isLoading
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Text(
                                        'Login sebagai ${selectedRole.toLowerCase()}',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                              ),
                            ),
                            const Spacer(),
                            const SizedBox(height: 35),
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.lock_outline_rounded,
                                  color: AppColors.cyan,
                                  size: 14,
                                ),
                                SizedBox(width: 7),
                                Text(
                                  'Akses aman • BAP PlayManager',
                                  style: TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 15),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
