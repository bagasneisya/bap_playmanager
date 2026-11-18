import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/app_colors.dart';

class PengaturanTarifScreen extends StatefulWidget {
  const PengaturanTarifScreen({super.key});

  @override
  State<PengaturanTarifScreen> createState() => _PengaturanTarifScreenState();
}

class _PengaturanTarifScreenState extends State<PengaturanTarifScreen> {
  final SupabaseClient supabase = Supabase.instance.client;

  List<Map<String, dynamic>> daftarTarif = [];

  bool isLoading = true;
  bool isSaving = false;

  @override
  void initState() {
    super.initState();
    ambilTarif();
  }

  // Mengambil seluruh tarif dari Supabase.
  Future<void> ambilTarif() async {
    if (mounted) {
      setState(() => isLoading = true);
    }

    try {
      final response = await supabase
          .from('tarif_sewa')
          .select()
          .order('jenis_ps')
          .order('jenis_sewa')
          .order('durasi_jam');

      if (!mounted) return;

      setState(() {
        daftarTarif = List<Map<String, dynamic>>.from(response);
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => isLoading = false);
      tampilkanPesan('Gagal mengambil data tarif: $e');
    }
  }

  // Menampilkan pesan di bagian bawah layar.
  void tampilkanPesan(String pesan) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(pesan),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // Format angka menjadi format Rupiah.
  String formatRupiah(int angka) {
    final hasil = angka.toString().replaceAllMapped(
          RegExp(r'\B(?=(\d{3})+(?!\d))'),
          (match) => '.',
        );

    return 'Rp$hasil';
  }

  // Form tambah dan edit tarif.
  Future<void> tampilkanFormTarif({
    Map<String, dynamic>? tarif,
  }) async {
    final bool sedangEdit = tarif != null;

    final durasiController = TextEditingController(
      text: sedangEdit ? tarif['durasi_jam'].toString() : '',
    );

    final hargaController = TextEditingController(
      text: sedangEdit ? tarif['harga'].toString() : '',
    );

    final bonusController = TextEditingController(
      text: sedangEdit ? tarif['bonus_menit'].toString() : '0',
    );

    String jenisPs = sedangEdit ? tarif['jenis_ps'] : 'PS3';

    String jenisSewa = sedangEdit ? tarif['jenis_sewa'] : 'Di Tempat';

    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: AppColors.surface,
              title: Text(
                sedangEdit ? 'Edit Tarif' : 'Tambah Tarif',
                style: TextStyle(
                  color: AppColors.text,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Jenis PlayStation',
                        style: TextStyle(color: AppColors.muted),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: jenisPs,
                        dropdownColor: AppColors.surface,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'PS3',
                            child: Text('PS3'),
                          ),
                          DropdownMenuItem(
                            value: 'PS4',
                            child: Text('PS4'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() {
                              jenisPs = value;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Jenis Sewa',
                        style: TextStyle(color: AppColors.muted),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: jenisSewa,
                        dropdownColor: AppColors.surface,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'Di Tempat',
                            child: Text('Di Tempat'),
                          ),
                          DropdownMenuItem(
                            value: 'Dibawa Pulang',
                            child: Text('Dibawa Pulang'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() {
                              jenisSewa = value;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: durasiController,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: AppColors.text),
                        decoration: const InputDecoration(
                          labelText: 'Durasi (jam)',
                          hintText: 'Contoh: 2',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          final angka = int.tryParse(value ?? '');

                          if (angka == null || angka <= 0) {
                            return 'Masukkan durasi dalam jam yang valid';
                          }

                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: hargaController,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: AppColors.text),
                        decoration: const InputDecoration(
                          labelText: 'Harga sewa (Rupiah)',
                          hintText: 'Contoh: 10000',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          final angka = int.tryParse(value ?? '');

                          if (angka == null || angka < 0) {
                            return 'Masukkan harga yang valid';
                          }

                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: bonusController,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: AppColors.text),
                        decoration: const InputDecoration(
                          labelText: 'Bonus menit',
                          hintText: 'Contoh: 10',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          final angka = int.tryParse(value ?? '');

                          if (angka == null || angka < 0) {
                            return 'Masukkan bonus menit yang valid';
                          }

                          return null;
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed:
                      isSaving ? null : () => Navigator.pop(dialogContext),
                  child: Text(
                    'Batal',
                    style: TextStyle(color: AppColors.muted),
                  ),
                ),
                ElevatedButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) {
                            return;
                          }

                          final durasi =
                              int.parse(durasiController.text.trim());

                          final harga = int.parse(hargaController.text.trim());

                          final bonus = int.parse(bonusController.text.trim());

                          setState(() => isSaving = true);

                          try {
                            final data = {
                              'jenis_ps': jenisPs,
                              'jenis_sewa': jenisSewa,
                              'durasi_jam': durasi,
                              'harga': harga,
                              'bonus_menit': bonus,
                              'updated_at':
                                  DateTime.now().toUtc().toIso8601String(),
                            };

                            if (sedangEdit) {
                              await supabase
                                  .from('tarif_sewa')
                                  .update(data)
                                  .eq('id', tarif['id']);
                            } else {
                              await supabase.from('tarif_sewa').insert(data);
                            }

                            // Pastikan halaman dan dialog masih aktif.
                            if (!mounted || !dialogContext.mounted) {
                              return;
                            }

                            Navigator.pop(dialogContext);

                            tampilkanPesan(
                              sedangEdit
                                  ? 'Tarif berhasil diperbarui.'
                                  : 'Tarif berhasil ditambahkan.',
                            );

                            await ambilTarif();
                          } on PostgrestException catch (e) {
                            if (!mounted) return;

                            tampilkanPesan(
                              'Gagal menyimpan tarif: ${e.message}',
                            );
                          } catch (e) {
                            if (!mounted) return;

                            tampilkanPesan('Terjadi kesalahan: $e');
                          } finally {
                            if (mounted) {
                              setState(() => isSaving = false);
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  child: isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(sedangEdit ? 'Simpan' : 'Tambah'),
                ),
              ],
            );
          },
        );
      },
    );

    durasiController.dispose();
    hargaController.dispose();
    bonusController.dispose();
  }

  // Menghapus tarif dari Supabase.
  Future<void> hapusTarif(Map<String, dynamic> tarif) async {
    final konfirmasi = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(
            'Hapus Tarif?',
            style: TextStyle(color: AppColors.text),
          ),
          content: Text(
            'Tarif ${tarif['jenis_ps']} ${tarif['durasi_jam']} jam '
            'akan dihapus.',
            style: TextStyle(color: AppColors.muted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              child: const Text('Hapus'),
            ),
          ],
        );
      },
    );

    if (konfirmasi != true) return;

    try {
      await supabase.from('tarif_sewa').delete().eq('id', tarif['id']);

      if (!mounted) return;

      tampilkanPesan('Tarif berhasil dihapus.');
      await ambilTarif();
    } on PostgrestException catch (e) {
      if (!mounted) return;
      tampilkanPesan('Gagal menghapus tarif: ${e.message}');
    } catch (e) {
      if (!mounted) return;
      tampilkanPesan('Terjadi kesalahan: $e');
    }
  }

  Widget buatKartuTarif(Map<String, dynamic> tarif) {
    final int harga = tarif['harga'] as int;
    final int durasi = tarif['durasi_jam'] as int;
    final int bonus = tarif['bonus_menit'] as int;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${tarif['jenis_ps']} • ${tarif['jenis_sewa']}',
                  style: TextStyle(
                    color: AppColors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Edit tarif',
                onPressed: () => tampilkanFormTarif(tarif: tarif),
                icon: Icon(
                  Icons.edit_outlined,
                  color: AppColors.primary,
                ),
              ),
              IconButton(
                tooltip: 'Hapus tarif',
                onPressed: () => hapusTarif(tarif),
                icon: const Icon(
                  Icons.delete_outline,
                  color: Colors.redAccent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  '$durasi jam',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 14,
                  ),
                ),
              ),
              Text(
                formatRupiah(harga),
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          if (bonus > 0) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.card_giftcard,
                  size: 16,
                  color: AppColors.muted,
                ),
                const SizedBox(width: 6),
                Text(
                  'Bonus $bonus menit',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: Text(
          'Pengaturan Tarif',
          style: TextStyle(
            color: AppColors.text,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: ambilTarif,
            icon: Icon(
              Icons.refresh,
              color: AppColors.text,
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: ambilTarif,
        child: isLoading
            ? const Center(
                child: CircularProgressIndicator(),
              )
            : daftarTarif.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 120),
                      Icon(
                        Icons.price_change_outlined,
                        size: 60,
                        color: AppColors.muted,
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: Text(
                          'Belum ada tarif sewa.',
                          style: TextStyle(
                            color: AppColors.text,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Center(
                        child: Text(
                          'Tambahkan tarif melalui tombol di bawah.',
                          style: TextStyle(color: AppColors.muted),
                        ),
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      Text(
                        'Daftar Tarif Sewa',
                        style: TextStyle(
                          color: AppColors.text,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Atur harga, durasi, dan bonus untuk setiap jenis sewa.',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 18),
                      ...daftarTarif.map(buatKartuTarif),
                    ],
                  ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: isSaving ? null : () => tampilkanFormTarif(),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Tambah Tarif'),
      ),
    );
  }
}
