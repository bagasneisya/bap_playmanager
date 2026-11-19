import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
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
                onOpenHistory: openHistory,
                onOpenReport: openReport,
              ),
        RiwayatKeuanganScreen(
          key: ValueKey(historyInitialTab),
          initialTab: historyInitialTab,
        ),
        const _AdminPlaceholder(
          title: 'Akun',
          subtitle: 'Pengaturan akun Admin BAP PlayManager.',
          icon: Icons.person_outline_rounded,
        ),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: IndexedStack(
        index: selectedIndex,
        children: pages,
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
                    color: isSelected ? AppColors.primary.withValues(alpha: 0.24) : Colors.transparent,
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
                            Icon(navigationIcons[index], color: isSelected ? AppColors.cyan : AppColors.muted, size: 19),
                            const SizedBox(height: 3),
                            Text(navigationLabels[index], maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: isSelected ? Colors.white : AppColors.muted, fontSize: 9,
                                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500)),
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

class _AdminPlaceholder extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;

  const _AdminPlaceholder({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                color: AppColors.primary,
                size: 54,
              ),
              const SizedBox(height: 18),
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 9),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
