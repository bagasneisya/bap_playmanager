import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/app_colors.dart';
import '../../widgets/ios_widgets.dart';
import '../../widgets/bukti_foto_widget.dart';
import '../../services/bukti_penyewaan_service.dart';
import '../../services/alarm_services.dart';
import '../../services/rental_alarm_controller.dart';
import '../../services/time_format.dart';
import '../../theme/page_style.dart';
import '../../widgets/page_header.dart';
import '../../widgets/top_alert.dart';
import '../../widgets/rupiah_input_formatter.dart';

class TransaksiKasirScreen extends StatefulWidget {
  const TransaksiKasirScreen({super.key});

  @override
  State<TransaksiKasirScreen> createState() => _TransaksiKasirScreenState();
}

class _TransaksiKasirScreenState extends State<TransaksiKasirScreen> {
  final SupabaseClient supabase = Supabase.instance.client;
  final TextEditingController namaController = TextEditingController();
  final TextEditingController nomorTeleponController = TextEditingController();
  final TextEditingController nominalQrisController = TextEditingController();
  final TextEditingController nominalTunaiController = TextEditingController();

  List<Map<String, dynamic>> daftarUnit = [];
  List<Map<String, dynamic>> daftarTarif = [];

  bool isLoading = true;
  bool isSaving = false;
  String? errorMessage;

  String selectedPs = '';
  String selectedRental = 'Di Tempat';
  String selectedPayment = 'Tunai';

  int? selectedUnitId;
  int? selectedDuration;

  File? fotoKtp;
  File? fotoBuktiPembayaran;

  // Informasi transaksi yang sudah berhasil disimpan.
  // Digunakan agar retry upload tidak membuat transaksi baru.
  int? transaksiTersimpanId;
  String? kodeTransaksiTersimpan;

  bool ktpTerunggah = false;
  bool buktiPembayaranTerunggah = false;
  bool ktpWajibUntukTransaksi = false;
  bool alarmTransaksiTerjadwal = false;
  bool nomorTeleponTersimpan = false;
  bool detailPembayaranTersimpan = false;

  // Bawa Pulang: foto KTP wajib (berapa pun durasinya).
  bool get requiresKtp => selectedRental == 'Bawa Pulang';

  // QRIS dan pembayaran campuran memerlukan bukti untuk bagian QRIS.
  bool get requiresPaymentProof =>
      selectedPayment == 'QRIS' ||
      (selectedPayment == 'Campuran' && _nominalQris > 0);

  int _parseNominal(String value) {
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits) ?? 0;
  }

  int get _nominalQris => selectedPayment == 'QRIS'
      ? selectedPrice
      : selectedPayment == 'Campuran'
      ? _parseNominal(nominalQrisController.text)
      : 0;

  int get _nominalTunai => selectedPayment == 'Tunai'
      ? selectedPrice
      : selectedPayment == 'Campuran'
      ? _parseNominal(nominalTunaiController.text)
      : 0;

  int get _totalNominalCampuran => _nominalQris + _nominalTunai;

  // Semua unit yang tersedia (jenis PS mengikuti unit yang dipilih).
  List<Map<String, dynamic>> get unitTersedia => daftarUnit;

  // Hal yang belum dilengkapi sebelum transaksi boleh dikonfirmasi.
  List<String> get missingItems {
    final missing = <String>[];

    if (namaController.text.trim().isEmpty) missing.add('nama pelanggan');
    if (requiresKtp && nomorTeleponController.text.trim().isEmpty) {
      missing.add('nomor telepon pelanggan');
    }
    if (selectedUnit == null) missing.add('unit PS');
    if (selectedTariff == null) missing.add('paket durasi');
    if (selectedPayment == 'Campuran') {
      if (_nominalQris <= 0) missing.add('nominal QRIS');
      if (_nominalTunai <= 0) missing.add('nominal Tunai');
      if (_totalNominalCampuran != selectedPrice) {
        missing.add(
          'total pembayaran harus sama dengan ${formatRupiah(selectedPrice)}',
        );
      }
    }
    if (requiresPaymentProof && fotoBuktiPembayaran == null) {
      missing.add('bukti transaksi QRIS');
    }
    if (requiresKtp && fotoKtp == null) missing.add('foto KTP');

    return missing;
  }

  bool get canSubmit => missingItems.isEmpty;

  List<Map<String, dynamic>> get tarifSesuaiPilihan {
    final hasil = daftarTarif.where((tarif) {
      return tarif['jenis_ps'] == selectedPs &&
          tarif['jenis_sewa'] == selectedRental;
    }).toList();

    hasil.sort(
      (a, b) => (a['durasi_jam'] as num).compareTo(b['durasi_jam'] as num),
    );

    return hasil;
  }

  List<int> get durationOptions {
    return tarifSesuaiPilihan
        .map((tarif) => (tarif['durasi_jam'] as num).toInt())
        .toList();
  }

  Map<String, dynamic>? get selectedTariff {
    if (selectedDuration == null) return null;

    for (final tarif in tarifSesuaiPilihan) {
      if ((tarif['durasi_jam'] as num).toInt() == selectedDuration) {
        return tarif;
      }
    }

    return null;
  }

  int get selectedPrice {
    return (selectedTariff?['harga'] as num?)?.toInt() ?? 0;
  }

  int get selectedBonus {
    return (selectedTariff?['bonus_menit'] as num?)?.toInt() ?? 0;
  }

  Map<String, dynamic>? get selectedUnit {
    if (selectedUnitId == null) return null;

    for (final unit in unitTersedia) {
      if ((unit['id'] as num).toInt() == selectedUnitId) {
        return unit;
      }
    }

    return null;
  }

  List<String> get availablePsTypes =>
      daftarUnit
          .map((unit) => unit['jenis']?.toString().trim() ?? '')
          .where((type) => type.isNotEmpty)
          .toSet()
          .toList()
        ..sort();

  @override
  void initState() {
    super.initState();
    loadFormData();
  }

  @override
  void dispose() {
    namaController.dispose();
    nomorTeleponController.dispose();
    nominalQrisController.dispose();
    nominalTunaiController.dispose();
    super.dispose();
  }

  // Membandingkan nomor unit berdasarkan angka yang terkandung di dalamnya.
  // Mendukung format "1", "PS 01", "Unit 2", dan format teks lainnya.
  int _compareUnitNumbers(dynamic first, dynamic second) {
    final firstText = first?.toString().trim() ?? '';
    final secondText = second?.toString().trim() ?? '';
    final firstMatch = RegExp(r'\d+').firstMatch(firstText);
    final secondMatch = RegExp(r'\d+').firstMatch(secondText);

    final firstNumber = firstMatch == null
        ? null
        : int.tryParse(firstMatch.group(0)!);
    final secondNumber = secondMatch == null
        ? null
        : int.tryParse(secondMatch.group(0)!);

    if (firstNumber != null && secondNumber != null) {
      final numericCompare = firstNumber.compareTo(secondNumber);
      if (numericCompare != 0) return numericCompare;
    } else if (firstNumber != null) {
      return -1;
    } else if (secondNumber != null) {
      return 1;
    }

    return firstText.toLowerCase().compareTo(secondText.toLowerCase());
  }

  // Mengambil unit tersedia dan seluruh tarif dari Supabase.
  Future<void> loadFormData() async {
    if (mounted) {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });
    }

    try {
      // Lepaskan unit dari transaksi yang sudah habis waktunya. Transaksi
      // yang dijeda tetap berstatus berlangsung dan unitnya tetap terpesan.
      try {
        await supabase.rpc('selesaikan_transaksi_kedaluwarsa');
      } catch (error) {
        debugPrint('Gagal menyinkronkan unit rental kedaluwarsa: $error');
      }

      final results = await Future.wait([
        supabase
            .from('ps')
            .select('id, nomor, jenis, status')
            .eq('status', 'Tersedia')
            .order('nomor'),
        supabase
            .from('tarif_sewa')
            .select('id, jenis_ps, jenis_sewa, durasi_jam, harga, bonus_menit')
            .order('jenis_ps')
            .order('durasi_jam'),
      ]);

      if (!mounted) return;

      final units = List<Map<String, dynamic>>.from(results[0]);
      final tariffs = List<Map<String, dynamic>>.from(results[1]);

      // Urutkan nomor unit secara numerik: PS 2 harus muncul sebelum PS 10.
      units.sort((a, b) => _compareUnitNumbers(a['nomor'], b['nomor']));

      setState(() {
        daftarUnit = units;
        daftarTarif = tariffs;

        final availableTypes =
            units
                .map((unit) => unit['jenis']?.toString().trim())
                .where((type) => type != null && type.isNotEmpty)
                .cast<String>()
                .toSet()
                .toList()
              ..sort();

        if (availableTypes.isNotEmpty && !availableTypes.contains(selectedPs)) {
          selectedPs = availableTypes.first;
        }

        _syncSelectedUnit();
        _syncSelectedDuration();

        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
        errorMessage = e.toString();
      });

      _showMessage('Gagal mengambil data transaksi: $e');
    }
  }

  void _syncSelectedUnit() {
    if (daftarUnit.isEmpty) {
      selectedUnitId = null;
      return;
    }

    final masihTersedia = daftarUnit.any(
      (unit) => (unit['id'] as num).toInt() == selectedUnitId,
    );

    if (!masihTersedia) {
      selectedUnitId = (daftarUnit.first['id'] as num).toInt();
    }

    // Jenis PS mengikuti unit yang dipilih agar tarif yang tampil sesuai.
    selectedPs =
        daftarUnit
            .firstWhere(
              (unit) => (unit['id'] as num).toInt() == selectedUnitId,
            )['jenis']
            ?.toString() ??
        '';
  }

  void _syncSelectedDuration() {
    final options = durationOptions;

    if (options.isEmpty) {
      selectedDuration = null;
      fotoKtp = null;
      return;
    }

    if (!options.contains(selectedDuration)) {
      selectedDuration = options.first;
    }

    if (!requiresKtp) {
      fotoKtp = null;
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    TopAlert.auto(context, message);
  }

  String formatRupiah(int angka) {
    final hasil = angka.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => '.',
    );

    return 'Rp$hasil';
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: AppColors.surface,
      hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppColors.primary),
      ),
    );
  }

  // Form pembagian pembayaran QRIS dan Tunai dengan gaya kartu aplikasi.
  Widget _mixedPaymentEditor() {
    final total = _totalNominalCampuran;
    final remaining = selectedPrice - total;
    final isMatch = selectedTariff != null && remaining == 0;

    Widget amountField({
      required String title,
      required String hint,
      required TextEditingController controller,
      required Color accent,
    }) {
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 7),
            TextField(
              controller: controller,
              enabled: !_locked,
              keyboardType: TextInputType.number,
              inputFormatters: const [RupiahInputFormatter()],
              onChanged: (_) => setState(() {}),
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
              decoration: _inputDecoration(hint).copyWith(
                prefixText: 'Rp ',
                prefixStyle: TextStyle(
                  color: accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(CupertinoIcons.arrow_swap, color: AppColors.cyan, size: 17),
              SizedBox(width: 8),
              Text(
                'Pembagian pembayaran',
                style: TextStyle(
                  color: AppColors.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              amountField(
                title: 'QRIS',
                hint: 'Contoh: 15.000',
                controller: nominalQrisController,
                accent: AppColors.cyan,
              ),
              const SizedBox(width: 10),
              amountField(
                title: 'Tunai',
                hint: 'Contoh: 10.000',
                controller: nominalTunaiController,
                accent: AppColors.success,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
            decoration: BoxDecoration(
              color: (isMatch ? AppColors.success : AppColors.warning)
                  .withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: (isMatch ? AppColors.success : AppColors.warning)
                    .withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isMatch
                      ? CupertinoIcons.checkmark_circle_fill
                      : CupertinoIcons.info_circle,
                  color: isMatch ? AppColors.success : AppColors.warning,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    selectedTariff == null
                        ? 'Pilih paket durasi terlebih dahulu.'
                        : isMatch
                        ? 'Total pembayaran sudah sesuai.'
                        : remaining > 0
                        ? 'Masih kurang ${formatRupiah(remaining)}.'
                        : 'Kelebihan ${formatRupiah(remaining.abs())}.',
                    style: TextStyle(
                      color: isMatch ? AppColors.success : AppColors.warning,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  formatRupiah(total),
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 7),
          const Text(
            'Bukti pembayaran hanya diperlukan untuk nominal QRIS.',
            style: TextStyle(color: AppColors.muted, fontSize: 10),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Text(
        title,
        style: const TextStyle(
          color: AppColors.text,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _summaryRow(String title, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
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

  bool get _locked => transaksiTersimpanId != null || isSaving;

  Widget _titleWithTrailing(String title, String? trailing) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (trailing != null)
            Text(
              trailing,
              style: const TextStyle(
                color: AppColors.cyan,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }

  Widget _banner({
    required Color color,
    required IconData icon,
    required String text,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 11,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Kartu unit PS (pilih salah satu).
  Widget _unitTile(Map<String, dynamic> unit) {
    final id = (unit['id'] as num).toInt();
    final selected = selectedUnitId == id;

    return GestureDetector(
      onTap: _locked
          ? null
          : () {
              setState(() {
                selectedUnitId = id;
                selectedPs = unit['jenis']?.toString() ?? '';
                _syncSelectedDuration();
              });
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.14)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  CupertinoIcons.game_controller,
                  color: selected ? AppColors.primary : AppColors.muted,
                  size: 20,
                ),
                const Spacer(),
                Icon(
                  selected
                      ? CupertinoIcons.checkmark_circle_fill
                      : CupertinoIcons.circle,
                  color: selected ? AppColors.primary : AppColors.muted,
                  size: 19,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${unit['nomor']}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              '${unit['jenis']}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.muted, fontSize: 11),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Text(
                'Tersedia',
                style: TextStyle(
                  color: AppColors.success,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _unitGrid() {
    final units = unitTersedia;

    if (units.isEmpty) {
      return _banner(
        color: AppColors.warning,
        icon: CupertinoIcons.exclamationmark_triangle,
        text: 'Tidak ada unit PS yang tersedia saat ini.',
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: units.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        mainAxisExtent: 112,
      ),
      itemBuilder: (context, index) => _unitTile(units[index]),
    );
  }

  // Paket durasi (grid 3 kolom).
  Widget _durationGrid() {
    final options = tarifSesuaiPilihan;

    if (options.isEmpty) {
      return _banner(
        color: AppColors.warning,
        icon: CupertinoIcons.exclamationmark_triangle,
        text: 'Tarif untuk pilihan PS dan jenis sewa ini belum diatur Admin.',
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: options.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        mainAxisExtent: 78,
      ),
      itemBuilder: (context, index) {
        final tarif = options[index];
        final hours = (tarif['durasi_jam'] as num).toInt();
        final price = (tarif['harga'] as num?)?.toInt() ?? 0;
        final bonus = (tarif['bonus_menit'] as num?)?.toInt() ?? 0;
        final selected = selectedDuration == hours;

        return GestureDetector(
          onTap: _locked
              ? null
              : () => setState(() => selectedDuration = hours),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? AppColors.primary : AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: selected ? AppColors.primary : AppColors.border,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$hours jam',
                  style: TextStyle(
                    color: selected ? Colors.white : AppColors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  Fmt.rupiah(price),
                  style: TextStyle(
                    color: selected
                        ? Colors.white.withValues(alpha: 0.9)
                        : AppColors.muted,
                    fontSize: 11,
                  ),
                ),
                if (bonus > 0)
                  Text(
                    '+$bonus mnt',
                    style: TextStyle(
                      color: selected ? Colors.white : AppColors.success,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Kartu unggah dokumen wajib (KTP / bukti QRIS).
  Widget _uploadCard({
    required String title,
    required IconData icon,
    required File? foto,
    required bool uploaded,
    required String hint,
    required ValueChanged<File?> onChanged,
    bool isKtp = false,
  }) {
    final done = foto != null || uploaded;
    final color = done ? AppColors.success : AppColors.warning;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.cyan, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  done ? 'Lengkap' : 'Wajib',
                  style: TextStyle(
                    color: color,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          IgnorePointer(
            ignoring: _locked,
            child: BuktiFotoWidget(
              judul: title,
              tampilkanJudul: false,
              foto: foto,
              onFotoChanged: onChanged,
              ktpCameraGuide: isKtp,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            uploaded ? 'Berhasil diunggah.' : hint,
            style: TextStyle(
              color: uploaded ? AppColors.success : AppColors.muted,
              fontSize: 10,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  // Memeriksa pilihan sebelum transaksi dikirim ke Supabase.
  bool _validateTransaction() {
    if (namaController.text.trim().isEmpty) {
      _showMessage('Nama pelanggan wajib diisi.');
      return false;
    }

    if (selectedUnit == null) {
      _showMessage('Pilih unit PlayStation yang tersedia.');
      return false;
    }

    if (selectedDuration == null || selectedTariff == null) {
      _showMessage('Tarif untuk pilihan ini belum tersedia.');
      return false;
    }

    if (selectedPayment == 'Campuran') {
      if (_nominalQris <= 0 || _nominalTunai <= 0) {
        _showMessage('Nominal QRIS dan Tunai harus lebih dari Rp0.');
        return false;
      }
      if (_totalNominalCampuran != selectedPrice) {
        final selisih = selectedPrice - _totalNominalCampuran;
        _showMessage(
          selisih > 0
              ? 'Pembayaran masih kurang ${formatRupiah(selisih)}.'
              : 'Pembayaran kelebihan ${formatRupiah(selisih.abs())}.',
        );
        return false;
      }
    }

    if (requiresPaymentProof && fotoBuktiPembayaran == null) {
      _showMessage('Bukti transaksi QRIS wajib diunggah.');
      return false;
    }

    if (requiresKtp && nomorTeleponController.text.trim().isEmpty) {
      _showMessage(
        'Nomor telepon pelanggan wajib diisi untuk sewa dibawa pulang.',
      );
      return false;
    }

    if (requiresKtp && fotoKtp == null) {
      _showMessage('Foto KTP wajib diunggah untuk sewa dibawa pulang.');
      return false;
    }

    return true;
  }

  // Menyimpan transaksi melalui RPC Supabase.
  Future<void> _submitTransaction() async {
    if (isSaving) return;

    // Jika transaksi sudah tersimpan, jangan buat transaksi kedua.
    // Lanjutkan proses upload bukti yang mungkin sebelumnya gagal.
    if (transaksiTersimpanId != null) {
      try {
        if (ktpWajibUntukTransaksi && !nomorTeleponTersimpan) {
          await _saveNomorTeleponTersimpan(transaksiTersimpanId!);
        }
        if (!alarmTransaksiTerjadwal) {
          alarmTransaksiTerjadwal = await _scheduleAlarmForSavedTransaction(
            transaksiId: transaksiTersimpanId!,
            namaPelanggan: namaController.text.trim(),
            nomorPs: selectedUnit?['nomor']?.toString() ?? '-',
            jenisPs: selectedUnit?['jenis']?.toString() ?? '-',
            durasiJam: selectedDuration ?? 0,
          );
        }
        await _uploadBuktiTersimpan();
      } catch (error) {
        _showMessage('Gagal menyimpan nomor telepon pelanggan: $error');
      }
      return;
    }

    if (!_validateTransaction()) return;

    setState(() {
      isSaving = true;
    });

    Map<String, dynamic>? profileDiagnosis;

    try {
      // Ambil keadaan profil untuk membantu mendiagnosis penolakan akses dari
      // fungsi database. Pemeriksaan otorisasi utama tetap berada di Supabase.
      final user = supabase.auth.currentUser;
      if (user != null) {
        try {
          final profile = await supabase
              .from('profiles')
              .select()
              .eq('id', user.id)
              .maybeSingle();

          if (profile != null) {
            profileDiagnosis = Map<String, dynamic>.from(profile);
            final role = profileDiagnosis['role']?.toString().trim() ?? '';
            final status =
                profileDiagnosis['status'] ??
                profileDiagnosis['status_akun'] ??
                profileDiagnosis['is_active'] ??
                profileDiagnosis['aktif'];

            debugPrint(
              'Diagnostik buat_transaksi: '
              'user_id=${user.id}, role="$role", status="$status"',
            );
          } else {
            debugPrint(
              'Diagnostik buat_transaksi: baris profiles untuk '
              'user_id=${user.id} tidak ditemukan.',
            );
          }
        } catch (profileError) {
          // Jangan menghentikan penyimpanan hanya karena query diagnostik
          // tidak diizinkan; RPC tetap menjadi sumber keputusan akses.
          debugPrint('Profil diagnostik tidak dapat dibaca: $profileError');
        }
      }

      final response = await supabase.rpc(
        'buat_transaksi',
        params: {
          'p_nama_pelanggan': namaController.text.trim(),
          'p_ps_id': selectedUnitId,
          'p_jenis_sewa': selectedRental,
          'p_durasi_jam': selectedDuration,
          'p_metode_pembayaran': selectedPayment == 'Campuran'
              ? 'QRIS'
              : selectedPayment,
          'p_catatan': null,
        },
      );

      final hasil = Map<String, dynamic>.from(response as Map);

      final id = (hasil['transaksi_id'] as num).toInt();
      final kode = hasil['kode_transaksi']?.toString();

      if (!mounted) return;

      setState(() {
        transaksiTersimpanId = id;
        kodeTransaksiTersimpan = kode;
        ktpWajibUntukTransaksi = requiresKtp;
        ktpTerunggah = false;
        buktiPembayaranTerunggah = false;
      });

      if (requiresKtp) {
        await _saveNomorTeleponTersimpan(id);
      }

      // Jadwalkan alarm pada HP yang membuat transaksi.
      // Kegagalan alarm tidak membatalkan transaksi yang sudah tersimpan.
      alarmTransaksiTerjadwal = await _scheduleAlarmForSavedTransaction(
        transaksiId: id,
        namaPelanggan: namaController.text.trim(),
        nomorPs: selectedUnit?['nomor']?.toString() ?? '-',
        jenisPs: selectedUnit?['jenis']?.toString() ?? '-',
        durasiJam: selectedDuration ?? 0,
      );

      // Setelah RPC berhasil, transaksi sudah tersimpan permanen.
      // Lanjutkan proses dokumen di dalam alur submit yang sama.
      // isSaving memang masih true pada tahap ini, jadi tandai bahwa pemanggilan
      // berasal dari submit awal agar guard retry tidak menghentikan proses.
      await _uploadBuktiTersimpan(dariSubmitAwal: true);
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isSaving = false;
      });

      _showMessage(_friendlyTransactionError(e, profileDiagnosis));
    }
  }

  // Menyimpan nomor telepon pada data pelanggan setelah RPC membuat transaksi.
  // Status tersimpan dipisah agar proses dapat dicoba ulang tanpa membuat transaksi baru.
  Future<void> _saveNomorTeleponTersimpan(int transaksiId) async {
    await supabase.rpc(
      'simpan_nomor_telepon_transaksi',
      params: {
        'p_transaksi_id': transaksiId,
        'p_nomor_telepon': nomorTeleponController.text.trim(),
      },
    );

    if (mounted) {
      setState(() => nomorTeleponTersimpan = true);
    }
  }

  // Mengubah pesan error database menjadi kalimat yang mudah dipahami.
  String _friendlyTransactionError(
    Object error,
    Map<String, dynamic>? profileDiagnosis,
  ) {
    final raw = error is PostgrestException ? error.message : error.toString();

    if (raw.toLowerCase().contains('profil atau akses')) {
      final role = profileDiagnosis?['role']?.toString() ?? 'tidak terbaca';
      final status =
          profileDiagnosis?['status'] ??
          profileDiagnosis?['status_akun'] ??
          profileDiagnosis?['is_active'] ??
          profileDiagnosis?['aktif'] ??
          'kolom status tidak ditemukan';

      return 'Gagal menyimpan transaksi: database menolak akses Kasir. '
          'Data profil yang terbaca: role="$role", status="$status". '
          'Periksa validasi role/status pada fungsi Supabase buat_transaksi.';
    }

    return 'Gagal menyimpan transaksi: $raw';
  }

  // Menjadwalkan alarm lokal untuk transaksi yang baru dibuat.
  Future<bool> _scheduleAlarmForSavedTransaction({
    required int transaksiId,
    required String namaPelanggan,
    required String nomorPs,
    required String jenisPs,
    required int durasiJam,
  }) async {
    try {
      // Ambil waktu selesai resmi dari database, bukan menghitung
      // ulang durasi di perangkat Kasir.
      final data = await supabase
          .from('transaksi')
          .select('waktu_mulai, waktu_selesai')
          .eq('id', transaksiId)
          .single();

      final waktuMulai = DateTime.parse(data['waktu_mulai'].toString())
          .toLocal();
      final waktuSelesai = DateTime.parse(data['waktu_selesai'].toString())
          .toLocal();

      // Minta izin saat alarm pertama kali akan digunakan.
      await AlarmService.instance.requestPermissions();

      await AlarmService.instance.scheduleAlarm(
        transaksiId: transaksiId,
        namaPelanggan: namaPelanggan,
        nomorPs: nomorPs,
        jenisPs: jenisPs,
        durasiJam: durasiJam,
        waktuMulai: waktuMulai,
        waktuSelesai: waktuSelesai,
      );

      // Jangan tampilkan toast sukses di tahap ini. Notifikasi final akan
      // ditampilkan satu kali setelah proses upload dokumen selesai.
      return true;
    } catch (e) {
      debugPrint('Gagal menjadwalkan alarm transaksi $transaksiId: $e');
      return false;
    }
  }

  // Menyimpan rincian nominal ke Supabase setelah bukti QRIS berhasil diunggah.
  // Untuk Tunai/QRIS tunggal, fungsi ini tetap menyimpan satu rincian agar
  // perhitungan saldo memiliki sumber data yang konsisten.
  Future<void> _savePaymentDetails(int transaksiId) async {
    if (detailPembayaranTersimpan) return;

    await supabase.rpc(
      'simpan_detail_pembayaran_transaksi',
      params: {
        'p_transaksi_id': transaksiId,
        'p_nominal_tunai': _nominalTunai,
        'p_nominal_qris': _nominalQris,
      },
    );

    detailPembayaranTersimpan = true;
  }

  // Mengunggah bukti untuk transaksi yang sudah berhasil dibuat.
  // Jika salah satu upload gagal, upload yang sudah berhasil tidak diulang.
  Future<void> _uploadBuktiTersimpan({bool dariSubmitAwal = false}) async {
    final transaksiId = transaksiTersimpanId;

    // Pemanggilan dari _submitTransaction boleh melanjutkan saat isSaving
    // masih true. Pemanggilan tombol Coba Lagi tetap dicegah bila sedang sibuk.
    if (transaksiId == null || (isSaving && !dariSubmitAwal)) return;

    setState(() {
      isSaving = true;
    });

    try {
      if (ktpWajibUntukTransaksi && !ktpTerunggah) {
        if (fotoKtp == null) {
          throw Exception('Foto KTP belum tersedia untuk diunggah.');
        }

        await BuktiPenyewaanService.uploadBukti(
          transaksiId: transaksiId,
          jenisBukti: 'KTP',
          file: fotoKtp!,
        );

        if (!mounted) return;

        setState(() {
          ktpTerunggah = true;
        });
      }

      if (fotoBuktiPembayaran != null && !buktiPembayaranTerunggah) {
        await BuktiPenyewaanService.uploadBukti(
          transaksiId: transaksiId,
          jenisBukti: 'Bukti Pembayaran',
          file: fotoBuktiPembayaran!,
        );

        if (!mounted) return;

        setState(() {
          buktiPembayaranTerunggah = true;
        });
      }

      // Tahap ini dijalankan setelah bukti QRIS selesai diproses agar pemicu
      // konfirmasi pembayaran QRIS yang sudah ada tetap berjalan seperti biasa.
      await _savePaymentDetails(transaksiId);

      if (!mounted) return;

      final kode = kodeTransaksiTersimpan ?? '-';

      setState(() {
        isSaving = false;
      });

      final pesanSukses = alarmTransaksiTerjadwal
          ? 'Transaksi $kode berhasil disimpan dan alarm berhasil dijadwalkan.'
          : 'Transaksi $kode berhasil disimpan, tetapi alarm belum berhasil '
                'dijadwalkan. Periksa izin notifikasi dan alarm HP.';
      _showMessage(pesanSukses);
      RentalAlarmController.instance.reload();

      _resetFormAfterSuccess();
      await loadFormData();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isSaving = false;
      });

      _showMessage(
        'Transaksi ${kodeTransaksiTersimpan ?? ''} sudah tersimpan, '
        'tetapi rincian pembayaran atau upload bukti belum selesai. '
        'Tekan tombol coba lagi untuk melanjutkan. Detail: $e',
      );
    }
  }

  // Membersihkan form setelah transaksi dan upload selesai.
  void _resetFormAfterSuccess() {
    if (!mounted) return;

    setState(() {
      namaController.clear();
      nomorTeleponController.clear();
      nominalQrisController.clear();
      nominalTunaiController.clear();

      fotoKtp = null;
      fotoBuktiPembayaran = null;

      transaksiTersimpanId = null;
      kodeTransaksiTersimpan = null;

      ktpTerunggah = false;
      buktiPembayaranTerunggah = false;
      ktpWajibUntukTransaksi = false;
      alarmTransaksiTerjadwal = false;
      nomorTeleponTersimpan = false;
      detailPembayaranTersimpan = false;
      selectedPayment = 'Tunai';

      selectedUnitId = null;
      selectedDuration = null;
    });
  }

  // Menampilkan gambar QRIS dari assets agar pelanggan dapat memindainya.
  // Popup ditutup melalui ikon X di pojok kanan atas.
  void _showQrisImage() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 40,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Center(
                      child: Text(
                        'QRIS Pembayaran',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.text,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        tooltip: 'Tutup',
                        onPressed: () => Navigator.pop(dialogContext),
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints.tightFor(
                          width: 36,
                          height: 36,
                        ),
                        padding: EdgeInsets.zero,
                        icon: const Icon(
                          CupertinoIcons.xmark,
                          color: AppColors.muted,
                          size: 19,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset(
                  'assets/img/qris.png',
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Gambar QRIS tidak ditemukan. Pastikan assets/img/qris.png tersedia.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingState() {
    return const Center(child: CircularProgressIndicator.adaptive());
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              color: AppColors.warning,
              size: 38,
            ),
            const SizedBox(height: 12),
            const Text(
              'Data transaksi gagal dimuat',
              style: TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              errorMessage ?? 'Terjadi kesalahan.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, fontSize: 11),
            ),
            const SizedBox(height: 15),
            ElevatedButton.icon(
              onPressed: loadFormData,
              icon: const Icon(CupertinoIcons.refresh),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return SafeArea(child: _buildLoadingState());
    }

    if (errorMessage != null) {
      return SafeArea(child: _buildErrorState());
    }

    final saved = transaksiTersimpanId != null;
    final missing = missingItems;
    final now = DateTime.now();

    final endTime = selectedDuration == null
        ? null
        : now.add(Duration(hours: selectedDuration!, minutes: selectedBonus));

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeader(
            title: 'Transaksi',
            subtitle: 'Lengkapi dokumen wajib sebelum konfirmasi.',
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: saved ? () async {} : loadFormData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  PageStyle.horizontalPadding,
                  0,
                  PageStyle.horizontalPadding,
                  110,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (saved) ...[
                      _banner(
                        color: AppColors.warning,
                        icon: CupertinoIcons.exclamationmark_triangle,
                        text:
                            'Transaksi ${kodeTransaksiTersimpan ?? ''} '
                            'sudah tersimpan. Jangan membuat transaksi baru. '
                            'Selesaikan upload bukti dengan tombol di bawah.',
                      ),
                      const SizedBox(height: 18),
                    ],

                    // NAMA PELANGGAN
                    _sectionTitle('Nama pelanggan'),
                    TextField(
                      controller: namaController,
                      enabled: !_locked,
                      textCapitalization: TextCapitalization.words,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 13,
                      ),
                      decoration: _inputDecoration('Masukkan nama pelanggan')
                          .copyWith(
                            suffixIcon: const Icon(
                              CupertinoIcons.person,
                              color: AppColors.muted,
                              size: 19,
                            ),
                          ),
                    ),
                    if (requiresKtp) ...[
                      const SizedBox(height: 12),
                      _sectionTitle('Nomor telepon pelanggan'),
                      TextField(
                        controller: nomorTeleponController,
                        enabled: !_locked,
                        keyboardType: TextInputType.phone,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(
                          color: AppColors.text,
                          fontSize: 13,
                        ),
                        decoration:
                            _inputDecoration(
                              'Masukkan nomor telepon / WhatsApp',
                            ).copyWith(
                              suffixIcon: const Icon(
                                CupertinoIcons.phone,
                                color: AppColors.muted,
                                size: 19,
                              ),
                            ),
                      ),
                    ],
                    const SizedBox(height: 22),

                    // PILIH UNIT
                    _titleWithTrailing(
                      'Pilih unit tersedia',
                      '${unitTersedia.length} unit',
                    ),
                    _unitGrid(),
                    const SizedBox(height: 22),

                    // JENIS PENYEWAAN
                    _sectionTitle('Jenis penyewaan'),
                    IosSegmented(
                      options: const ['Di Tempat', 'Bawa Pulang'],
                      value: selectedRental,
                      height: 42,
                      fontSize: 12,
                      onChanged: (value) {
                        if (_locked) return;

                        setState(() {
                          selectedRental = value;
                          if (!requiresKtp) {
                            fotoKtp = null;
                            nomorTeleponController.clear();
                          }
                          _syncSelectedDuration();
                        });
                      },
                    ),
                    const SizedBox(height: 22),

                    // PAKET DURASI
                    _sectionTitle('Paket durasi'),
                    _durationGrid(),
                    const SizedBox(height: 22),

                    // METODE PEMBAYARAN
                    _sectionTitle('Metode pembayaran'),
                    IosSegmented(
                      options: const ['Tunai', 'QRIS', 'Campuran'],
                      value: selectedPayment,
                      height: 42,
                      fontSize: 12,
                      onChanged: (value) {
                        if (_locked) return;

                        setState(() {
                          selectedPayment = value;
                          if (!requiresPaymentProof) {
                            fotoBuktiPembayaran = null;
                          }
                        });
                      },
                    ),
                    if (selectedPayment == 'Campuran') ...[
                      const SizedBox(height: 12),
                      _mixedPaymentEditor(),
                    ],
                    const SizedBox(height: 14),

                    if (requiresPaymentProof) ...[
                      const SizedBox(height: 14),
                      _uploadCard(
                        title: 'Unggah bukti transaksi QRIS',
                        icon: CupertinoIcons.doc_text_viewfinder,
                        foto: fotoBuktiPembayaran,
                        uploaded: buktiPembayaranTerunggah,
                        hint:
                            'Foto atau tangkapan layar bukti pembayaran '
                            'QRIS. Wajib sebelum konfirmasi.',
                        onChanged: (foto) {
                          setState(() => fotoBuktiPembayaran = foto);
                        },
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _showQrisImage,
                          icon: const Icon(CupertinoIcons.qrcode),
                          label: const Text('Lihat QRIS Pembayaran'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.cyan,
                            side: const BorderSide(color: AppColors.cyan),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],

                    if (requiresKtp) ...[
                      const SizedBox(height: 14),
                      _uploadCard(
                        title: 'Unggah foto KTP',
                        icon: CupertinoIcons.person_crop_rectangle,
                        foto: fotoKtp,
                        uploaded: ktpTerunggah,
                        hint:
                            'Foto KTP pelanggan sebagai jaminan sewa '
                            'dibawa pulang. Wajib sebelum konfirmasi.',
                        isKtp: true,
                        onChanged: (foto) {
                          setState(() => fotoKtp = foto);
                        },
                      ),
                    ],

                    const SizedBox(height: 22),

                    // RINGKASAN
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  Fmt.dayDate(now),
                                  style: const TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                              const Text(
                                'Transaksi baru',
                                style: TextStyle(
                                  color: AppColors.cyan,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const Divider(color: AppColors.border, height: 20),
                          _summaryRow(
                            'Pelanggan',
                            namaController.text.trim().isEmpty
                                ? '-'
                                : namaController.text.trim(),
                          ),
                          _summaryRow(
                            'Unit PS',
                            selectedUnit == null
                                ? '-'
                                : '${selectedUnit!['nomor']} · '
                                      '${selectedUnit!['jenis']}',
                          ),
                          _summaryRow('Penyewaan', selectedRental),
                          _summaryRow(
                            'Durasi',
                            selectedDuration == null
                                ? '-'
                                : '$selectedDuration jam'
                                      '${selectedBonus > 0 ? ' + $selectedBonus mnt' : ''}',
                          ),
                          _summaryRow(
                            'Mulai / estimasi selesai',
                            endTime == null
                                ? '-'
                                : '${Fmt.clockWib(now)} / '
                                      '${Fmt.clockWib(endTime)}',
                          ),
                          _summaryRow('Pembayaran', selectedPayment),
                          if (selectedPayment == 'Campuran') ...[
                            _summaryRow('QRIS', formatRupiah(_nominalQris)),
                            _summaryRow('Tunai', formatRupiah(_nominalTunai)),
                            _summaryRow(
                              'Status nominal',
                              _totalNominalCampuran == selectedPrice
                                  ? 'Sesuai total'
                                  : 'Belum sesuai total',
                            ),
                          ],
                          const Divider(color: AppColors.border, height: 20),
                          Row(
                            children: [
                              const Text(
                                'Total pembayaran',
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 12,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                selectedTariff == null
                                    ? '-'
                                    : Fmt.rupiah(selectedPrice),
                                style: const TextStyle(
                                  color: AppColors.cyan,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    if (!saved && missing.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _banner(
                        color: AppColors.warning,
                        icon: CupertinoIcons.exclamationmark_triangle,
                        text:
                            'Konfirmasi belum tersedia. Lengkapi: '
                            '${missing.join(', ')}.',
                      ),
                    ],

                    const SizedBox(height: 14),

                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton.icon(
                        onPressed: isSaving || (!saved && !canSubmit)
                            ? null
                            : _submitTransaction,
                        icon: isSaving
                            ? const IosSpinner(color: Colors.white, size: 18)
                            : Icon(
                                saved
                                    ? CupertinoIcons.cloud_upload
                                    : canSubmit
                                    ? CupertinoIcons.checkmark_circle
                                    : CupertinoIcons.lock,
                                size: 19,
                              ),
                        label: Text(
                          isSaving
                              ? 'Memproses...'
                              : saved
                              ? 'Coba Upload Bukti Lagi'
                              : 'Konfirmasi transaksi',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    _banner(
                      color: AppColors.cyan,
                      icon: CupertinoIcons.info_circle,
                      text:
                          'Pastikan pembayaran diterima. Sesi dan alarm '
                          'dimulai setelah transaksi dikonfirmasi.',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
