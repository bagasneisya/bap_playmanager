import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../theme/app_colors.dart';
import '../../widgets/ios_widgets.dart';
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
    CupertinoIcons.square_grid_2x2,
    CupertinoIcons.cart_badge_plus,
    CupertinoIcons.clock,
    CupertinoIcons.person,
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

      // Navigasi bagian bawah bergaya iOS.
      bottomNavigationBar: IosTabBar(
        icons: navigationIcons,
        labels: navigationLabels,
        currentIndex: selectedIndex,
        onTap: (index) => setState(() => selectedIndex = index),
      ),
    );
  }
}
