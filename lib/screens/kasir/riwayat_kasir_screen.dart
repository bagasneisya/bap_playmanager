import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/time_format.dart';
import '../../theme/app_colors.dart';
import '../../theme/page_style.dart';
import '../../widgets/accent_card.dart';
import '../../widgets/ios_widgets.dart';
import '../../widgets/page_header.dart';
import '../../widgets/period_filter.dart';
import '../../widgets/top_alert.dart';

class RiwayatKasirScreen extends StatefulWidget {
  const RiwayatKasirScreen({super.key});

  @override
  State<RiwayatKasirScreen> createState() => _RiwayatKasirScreenState();
}

class _RiwayatKasirScreenState extends State<RiwayatKasirScreen> {
  final SupabaseClient supabase = Supabase.instance.client;
  final TextEditingController searchController = TextEditingController();

  List<Map<String, dynamic>> rows = [];
  bool isLoading = true;

  String period = 'Hari';
  DateTime date = DateTime.now();
  String statusFilter = 'Semua';

  static const List<String> statusOptions = [
    'Semua',
    'Berlangsung',
    'Selesai',
    'Dibatalkan',
  ];

  @override
  void initState() {
    super.initState();
    loadData();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  Future<void> loadData() async {
    setState(() => isLoading = true);

    try {
      final result = await supabase.from('transaksi').select('''
            id,
            kode_transaksi,
            jenis_sewa,
            durasi_jam,
            total_harga,
            metode_pembayaran,
            status,
            status_pembayaran,
            waktu_mulai,
            waktu_selesai,
            pelanggan(nama),
            ps(nomor, jenis)
          ''').order('waktu_mulai', ascending: false);

      if (!mounted) return;

      setState(() {
        rows = List<Map<String, dynamic>>.from(result);
        isLoading = false;
      });
    } catch (error) {
      debugPrint('Gagal memuat riwayat kasir: $error');

      if (!mounted) return;

      setState(() => isLoading = false);
      TopAlert.error(context, 'Gagal memuat riwayat transaksi.');
    }
  }

  // ---------------------------------------------------------
  // DATA TURUNAN
  // ---------------------------------------------------------

  String _name(Map<String, dynamic> row) {
    final p = row['pelanggan'];
    return p is Map && p['nama'] != null ? p['nama'].toString() : 'Pelanggan';
  }

  String _unit(Map<String, dynamic> row) {
    final p = row['ps'];
    if (p is! Map) return '-';
    return '${p['nomor'] ?? '-'} · ${p['jenis'] ?? '-'}';
  }

  int _amount(Map<String, dynamic> row) =>
      (row['total_harga'] as num?)?.toInt() ?? 0;

  /// Transaksi dalam periode terpilih (untuk kartu total).
  List<Map<String, dynamic>> get periodRows {
    return rows.where((row) {
      return PeriodRange.contains(period, date, row['waktu_mulai']);
    }).toList();
  }

  List<Map<String, dynamic>> get incomeRows {
    return periodRows.where((row) {
      return row['status_pembayaran'] == 'Lunas' &&
          row['status'] != 'Dibatalkan';
    }).toList();
  }

  int get totalIncome =>
      incomeRows.fold<int>(0, (sum, row) => sum + _amount(row));

  /// Daftar yang ditampilkan: periode + status + pencarian.
  List<Map<String, dynamic>> get visibleRows {
    final query = searchController.text.trim().toLowerCase();

    return periodRows.where((row) {
      if (statusFilter != 'Semua' && row['status'] != statusFilter) {
        return false;
      }

      if (query.isEmpty) return true;

      return _name(row).toLowerCase().contains(query) ||
          _unit(row).toLowerCase().contains(query) ||
          (row['kode_transaksi']?.toString().toLowerCase() ?? '')
              .contains(query);
    }).toList();
  }

  // ---------------------------------------------------------
  // TAMPILAN
  // ---------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final list = visibleRows;

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeader(
            title: 'Riwayat Transaksi',
            subtitle: 'Pantau seluruh transaksi penyewaan PS.',
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: loadData,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  PageStyle.horizontalPadding,
                  0,
                  PageStyle.horizontalPadding,
                  110,
                ),
                children: [
                  // FILTER PERIODE
                  PeriodFilterBar(
                    period: period,
                    date: date,
                    onPeriodChanged: (value) =>
                        setState(() => period = value),
                    onDateChanged: (value) => setState(() => date = value),
                  ),
                  const SizedBox(height: 16),

                  // KARTU TOTAL (HIJAU)
                  AccentSummaryCard(
                    title: 'Total Keseluruhan Rental',
                    amount: isLoading ? '...' : Fmt.rupiah(totalIncome),
                    accent: const Color(0xFF22C55E),
                    icon: CupertinoIcons.arrow_up_right,
                    info: isLoading
                        ? 'Memuat transaksi...'
                        : '${incomeRows.length} transaksi lunas',
                  ),
                  const SizedBox(height: 16),

                  // PENCARIAN
                  TextField(
                    controller: searchController,
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 12,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Cari nama pelanggan, unit, atau kode...',
                      hintStyle: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                      prefixIcon: const Icon(
                        CupertinoIcons.search,
                        color: AppColors.muted,
                        size: 20,
                      ),
                      suffixIcon: searchController.text.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                searchController.clear();
                                setState(() {});
                              },
                              icon: const Icon(
                                CupertinoIcons.xmark,
                                color: AppColors.muted,
                                size: 18,
                              ),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // FILTER STATUS
                  IosSegmented(
                    options: statusOptions,
                    value: statusFilter,
                    fontSize: 10,
                    height: 38,
                    onChanged: (value) =>
                        setState(() => statusFilter = value),
                  ),
                  const SizedBox(height: 18),

                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Daftar Transaksi',
                          style: TextStyle(
                            color: AppColors.text,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        '${list.length} transaksi',
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  if (isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(
                        child: IosSpinner(color: AppColors.muted, size: 28),
                      ),
                    )
                  else if (list.isEmpty)
                    _emptyState()
                  else
                    ...list.map(_transactionCard),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: const Column(
        children: [
          Icon(CupertinoIcons.doc_text, color: AppColors.muted, size: 38),
          SizedBox(height: 12),
          Text(
            'Transaksi tidak ditemukan',
            style: TextStyle(
              color: AppColors.text,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 5),
          Text(
            'Tidak ada transaksi pada periode atau pencarian ini.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 11,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Berlangsung':
        return AppColors.cyan;
      case 'Selesai':
        return AppColors.success;
      case 'Dibatalkan':
        return AppColors.danger;
      default:
        return AppColors.muted;
    }
  }

  Widget _transactionCard(Map<String, dynamic> row) {
    final status = row['status']?.toString() ?? '-';
    final color = _statusColor(status);

    final start = DateTime.tryParse(row['waktu_mulai']?.toString() ?? '');

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _name(row),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    color: color,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${row['kode_transaksi'] ?? '-'}'
            '${start == null ? '' : ' · ${Fmt.dateTime(start)}'}',
            style: const TextStyle(color: AppColors.muted, fontSize: 11),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_unit(row)} · ${row['jenis_sewa'] ?? '-'} · '
                  '${row['durasi_jam'] ?? '-'} jam',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 11,
                  ),
                ),
              ),
              Text(
                Fmt.rupiah(_amount(row)),
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Pembayaran ${row['metode_pembayaran'] ?? '-'} · '
            '${row['status_pembayaran'] ?? '-'}',
            style: const TextStyle(color: AppColors.muted, fontSize: 10),
          ),
        ],
      ),
    );
  }
}
