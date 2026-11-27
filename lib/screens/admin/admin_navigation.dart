import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../theme/app_colors.dart';
import '../../theme/page_style.dart';
import '../../widgets/ios_widgets.dart';
import 'data_ps_screen.dart';
import 'akun_admin_screen.dart';
import 'cetak_laporan_screen.dart';
import 'keuangan_screen.dart';
import 'riwayat_keuangan_screen.dart';

class AdminNavigation extends StatefulWidget {
  const AdminNavigation({super.key});

  @override
  State<AdminNavigation> createState() => _AdminNavigationState();
}

class _AdminNavigationState extends State<AdminNavigation> {
  int selectedIndex = 0;
  String historyInitialTab = 'Pelanggan';
  LaporanData? activeReport;

  void openHistory(String tab) {
    setState(() {
      activeReport = null;
      historyInitialTab = tab;
      selectedIndex = 2;
    });
  }

  void openReport(LaporanData data) {
    setState(() {
      activeReport = data;
      selectedIndex = 1;
    });
  }

  List<Widget> get pages => [
        const DataPsScreen(),
        activeReport != null
            ? CetakLaporanScreen(
                data: activeReport!,
                onBack: () => setState(() => activeReport = null),
              )
            : KeuanganScreen(
                onOpenHistory: openHistory,
                onOpenReport: openReport,
              ),
        RiwayatKeuanganScreen(
          key: ValueKey(historyInitialTab),
          initialTab: historyInitialTab,
        ),
        const AkunAdminScreen(),
      ];

  final List<IconData> navigationIcons = const [
    CupertinoIcons.game_controller,
    CupertinoIcons.creditcard,
    CupertinoIcons.doc_text,
    CupertinoIcons.person,
  ];

  final List<String> navigationLabels = const [
    'Data PS',
    'Keuangan',
    'Riwayat',
    'Akun',
  ];

  Widget _buildAdminHeader() {
    // Logo berbentuk persegi dengan sedikit ruang kosong di tepi kirinya.
    // Margin kiri dibuat lebih kecil dari padding halaman (20) agar bagian
    // logo yang terlihat sejajar lurus dengan tulisan judul halaman.
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PageStyle.horizontalPadding - 4,
        4,
        PageStyle.horizontalPadding,
        2,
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
            child: const Text(
              'ADMIN',
              style: TextStyle(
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildAdminHeader(),
            Expanded(
              child: IndexedStack(
                index: selectedIndex,
                children: pages,
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: IosTabBar(
        icons: navigationIcons,
        labels: navigationLabels,
        currentIndex: selectedIndex,
        onTap: (index) {
          setState(() {
            selectedIndex = index;
            if (index != 1) activeReport = null;
          });
        },
      ),
    );
  }
}
