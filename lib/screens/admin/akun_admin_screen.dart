import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/supabase_services.dart';
import '../../theme/app_colors.dart';
import '../../theme/page_style.dart';
import '../../widgets/account_security.dart';
import '../../widgets/logout_dialog.dart';
import '../../widgets/page_header.dart';
import '../../widgets/top_alert.dart';
import '../login_screen.dart';

class AkunAdminScreen extends StatefulWidget {
  const AkunAdminScreen({super.key});

  @override
  State<AkunAdminScreen> createState() => _AkunAdminScreenState();
}

class _AkunAdminScreenState extends State<AkunAdminScreen> {
  String get emailAktif =>
      Supabase.instance.client.auth.currentUser?.email ??
      'Email tidak tersedia';

  void showMessage(String message) {
    if (!mounted) return;
    TopAlert.error(context, message);
  }

  Future<void> konfirmasiLogout() async {
    final yes = await showLogoutDialog(context, roleLabel: 'Admin');

    if (!yes || !mounted) return;

    try {
      await SupabaseService.logout();

      if (!mounted) return;

      Navigator.of(
        context,
        rootNavigator: true,
      ).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => const LoginScreen(),
        ),
        (route) => false,
      );
    } catch (error) {
      debugPrint('Logout Admin gagal: $error');

      if (!mounted) return;

      showMessage('Logout gagal. Silakan coba lagi.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeader(
            title: 'Akun Admin',
            subtitle: 'Kelola identitas dan keamanan akun Anda.',
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                PageStyle.horizontalPadding,
                0,
                PageStyle.horizontalPadding,
                110,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildProfileCard(),
                  const SizedBox(height: PageStyle.sectionGap),
                  const AccountSecuritySections(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          const Icon(
            CupertinoIcons.person,
            color: AppColors.cyan,
            size: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  emailAktif,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PageStyle.body.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Akun Admin · BAP PlayManager',
                  style: PageStyle.caption,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: konfirmasiLogout,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppColors.danger.withValues(alpha: 0.45),
                ),
              ),
              child: const Text(
                'Logout',
                style: TextStyle(
                  color: AppColors.danger,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppColors.border),
    );
  }
}
