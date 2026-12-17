import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../../services/rental_alarm_controller.dart';
import '../../services/time_format.dart';
import '../../theme/app_colors.dart';
import '../../widgets/account_page.dart';
import '../../widgets/ios_widgets.dart';
import '../../widgets/page_header.dart';
import 'dashboard_kasir_screen.dart';
import 'transaksi_kasir_screen.dart';
import 'riwayat_kasir_screen.dart';

class KasirNavigation extends StatefulWidget {
  const KasirNavigation({super.key});

  @override
  State<KasirNavigation> createState() => _KasirNavigationState();
}

class _KasirNavigationState extends State<KasirNavigation>
    with WidgetsBindingObserver {
  int selectedIndex = 0;

  final RentalAlarmController _alarm = RentalAlarmController.instance;
  StreamSubscription<RentalItem>? _finishedSub;
  Timer? _stoppedNotificationPoll;
  bool _checkingStoppedNotifications = false;

  // Antrean popup agar beberapa rental selesai tidak saling menimpa.
  final List<RentalItem> _queue = [];
  bool _showingPopup = false;
  RentalItem? _activePopupItem;
  BuildContext? _activePopupContext;

  static const MethodChannel _alarmChannel = MethodChannel(
    'com.example.bap_playmanager/native_alarm',
  );

  List<Widget> get pages => [
        DashboardKasirScreen(
          onOpenHistory: () => setState(() => selectedIndex = 2),
        ),
        const TransaksiKasirScreen(),
        const RiwayatKasirScreen(),
        const AccountPage(roleLabel: 'Kasir'),
      ];

  final List<IconData> navigationIcons = const [
    CupertinoIcons.square_grid_2x2,
    CupertinoIcons.cart_badge_plus,
    CupertinoIcons.clock,
    CupertinoIcons.person,
  ];

  final List<String> navigationLabels = const [
    'Dashboard',
    'Transaksi',
    'Riwayat',
    'Akun',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _finishedSub = _alarm.onFinished.listen((item) {
      _queue.add(item);
      _showNextPopup();
    });

    _alarm.start();

    // Tombol notifikasi ditangani native receiver dan tidak selalu membuat
    // Flutter menerima lifecycle resumed (misalnya aplikasi tetap terbuka).
    // Poll ringan ini memastikan popup aktif ikut ditutup tanpa menunggu user.
    _stoppedNotificationPoll = Timer.periodic(
      const Duration(milliseconds: 700),
      (_) => _handleStoppedNotifications(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _finishedSub?.cancel();
    _stoppedNotificationPoll?.cancel();
    _alarm.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Saat aplikasi dibuka lagi (mis. dari notifikasi alarm), periksa
    // rental yang waktunya sudah habis.
    if (state == AppLifecycleState.resumed) {
      _handleStoppedNotifications();
      _alarm.reload();
    }
  }

  // Jika tombol Matikan Alarm ditekan dari notifikasi Android, tutup
  // juga dialog Flutter yang sebelumnya masih tertinggal di layar.
  Future<void> _handleStoppedNotifications() async {
    if (_checkingStoppedNotifications || !mounted) return;
    _checkingStoppedNotifications = true;

    try {
      final ids = await _alarmChannel.invokeListMethod<int>(
        'consumeStoppedAlarmIds',
      );
      if (!mounted || ids == null || ids.isEmpty) return;

      _queue.removeWhere((item) => ids.contains(item.id));

      final active = _activePopupItem;
      final dialogContext = _activePopupContext;
      if (active != null &&
          ids.contains(active.id) &&
          dialogContext != null &&
          dialogContext.mounted) {
        Navigator.of(dialogContext).pop();
      }
    } catch (error) {
      debugPrint('Gagal menyinkronkan popup alarm: $error');
    } finally {
      _checkingStoppedNotifications = false;
    }
  }

  Future<void> _showNextPopup() async {
    if (_showingPopup || _queue.isEmpty || !mounted) return;

    _showingPopup = true;

    final item = _queue.removeAt(0);
    _activePopupItem = item;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        _activePopupContext = dialogContext;
        return _FinishedDialog(item: item);
      },
    );

    _activePopupContext = null;
    _activePopupItem = null;

    // Matikan suara alarm setelah popup ditutup.
    await _alarm.stopRinging(item);

    _showingPopup = false;

    if (mounted) _showNextPopup();
  }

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
            const RoleHeader(roleLabel: 'Kasir'),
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
        onTap: (index) => setState(() => selectedIndex = index),
      ),
    );
  }
}

/// Popup "Rental selesai" dengan tombol untuk mematikan alarm.
class _FinishedDialog extends StatelessWidget {
  final RentalItem item;

  const _FinishedDialog({required this.item});

  @override
  Widget build(BuildContext context) {
    return IosAlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.border),
      ),
      titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
      contentPadding: const EdgeInsets.fromLTRB(22, 8, 22, 18),
      actionsPadding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
      title: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              CupertinoIcons.alarm,
              color: AppColors.danger,
              size: 22,
            ),
          ),
          const SizedBox(width: 13),
          const Expanded(
            child: Text(
              'Rental Telah Selesai',
              style: TextStyle(
                color: AppColors.text,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item.nomorPs} · ${item.jenisPs}',
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  item.nama,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Mulai ${Fmt.clockWib(item.mulai)} · '
                  'Selesai ${Fmt.clockWib(item.selesai)}',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Waktu sewa unit ini telah habis. Matikan alarm lalu '
            'periksa unit PlayStation.',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
      ),
      actions: [
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(CupertinoIcons.bell_slash, size: 18),
            label: const Text(
              'Matikan Alarm',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
