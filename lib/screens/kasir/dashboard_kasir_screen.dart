import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/rental_alarm_controller.dart';
import '../../services/time_format.dart';
import '../../theme/app_colors.dart';
import '../../theme/page_style.dart';
import '../../widgets/accent_card.dart';
import '../../widgets/animated_gamepad.dart';
import '../../widgets/ios_widgets.dart';
import '../../widgets/page_header.dart';
import '../../widgets/top_alert.dart';

class DashboardKasirScreen extends StatefulWidget {
  /// Dipanggil saat kartu pendapatan ditekan (menuju Riwayat).
  final VoidCallback? onOpenHistory;

  const DashboardKasirScreen({super.key, this.onOpenHistory});

  @override
  State<DashboardKasirScreen> createState() => _DashboardKasirScreenState();
}

class _DashboardKasirScreenState extends State<DashboardKasirScreen> {
  final SupabaseClient supabase = Supabase.instance.client;
  final RentalAlarmController alarm = RentalAlarmController.instance;

  int todayIncome = 0;
  int todayCount = 0;
  bool loadingIncome = true;

  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _loadIncome();

    // Pendapatan diperbarui otomatis setiap 30 detik.
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _loadIncome(silent: true),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadIncome({bool silent = false}) async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = start.add(const Duration(days: 1));

    try {
      final rows = await supabase
          .from('transaksi')
          .select('id, total_harga, status, status_pembayaran, waktu_mulai')
          .gte('waktu_mulai', start.toUtc().toIso8601String())
          .lt('waktu_mulai', end.toUtc().toIso8601String());

      var total = 0;
      var count = 0;

      for (final row in List<Map<String, dynamic>>.from(rows)) {
        // Transaksi yang dikonfirmasi langsung masuk ke pendapatan.
        if (row['status'] == 'Dibatalkan') continue;

        total += (row['total_harga'] as num?)?.toInt() ?? 0;
        count++;
      }

      if (!mounted) return;

      setState(() {
        todayIncome = total;
        todayCount = count;
        loadingIncome = false;
      });
    } catch (error) {
      debugPrint('Gagal memuat pendapatan hari ini: $error');

      if (!mounted) return;

      setState(() => loadingIncome = false);

      if (!silent) {
        TopAlert.error(context, 'Gagal memuat pendapatan hari ini.');
      }
    }
  }

  Future<void> _refresh() async {
    await Future.wait([_loadIncome(), alarm.reload()]);
  }

  Future<void> _toggle(RentalItem item) async {
    try {
      if (item.paused) {
        final alarmScheduled = await alarm.resume(item);
        if (mounted) {
          if (alarmScheduled) {
            TopAlert.success(
              context,
              'Rental ${item.nomorPs} berhasil dilanjutkan.',
            );
          } else {
            TopAlert.error(
              context,
              'Rental ${item.nomorPs} sudah dilanjutkan, tetapi notifikasi '
              'perangkat belum berhasil dijadwalkan. Segarkan Dashboard '
              'dan periksa izin alarm HP.',
            );
          }
        }
      } else {
        await alarm.pause(item);
        if (mounted) {
          TopAlert.success(context, 'Rental ${item.nomorPs} berhasil dijeda.');
        }
      }
    } catch (error) {
      debugPrint('Gagal jeda/lanjut alarm: $error');
      if (mounted) {
        TopAlert.error(
          context,
          item.paused
              ? 'Gagal melanjutkan rental. Detail: $error'
              : 'Gagal menjeda rental. Detail: $error',
        );
      }
    }
  }

  // ---------------------------------------------------------
  // TAMPILAN
  // ---------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeader(
            title: 'Dashboard',
            subtitle: 'Selamat datang di BAP PlayManager.',
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  PageStyle.horizontalPadding,
                  0,
                  PageStyle.horizontalPadding,
                  110,
                ),
                children: [
                  _greetingCard(),
                  const SizedBox(height: 16),
                  AccentSummaryCard(
                    title: 'Total Pendapatan Hari Ini',
                    amount: loadingIncome ? '...' : Fmt.rupiah(todayIncome),
                    accent: const Color(0xFF2F80FF),
                    icon: CupertinoIcons.arrow_up_right,
                    info:
                        '${loadingIncome ? '-' : todayCount} transaksi'
                        ' · ${Fmt.dayDate(DateTime.now())}'
                        ' · Ketuk untuk lihat riwayat',
                    onTap: widget.onOpenHistory,
                  ),
                  const SizedBox(height: 26),
                  ListenableBuilder(
                    listenable: alarm,
                    builder: (context, _) => _alarmSection(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _greetingCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, Color(0xFF0752B5)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Halo, Kasir!',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  'Kelola transaksi rental PS dengan mudah dan cepat.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          const AnimatedGamepad(size: 48),
        ],
      ),
    );
  }

  Widget _alarmSection() {
    final now = DateTime.now();

    // Urut dari sisa waktu paling sedikit (paling atas) sampai paling lama.
    // Rental yang dijeda memakai sisa waktu saat jeda dimulai.
    final items = [...alarm.items]
      ..sort((a, b) => a.remaining(now).compareTo(b.remaining(now)));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Timer Alarm Rental',
                style: TextStyle(
                  color: AppColors.text,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            GestureDetector(
              onTap: () async {
                try {
                  await alarm.addTestRental(seconds: 10);

                  if (mounted) {
                    TopAlert.success(
                      context,
                      'Alarm uji berhasil dijadwalkan: berbunyi 10 detik lagi.',
                    );
                  }
                } catch (error) {
                  debugPrint('Gagal menjadwalkan alarm uji: $error');

                  if (mounted) {
                    TopAlert.error(
                      context,
                      'Alarm uji gagal dijadwalkan. $error',
                    );
                  }
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: AppColors.danger.withValues(alpha: 0.7),
                  ),
                ),
                child: const Text(
                  'Tes alarm',
                  style: TextStyle(
                    color: AppColors.danger,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${items.length} aktif',
              style: const TextStyle(
                color: AppColors.cyan,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 13),
        if (items.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                alarm.loading
                    ? const IosSpinner(color: AppColors.muted, size: 28)
                    : const Icon(
                        CupertinoIcons.alarm,
                        color: AppColors.muted,
                        size: 37,
                      ),
                const SizedBox(height: 11),
                Text(
                  alarm.loading
                      ? 'Memuat rental...'
                      : 'Belum ada rental berlangsung',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'Timer alarm rental yang aktif akan tampil di sini.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          )
        else
          ...items.map((item) => _rentalCard(item, now)),
      ],
    );
  }

  Widget _rentalCard(RentalItem item, DateTime now) {
    final remaining = item.remaining(now);
    final expired = !item.paused && remaining <= Duration.zero;
    final busy = alarm.busyIds.contains(item.id);

    final Color statusColor = item.paused
        ? AppColors.warning
        : expired
        ? AppColors.danger
        : AppColors.success;

    final String statusText = item.paused
        ? 'Dijeda'
        : expired
        ? 'Waktu habis'
        : 'Berjalan';

    final estimated = item.estimatedEnd(now);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: statusColor.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                CupertinoIcons.game_controller,
                color: AppColors.cyan,
                size: 18,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  '${item.nomorPs} · ${item.jenisPs}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            item.nama,
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Text(
            Fmt.countdown(remaining),
            style: TextStyle(
              color: expired ? AppColors.danger : AppColors.text,
              fontSize: 32,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _timeInfo('Mulai', Fmt.clockWib(item.mulai))),
              Expanded(
                child: _timeInfo(
                  item.paused ? 'Estimasi selesai' : 'Selesai',
                  Fmt.clockWib(estimated),
                ),
              ),
            ],
          ),
          if (item.paused) ...[
            const SizedBox(height: 8),
            const Text(
              'Waktu jeda tidak dihitung. Estimasi selesai diperbarui '
              'otomatis sesuai waktu rental dilanjutkan.',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 10,
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: item.paused
                ? ElevatedButton.icon(
                    onPressed: busy ? null : () => _toggle(item),
                    icon: busy
                        ? const IosSpinner(color: Colors.white, size: 16)
                        : const Icon(CupertinoIcons.play_fill, size: 16),
                    label: const Text(
                      'Lanjutkan',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                : OutlinedButton.icon(
                    onPressed: busy || expired ? null : () => _toggle(item),
                    icon: busy
                        ? const IosSpinner(color: AppColors.warning, size: 16)
                        : const Icon(CupertinoIcons.pause_fill, size: 16),
                    label: const Text(
                      'Jeda',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.warning,
                      side: BorderSide(
                        color: AppColors.warning.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _timeInfo(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: AppColors.muted, fontSize: 10),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.text,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
