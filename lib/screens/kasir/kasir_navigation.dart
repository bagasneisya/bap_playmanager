import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import 'dashboard_kasir_screen.dart';
import 'transaksi_kasir_screen.dart';
import 'riwayat_kasir_screen.dart';
import 'profil_kasir_screen.dart';

class KasirNavigation extends StatefulWidget {
  const KasirNavigation({super.key});

  @override
  State<KasirNavigation> createState() => _KasirNavigationState();
}

class _KasirNavigationState extends State<KasirNavigation> {
  int selectedIndex = 0;

  // Daftar halaman yang ditampilkan pada navigasi Kasir.
  final List<Widget> pages = const [
    DashboardKasirScreen(),
    TransaksiKasirScreen(),
    RiwayatKasirScreen(),
    ProfilKasirScreen(),
  ];

  // Ikon navigasi bawah.
  final List<IconData> navigationIcons = const [
    Icons.dashboard_outlined,
    Icons.add_shopping_cart_rounded,
    Icons.history_rounded,
    Icons.person_outline_rounded,
  ];

  // Label navigasi bawah.
  final List<String> navigationLabels = const [
    'Dashboard',
    'Transaksi',
    'Riwayat',
    'Akun',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,

      // Menampilkan halaman sesuai menu yang dipilih.
      body: IndexedStack(
        index: selectedIndex,
        children: pages,
      ),

      // Navigasi bagian bawah.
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
