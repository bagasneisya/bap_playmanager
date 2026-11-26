import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_colors.dart';
import '../services/supabase_services.dart';
import '../services/supabase_config.dart';
import '../widgets/top_alert.dart';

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

  final TextEditingController emailController = TextEditingController();

  final TextEditingController passwordController = TextEditingController();

  // =========================================================
  // DISPOSE
  // =========================================================

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  // =========================================================
  // NOTIFIKASI
  // =========================================================

  void _showError(String message) {
    if (!mounted) return;

    TopAlert.error(context, message);
  }

  // =========================================================
  // BERSIHKAN SESI LOKAL
  // =========================================================

  Future<void> _clearSession() async {
    try {
      await SupabaseService.client.auth.signOut(
        scope: SignOutScope.local,
      );
    } catch (error) {
      debugPrint('Gagal membersihkan sesi: $error');
    }
  }

  // =========================================================
  // PESAN ERROR AUTH
  // =========================================================

  String _authErrorMessage(AuthException error) {
    final message = error.message.toLowerCase();

    if (message.contains('invalid login credentials')) {
      return 'Email atau password salah. Periksa kembali '
          'akun pada project Supabase yang digunakan.';
    }

    if (message.contains('email not confirmed')) {
      return 'Email akun belum dikonfirmasi.';
    }

    if (message.contains('too many requests')) {
      return 'Terlalu banyak percobaan login. '
          'Silakan coba lagi nanti.';
    }

    return 'Autentikasi gagal: ${error.message}';
  }

  // =========================================================
  // PESAN ERROR DATABASE
  // =========================================================

  String _databaseErrorMessage(PostgrestException error) {
    if (error.code == '42501') {
      return 'Akun berhasil diverifikasi, tetapi tidak '
          'memiliki izin membaca tabel profiles. '
          'Periksa GRANT SELECT dan kebijakan RLS.';
    }

    if (error.code == 'PGRST116') {
      return 'Profil akun tidak ditemukan di database.';
    }

    return 'Gagal membaca profil: ${error.message}';
  }

  // =========================================================
  // PILIH ROLE
  // =========================================================

  Widget _roleButton(String role) {
    final bool selected = selectedRole == role;

    return Expanded(
      child: GestureDetector(
        onTap: isLoading
            ? null
            : () {
                setState(() {
                  selectedRole = role;
                });
              },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            role,
            style: TextStyle(
              color: selected ? Colors.white : AppColors.muted,
              fontSize: 12,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================
  // LABEL INPUT
  // =========================================================

  Widget _label(String text) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.text,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  // =========================================================
  // DECORATION INPUT
  // =========================================================

  InputDecoration _inputDecoration({
    required String hint,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      suffixIcon: suffixIcon,
    );
  }

  // =========================================================
  // GARIS DEKORASI
  // =========================================================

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

  // =========================================================
  // LOGIN
  // =========================================================

  Future<void> _login() async {
    if (isLoading) return;

    final String email = emailController.text.trim();
    final String password = passwordController.text;

    if (email.isEmpty) {
      _showError('Silakan isi email Anda.');
      return;
    }

    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      _showError('Format email tidak valid.');
      return;
    }

    if (password.isEmpty) {
      _showError('Silakan isi password Anda.');
      return;
    }

    setState(() {
      isLoading = true;
    });

    bool authSucceeded = false;

    try {
      // -----------------------------------------------------
      // 1. PASTIKAN PROJECT SUPABASE
      // -----------------------------------------------------

      debugPrint(
        'Supabase project: '
        '${Uri.parse(SupabaseConfig.url).host}',
      );

      // -----------------------------------------------------
      // 2. AUTENTIKASI EMAIL DAN PASSWORD
      // -----------------------------------------------------

      final authResponse = await SupabaseService.login(
        email: email,
        password: password,
      );

      if (authResponse.user == null) {
        _showError('Pengguna tidak ditemukan.');
        return;
      }

      authSucceeded = true;

      debugPrint(
        'Autentikasi berhasil. '
        'User ID: ${authResponse.user!.id}',
      );

      // -----------------------------------------------------
      // 3. AMBIL PROFIL
      // -----------------------------------------------------

      final profile = await SupabaseService.getUserProfile();

      if (!mounted) return;

      if (profile == null) {
        await _clearSession();
        authSucceeded = false;

        if (!mounted) return;

        _showError(
          'Profil akun belum ditemukan. '
          'Pastikan User ID pada profiles sama dengan '
          'User ID pada Authentication.',
        );

        return;
      }

      // -----------------------------------------------------
      // 4. BACA ROLE DATABASE
      // -----------------------------------------------------

      final String databaseRole =
          (profile['role'] ?? '').toString().trim().toLowerCase();

      final String requestedRole = selectedRole.trim().toLowerCase();

      debugPrint('Role database: $databaseRole');
      debugPrint('Role dipilih: $requestedRole');

      // -----------------------------------------------------
      // 5. VALIDASI ROLE
      // -----------------------------------------------------

      if (databaseRole != 'admin' && databaseRole != 'kasir') {
        await _clearSession();
        authSucceeded = false;

        if (!mounted) return;

        _showError(
          'Role akun tidak dikenali. '
          'Periksa kolom role pada tabel profiles.',
        );

        return;
      }

      // -----------------------------------------------------
      // 6. COCOKKAN ROLE
      // -----------------------------------------------------

      if (databaseRole != requestedRole) {
        await _clearSession();
        authSucceeded = false;

        if (!mounted) return;

        _showError(
          'Akun ini terdaftar sebagai '
          '${databaseRole.toUpperCase()}. '
          'Silakan pilih role yang benar.',
        );

        return;
      }

      // -----------------------------------------------------
      // 7. NAVIGASI
      // -----------------------------------------------------

      if (!mounted) return;

      if (databaseRole == 'admin') {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (_) => const AdminNavigation(),
          ),
          (route) => false,
        );
      } else {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (_) => const KasirNavigation(),
          ),
          (route) => false,
        );
      }
    } on AuthException catch (error, stackTrace) {
      debugPrint('AUTH ERROR: ${error.message}');
      debugPrintStack(stackTrace: stackTrace);

      if (authSucceeded) {
        await _clearSession();
      }

      if (mounted) {
        _showError(_authErrorMessage(error));
      }
    } on PostgrestException catch (error, stackTrace) {
      debugPrint('DATABASE ERROR: ${error.message}');
      debugPrint('DATABASE CODE: ${error.code}');
      debugPrintStack(stackTrace: stackTrace);

      if (authSucceeded) {
        await _clearSession();
      }

      if (mounted) {
        _showError(_databaseErrorMessage(error));
      }
    } catch (error, stackTrace) {
      debugPrint('LOGIN ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (authSucceeded) {
        await _clearSession();
      }

      if (mounted) {
        _showError(
          'Terjadi kesalahan saat login. '
          'Periksa koneksi dan konfigurasi aplikasi.',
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

  // =========================================================
  // LUPA PASSWORD
  // =========================================================

  void _openForgotPassword() {
    if (isLoading) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const ForgotPasswordScreen(),
      ),
    );
  }

  // =========================================================
  // BUILD
  // =========================================================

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
            // DEKORASI ATAS
            Positioned(
              top: -65,
              left: -75,
              child: Transform.rotate(
                angle: -0.55,
                child: _decorationLines(),
              ),
            ),

            // DEKORASI BAWAH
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

                            // LOGO
                            Center(
                              child: Image.asset(
                                'assets/img/logo1.png',
                                width: 180,
                                height: 180,
                                fit: BoxFit.contain,
                              ),
                            ),

                            const SizedBox(height: 27),

                            // SELAMAT DATANG - KIRI
                            const Text(
                              'Selamat Datang',
                              textAlign: TextAlign.left,
                              style: TextStyle(
                                color: AppColors.text,
                                fontSize: 25,
                                fontWeight: FontWeight.w700,
                              ),
                            ),

                            const SizedBox(height: 7),

                            // DESKRIPSI - KIRI
                            const Text(
                              'Masuk untuk mulai mengelola rental.',
                              textAlign: TextAlign.left,
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                              ),
                            ),

                            const SizedBox(height: 29),

                            // ROLE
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

                            // EMAIL
                            _label('Email'),

                            const SizedBox(height: 8),

                            TextField(
                              controller: emailController,
                              enabled: !isLoading,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              enableSuggestions: false,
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

                            // PASSWORD
                            _label('Password'),

                            const SizedBox(height: 8),

                            TextField(
                              controller: passwordController,
                              enabled: !isLoading,
                              obscureText: !isPasswordVisible,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) {
                                if (!isLoading) {
                                  _login();
                                }
                              },
                              style: const TextStyle(
                                color: AppColors.text,
                                fontSize: 13,
                              ),
                              decoration: _inputDecoration(
                                hint: 'Masukkan password',
                                suffixIcon: IconButton(
                                  onPressed: isLoading
                                      ? null
                                      : () {
                                          setState(() {
                                            isPasswordVisible =
                                                !isPasswordVisible;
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

                            // LUPA PASSWORD - KANAN
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed:
                                    isLoading ? null : _openForgotPassword,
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

                            // TOMBOL LOGIN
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
                                        'Login sebagai '
                                        '${selectedRole.toLowerCase()}',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                              ),
                            ),

                            const Spacer(),

                            const SizedBox(height: 35),

                            // FOOTER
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
