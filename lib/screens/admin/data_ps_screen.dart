import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/app_colors.dart';

class DataPsScreen extends StatefulWidget {
  const DataPsScreen({super.key});

  @override
  State<DataPsScreen> createState() => _DataPsScreenState();
}

class _DataPsScreenState extends State<DataPsScreen> {
  final SupabaseClient supabase = Supabase.instance.client;
  final TextEditingController searchController = TextEditingController();

  List<Map<String, dynamic>> units = [];
  List<Map<String, dynamic>> tariffs = [];
  bool isLoading = true;
  String searchQuery = '';

  int get availableCount =>
      units.where((u) => (u['status'] ?? '') == 'Tersedia').length;
  int get rentedCount =>
      units.where((u) => ['Digunakan', 'Disewa'].contains(u['status'])).length;
  int get pausedCount => units.where((u) => u['status'] == 'Dijeda').length;

  List<Map<String, dynamic>> get filteredUnits {
    final q = searchQuery.trim().toLowerCase();
    if (q.isEmpty) {
      return units;
    }
    return units.where((u) {
      return (u['nomor'] ?? '').toString().toLowerCase().contains(q) ||
          (u['jenis'] ?? '').toString().toLowerCase().contains(q);
    }).toList();
  }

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
    if (mounted) setState(() => isLoading = true);
    try {
      final results = await Future.wait([
        supabase.from('ps').select('id, nomor, jenis, status').order('nomor'),
        supabase
            .from('tarif_sewa')
            .select('id, jenis_ps, jenis_sewa, durasi_jam, harga, bonus_menit')
            .order('durasi_jam'),
      ]);
      if (!mounted) {
        return;
      }
      setState(() {
        units = List<Map<String, dynamic>>.from(results[0]);
        tariffs = List<Map<String, dynamic>>.from(results[1]);
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() => isLoading = false);
      message('Gagal memuat data PS dan tarif: $e');
    }
  }

  void message(String text) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
  }

  int number(dynamic value) {
    if (value is num) {
      return value.toInt();
    }
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String rupiah(dynamic value) {
    final raw = number(value).toString();
    final out = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      out.write(raw[i]);
      final remaining = raw.length - i - 1;
      if (remaining > 0 && remaining % 3 == 0) out.write('.');
    }
    return 'Rp${out.toString()}';
  }

  Color statusColor(String status) {
    switch (status) {
      case 'Tersedia':
        return AppColors.success;
      case 'Digunakan':
      case 'Disewa':
        return const Color(0xFF00B8F0);
      case 'Dijeda':
        return AppColors.warning;
      default:
        return AppColors.muted;
    }
  }

  List<Map<String, dynamic>> tariffsFor(String type) {
    // Kartu mengikuti paket sewa Di Tempat yang juga tersedia pada transaksi.
    return tariffs
        .where((t) => t['jenis_ps'] == type && t['jenis_sewa'] == 'Di Tempat')
        .toList()
      ..sort(
          (a, b) => number(a['durasi_jam']).compareTo(number(b['durasi_jam'])));
  }

  Future<void> openUnitForm({Map<String, dynamic>? unit}) async {
    final editing = unit != null;
    final nameController =
        TextEditingController(text: unit?['nomor']?.toString() ?? '');
    String selectedType = unit?['jenis']?.toString() ?? 'PS3';
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final bottomInset = MediaQuery.of(context).viewInsets.bottom;
          return Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * .88,
              ),
              decoration: const BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                editing ? 'Edit Unit PS' : 'Tambah unit PS',
                                style: const TextStyle(
                                  color: AppColors.text,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            _iconButton(
                              Icons.close,
                              () => Navigator.pop(sheetContext),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Siapkan unit baru beserta paket sewanya.',
                          style:
                              TextStyle(color: AppColors.muted, fontSize: 11),
                        ),
                        const SizedBox(height: 20),
                        _label('Nama unit'),
                        const SizedBox(height: 7),
                        TextField(
                          controller: nameController,
                          textCapitalization: TextCapitalization.characters,
                          style: const TextStyle(
                              color: AppColors.text, fontSize: 12),
                          decoration: _decoration(hint: 'Contoh: PS 07'),
                        ),
                        const SizedBox(height: 14),
                        _label('Tipe PlayStation'),
                        const SizedBox(height: 7),
                        DropdownButtonFormField<String>(
                          initialValue: selectedType,
                          dropdownColor: AppColors.surfaceLight,
                          style: const TextStyle(
                              color: AppColors.text, fontSize: 12),
                          decoration: _decoration(),
                          icon: const Icon(Icons.keyboard_arrow_down,
                              color: AppColors.muted, size: 18),
                          items: const [
                            DropdownMenuItem(value: 'PS3', child: Text('PS3')),
                            DropdownMenuItem(value: 'PS4', child: Text('PS4')),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setSheetState(() => selectedType = v);
                            }
                          },
                        ),
                        const SizedBox(height: 20),
                        const Text(
                          'Paket durasi & harga',
                          style: TextStyle(
                            color: AppColors.text,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Paket Di Tempat untuk tipe PS ini. Pengaturan paket berlaku untuk semua unit dengan tipe yang sama.',
                          style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 10,
                              height: 1.4),
                        ),
                        const SizedBox(height: 12),
                        _tariffEditorPreview(selectedType, sheetContext),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () => _openTariffEditor(
                            jenisPs: selectedType,
                            onChanged: loadData,
                          ),
                          icon: const Icon(Icons.add, size: 17),
                          label: const Text('Tambah / Kelola Paket'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.text,
                            backgroundColor: AppColors.surfaceLight,
                            side: const BorderSide(color: AppColors.border),
                            minimumSize: const Size.fromHeight(42),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                    child: Row(
                      children: [
                        if (editing) ...[
                          Expanded(
                            child: SizedBox(
                              height: 44,
                              child: OutlinedButton.icon(
                                onPressed: saving
                                    ? null
                                    : () async {
                                        final confirmed =
                                            await showDialog<bool>(
                                          context: sheetContext,
                                          builder: (dialogContext) =>
                                              AlertDialog(
                                            backgroundColor: AppColors.surface,
                                            title: const Text(
                                              'Hapus Unit?',
                                              style: TextStyle(
                                                  color: AppColors.text),
                                            ),
                                            content: Text(
                                              'Yakin ingin menghapus ${unit['nomor']}?',
                                              style: const TextStyle(
                                                color: AppColors.muted,
                                                fontSize: 12,
                                              ),
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () => Navigator.pop(
                                                    dialogContext, false),
                                                child: const Text('Batal'),
                                              ),
                                              TextButton(
                                                onPressed: () => Navigator.pop(
                                                    dialogContext, true),
                                                child: const Text(
                                                  'Hapus',
                                                  style: TextStyle(
                                                      color: AppColors.danger),
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                        if (!mounted ||
                                            !sheetContext.mounted ||
                                            confirmed != true) {
                                          return;
                                        }
                                        setSheetState(() => saving = true);
                                        try {
                                          await supabase
                                              .from('ps')
                                              .delete()
                                              .eq('id', unit['id']);
                                          if (!mounted ||
                                              !sheetContext.mounted) {
                                            return;
                                          }
                                          Navigator.pop(sheetContext);
                                          await loadData();
                                          if (mounted) {
                                            message('Unit berhasil dihapus.');
                                          }
                                        } on PostgrestException catch (e) {
                                          if (!sheetContext.mounted) {
                                            return;
                                          }
                                          setSheetState(() => saving = false);
                                          ScaffoldMessenger.of(sheetContext)
                                              .showSnackBar(
                                            SnackBar(
                                                content: Text(
                                                    'Unit tidak dapat dihapus: ${e.message}')),
                                          );
                                        } catch (e) {
                                          if (!sheetContext.mounted) {
                                            return;
                                          }
                                          setSheetState(() => saving = false);
                                          ScaffoldMessenger.of(sheetContext)
                                              .showSnackBar(
                                            SnackBar(
                                                content: Text(
                                                    'Gagal menghapus unit: $e')),
                                          );
                                        }
                                      },
                                icon:
                                    const Icon(Icons.delete_outline, size: 16),
                                label: const Text('Hapus'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.danger,
                                  backgroundColor:
                                      AppColors.danger.withValues(alpha: .10),
                                  side: BorderSide.none,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          flex: editing ? 1 : 1,
                          child: SizedBox(
                            height: 44,
                            child: ElevatedButton.icon(
                              onPressed: saving
                                  ? null
                                  : () async {
                                      final name = nameController.text
                                          .trim()
                                          .toUpperCase();
                                      if (name.isEmpty) {
                                        ScaffoldMessenger.of(sheetContext)
                                            .showSnackBar(
                                          const SnackBar(
                                              content: Text(
                                                  'Nama unit wajib diisi.')),
                                        );
                                        return;
                                      }
                                      final duplicate = units.any((u) =>
                                          (u['nomor'] ?? '')
                                                  .toString()
                                                  .toUpperCase() ==
                                              name &&
                                          (!editing || u['id'] != unit['id']));
                                      if (duplicate) {
                                        ScaffoldMessenger.of(sheetContext)
                                            .showSnackBar(
                                          const SnackBar(
                                              content: Text(
                                                  'Nama unit sudah digunakan.')),
                                        );
                                        return;
                                      }
                                      setSheetState(() => saving = true);
                                      try {
                                        if (editing) {
                                          await supabase.from('ps').update({
                                            'nomor': name,
                                            'jenis': selectedType,
                                          }).eq('id', unit['id']);
                                        } else {
                                          await supabase.from('ps').insert({
                                            'nomor': name,
                                            'jenis': selectedType,
                                            'status': 'Tersedia',
                                          });
                                        }
                                        if (!mounted || !sheetContext.mounted) {
                                          return;
                                        }
                                        Navigator.pop(sheetContext);
                                        await loadData();
                                        if (!mounted) {
                                          return;
                                        }
                                        message(editing
                                            ? 'Data unit berhasil diperbarui.'
                                            : 'Unit PS berhasil ditambahkan.');
                                      } on PostgrestException catch (e) {
                                        if (!sheetContext.mounted) {
                                          return;
                                        }
                                        setSheetState(() => saving = false);
                                        ScaffoldMessenger.of(sheetContext)
                                            .showSnackBar(
                                          SnackBar(
                                              content: Text(
                                                  'Gagal menyimpan unit: ${e.message}')),
                                        );
                                      } catch (e) {
                                        if (!sheetContext.mounted) {
                                          return;
                                        }
                                        setSheetState(() => saving = false);
                                        ScaffoldMessenger.of(sheetContext)
                                            .showSnackBar(
                                          SnackBar(
                                              content: Text(
                                                  'Terjadi kesalahan: $e')),
                                        );
                                      }
                                    },
                              icon: const Icon(Icons.check, size: 16),
                              label: const Text('Simpan'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(9)),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    nameController.dispose();
  }

  Widget _tariffEditorPreview(String type, BuildContext sheetContext) {
    final list = tariffsFor(type);
    if (list.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.background,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Text('Belum ada paket Di Tempat untuk tipe ini.',
            style: TextStyle(color: AppColors.muted, fontSize: 11)),
      );
    }
    return Column(
      children: list
          .map((t) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(child: _miniValue('${t['durasi_jam']} jam')),
                    const SizedBox(width: 7),
                    Expanded(flex: 2, child: _miniValue(rupiah(t['harga']))),
                    _iconButton(
                        Icons.edit_outlined,
                        () => _openTariffEditor(
                              jenisPs: type,
                              tarif: t,
                              onChanged: loadData,
                            )),
                  ],
                ),
              ))
          .toList(),
    );
  }

  Future<void> _openTariffEditor({
    required String jenisPs,
    Map<String, dynamic>? tarif,
    required Future<void> Function() onChanged,
  }) async {
    final editing = tarif != null;
    final duration =
        TextEditingController(text: editing ? '${tarif['durasi_jam']}' : '');
    final price =
        TextEditingController(text: editing ? '${tarif['harga']}' : '');
    final bonus = TextEditingController(
        text: editing ? '${tarif['bonus_menit'] ?? 0}' : '0');
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(editing ? 'Edit Paket' : 'Tambah Paket',
              style: const TextStyle(color: AppColors.text, fontSize: 16)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _label('Tipe PlayStation: $jenisPs'),
                const SizedBox(height: 12),
                TextField(
                  controller: duration,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: AppColors.text, fontSize: 12),
                  decoration: _decoration(label: 'Durasi (jam)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: price,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: AppColors.text, fontSize: 12),
                  decoration: _decoration(label: 'Harga (Rupiah)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bonus,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: AppColors.text, fontSize: 12),
                  decoration: _decoration(label: 'Bonus menit'),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Paket ini disimpan sebagai tarif Di Tempat dan dipakai semua unit dengan tipe yang sama.',
                  style: TextStyle(color: AppColors.muted, fontSize: 10),
                ),
              ],
            ),
          ),
          actions: [
            if (editing)
              TextButton(
                onPressed: saving
                    ? null
                    : () async {
                        setDialogState(() => saving = true);
                        try {
                          await supabase
                              .from('tarif_sewa')
                              .delete()
                              .eq('id', tarif['id']);
                          if (!dialogContext.mounted) {
                            return;
                          }
                          Navigator.pop(dialogContext);
                          await onChanged();
                        } catch (e) {
                          if (!dialogContext.mounted) {
                            return;
                          }
                          setDialogState(() => saving = false);
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            SnackBar(
                                content: Text('Gagal menghapus paket: $e')),
                          );
                        }
                      },
                child: const Text('Hapus',
                    style: TextStyle(color: AppColors.danger)),
              ),
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child:
                  const Text('Batal', style: TextStyle(color: AppColors.muted)),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final d = int.tryParse(duration.text.trim());
                      final h = int.tryParse(price.text.trim());
                      final b = int.tryParse(bonus.text.trim());
                      if (d == null ||
                          d <= 0 ||
                          h == null ||
                          h < 0 ||
                          b == null ||
                          b < 0) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          const SnackBar(
                              content: Text(
                                  'Isi durasi, harga, dan bonus dengan angka yang valid.')),
                        );
                        return;
                      }
                      setDialogState(() => saving = true);
                      try {
                        final data = {
                          'jenis_ps': jenisPs,
                          'jenis_sewa': 'Di Tempat',
                          'durasi_jam': d,
                          'harga': h,
                          'bonus_menit': b,
                          'updated_at':
                              DateTime.now().toUtc().toIso8601String(),
                        };
                        if (editing) {
                          await supabase
                              .from('tarif_sewa')
                              .update(data)
                              .eq('id', tarif['id']);
                        } else {
                          await supabase.from('tarif_sewa').insert(data);
                        }
                        if (!dialogContext.mounted) {
                          return;
                        }
                        Navigator.pop(dialogContext);
                        await onChanged();
                      } on PostgrestException catch (e) {
                        if (!dialogContext.mounted) {
                          return;
                        }
                        setDialogState(() => saving = false);
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          SnackBar(
                              content:
                                  Text('Gagal menyimpan paket: ${e.message}')),
                        );
                      } catch (e) {
                        if (!dialogContext.mounted) {
                          return;
                        }
                        setDialogState(() => saving = false);
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          SnackBar(content: Text('Terjadi kesalahan: $e')),
                        );
                      }
                    },
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white),
              child: saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : Text(editing ? 'Simpan' : 'Tambah'),
            ),
          ],
        ),
      ),
    );
    duration.dispose();
    price.dispose();
    bonus.dispose();
  }

  Future<void> deleteUnit(Map<String, dynamic> unit) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title:
            const Text('Hapus Unit?', style: TextStyle(color: AppColors.text)),
        content: Text(
          'Unit ${unit['nomor']} akan dihapus. Unit yang memiliki riwayat transaksi mungkin tidak dapat dihapus.',
          style: const TextStyle(color: AppColors.muted, fontSize: 12),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Hapus',
                  style: TextStyle(color: AppColors.danger))),
        ],
      ),
    );
    if (!mounted || yes != true) return;
    try {
      await supabase.from('ps').delete().eq('id', unit['id']);
      await loadData();
      if (mounted) {
        message('Unit berhasil dihapus.');
      }
    } on PostgrestException catch (e) {
      if (mounted) {
        message('Unit tidak dapat dihapus: ${e.message}');
      }
    } catch (e) {
      if (mounted) {
        message('Terjadi kesalahan: $e');
      }
    }
  }

  static Widget _label(String text) => Text(
        text,
        style: const TextStyle(
            color: AppColors.text, fontSize: 11, fontWeight: FontWeight.w600),
      );

  static InputDecoration _decoration({String? hint, String? label}) =>
      InputDecoration(
        hintText: hint,
        labelText: label,
        hintStyle: const TextStyle(color: AppColors.muted, fontSize: 11),
        labelStyle: const TextStyle(color: AppColors.muted, fontSize: 11),
        filled: true,
        fillColor: AppColors.background,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.2),
        ),
      );

  static Widget _miniValue(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.background,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(text,
            style: const TextStyle(color: AppColors.text, fontSize: 10)),
      );

  static Widget _iconButton(IconData icon, VoidCallback onTap) => IconButton(
        onPressed: onTap,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints.tightFor(width: 30, height: 30),
        padding: EdgeInsets.zero,
        icon: Icon(icon, color: AppColors.muted, size: 17),
      );

  Widget _summaryCard(String title, int count, Color color) {
    return Expanded(
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('$count',
                style: TextStyle(
                    color: color, fontSize: 17, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.muted, fontSize: 8)),
          ],
        ),
      ),
    );
  }

  Widget _unitCard(Map<String, dynamic> unit) {
    final status = unit['status']?.toString() ?? 'Tersedia';
    final color = statusColor(status);
    final type = unit['jenis']?.toString() ?? '-';
    final packages = tariffsFor(type);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .13),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(status,
                        style: TextStyle(
                            color: color,
                            fontSize: 8,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
              _iconButton(Icons.edit_outlined, () => openUnitForm(unit: unit)),
            ],
          ),
          Row(
            children: [
              const Icon(Icons.sports_esports_outlined,
                  color: AppColors.cyan, size: 13),
              const SizedBox(width: 5),
              Expanded(
                  child: Text('${unit['nomor']}',
                      style: const TextStyle(
                          color: AppColors.text, fontSize: 10))),
              Text(type,
                  style: const TextStyle(color: AppColors.muted, fontSize: 8)),
              PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 110),
                iconSize: 15,
                icon: const Icon(Icons.more_horiz,
                    color: AppColors.muted, size: 15),
                color: AppColors.surfaceLight,
                onSelected: (v) {
                  if (v == 'delete') {
                    deleteUnit(unit);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'delete', child: Text('Hapus unit')),
                ],
              ),
            ],
          ),
          const Divider(height: 8, color: AppColors.border),
          if (packages.isEmpty)
            const Text('Paket belum diatur',
                style: TextStyle(color: AppColors.muted, fontSize: 8))
          else
            ...packages.map((p) => Container(
                  margin: const EdgeInsets.only(bottom: 4),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                        color: AppColors.border.withValues(alpha: .7)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                          child: Text('${p['durasi_jam']} jam',
                              style: const TextStyle(
                                  color: AppColors.muted, fontSize: 8))),
                      Text(rupiah(p['harga']),
                          style: const TextStyle(
                              color: AppColors.muted, fontSize: 8)),
                    ],
                  ),
                )),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Stack(
        children: [
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 9, 16, 10),
                child: Row(
                  children: [
                    Image.asset(
                      'assets/img/logo1.png',
                      width: 74,
                      height: 29,
                      fit: BoxFit.contain,
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceLight,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: const Text(
                        'ADMIN',
                        style: TextStyle(
                          color: AppColors.cyan,
                          fontSize: 8,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text(
                        'Data PlayStation',
                        style: TextStyle(
                          color: AppColors.text,
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Kelola unit dan paket rental Anda.',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 9,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : RefreshIndicator(
                        onRefresh: loadData,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 80),
                          children: [
                            Row(
                              children: [
                                _summaryCard(
                                    'Total unit', units.length, AppColors.text),
                                const SizedBox(width: 6),
                                _summaryCard('Tersedia', availableCount,
                                    AppColors.success),
                                const SizedBox(width: 6),
                                _summaryCard(
                                    'Disewa', rentedCount, AppColors.cyan),
                                const SizedBox(width: 6),
                                _summaryCard(
                                    'Dijeda', pausedCount, AppColors.warning),
                              ],
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: searchController,
                              onChanged: (v) => setState(() => searchQuery = v),
                              style: const TextStyle(
                                color: AppColors.text,
                                fontSize: 10,
                              ),
                              decoration: _decoration(
                                hint: 'Cari nama atau tipe PS',
                              ).copyWith(
                                prefixIcon: const Icon(
                                  Icons.search,
                                  color: AppColors.muted,
                                  size: 16,
                                ),
                                prefixIconConstraints:
                                    const BoxConstraints(minWidth: 36),
                                suffixIcon: searchQuery.isEmpty
                                    ? null
                                    : IconButton(
                                        onPressed: () {
                                          searchController.clear();
                                          setState(() => searchQuery = '');
                                        },
                                        icon: const Icon(
                                          Icons.close,
                                          color: AppColors.muted,
                                          size: 15,
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            if (filteredUnits.isEmpty)
                              Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Text(
                                  searchQuery.isEmpty
                                      ? 'Belum ada unit PlayStation.'
                                      : 'Unit tidak ditemukan.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 10,
                                  ),
                                ),
                              )
                            else
                              GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: filteredUnits.length,
                                gridDelegate:
                                    const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  crossAxisSpacing: 8,
                                  mainAxisSpacing: 8,
                                  mainAxisExtent: 132,
                                ),
                                itemBuilder: (context, index) =>
                                    _unitCard(filteredUnits[index]),
                              ),
                          ],
                        ),
                      ),
              ),
            ],
          ),

          // Tombol tetap berada di pojok kanan bawah layar.
          Positioned(
            right: 16,
            bottom: 16,
            child: SizedBox(
              height: 42,
              child: ElevatedButton.icon(
                onPressed: () => openUnitForm(),
                icon: const Icon(Icons.add, size: 17),
                label: const Text(
                  'Tambah unit PS',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 4,
                  padding: const EdgeInsets.symmetric(horizontal: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
