
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/app_colors.dart';
import 'pengaturan_tarif_screen.dart';

class DataPsScreen extends StatefulWidget {
  const DataPsScreen({super.key});

  @override
  State<DataPsScreen> createState() => _DataPsScreenState();
}

class _DataPsScreenState extends State<DataPsScreen> {
  final SupabaseClient supabase = Supabase.instance.client;

  List<Map<String, dynamic>> units = [];
  bool isLoading = true;

  int get availableCount =>
      units.where((unit) => unit['status'] == 'Tersedia').length;

  int get rentedCount =>
      units.where((unit) => unit['status'] == 'Digunakan').length;

  @override
  void initState() {
    super.initState();
    loadUnits();
  }

  Future<void> loadUnits() async {
    try {
      final response = await supabase
          .from('ps')
          .select('id, nomor, jenis, status')
          .order('nomor');

      if (!mounted) return;

      setState(() {
        units = List<Map<String, dynamic>>.from(response);
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      showMessage('Gagal mengambil data PS: $e');
    }
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Color statusColor(String status) {
    switch (status) {
      case 'Tersedia':
        return AppColors.success;
      case 'Digunakan':
        return AppColors.warning;
      default:
        return AppColors.muted;
    }
  }

  Future<void> showUnitForm({Map<String, dynamic>? unit}) async {
    final isEditing = unit != null;

    final numberController = TextEditingController(
      text: unit?['nomor']?.toString() ?? '',
    );

    String selectedType = unit?['jenis']?.toString() ?? 'PS3';
    bool isSaving = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(24),
        ),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                22,
                24,
                22,
                MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.border,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      isEditing ? 'Edit PlayStation' : 'Tambah PlayStation',
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      isEditing
                          ? 'Ubah informasi unit PlayStation.'
                          : 'Masukkan informasi unit PlayStation baru.',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _formLabel('Nomor PlayStation'),
                    const SizedBox(height: 9),
                    TextField(
                      controller: numberController,
                      textCapitalization: TextCapitalization.characters,
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 14,
                      ),
                      decoration: _inputDecoration(
                        hint: 'Contoh: PS07',
                      ),
                    ),
                    const SizedBox(height: 20),
                    _formLabel('Jenis PlayStation'),
                    const SizedBox(height: 9),
                    _dropdownField(
                      value: selectedType,
                      options: const ['PS3', 'PS4'],
                      onChanged: (value) {
                        if (value == null) return;

                        setSheetState(() {
                          selectedType = value;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceLight,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            color: AppColors.primary,
                            size: 19,
                          ),
                          SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              'Tarif PS3 dan PS4 diatur secara terpisah melalui Pengaturan Tarif. Setiap unit dengan jenis PS yang sama menggunakan tarif yang sama.',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: isSaving
                                ? null
                                : () => Navigator.pop(sheetContext),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.text,
                              side: const BorderSide(
                                color: AppColors.border,
                              ),
                              minimumSize: const Size.fromHeight(50),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                            ),
                            child: const Text('Batal'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: isSaving
                                ? null
                                : () async {
                                    final number = numberController.text
                                        .trim()
                                        .toUpperCase();

                                    if (number.isEmpty) {
                                      ScaffoldMessenger.of(
                                        sheetContext,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Nomor PlayStation wajib diisi.',
                                          ),
                                        ),
                                      );
                                      return;
                                    }

                                    final duplicate = units.any(
                                      (item) =>
                                          item['nomor']
                                              .toString()
                                              .toUpperCase() ==
                                          number &&
                                          (!isEditing ||
                                              item['id'] != unit['id']),
                                    );

                                    if (duplicate) {
                                      ScaffoldMessenger.of(
                                        sheetContext,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Nomor PlayStation sudah digunakan.',
                                          ),
                                        ),
                                      );
                                      return;
                                    }

                                    setSheetState(() {
                                      isSaving = true;
                                    });

                                    try {
                                      if (isEditing) {
                                        await supabase.from('ps').update({
                                          'nomor': number,
                                          'jenis': selectedType,
                                          'updated_at': DateTime.now()
                                              .toIso8601String(),
                                        }).eq('id', unit['id']);
                                      } else {
                                        await supabase.from('ps').insert({
                                          'nomor': number,
                                          'jenis': selectedType,
                                          'status': 'Tersedia',
                                        });
                                      }

                                      if (!mounted ||
                                          !sheetContext.mounted) {
                                        return;
                                      }

                                      Navigator.pop(sheetContext);

                                      await loadUnits();

                                      if (!mounted) return;

                                      showMessage(
                                        isEditing
                                            ? 'Data unit berhasil diperbarui.'
                                            : 'Unit PlayStation berhasil ditambahkan.',
                                      );
                                    } catch (e) {
                                      if (!mounted ||
                                          !sheetContext.mounted) {
                                        return;
                                      }

                                      setSheetState(() {
                                        isSaving = false;
                                      });

                                      ScaffoldMessenger.of(
                                        sheetContext,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Gagal menyimpan unit: $e',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              minimumSize: const Size.fromHeight(50),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                            ),
                            child: isSaving
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    isEditing
                                        ? 'Simpan Perubahan'
                                        : 'Tambah Unit',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    numberController.dispose();
  }

  Future<void> confirmDelete(Map<String, dynamic> unit) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Text(
            'Hapus Unit?',
            style: TextStyle(
              color: AppColors.text,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text(
            'Unit ${unit['nomor']} akan dihapus dari daftar. Unit yang sudah memiliki riwayat transaksi tidak dapat dihapus.',
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 14,
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text(
                'Batal',
                style: TextStyle(color: AppColors.muted),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text(
                'Hapus',
                style: TextStyle(
                  color: AppColors.danger,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true) return;

    try {
      await supabase.from('ps').delete().eq('id', unit['id']);

      await loadUnits();

      if (!mounted) return;

      showMessage('Unit berhasil dihapus.');
    } catch (e) {
      if (!mounted) return;

      showMessage(
        'Unit tidak dapat dihapus. Mungkin unit sudah memiliki riwayat transaksi. $e',
      );
    }
  }

  static Widget _formLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.text,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  static InputDecoration _inputDecoration({
    required String hint,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        color: AppColors.muted,
        fontSize: 13,
      ),
      filled: true,
      fillColor: AppColors.surfaceLight,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 15,
        vertical: 16,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: AppColors.border,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: AppColors.primary,
          width: 1.4,
        ),
      ),
    );
  }

  static Widget _dropdownField({
    required String value,
    required List<String> options,
    required ValueChanged<String?> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      dropdownColor: AppColors.surface,
      style: const TextStyle(
        color: AppColors.text,
        fontSize: 14,
      ),
      decoration: _inputDecoration(hint: ''),
      icon: const Icon(
        Icons.keyboard_arrow_down_rounded,
        color: AppColors.muted,
      ),
      items: options.map((option) {
        return DropdownMenuItem<String>(
          value: option,
          child: Text(option),
        );
      }).toList(),
      onChanged: onChanged,
    );
  }

  Widget buildSummaryCard({
    required String title,
    required int count,
    required Color color,
    required IconData icon,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 15,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 19),
            const SizedBox(height: 12),
            Text(
              '$count',
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              title,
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
    );
  }

  Widget buildUnitCard(Map<String, dynamic> unit) {
    final status = unit['status']?.toString() ?? 'Tersedia';
    final color = statusColor(status);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.sports_esports_rounded,
                  color: AppColors.primary,
                  size: 25,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      unit['nomor'].toString(),
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      unit['jenis'].toString(),
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 9),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        status,
                        style: TextStyle(
                          color: color,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                color: AppColors.surfaceLight,
                icon: const Icon(
                  Icons.more_vert_rounded,
                  color: AppColors.muted,
                ),
                onSelected: (value) {
                  if (value == 'edit') {
                    showUnitForm(unit: unit);
                  } else if (value == 'delete') {
                    confirmDelete(unit);
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(
                          Icons.edit_outlined,
                          color: AppColors.text,
                          size: 18,
                        ),
                        SizedBox(width: 10),
                        Text(
                          'Edit',
                          style: TextStyle(color: AppColors.text),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline_rounded,
                          color: AppColors.danger,
                          size: 18,
                        ),
                        SizedBox(width: 10),
                        Text(
                          'Hapus',
                          style: TextStyle(color: AppColors.danger),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'BAP PlayManager',
                        style: TextStyle(
                          color: AppColors.cyan,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                        ),
                      ),
                      SizedBox(height: 7),
                      Text(
                        'Data PlayStation',
                        style: TextStyle(
                          color: AppColors.text,
                          fontSize: 23,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: IconButton(
                    tooltip: 'Pengaturan Tarif',
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const PengaturanTarifScreen(),
                        ),
                      );
                    },
                    icon: const Icon(
                      Icons.price_change_outlined,
                      color: AppColors.text,
                      size: 20,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: isLoading
                ? const Center(
                    child: CircularProgressIndicator(),
                  )
                : RefreshIndicator(
                    onRefresh: loadUnits,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(
                        20,
                        0,
                        20,
                        22,
                      ),
                      children: [
                        Row(
                          children: [
                            buildSummaryCard(
                              title: 'Total Unit',
                              count: units.length,
                              color: AppColors.primary,
                              icon: Icons.sports_esports_outlined,
                            ),
                            const SizedBox(width: 9),
                            buildSummaryCard(
                              title: 'Tersedia',
                              count: availableCount,
                              color: AppColors.success,
                              icon: Icons.check_circle_outline_rounded,
                            ),
                            const SizedBox(width: 9),
                            buildSummaryCard(
                              title: 'Digunakan',
                              count: rentedCount,
                              color: AppColors.warning,
                              icon: Icons.timer_outlined,
                            ),
                          ],
                        ),
                        const SizedBox(height: 25),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Daftar Unit',
                                style: TextStyle(
                                  color: AppColors.text,
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Text(
                              '${units.length} Unit',
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (units.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(28),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: AppColors.border,
                              ),
                            ),
                            child: const Column(
                              children: [
                                Icon(
                                  Icons.sports_esports_outlined,
                                  color: AppColors.muted,
                                  size: 38,
                                ),
                                SizedBox(height: 12),
                                Text(
                                  'Belum ada unit PlayStation',
                                  style: TextStyle(
                                    color: AppColors.text,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                SizedBox(height: 5),
                                Text(
                                  'Tambahkan unit untuk mulai mengelola data PS.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          ...units.map(buildUnitCard),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 52,
                          child: ElevatedButton.icon(
                            onPressed: () => showUnitForm(),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text(
                              'Tambah PlayStation',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
