import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/app_colors.dart';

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
  SupabaseClient get supabase => Supabase.instance.client;

  Future<String?>? _ktpUrlFuture;
  Future<String?>? _paymentProofUrlFuture;

  Map<String, dynamic> get transaction => widget.transaction;

  String _value(List<String> keys, String fallback) {
    for (final key in keys) {
      final value = transaction[key];

      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString().trim();
      }
    }

    return fallback;
  }

  Map<String, dynamic>? _evidence(String jenis) {
    final raw = transaction['bukti_penyewaan'];

    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          final evidence = Map<String, dynamic>.from(item);

          if (evidence['jenis_bukti']?.toString() == jenis) {
            return evidence;
          }
        }
      }
    }

    if (raw is Map) {
      final evidence = Map<String, dynamic>.from(raw);

      if (evidence['jenis_bukti']?.toString() == jenis) {
        return evidence;
      }
    }

    return null;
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

  int get durationHours {
    final raw = _value(['duration', 'durasi_jam', 'durasi'], '2');

    return int.tryParse(
          RegExp(r'\d+').firstMatch(raw)?.group(0) ?? '',
        ) ??
        0;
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

  String get transactionId => _value(['kode_transaksi', 'id'], 'TRX-001');

  String get transactionStatus => _value(['status'], 'Status tidak diketahui');

  bool get isQRIS => paymentMethod.toLowerCase().contains('qris');

  bool get needsKtp => durationHours > 6;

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

  Future<String?> _getEvidenceUrl(String jenis) async {
    final evidence = _evidence(jenis);

    if (evidence == null) return null;

    final path = evidence['storage_path']?.toString();

    if (path == null || path.trim().isEmpty) return null;

    final bucket = jenis == 'KTP' ? 'ktp-pelanggan' : 'bukti-pembayaran';

    try {
      return await supabase.storage.from(bucket).createSignedUrl(path, 600);
    } catch (e) {
      debugPrint('Gagal mengambil bukti $jenis: $e');
      return null;
    }
  }

  @override
  void initState() {
    super.initState();

    _ktpUrlFuture = _getEvidenceUrl('KTP');
    _paymentProofUrlFuture = _getEvidenceUrl('Bukti Pembayaran');
  }

  @override
  Widget build(BuildContext context) {
    final ktpAvailable = _evidence('KTP') != null;
    final paymentProofAvailable = _evidence('Bukti Pembayaran') != null;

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
              if (isQRIS || paymentProofAvailable) ...[
                const SizedBox(height: 16),
                _buildEvidenceCard(
                  title: 'Bukti Pembayaran',
                  jenis: 'Bukti Pembayaran',
                  available: paymentProofAvailable,
                  future: _paymentProofUrlFuture,
                ),
              ],
              if (needsKtp || ktpAvailable) ...[
                const SizedBox(height: 16),
                _buildEvidenceCard(
                  title: 'Dokumen Identitas (KTP)',
                  jenis: 'KTP',
                  available: ktpAvailable,
                  future: _ktpUrlFuture,
                ),
              ],
              const SizedBox(height: 16),
              _buildInformationCard(),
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

  Widget _buildEvidenceCard({
    required String title,
    required String jenis,
    required bool available,
    required Future<String?>? future,
  }) {
    return _sectionCard(
      title: title,
      icon: jenis == 'KTP' ? CupertinoIcons.person_crop_rectangle : CupertinoIcons.photo,
      children: [
        if (!available)
          _buildEvidenceUnavailable(jenis)
        else
          FutureBuilder<String?>(
            future: future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return _buildEvidenceLoading();
              }

              if (snapshot.hasError ||
                  snapshot.data == null ||
                  snapshot.data!.isEmpty) {
                return _buildEvidenceError();
              }

              return Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.network(
                      snapshot.data!,
                      width: double.infinity,
                      fit: BoxFit.contain,
                      loadingBuilder: (context, child, progress) {
                        if (progress == null) return child;

                        return _buildEvidenceLoading();
                      },
                      errorBuilder: (context, error, stackTrace) {
                        return _buildEvidenceError();
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(
                        Icons.verified_rounded,
                        color: Color(0xFF35D995),
                        size: 16,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          jenis == 'KTP'
                              ? 'Dokumen KTP tersedia'
                              : 'Bukti pembayaran tersedia',
                          style: const TextStyle(
                            color: Color(0xFF35D995),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
      ],
    );
  }

  Widget _buildEvidenceLoading() {
    return Container(
      width: double.infinity,
      height: 190,
      decoration: BoxDecoration(
        color: const Color(0xFF101E32),
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Center(
        child: CircularProgressIndicator.adaptive(
valueColor: AlwaysStoppedAnimation<Color>(AppColors.cyan),
        ),
      ),
    );
  }

  Widget _buildEvidenceUnavailable(String jenis) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF101E32),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.image_not_supported_outlined,
            color: AppColors.muted,
            size: 35,
          ),
          const SizedBox(height: 10),
          Text(
            jenis == 'KTP'
                ? 'Belum ada foto KTP'
                : 'Belum ada bukti pembayaran',
            style: const TextStyle(
              color: AppColors.text,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEvidenceError() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF101E32),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: const Column(
        children: [
          Icon(
            CupertinoIcons.exclamationmark_triangle,
            color: Color(0xFFFFC857),
            size: 35,
          ),
          SizedBox(height: 10),
          Text(
            'Gambar tidak dapat ditampilkan',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.text,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 5),
          Text(
            'Periksa nama bucket, lokasi file, dan izin akses penyimpanan.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInformationCard() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF10243B),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.border,
        ),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            CupertinoIcons.info,
            color: AppColors.cyan,
            size: 19,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Admin dapat melihat informasi transaksi, bukti '
              'pembayaran, dan dokumen identitas pelanggan. '
              'Pengelolaan transaksi tetap dilakukan melalui '
              'halaman yang memiliki akses sesuai peran.',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 11,
                height: 1.6,
              ),
            ),
          ),
        ],
      ),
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
        border: Border.all(
          color: AppColors.border,
        ),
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
