import 'package:material_ui/material_ui.dart';

import '../theme/page_style.dart';

/// Header halaman Admin (judul + subtitle) dengan ukuran yang seragam.
/// Logo ditampilkan oleh AdminNavigation tepat di atas header ini.
class PageHeader extends StatelessWidget {
  final String title;
  final String subtitle;

  const PageHeader({
    super.key,
    required this.title,
    required this.subtitle,
  });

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
