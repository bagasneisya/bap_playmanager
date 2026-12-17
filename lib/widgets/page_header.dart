import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/page_style.dart';

/// Header halaman Admin (judul + subtitle) dengan ukuran yang seragam.
/// Logo ditampilkan oleh AdminNavigation tepat di atas header ini.
class PageHeader extends StatelessWidget {
  final String title;
  final String subtitle;

  const PageHeader({super.key, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PageStyle.horizontalPadding,
        0,
        PageStyle.horizontalPadding,
        PageStyle.headerBottomGap,
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: PageStyle.title),
            const SizedBox(height: PageStyle.titleSubtitleGap),
            Text(subtitle, style: PageStyle.subtitle),
          ],
        ),
      ),
    );
  }
}

/// Header atas yang dipakai bersama oleh Admin dan Kasir:
/// logo di kiri dan label peran (ADMIN / KASIR) di kanan.
class RoleHeader extends StatelessWidget {
  final String roleLabel;

  const RoleHeader({super.key, required this.roleLabel});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PageStyle.horizontalPadding - 4,
        2,
        PageStyle.horizontalPadding,
        0,
      ),
      child: Row(
        children: [
          Image.asset(
            'assets/img/logo1.png',
            width: 48,
            height: 48,
            fit: BoxFit.contain,
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              roleLabel.toUpperCase(),
              style: const TextStyle(
                color: AppColors.cyan,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.7,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
