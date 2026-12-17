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
import '../../screens/admin/detail_transaksi_screen.dart';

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
      final currentUser = supabase.auth.currentUser;
      if (currentUser == null) {
        throw Exception('Sesi login Kasir tidak ditemukan.');
      }

      // Riwayat Kasir hanya menampilkan transaksi yang dibuat oleh akun
      // Kasir yang sedang login. Bukti tetap diambil dari relasi transaksi.
      final result = await supabase
          .from('transaksi')
          .select('''
            id,
            kode_transaksi,
            jenis_sewa,
            durasi_jam,
            total_harga,
            metode_pembayaran,
            status,
            status_pembayaran,
            admin_id,
            bukti_penyewaan(id, transaksi_id, jenis_bukti, storage_path, uploaded_by),
            waktu_mulai,
            waktu_selesai,
            pelanggan(nama, nomor_telepon),
            ps(nomor, jenis)
          ''')
          .eq('admin_id', currentUser.id)
          .order('waktu_mulai', ascending: false);

      final transactionRows = List<Map<String, dynamic>>.from(result);
      final transactionIds = transactionRows
          .map((row) => (row['id'] as num?)?.toInt() ?? 0)
          .where((id) => id > 0)
          .toList();
      final paymentRows = transactionIds.isEmpty
          ? <dynamic>[]
          : await supabase
              .from('detail_pembayaran')
              .select('transaksi_id, metode_pembayaran, nominal')
              .inFilter('transaksi_id', transactionIds);
      final groupedPayments = <int, List<Map<String, dynamic>>>{};
      for (final value in paymentRows) {
        final detail = Map<String, dynamic>.from(value as Map);
        final id = (detail['transaksi_id'] as num).toInt();
        groupedPayments.putIfAbsent(id, () => []).add(detail);
      }

      final enrichedRows = transactionRows.map((row) {
        final details = groupedPayments[(row['id'] as num).toInt()] ??
            <Map<String, dynamic>>[];
        final hasCash = details.any((item) => item['metode_pembayaran'] == 'Tunai');
        final hasQris = details.any((item) => item['metode_pembayaran'] == 'QRIS');
        return <String, dynamic>{
          ...row,
          'payment_details': details,
          'payment_label': hasCash && hasQris
              ? 'Campuran'
              : (row['metode_pembayaran'] ?? '-').toString(),
        };
      }).toList();

      if (!mounted) return;

      setState(() {
        rows = enrichedRows;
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

  String _phone(Map<String, dynamic> row) {
    final pelanggan = row['pelanggan'];
    if (pelanggan is! Map) return '-';
    return pelanggan['nomor_telepon']?.toString() ?? '-';
  }

  String _unit(Map<String, dynamic> row) {
    final p = row['ps'];
    if (p is! Map) return '-';
    return '${p['nomor'] ?? '-'} · ${p['jenis'] ?? '-'}';
  }

  String _unitNumber(Map<String, dynamic> row) {
    final p = row['ps'];
    return p is Map ? p['nomor']?.toString() ?? '-' : '-';
  }

  String _unitType(Map<String, dynamic> row) {
    final p = row['ps'];
    return p is Map ? p['jenis']?.toString() ?? '-' : '-';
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
    // Transaksi yang dikonfirmasi langsung masuk ke pendapatan.
    return periodRows.where((row) => row['status'] != 'Dibatalkan').toList();
  }

  int get totalIncome =>
      incomeRows.fold<int>(0, (sum, row) => sum + _amount(row));

  /// Daftar yang ditampilkan: periode + status + pencarian.
  List<Map<String, dynamic>> get visibleRows {
    final query = searchController.text.trim().toLowerCase();

    return periodRows.where((row) {
      if (query.isEmpty) return true;

      return _name(row).toLowerCase().contains(query) ||
          _unit(row).toLowerCase().contains(query) ||
          (row['kode_transaksi']?.toString().toLowerCase() ?? '').contains(
            query,
          );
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
                    onPeriodChanged: (value) => setState(() => period = value),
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
                        : '${incomeRows.length} transaksi',
                  ),
                  const SizedBox(height: 16),

                  // PENCARIAN
                  TextField(
                    controller: searchController,
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(color: AppColors.text, fontSize: 12),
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
            style: TextStyle(color: AppColors.muted, fontSize: 11, height: 1.5),
          ),
        ],
      ),
    );
  }

  void _openTransactionDetail(Map<String, dynamic> row) {
    final start = DateTime.tryParse(row['waktu_mulai']?.toString() ?? '')
        ?.toLocal();
    final duration = row['durasi_jam']?.toString() ?? '-';
    final ps = row['ps'] is Map
        ? Map<String, dynamic>.from(row['ps'])
        : <String, dynamic>{};
    final customer = row['pelanggan'] is Map
        ? Map<String, dynamic>.from(row['pelanggan'])
        : <String, dynamic>{};

    final detail = <String, dynamic>{
      ...row,
      'database_id': row['id'],
      'name': customer['nama'] ?? _name(row),
      'phone': customer['nomor_telepon'] ?? _phone(row),
      'unit': ps['nomor'] ?? '-',
      'type': ps['jenis'] ?? '-',
      'duration': '$duration jam',
      'amount': _amount(row),
      'payment': row['payment_label'] ?? row['metode_pembayaran'] ?? '-',
      'rental': row['jenis_sewa'] ?? '-',
      'date': start == null ? '-' : Fmt.date(start),
      'time': start == null ? '-' : Fmt.clockWib(start),
    };

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DetailTransaksiScreen(transaction: detail),
      ),
    );
  }

  Widget _transactionCard(Map<String, dynamic> row) {
    final payment = row['payment_label']?.toString() ?? row['metode_pembayaran']?.toString() ?? '-';
    final start = DateTime.tryParse(row['waktu_mulai']?.toString() ?? '');
    final durationHours = row['durasi_jam']?.toString() ?? '-';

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
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              _paymentBadge(payment),
            ],
          ),
          const SizedBox(height: 8),
          _transactionInfoLine(
            'ID Transaksi',
            row['kode_transaksi']?.toString() ?? '-',
          ),
          const SizedBox(height: 5),
          _transactionInfoLine('Telepon', _phone(row)),
          if (payment == 'Campuran') ...[
            const SizedBox(height: 10),
            _paymentBreakdown(row),
          ],
          const SizedBox(height: 12),
          Container(height: 1, color: AppColors.border),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: 6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Nomor PS  ${_unitNumber(row)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tipe PS  ${_unitType(row)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 10,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Durasi  $durationHours jam',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 4,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      Fmt.rupiah(_amount(row)),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 15,
                        height: 1.0,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Icon(
                CupertinoIcons.clock,
                color: AppColors.muted,
                size: 13,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  start == null ? '-' : Fmt.dateTime(start),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.muted, fontSize: 10),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          SizedBox(
            width: double.infinity,
            height: 40,
            child: OutlinedButton.icon(
              onPressed: () => _openTransactionDetail(row),
              icon: const Icon(CupertinoIcons.doc_text, size: 15),
              label: const Text(
                'Detail Transaksi',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.cyan,
                side: BorderSide(color: AppColors.cyan.withValues(alpha: 0.48)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _transactionInfoLine(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 82,
          child: Text(
            label,
            style: const TextStyle(color: AppColors.muted, fontSize: 10),
          ),
        ),
        const Text(
          ': ',
          style: TextStyle(color: AppColors.muted, fontSize: 10),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.muted, fontSize: 10),
          ),
        ),
      ],
    );
  }

  Widget _paymentBreakdown(Map<String, dynamic> row) {
    final raw = row['payment_details'];
    if (raw is! List) return const SizedBox.shrink();
    final details = raw.whereType<Map>().toList();
    if (details.isEmpty) return const SizedBox.shrink();

    int amountFor(String method) {
      return details.where((item) => item['metode_pembayaran'] == method)
          .fold<int>(0, (sum, item) => sum + ((item['nominal'] as num?)?.toInt() ?? 0));
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.8)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(CupertinoIcons.qrcode, color: AppColors.cyan, size: 14),
              const SizedBox(width: 7),
              const Expanded(child: Text('QRIS', style: TextStyle(color: AppColors.muted, fontSize: 10))),
              Text(Fmt.rupiah(amountFor('QRIS')), style: const TextStyle(color: AppColors.text, fontSize: 10, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.payments_outlined, color: AppColors.success, size: 14),
              const SizedBox(width: 7),
              const Expanded(child: Text('Tunai', style: TextStyle(color: AppColors.muted, fontSize: 10))),
              Text(Fmt.rupiah(amountFor('Tunai')), style: const TextStyle(color: AppColors.text, fontSize: 10, fontWeight: FontWeight.w700)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _paymentBadge(String payment) {
    final isTunai = payment.toUpperCase() == 'TUNAI';
    final color = isTunai ? AppColors.success : AppColors.cyan;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.24)),
      ),
      child: Text(
        payment,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
