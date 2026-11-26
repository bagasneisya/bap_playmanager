import 'package:material_ui/material_ui.dart';

import '../../theme/app_colors.dart';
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
    Icons.sports_esports_outlined,
    Icons.account_balance_wallet_outlined,
    Icons.receipt_long_outlined,
    Icons.person_outline_rounded,
  ];

  final List<String> navigationLabels = const [
    'Data PS',
    'Keuangan',
    'Riwayat',
    'Akun',
  ];

  Widget _buildAdminHeader() {
    return Padding(
      // Padding kiri logo diubah dari 4 menjadi 0.
      padding: const EdgeInsets.fromLTRB(0, 7, 16, 8),
      child: Row(
        children: [
          Image.asset(
            'assets/img/logo1.png',
            width: 116,
            height: 48,
            fit: BoxFit.contain,
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: BoxDecoration(
              color: AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: AppColors.border.withValues(alpha: 0.75),
              ),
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
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(12, 5, 12, 7),
        child: Container(
          height: 62,
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xFF0B1728),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.border.withValues(alpha: 0.8)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.22),
                blurRadius: 18,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Row(
            children: List.generate(navigationLabels.length, (index) {
              final isSelected = selectedIndex == index;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Material(
                    color: isSelected
                        ? AppColors.primary.withValues(alpha: 0.24)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        setState(() {
                          selectedIndex = index;
                          if (index != 1) activeReport = null;
                        });
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              navigationIcons[index],
                              color:
                                  isSelected ? AppColors.cyan : AppColors.muted,
                              size: 19,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              navigationLabels[index],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color:
                                    isSelected ? Colors.white : AppColors.muted,
                                fontSize: 9,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
