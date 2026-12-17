import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../theme/app_colors.dart';
import '../../widgets/account_page.dart';
import '../../widgets/ios_widgets.dart';
import '../../widgets/page_header.dart';
import 'data_ps_screen.dart';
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
                isActive: selectedIndex == 1,
                onOpenHistory: openHistory,
                onOpenReport: openReport,
              ),
        RiwayatKeuanganScreen(
          key: ValueKey(historyInitialTab),
          initialTab: historyInitialTab,
        ),
        const AccountPage(roleLabel: 'Admin'),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      // Konten memanjang sampai di belakang tab bar yang melayang.
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const RoleHeader(roleLabel: 'Admin'),
            Expanded(
              // Status bar sudah ditangani SafeArea di atas, jadi padding atas
              // dan bawah dihapus agar halaman tidak menambah jarak lagi.
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                removeBottom: true,
                child: IndexedStack(
                  index: selectedIndex,
                  children: pages,
                ),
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
