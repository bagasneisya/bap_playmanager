import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/supabase_services.dart';
import '../theme/app_colors.dart';

import 'login_screen.dart';
import 'admin/admin_navigation.dart';
import 'kasir/kasir_navigation.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _navigationTimer;

  bool _isNavigating = false;

  @override
  void initState() {
    super.initState();

    // Memberi waktu untuk menampilkan animasi splash.
    _navigationTimer = Timer(
      const Duration(milliseconds: 2500),
      _checkLoginSession,
    );
  }

  // =========================================================
  // MEMERIKSA SESI LOGIN
  // =========================================================

  Future<void> _checkLoginSession() async {
    if (!mounted || _isNavigating) return;

    try {
      // Belum ada sesi login.
      if (!SupabaseService.isLoggedIn) {
        _openPage(const LoginScreen());
        return;
      }

      // Mengambil profil pengguna.
      final profile = await SupabaseService.getUserProfile();

      if (!mounted) return;

      // Profil tidak ditemukan.
      if (profile == null) {
        await SupabaseService.client.auth.signOut(
          scope: SignOutScope.local,
        );

        if (!mounted) return;

        _openPage(const LoginScreen());
        return;
      }

      final role = (profile['role'] ?? '').toString().trim().toLowerCase();

      // Navigasi Admin.
      if (role == 'admin') {
        _openPage(const AdminNavigation());
      }

      // Navigasi Kasir.
      else if (role == 'kasir') {
        _openPage(const KasirNavigation());
      }

      // Role tidak dikenali.
      else {
        await SupabaseService.client.auth.signOut(
          scope: SignOutScope.local,
        );

        if (!mounted) return;

        _openPage(const LoginScreen());
      }
    } catch (error, stackTrace) {
      debugPrint('Splash Session Error: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      _openPage(const LoginScreen());
    }
  }

  // =========================================================
  // NAVIGASI
  // =========================================================

  void _openPage(Widget page) {
    if (!mounted || _isNavigating) return;

    _isNavigating = true;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => page,
      ),
    );
  }

  // =========================================================
  // DEKORASI DIAGONAL
  // =========================================================

  Widget _diagonalDecoration({
    required double width,
    required double height,
  }) {
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        children: List.generate(3, (index) {
          return Positioned(
            left: index * 38,
            top: 0,
            child: Transform.rotate(
              angle: -0.65,
              child: Container(
                width: 9,
                height: height * 1.4,
                color: AppColors.primary.withValues(
                  alpha: 0.16 - (index * 0.025),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // =========================================================
  // ANIMASI LOADING STRIP BIRU
  // =========================================================

  Widget _buildLoadingStrip() {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 38,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: const SizedBox(
          height: 4,
          child: LinearProgressIndicator(
            minHeight: 4,
            backgroundColor: Color(0xFF172B43),
            valueColor: AlwaysStoppedAnimation<Color>(
              AppColors.cyan,
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================
  // DISPOSE
  // =========================================================

  @override
  void dispose() {
    _navigationTimer?.cancel();
    super.dispose();
  }

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          // Dekorasi atas.
          Positioned(
            top: -55,
            left: -75,
            child: _diagonalDecoration(
              width: 240,
              height: 230,
            ),
          ),

          // Dekorasi bawah.
          Positioned(
            bottom: -100,
            right: -65,
            child: _diagonalDecoration(
              width: 250,
              height: 250,
            ),
          ),

          // KONTEN UTAMA.
          SafeArea(
            child: SizedBox(
              width: double.infinity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Spacer(),

                  // LOGO.
                  Image.asset(
                    'assets/img/logo1.png',
                    width: 180,
                    height: 180,
                    fit: BoxFit.contain,
                  ),

                  const SizedBox(height: 28),

                  // TAGLINE ATAS.
                  const Text(
                    'KENDALI RENTAL DALAM GENGGAMAN',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.cyan,
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 2,
                    ),
                  ),

                  const SizedBox(height: 27),

                  // SLOGAN.
                  const Text(
                    'Main lancar Kelola pintar',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),

                  const SizedBox(height: 7),

                  const Text(
                    'Satu kendali untuk seluruh rental Anda.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 10,
                    ),
                  ),

                  const Spacer(),

                  // KETERANGAN LOADING.
                  const Text(
                    'Menyiapkan ruang bermain Anda...',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                    ),
                  ),

                  const SizedBox(height: 16),

                  // ANIMASI STRIP BIRU.
                  _buildLoadingStrip(),

                  const Spacer(),

                  // FOOTER.
                  const Padding(
                    padding: EdgeInsets.only(
                      bottom: 25,
                    ),
                    child: Text(
                      '© BAP PlayManager • Versi 1.0.0',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 9,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
