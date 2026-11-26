import 'package:material_ui/material_ui.dart';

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
              BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 18, offset: const Offset(0, 5)),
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
                      onTap: () => setState(() => selectedIndex = index),
                      child: Padding(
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
