import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../theme/app_colors.dart';
import '../../services/bukti_penyewaan_service.dart';
import '../../widgets/bukti_transaksi_manager.dart';

class DetailTransaksiScreen extends StatefulWidget {
  final Map<String, dynamic> transaction;

  const DetailTransaksiScreen({
    super.key,
    required this.transaction,
  });

  @override
  State<DetailTransaksiScreen> createState() => _DetailTransaksiScreenState();
}

class _DetailTransaksiScreenState extends State<DetailTransaksiScreen> {
  Map<String, dynamic> get transaction => widget.transaction;

  bool _isCashier = false;
  bool _roleLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadViewerRole();
  }

  Future<void> _loadViewerRole() async {
    try {
      final role = await BuktiPenyewaanService.getCurrentUserRole();
      if (!mounted) return;
      setState(() {
        _isCashier = role == 'kasir';
        _roleLoaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _roleLoaded = true);
    }
  }

  String _value(List<String> keys, String fallback) {
    for (final key in keys) {
      final value = transaction[key];

      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString().trim();
      }
    }

    return fallback;
  }

  String get customerName =>
      _value(['name', 'nama', 'customer'], 'Nama pelanggan');

  String get customerPhone =>
      _value(['phone', 'no_whatsapp', 'telepon', 'no_hp'], '-');

  String get playStation => _value(['unit', 'nomor_ps', 'nomor', 'ps'], 'PS01');

  String get playStationType =>
      _value(['type', 'jenis_ps', 'jenis'], 'PlayStation');

  String get duration {
    final raw = _value(['duration', 'durasi_jam', 'durasi'], '2');

    if (raw.toLowerCase().contains('jam')) {
      return raw;
    }

    return '$raw Jam';
  }

  String get amount {
    final raw = _value(
      ['amount', 'total_harga', 'total', 'harga'],
      '0',
    );

    if (raw.toLowerCase().contains('rp')) {
      return raw;
    }

    final number = int.tryParse(
      raw.replaceAll(RegExp(r'[^0-9]'), ''),
    );

    if (number == null) return raw;

    return 'Rp${_formatRupiah(number)}';
  }

  String _formatRupiah(int number) {
    final value = number.toString();
    final result = StringBuffer();

    for (int i = 0; i < value.length; i++) {
      result.write(value[i]);

      final remaining = value.length - i - 1;

      if (remaining > 0 && remaining % 3 == 0) {
        result.write('.');
      }
    }

    return result.toString();
  }

  String get paymentMethod =>
      _value(['payment', 'metode_pembayaran', 'metode'], 'Tunai');

  List<Map<String, dynamic>> get paymentDetails {
    final raw = transaction['payment_details'];
    if (raw is! List) return [];
    return raw.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  String _paymentRupiah(dynamic value) {
    final amount = value is num ? value.toInt() : int.tryParse(value?.toString() ?? '') ?? 0;
    return 'Rp${_formatRupiah(amount)}';
  }

  String get transactionId => _value(['kode_transaksi', 'id'], 'TRX-001');

  String get transactionStatus => _value(['status'], 'Status tidak diketahui');

  DateTime? get transactionDateTime {
    // Waktu mulai dari database menjadi sumber utama.
    final mulai = transaction['waktu_mulai'];

    if (mulai != null && mulai.toString().trim().isNotEmpty) {
      final parsed = DateTime.tryParse(mulai.toString());
      if (parsed != null) return parsed.toLocal();
    }

    // Mendukung data yang sudah diformat oleh halaman riwayat.
    final time = transaction['time']?.toString();

    if (time != null && time.contains('T')) {
      final parsed = DateTime.tryParse(time);
      if (parsed != null) return parsed.toLocal();
    }

    final waktu = transaction['waktu']?.toString();

    if (waktu != null && waktu.contains('T')) {
      final parsed = DateTime.tryParse(waktu);
      if (parsed != null) return parsed.toLocal();
    }

    return null;
  }

  String get transactionDate {
    final raw = transaction['date'] ?? transaction['tanggal'];

    if (raw != null && raw.toString().trim().isNotEmpty) {
      return raw.toString();
    }

    final date = transactionDateTime;
    if (date == null) return '-';

    const months = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];

    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  String get transactionTime {
    // Gunakan waktu yang sudah diformat jika tersedia.
    final rawTime = transaction['time'] ?? transaction['waktu'];

    if (rawTime != null) {
      final value = rawTime.toString().trim();

      if (value.isNotEmpty && !value.contains('T')) {
        return value;
      }
    }

    final date = transactionDateTime;
    if (date == null) return '-';

    return '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }

  String get statusLabel {
    final status = transactionStatus.trim();

    if (status.isEmpty) return 'Status tidak diketahui';

    return status;
  }

  Color get statusColor {
    switch (transactionStatus.toLowerCase()) {
      case 'selesai':
        return const Color(0xFF35D995);

      case 'dibatalkan':
        return const Color(0xFFFF6B6B);

      case 'berlangsung':
        return const Color(0xFFFFC857);

      default:
        return AppColors.muted;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.text,
        elevation: 0,
        title: const Text(
          'Detail Transaksi',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildTransactionHeader(),
              const SizedBox(height: 20),
              _buildCustomerCard(),
              const SizedBox(height: 16),
              _buildRentalCard(),
              const SizedBox(height: 16),
              _buildPaymentCard(),
              if (_roleLoaded && _isCashier) ...[
                const SizedBox(height: 16),
                _buildEvidenceCard(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTransactionHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0755B8),
            Color(0xFF087DFF),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(
                  CupertinoIcons.doc_text,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.circle,
                      color: statusColor,
                      size: 10,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      statusLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          const Text(
            'Total Transaksi',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            amount,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 16),
          Divider(
            color: Colors.white.withValues(alpha: 0.2),
            height: 1,
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              const Text(
                'ID Transaksi',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                ),
              ),
              const Spacer(),
              Text(
                transactionId,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCustomerCard() {
    return _sectionCard(
      title: 'Informasi Pelanggan',
      icon: CupertinoIcons.person,
      children: [
        _infoRow('Nama pelanggan', customerName),
        _infoRow('Nomor telepon', customerPhone),
      ],
    );
  }

  Widget _buildRentalCard() {
    return _sectionCard(
      title: 'Informasi Penyewaan',
      icon: CupertinoIcons.game_controller,
      children: [
        _infoRow('Unit PlayStation', playStation),
        _infoRow('Jenis PlayStation', playStationType),
        _infoRow('Jenis sewa', _value(['rental', 'jenis_sewa'], '-')),
        _infoRow('Durasi sewa', duration),
        _infoRow('Tanggal transaksi', transactionDate),
        _infoRow('Waktu transaksi', transactionTime),
      ],
    );
  }

  Widget _buildPaymentCard() {
    return _sectionCard(
      title: 'Rincian Pembayaran',
      icon: CupertinoIcons.creditcard,
      children: [
        _infoRow('Metode pembayaran', paymentMethod),
        if (paymentMethod == 'Campuran' && paymentDetails.isNotEmpty) ...[
          _infoRow(
            'QRIS',
            _paymentRupiah(paymentDetails
                .where((item) => item['metode_pembayaran'] == 'QRIS')
                .fold<num>(0, (sum, item) => sum + (item['nominal'] as num? ?? 0))),
          ),
          _infoRow(
            'Tunai',
            _paymentRupiah(paymentDetails
                .where((item) => item['metode_pembayaran'] == 'Tunai')
                .fold<num>(0, (sum, item) => sum + (item['nominal'] as num? ?? 0))),
          ),
        ],
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.2),
            ),
          ),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Total dibayarkan',
                  style: TextStyle(
                    color: AppColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                amount,
                style: const TextStyle(
                  color: AppColors.cyan,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }


  Widget _buildEvidenceCard() {
    final id = int.tryParse(
      (transaction['database_id'] ?? transaction['id'] ?? '').toString(),
    );
    return _sectionCard(
      title: 'Foto KTP & Bukti Pembayaran',
      icon: CupertinoIcons.photo,
      children: [
        if (id == null)
          const Text(
            'ID transaksi tidak tersedia untuk memuat foto.',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          )
        else
          BuktiTransaksiManager(transaksiId: id, embedded: true),
      ],
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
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
              Icon(
                icon,
                color: AppColors.cyan,
                size: 19,
              ),
              const SizedBox(width: 9),
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          ...children,
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
