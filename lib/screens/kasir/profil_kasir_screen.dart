import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/app_colors.dart';
import '../../widgets/ios_widgets.dart';
import '../../services/supabase_services.dart';
import '../login_screen.dart';

class ProfilKasirScreen extends StatefulWidget {
  const ProfilKasirScreen({super.key});

  @override
  State<ProfilKasirScreen> createState() => _ProfilKasirScreenState();
}

class _ProfilKasirScreenState extends State<ProfilKasirScreen> {
  bool isLoggingOut = false;

  // =========================================================
  // 1. MENGAMBIL DATA PROFIL KASIR
  // =========================================================

  Future<Map<String, dynamic>?> _getProfile() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;

    if (user == null) return null;

    return await client
        .from('profiles')
        .select('full_name, role')
        .eq('id', user.id)
        .maybeSingle();
  }

  // =========================================================
  // 2. PROSES LOGOUT
  // =========================================================

  Future<void> _logout() async {
    if (isLoggingOut) return;

    setState(() {
      isLoggingOut = true;
    });

    try {
      // Logout melalui satu fungsi bersama. Fungsi ini akan
      // menghentikan alarm dan menonaktifkan token perangkat
      // sebelum menghapus sesi Supabase lokal.
      await SupabaseService.logout();

      if (!mounted) return;

      // -----------------------------------------------------
      // LANGKAH 3: KEMBALI KE HALAMAN LOGIN
      // -----------------------------------------------------
      // Menghapus seluruh halaman sebelumnya dari navigation
      // stack agar pengguna tidak kembali ke halaman Kasir.

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => const LoginScreen(),
        ),
        (route) => false,
      );
    } catch (error, stackTrace) {
      debugPrint('Logout Error: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      setState(() {
        isLoggingOut = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Gagal keluar dari akun. Silakan coba lagi.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  // =========================================================
  // 3. KONFIRMASI LOGOUT
  // =========================================================

  void _showLogoutConfirmation() {
    if (isLoggingOut) return;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return IosAlertDialog(
          backgroundColor: AppColors.surface,
          title: const Text(
            'Keluar dari akun?',
            style: TextStyle(
              color: AppColors.text,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: const Text(
            'Apakah kamu yakin ingin keluar dari akun Kasir?',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 13,
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text(
                'Batal',
                style: TextStyle(
                  color: AppColors.muted,
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                _logout();
              },
              child: const Text(
                'Keluar',
                style: TextStyle(
                  color: Colors.redAccent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // =========================================================
  // 4. KOMPONEN INFORMASI PROFIL
  // =========================================================

  Widget _profileItem({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          Container(
            width: 39,
            height: 39,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(
              icon,
              color: AppColors.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 10,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // 5. KONTEN PROFIL
  // =========================================================

  Widget _buildProfileContent(
    Map<String, dynamic>? profile,
    String email,
  ) {
    if (profile == null) {
      return const Center(
        child: Text(
          'Data profil tidak ditemukan.',
          style: TextStyle(
            color: AppColors.muted,
            fontSize: 12,
          ),
        ),
      );
    }

    final fullName = profile['full_name']?.toString() ?? 'Kasir';
    final role = profile['role']?.toString() ?? 'kasir';

    return Column(
      children: [
        // FOTO / IKON PROFIL
        Container(
          width: 88,
          height: 88,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.13),
            shape: BoxShape.circle,
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.4),
              width: 1.5,
            ),
          ),
          child: const Icon(
            CupertinoIcons.person_fill,
            color: AppColors.primary,
            size: 45,
          ),
        ),

        const SizedBox(height: 14),

        Text(
          fullName,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.text,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),

        const SizedBox(height: 6),

        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 13,
            vertical: 5,
          ),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            role.toUpperCase(),
            style: const TextStyle(
              color: AppColors.cyan,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),

        const SizedBox(height: 28),

        // INFORMASI AKUN
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: 15,
            vertical: 5,
          ),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AppColors.border,
            ),
          ),
          child: Column(
            children: [
              _profileItem(
                icon: CupertinoIcons.person,
                title: 'Nama Pengguna',
                value: fullName,
              ),
              const Divider(
                color: AppColors.border,
                height: 1,
              ),
              _profileItem(
                icon: CupertinoIcons.mail,
                title: 'Email',
                value: email,
              ),
              const Divider(
                color: AppColors.border,
                height: 1,
              ),
              _profileItem(
                icon: CupertinoIcons.person_crop_rectangle,
                title: 'Hak Akses',
                value: role.toUpperCase(),
              ),
            ],
          ),
        ),

        const SizedBox(height: 25),

        // TOMBOL LOGOUT
        SizedBox(
          width: double.infinity,
          height: 47,
          child: OutlinedButton.icon(
            onPressed: isLoggingOut ? null : _showLogoutConfirmation,
            icon: isLoggingOut
                ? const SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator.adaptive(
strokeWidth: 2,
                    ),
                  )
                : const Icon(CupertinoIcons.square_arrow_right),
            label: Text(
              isLoggingOut ? 'Sedang keluar...' : 'Keluar dari Akun',
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.redAccent,
              side: const BorderSide(
                color: Colors.redAccent,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // =========================================================
  // 6. TAMPILAN UTAMA
  // =========================================================

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Profil Saya',
              style: TextStyle(
                color: AppColors.text,
                fontSize: 23,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'Informasi akun Kasir BAP PlayManager.',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 30),
            FutureBuilder<Map<String, dynamic>?>(
              future: _getProfile(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(50),
                    child: Center(
                      child: CircularProgressIndicator.adaptive(
valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                      ),
                    ),
                  );
                }

                if (snapshot.hasError) {
                  return const Center(
                    child: Text(
                      'Gagal memuat informasi profil.',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                  );
                }

                return _buildProfileContent(
                  snapshot.data,
                  user?.email ?? '-',
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
