import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import 'data_ps_screen.dart';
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

  void openHistory(String tab) {
    setState(() {
      historyInitialTab = tab;
      selectedIndex = 2;
    });
  }

  List<Widget> get pages => [
        const DataPsScreen(),
        KeuanganScreen(onOpenHistory: openHistory),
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
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(
            top: BorderSide(
              color: AppColors.border,
              width: 0.7,
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 70,
            child: Row(
              children: List.generate(
                navigationLabels.length,
                (index) {
                  final isSelected = selectedIndex == index;

                  return Expanded(
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          selectedIndex = index;
                        });
                      },
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            navigationIcons[index],
                            color: isSelected
                                ? AppColors.primary
                                : AppColors.muted,
                            size: 22,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            navigationLabels[index],
                            style: TextStyle(
                              color: isSelected
                                  ? AppColors.primary
                                  : AppColors.muted,
                              fontSize: 10,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 3),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: isSelected ? 18 : 0,
                            height: 2,
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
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
