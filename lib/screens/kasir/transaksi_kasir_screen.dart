import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/app_colors.dart';
import '../../widgets/ios_widgets.dart';
import '../../widgets/bukti_foto_widget.dart';
import '../../services/bukti_penyewaan_service.dart';
import '../../services/alarm_services.dart';

class TransaksiKasirScreen extends StatefulWidget {
  const TransaksiKasirScreen({super.key});

  @override
  State<TransaksiKasirScreen> createState() => _TransaksiKasirScreenState();
}

class _TransaksiKasirScreenState extends State<TransaksiKasirScreen> {
  final SupabaseClient supabase = Supabase.instance.client;
  final TextEditingController namaController = TextEditingController();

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

  bool get requiresKtp =>
      selectedRental == 'Bawa Pulang' && (selectedDuration ?? 0) > 6;

  List<Map<String, dynamic>> get unitTersedia {
    return daftarUnit.where((unit) {
      return unit['jenis'] == selectedPs;
    }).toList();
  }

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

  List<String> get availablePsTypes => daftarUnit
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
    super.dispose();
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
      final results = await Future.wait([
        supabase
            .from('ps')
            .select('id, nomor, jenis, status')
            .eq('status', 'Tersedia')
            .order('nomor'),
        supabase
            .from('tarif_sewa')
            .select(
              'id, jenis_ps, jenis_sewa, durasi_jam, harga, bonus_menit',
            )
            .order('jenis_ps')
            .order('durasi_jam'),
      ]);

      if (!mounted) return;

      final units = List<Map<String, dynamic>>.from(results[0]);
      final tariffs = List<Map<String, dynamic>>.from(results[1]);

      setState(() {
        daftarUnit = units;
        daftarTarif = tariffs;

        final availableTypes = units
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
    final tersedia = unitTersedia;

    if (tersedia.isEmpty) {
      selectedUnitId = null;
      return;
    }

    final masihTersedia = tersedia.any(
      (unit) => (unit['id'] as num).toInt() == selectedUnitId,
    );

    if (!masihTersedia) {
      selectedUnitId = (tersedia.first['id'] as num).toInt();
    }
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

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.surfaceLight,
        behavior: SnackBarBehavior.floating,
      ),
    );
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
      hintStyle: const TextStyle(
        color: AppColors.muted,
        fontSize: 12,
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 14,
      ),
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

  Widget _fieldLabel(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Text(
        title,
        style: const TextStyle(
          color: AppColors.muted,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _selectCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: transaksiTersimpanId != null || isSaving ? null : onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primary.withValues(alpha: 0.12)
                : AppColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.border,
              width: selected ? 1.3 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                color: selected ? AppColors.primary : AppColors.muted,
                size: 22,
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 10,
                ),
              ),
            ],
          ),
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
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 12,
            ),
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

  Widget _buildUnitDropdown() {
    final units = unitTersedia;

    if (units.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: const Text(
          'Tidak ada unit PS yang tersedia untuk jenis ini.',
          style: TextStyle(
            color: AppColors.warning,
            fontSize: 12,
          ),
        ),
      );
    }

    return IosPickerField<int>(
      hint: 'Pilih unit PlayStation',
      title: 'Pilih unit PlayStation',
      value: selectedUnitId,
      options: units.map((unit) {
        final id = (unit['id'] as num).toInt();

        return MapEntry<int, String>(
          id,
          '${unit['nomor']} - ${unit['jenis']}',
        );
      }).toList(),
      onChanged: transaksiTersimpanId != null || isSaving
          ? null
          : (value) {
              setState(() {
                selectedUnitId = value;
              });
            },
    );
  }

  Widget _buildDurationOptions() {
    final options = durationOptions;

    if (options.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: const Text(
          'Tarif untuk pilihan PS dan jenis sewa ini belum diatur Admin.',
          style: TextStyle(
            color: AppColors.warning,
            fontSize: 12,
            height: 1.5,
          ),
        ),
      );
    }

    return Wrap(
      spacing: 9,
      runSpacing: 9,
      children: options.map((duration) {
        final selected = selectedDuration == duration;

        return ChoiceChip(
          label: Text('$duration Jam'),
          selected: selected,
          onSelected: transaksiTersimpanId != null || isSaving
              ? null
              : (value) {
                  if (!value) return;

                  setState(() {
                    selectedDuration = duration;

                    if (!requiresKtp) {
                      fotoKtp = null;
                    }
                  });
                },
          selectedColor: AppColors.primary,
          backgroundColor: AppColors.surface,
          side: BorderSide(
            color: selected ? AppColors.primary : AppColors.border,
          ),
          labelStyle: TextStyle(
            color: selected ? Colors.white : AppColors.text,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
          showCheckmark: false,
          pressElevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildPriceInformation() {
    if (selectedTariff == null) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        children: [
          _summaryRow('Harga dari Admin', formatRupiah(selectedPrice)),
          _summaryRow('Bonus waktu', '$selectedBonus menit'),
          const Divider(color: AppColors.border, height: 18),
          _summaryRow('Total pembayaran', formatRupiah(selectedPrice)),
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

    if (requiresKtp && fotoKtp == null) {
      _showMessage(
        'Foto KTP wajib dipilih untuk sewa dibawa pulang lebih dari 6 jam.',
      );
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
      await _uploadBuktiTersimpan();
      return;
    }

    if (!_validateTransaction()) return;

    setState(() {
      isSaving = true;
    });

    try {
      final response = await supabase.rpc(
        'buat_transaksi',
        params: {
          'p_nama_pelanggan': namaController.text.trim(),
          'p_ps_id': selectedUnitId,
          'p_jenis_sewa': selectedRental,
          'p_durasi_jam': selectedDuration,
          'p_metode_pembayaran': selectedPayment,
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

      // Jadwalkan alarm pada HP yang membuat transaksi.
      // Kegagalan alarm tidak membatalkan transaksi yang sudah tersimpan.
      await _scheduleAlarmForSavedTransaction(
        transaksiId: id,
        namaPelanggan: namaController.text.trim(),
        nomorPs: selectedUnit?['nomor']?.toString() ?? '-',
      );

      // Setelah RPC berhasil, transaksi sudah tersimpan permanen.
      // Upload foto dilakukan setelahnya.
      await _uploadBuktiTersimpan();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isSaving = false;
      });

      _showMessage('Gagal menyimpan transaksi: $e');
    }
  }

  // Menjadwalkan alarm lokal untuk transaksi yang baru dibuat.
  Future<void> _scheduleAlarmForSavedTransaction({
    required int transaksiId,
    required String namaPelanggan,
    required String nomorPs,
  }) async {
    try {
      // Ambil waktu selesai resmi dari database, bukan menghitung
      // ulang durasi di perangkat Kasir.
      final data = await supabase
          .from('transaksi')
          .select('waktu_selesai')
          .eq('id', transaksiId)
          .single();

      final waktuSelesai = DateTime.parse(
        data['waktu_selesai'].toString(),
      ).toLocal();

      // Minta izin saat alarm pertama kali akan digunakan.
      await AlarmService.instance.requestPermissions();

      await AlarmService.instance.scheduleAlarm(
        transaksiId: transaksiId,
        namaPelanggan: namaPelanggan,
        nomorPs: nomorPs,
        waktuSelesai: waktuSelesai,
      );

      if (mounted) {
        _showMessage('Alarm transaksi berhasil dijadwalkan di HP ini.');
      }
    } catch (e) {
      debugPrint('Gagal menjadwalkan alarm transaksi $transaksiId: $e');

      if (mounted) {
        _showMessage(
          'Transaksi tersimpan, tetapi alarm gagal dijadwalkan. '
          'Periksa izin notifikasi dan alarm HP. Detail: $e',
        );
      }
    }
  }

  // Mengunggah bukti untuk transaksi yang sudah berhasil dibuat.
  // Jika salah satu upload gagal, upload yang sudah berhasil tidak diulang.
  Future<void> _uploadBuktiTersimpan() async {
    final transaksiId = transaksiTersimpanId;

    if (transaksiId == null || isSaving) return;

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

      if (!mounted) return;

      final kode = kodeTransaksiTersimpan ?? '-';

      setState(() {
        isSaving = false;
      });

      _showMessage('Transaksi $kode berhasil disimpan.');

      _resetFormAfterSuccess();
      await loadFormData();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isSaving = false;
      });

      _showMessage(
        'Transaksi ${kodeTransaksiTersimpan ?? ''} sudah tersimpan, '
        'tetapi upload bukti belum selesai. '
        'Tekan tombol coba lagi untuk melanjutkan. Detail: $e',
      );
    }
  }

  // Membersihkan form setelah transaksi dan upload selesai.
  void _resetFormAfterSuccess() {
    if (!mounted) return;

    setState(() {
      namaController.clear();

      fotoKtp = null;
      fotoBuktiPembayaran = null;

      transaksiTersimpanId = null;
      kodeTransaksiTersimpan = null;

      ktpTerunggah = false;
      buktiPembayaranTerunggah = false;
      ktpWajibUntukTransaksi = false;

      selectedUnitId = null;
      selectedDuration = null;
    });
  }

  Widget _buildLoadingState() {
    return const Center(
      child: CircularProgressIndicator.adaptive(
),
    );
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
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 11,
              ),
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

    final transaksiSudahTersimpan = transaksiTersimpanId != null;

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: transaksiSudahTersimpan ? () async {} : loadFormData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Transaksi Baru',
                style: TextStyle(
                  color: AppColors.text,
                  fontSize: 23,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'Masukkan informasi penyewaan pelanggan.',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 12,
                ),
              ),

              if (transaksiSudahTersimpan) ...[
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppColors.warning.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    'Transaksi ${kodeTransaksiTersimpan ?? ''} sudah tersimpan. '
                    'Jangan membuat transaksi baru. Selesaikan upload bukti '
                    'menggunakan tombol di bawah.',
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 11,
                      height: 1.5,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 25),

              // INFORMASI PELANGGAN
              _sectionTitle('Informasi Pelanggan'),
              _fieldLabel('Nama Pelanggan'),

              TextField(
                controller: namaController,
                enabled: !transaksiSudahTersimpan && !isSaving,
                textCapitalization: TextCapitalization.words,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 13,
                ),
                decoration: _inputDecoration(
                  'Masukkan nama pelanggan',
                ),
              ),

              const SizedBox(height: 25),

              // JENIS PLAYSTATION
              _sectionTitle('Pilih Jenis PlayStation'),

              if (availablePsTypes.isEmpty)
                const Text(
                  'Belum ada tipe PS yang tersedia. Tambahkan unit melalui menu Admin.',
                  style: TextStyle(color: AppColors.warning, fontSize: 11),
                )
              else
                SizedBox(
                  height: 100,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: availablePsTypes.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (context, index) {
                      final type = availablePsTypes[index];
                      final selected = selectedPs == type;
                      return InkWell(
                        onTap: transaksiTersimpanId != null || isSaving
                            ? null
                            : () {
                                setState(() {
                                  selectedPs = type;
                                  _syncSelectedUnit();
                                  _syncSelectedDuration();
                                });
                              },
                        borderRadius: BorderRadius.circular(18),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: 150,
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.primary.withValues(alpha: 0.12)
                                : AppColors.surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: selected ? AppColors.primary : AppColors.border,
                              width: selected ? 1.3 : 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                CupertinoIcons.game_controller,
                                color: selected ? AppColors.primary : AppColors.muted,
                                size: 22,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                type,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.text,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${daftarUnit.where((unit) => unit['jenis'] == type).length} unit tersedia',
                                style: const TextStyle(color: AppColors.muted, fontSize: 10),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

              const SizedBox(height: 17),

              _fieldLabel('Unit PlayStation'),
              _buildUnitDropdown(),

              const SizedBox(height: 25),

              // JENIS PENYEWAAN
              _sectionTitle('Jenis Penyewaan'),

              Row(
                children: [
                  _selectCard(
                    title: 'Di Tempat',
                    subtitle: 'Bermain di lokasi rental',
                    icon: Icons.storefront_outlined,
                    selected: selectedRental == 'Di Tempat',
                    onTap: () {
                      setState(() {
                        selectedRental = 'Di Tempat';
                        fotoKtp = null;
                        _syncSelectedDuration();
                      });
                    },
                  ),
                  const SizedBox(width: 12),
                  _selectCard(
                    title: 'Bawa Pulang',
                    subtitle: 'Disewa untuk dibawa pulang',
                    icon: CupertinoIcons.house,
                    selected: selectedRental == 'Bawa Pulang',
                    onTap: () {
                      setState(() {
                        selectedRental = 'Bawa Pulang';
                        fotoKtp = null;
                        _syncSelectedDuration();
                      });
                    },
                  ),
                ],
              ),

              const SizedBox(height: 25),

              // DURASI
              _sectionTitle('Durasi Penyewaan'),
              _buildDurationOptions(),

              const SizedBox(height: 15),

              _buildPriceInformation(),

              // FOTO KTP
              if (requiresKtp) ...[
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppColors.warning.withValues(alpha: 0.45),
                    ),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        CupertinoIcons.person_crop_rectangle,
                        color: AppColors.warning,
                        size: 21,
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Penyewaan dibawa pulang lebih dari 6 jam '
                          'memerlukan foto KTP pelanggan sebagai data jaminan.',
                          style: TextStyle(
                            color: AppColors.text,
                            fontSize: 11,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 15),
                IgnorePointer(
                  ignoring: transaksiSudahTersimpan || isSaving,
                  child: BuktiFotoWidget(
                    judul: 'Foto KTP Pelanggan',
                    foto: fotoKtp,
                    onFotoChanged: (foto) {
                      setState(() => fotoKtp = foto);
                    },
                  ),
                ),
                if (ktpTerunggah)
                  const Text(
                    'Foto KTP berhasil diunggah.',
                    style: TextStyle(
                      color: AppColors.success,
                      fontSize: 11,
                    ),
                  ),
              ],

              const SizedBox(height: 25),

              // METODE PEMBAYARAN
              _sectionTitle('Metode Pembayaran'),

              Row(
                children: [
                  _selectCard(
                    title: 'Tunai',
                    subtitle: 'Pembayaran cash',
                    icon: CupertinoIcons.money_dollar_circle,
                    selected: selectedPayment == 'Tunai',
                    onTap: () {
                      setState(() => selectedPayment = 'Tunai');
                    },
                  ),
                  const SizedBox(width: 12),
                  _selectCard(
                    title: 'QRIS',
                    subtitle: 'Pembayaran digital',
                    icon: CupertinoIcons.creditcard,
                    selected: selectedPayment == 'QRIS',
                    onTap: () {
                      setState(() => selectedPayment = 'QRIS');
                    },
                  ),
                ],
              ),

              const SizedBox(height: 20),

              _sectionTitle('Bukti Pembayaran'),

              IgnorePointer(
                ignoring: transaksiSudahTersimpan || isSaving,
                child: BuktiFotoWidget(
                  judul: 'Foto Bukti Pembayaran',
                  foto: fotoBuktiPembayaran,
                  onFotoChanged: (foto) {
                    setState(() => fotoBuktiPembayaran = foto);
                  },
                ),
              ),

              if (buktiPembayaranTerunggah)
                const Padding(
                  padding: EdgeInsets.only(top: 7),
                  child: Text(
                    'Bukti pembayaran berhasil diunggah.',
                    style: TextStyle(
                      color: AppColors.success,
                      fontSize: 11,
                    ),
                  ),
                ),

              const SizedBox(height: 25),

              // RINGKASAN
              _sectionTitle('Ringkasan Penyewaan'),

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
                    _summaryRow(
                      'Pelanggan',
                      namaController.text.trim().isEmpty
                          ? '-'
                          : namaController.text.trim(),
                    ),
                    _summaryRow('Jenis PS', selectedPs),
                    _summaryRow(
                      'Unit PS',
                      selectedUnit?['nomor']?.toString() ?? '-',
                    ),
                    _summaryRow('Penyewaan', selectedRental),
                    _summaryRow(
                      'Durasi',
                      selectedDuration == null ? '-' : '$selectedDuration Jam',
                    ),
                    _summaryRow('Pembayaran', selectedPayment),
                    _summaryRow(
                      'Bonus',
                      selectedTariff == null ? '-' : '$selectedBonus menit',
                    ),
                    _summaryRow(
                      'Foto KTP',
                      ktpTerunggah
                          ? 'Sudah diunggah'
                          : requiresKtp
                              ? (fotoKtp == null
                                  ? 'Belum dipilih'
                                  : 'Sudah dipilih')
                              : 'Tidak diperlukan',
                    ),
                    _summaryRow(
                      'Bukti Pembayaran',
                      buktiPembayaranTerunggah
                          ? 'Sudah diunggah'
                          : fotoBuktiPembayaran == null
                              ? 'Belum dipilih'
                              : 'Sudah dipilih',
                    ),
                    const Divider(
                      color: AppColors.border,
                      height: 22,
                    ),
                    _summaryRow(
                      'Total Pembayaran',
                      selectedTariff == null
                          ? 'Tarif belum tersedia'
                          : formatRupiah(selectedPrice),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 22),

              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: isSaving ? null : _submitTransaction,
                  icon: isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator.adaptive(
strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : Icon(
                          transaksiSudahTersimpan
                              ? CupertinoIcons.cloud_upload
                              : Icons.save_outlined,
                          size: 19,
                        ),
                  label: Text(
                    isSaving
                        ? 'Memproses...'
                        : transaksiSudahTersimpan
                            ? 'Coba Upload Bukti Lagi'
                            : 'Simpan Transaksi',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 10),

              Text(
                transaksiSudahTersimpan
                    ? 'Transaksi sudah tersimpan. Tombol di atas hanya '
                        'melanjutkan upload bukti yang belum berhasil.'
                    : 'Harga dan bonus akan divalidasi kembali oleh '
                        'Supabase ketika transaksi disimpan.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 10,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}