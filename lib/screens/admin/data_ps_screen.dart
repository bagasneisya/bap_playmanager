import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/app_colors.dart';

// Formatter harga: 25000 menjadi 25.000.
class ThousandsSeparatorInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');

    if (digits.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final formatted = _formatDigits(digits);

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(
        offset: formatted.length,
      ),
    );
  }

  String _formatDigits(String value) {
    final result = StringBuffer();

    for (var i = 0; i < value.length; i++) {
      result.write(value[i]);

      final remaining = value.length - i - 1;

      if (remaining > 0 && remaining % 3 == 0) {
        result.write('.');
      }
    }

    return result.toString();
  }
}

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
    if (mounted) {
      setState(() => isLoading = true);
    }

    try {
      final results = await Future.wait([
        supabase.from('ps').select('id, nomor, jenis, status').order('nomor'),
        supabase
            .from('tarif_sewa')
            .select(
              'id, jenis_ps, jenis_sewa, durasi_jam, harga, bonus_menit',
            )
            .order('durasi_jam'),
      ]);

      if (!mounted) return;

      setState(() {
        units = List<Map<String, dynamic>>.from(results[0]);
        tariffs = List<Map<String, dynamic>>.from(results[1]);
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => isLoading = false);
      message('Gagal memuat data PS dan tarif: $e');
    }
  }

  void message(String text) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  int number(dynamic value) {
    if (value is num) {
      return value.toInt();
    }

    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  // Mengubah teks harga seperti 25.000 menjadi angka 25000.
  int parsePrice(String value) {
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits) ?? 0;
  }

  String rupiah(dynamic value) {
    final raw = number(value).toString();
    final out = StringBuffer();

    for (var i = 0; i < raw.length; i++) {
      out.write(raw[i]);

      final remaining = raw.length - i - 1;

      if (remaining > 0 && remaining % 3 == 0) {
        out.write('.');
      }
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
    return tariffs.where((t) => t['jenis_ps'] == type).toList()
      ..sort((a, b) {
        final kindCompare = (a['jenis_sewa'] ?? '')
            .toString()
            .compareTo((b['jenis_sewa'] ?? '').toString());

        if (kindCompare != 0) return kindCompare;

        return number(a['durasi_jam']).compareTo(
          number(b['durasi_jam']),
        );
      });
  }

  // Banner merah untuk menampilkan pesan error.
  static Widget _errorBanner(String text) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.12),
        border: Border.all(
          color: AppColors.danger.withValues(alpha: 0.5),
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.danger,
            size: 19,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: AppColors.danger,
                fontSize: 11,
                height: 1.45,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> openUnitForm({Map<String, dynamic>? unit}) async {
    final editing = unit != null;

    final nameController = TextEditingController(
      text: unit?['nomor']?.toString() ?? '',
    );

    final typeController = TextEditingController(
      text: unit?['jenis']?.toString() ?? '',
    );

    bool saving = false;
    String? sheetError;

    final result = await showModalBottomSheet<String>(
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
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(22),
                ),
                border: Border(
                  top: BorderSide(color: AppColors.border),
                ),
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
                                editing ? 'Edit Unit PS' : 'Tambah Unit PS',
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
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 11,
                          ),
                        ),

                        const SizedBox(height: 16),

                        if (sheetError != null) _errorBanner(sheetError!),

                        _label('Nama unit'),

                        const SizedBox(height: 7),

                        TextField(
                          controller: nameController,
                          textCapitalization: TextCapitalization.characters,
                          style: const TextStyle(
                            color: AppColors.text,
                            fontSize: 12,
                          ),
                          decoration: _decoration(
                            hint: 'Contoh: PS 07',
                          ),
                        ),

                        const SizedBox(height: 14),

                        _label('Tipe PlayStation'),

                        const SizedBox(height: 7),

                        TextField(
                          controller: typeController,
                          textCapitalization: TextCapitalization.characters,
                          style: const TextStyle(
                            color: AppColors.text,
                            fontSize: 12,
                          ),
                          decoration: _decoration(
                            hint: 'Contoh: PS3 Slim, PS4 Pro, PS5',
                          ),
                          onChanged: (_) {
                            setSheetState(() {
                              sheetError = null;
                            });
                          },
                        ),

                        const SizedBox(height: 20),

                        const Text(
                          'Tarif berdasarkan tipe PS',
                          style: TextStyle(
                            color: AppColors.text,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),

                        const SizedBox(height: 6),

                        const Text(
                          'Tambahkan tarif untuk tipe ini. Semua unit dengan tipe yang sama akan memakai tarif yang sama.',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 10,
                            height: 1.4,
                          ),
                        ),

                        const SizedBox(height: 12),

                        _tariffEditorPreview(
                          typeController.text.trim().toUpperCase(),
                          sheetContext,
                          () => setSheetState(() {}),
                        ),

                        const SizedBox(height: 12),

                        // Hanya tombol Tambah Jam.
                        SizedBox(
                          width: double.infinity,
                          height: 44,
                          child: OutlinedButton.icon(
                            onPressed: typeController.text.trim().isEmpty
                                ? null
                                : () => _openTariffEditor(
                                      jenisPs: typeController.text
                                          .trim()
                                          .toUpperCase(),
                                      initialJenisSewa: 'Di Tempat',
                                      onChanged: () async {
                                        await loadData();

                                        if (sheetContext.mounted) {
                                          setSheetState(() {
                                            sheetError = null;
                                          });
                                        }
                                      },
                                    ),
                            icon: const Icon(
                              Icons.add,
                              size: 18,
                            ),
                            label: const Text(
                              'Tambah Jam',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.text,
                              backgroundColor: AppColors.surfaceLight,
                              side: const BorderSide(
                                color: AppColors.border,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Tombol bawah dirapikan.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                    child: Row(
                      children: [
                        if (editing) ...[
                          SizedBox(
                            width: 104,
                            height: 46,
                            child: OutlinedButton.icon(
                              onPressed: saving
                                  ? null
                                  : () async {
                                      final confirmed = await showDialog<bool>(
                                        context: sheetContext,
                                        builder: (dialogContext) => AlertDialog(
                                          backgroundColor: AppColors.surface,
                                          title: const Text(
                                            'Hapus Unit?',
                                            style: TextStyle(
                                              color: AppColors.text,
                                            ),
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
                                                dialogContext,
                                                false,
                                              ),
                                              child: const Text('Batal'),
                                            ),
                                            TextButton(
                                              onPressed: () => Navigator.pop(
                                                dialogContext,
                                                true,
                                              ),
                                              child: const Text(
                                                'Hapus',
                                                style: TextStyle(
                                                  color: AppColors.danger,
                                                ),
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

                                      setSheetState(() {
                                        saving = true;
                                        sheetError = null;
                                      });

                                      try {
                                        await supabase
                                            .from('ps')
                                            .delete()
                                            .eq('id', unit['id']);

                                        if (!mounted || !sheetContext.mounted) {
                                          return;
                                        }

                                        Navigator.pop(
                                          sheetContext,
                                          'deleted',
                                        );
                                      } on PostgrestException catch (e) {
                                        if (!sheetContext.mounted) return;

                                        setSheetState(() {
                                          saving = false;
                                          sheetError =
                                              'Unit tidak dapat dihapus: ${e.message}';
                                        });
                                      } catch (e) {
                                        if (!sheetContext.mounted) return;

                                        setSheetState(() {
                                          saving = false;
                                          sheetError =
                                              'Gagal menghapus unit: $e';
                                        });
                                      }
                                    },
                              icon: const Icon(
                                Icons.delete_outline,
                                size: 15,
                              ),
                              label: const Text(
                                'Hapus',
                                style: TextStyle(fontSize: 11),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.danger,
                                backgroundColor:
                                    AppColors.danger.withValues(alpha: .10),
                                side: BorderSide(
                                  color: AppColors.danger.withValues(
                                    alpha: .3,
                                  ),
                                ),
                                padding: EdgeInsets.zero,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: SizedBox(
                            height: 46,
                            child: ElevatedButton.icon(
                              onPressed: saving
                                  ? null
                                  : () async {
                                      final name = nameController.text
                                          .trim()
                                          .toUpperCase();

                                      final type = typeController.text
                                          .trim()
                                          .toUpperCase();

                                      if (name.isEmpty) {
                                        setSheetState(() {
                                          sheetError = 'Nama unit wajib diisi.';
                                        });
                                        return;
                                      }

                                      if (type.isEmpty) {
                                        setSheetState(() {
                                          sheetError =
                                              'Tipe PlayStation wajib diisi.';
                                        });
                                        return;
                                      }

                                      final duplicate = units.any(
                                        (u) =>
                                            (u['nomor'] ?? '')
                                                    .toString()
                                                    .toUpperCase() ==
                                                name &&
                                            (!editing || u['id'] != unit['id']),
                                      );

                                      if (duplicate) {
                                        setSheetState(() {
                                          sheetError =
                                              'Nama unit sudah digunakan.';
                                        });
                                        return;
                                      }

                                      final typeTariffs = tariffs
                                          .where(
                                            (t) => t['jenis_ps'] == type,
                                          )
                                          .toList();

                                      final hasFirstHour = typeTariffs.any(
                                        (t) =>
                                            t['jenis_sewa'] == 'Di Tempat' &&
                                            number(t['durasi_jam']) == 1,
                                      );

                                      final takeHomeDurations = typeTariffs
                                          .where(
                                            (t) =>
                                                t['jenis_sewa'] ==
                                                'Bawa Pulang',
                                          )
                                          .map(
                                            (t) => number(t['durasi_jam']),
                                          )
                                          .toSet();

                                      final hasAllTakeHome = [6, 12, 24]
                                          .every(takeHomeDurations.contains);

                                      final sameTypeAsBefore = editing &&
                                          (unit['jenis'] ?? '')
                                                  .toString()
                                                  .toUpperCase() ==
                                              type;

                                      if (!sameTypeAsBefore &&
                                          (!hasFirstHour || !hasAllTakeHome)) {
                                        setSheetState(() {
                                          sheetError =
                                              'Lengkapi tarif tipe ini terlebih dahulu: Main di Tempat 1 jam dan Bawa Pulang 6, 12, serta 24 jam.';
                                        });
                                        return;
                                      }

                                      setSheetState(() {
                                        saving = true;
                                        sheetError = null;
                                      });

                                      try {
                                        if (editing) {
                                          await supabase.from('ps').update({
                                            'nomor': name,
                                            'jenis': type,
                                          }).eq('id', unit['id']);
                                        } else {
                                          await supabase.from('ps').insert({
                                            'nomor': name,
                                            'jenis': type,
                                            'status': 'Tersedia',
                                          });
                                        }

                                        if (!mounted || !sheetContext.mounted) {
                                          return;
                                        }

                                        Navigator.pop(
                                          sheetContext,
                                          'saved',
                                        );
                                      } on PostgrestException catch (e) {
                                        if (!sheetContext.mounted) return;

                                        setSheetState(() {
                                          saving = false;
                                          sheetError =
                                              'Gagal menyimpan unit: ${e.message}';
                                        });
                                      } catch (e) {
                                        if (!sheetContext.mounted) return;

                                        setSheetState(() {
                                          saving = false;
                                          sheetError = 'Terjadi kesalahan: $e';
                                        });
                                      }
                                    },
                              icon: const Icon(
                                Icons.check_rounded,
                                size: 17,
                              ),
                              label: Text(
                                editing ? 'Simpan Perubahan' : 'Simpan Unit',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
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
    typeController.dispose();

    if (result != null && mounted) {
      await loadData();

      if (!mounted) return;

      if (result == 'deleted') {
        message('Unit berhasil dihapus.');
      } else {
        message(
          editing
              ? 'Data unit berhasil diperbarui.'
              : 'Unit PS berhasil ditambahkan.',
        );
      }
    }
  }

  Widget _tariffEditorPreview(
    String type,
    BuildContext sheetContext,
    VoidCallback refreshSheet,
  ) {
    final list = tariffsFor(type);

    if (list.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.background,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Text(
          'Belum ada tarif untuk tipe ini. Tambahkan paket 1 jam Main di Tempat terlebih dahulu.',
          style: TextStyle(
            color: AppColors.muted,
            fontSize: 11,
          ),
        ),
      );
    }

    return Column(
      children: list.map((t) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Expanded(
                flex: 2,
                child: _miniValue(
                  '${t['jenis_sewa']} • ${t['durasi_jam']} jam',
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                flex: 2,
                child: _miniValue(rupiah(t['harga'])),
              ),
              _iconButton(
                Icons.edit_outlined,
                () => _openTariffEditor(
                  jenisPs: type,
                  tarif: t,
                  onChanged: () async {
                    await loadData();

                    if (sheetContext.mounted) {
                      refreshSheet();
                    }
                  },
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Future<void> _openTariffEditor({
    required String jenisPs,
    Map<String, dynamic>? tarif,
    String initialJenisSewa = 'Di Tempat',
    required Future<void> Function() onChanged,
  }) async {
    final editing = tarif != null;

    final typeController = TextEditingController(text: jenisPs);

    final duration = TextEditingController(
      text: editing ? '${tarif['durasi_jam']}' : '',
    );

    final price = TextEditingController(
      text: editing ? _formatPriceText('${tarif['harga']}') : '',
    );

    final bonus = TextEditingController(
      text: editing ? '${tarif['bonus_menit'] ?? 0}' : '0',
    );

    String jenisSewa = editing
        ? (tarif['jenis_sewa']?.toString() ?? 'Di Tempat')
        : initialJenisSewa;

    bool saving = false;
    String? dialogError;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  editing ? 'Edit Paket Tarif' : 'Tambah Paket Tarif',
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                onPressed:
                    saving ? null : () => Navigator.pop(dialogContext, false),
                icon: const Icon(
                  Icons.close,
                  color: AppColors.muted,
                  size: 20,
                ),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (dialogError != null) _errorBanner(dialogError!),
                  TextField(
                    controller: typeController,
                    readOnly: true,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 12,
                    ),
                    decoration: _decoration(
                      label: 'Tipe PlayStation',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: jenisSewa,
                    dropdownColor: AppColors.surface,
                    decoration: _decoration(label: 'Jenis sewa'),
                    items: const [
                      DropdownMenuItem(
                        value: 'Di Tempat',
                        child: Text('Di Tempat'),
                      ),
                      DropdownMenuItem(
                        value: 'Bawa Pulang',
                        child: Text('Bawa Pulang'),
                      ),
                    ],
                    onChanged: saving
                        ? null
                        : (value) {
                            if (value == null) return;

                            setDialogState(() {
                              jenisSewa = value;
                              dialogError = null;
                            });
                          },
                  ),
                  const SizedBox(height: 12),
                  if (jenisSewa == 'Di Tempat') ...[
                    TextField(
                      controller: duration,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 12,
                      ),
                      decoration: _decoration(
                        label: 'Durasi (jam)',
                        hint: 'Contoh: 1, 2, 3, 5, 7',
                      ),
                      onChanged: (_) {
                        setDialogState(() {
                          dialogError = null;
                        });
                      },
                    ),
                  ] else ...[
                    DropdownButtonFormField<int>(
                      initialValue: [6, 12, 24].contains(
                        int.tryParse(duration.text),
                      )
                          ? int.tryParse(duration.text)
                          : null,
                      dropdownColor: AppColors.surface,
                      decoration: _decoration(
                        label: 'Durasi Bawa Pulang',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 6,
                          child: Text('6 jam'),
                        ),
                        DropdownMenuItem(
                          value: 12,
                          child: Text('12 jam'),
                        ),
                        DropdownMenuItem(
                          value: 24,
                          child: Text('24 jam'),
                        ),
                      ],
                      onChanged: saving
                          ? null
                          : (value) {
                              if (value == null) return;

                              duration.text = value.toString();

                              setDialogState(() {
                                dialogError = null;
                              });
                            },
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: price,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      ThousandsSeparatorInputFormatter(),
                    ],
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: _decoration(
                      label: 'Harga (Rupiah)',
                      hint: 'Contoh: 25.000',
                    ).copyWith(
                      prefixText: 'Rp ',
                      prefixStyle: const TextStyle(
                        color: AppColors.text,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onChanged: (_) {
                      setDialogState(() {
                        dialogError = null;
                      });
                    },
                  ),
                  if (jenisSewa == 'Di Tempat') ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: bonus,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 12,
                      ),
                      decoration: _decoration(
                        label: 'Bonus menit',
                        hint: 'Contoh: 10',
                      ),
                      onChanged: (_) {
                        setDialogState(() {
                          dialogError = null;
                        });
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    jenisSewa == 'Di Tempat'
                        ? 'Tambahkan durasi mulai dari 1 jam. Tarif digunakan oleh semua unit dengan tipe yang sama.'
                        : 'Durasi Bawa Pulang hanya menyediakan pilihan 6, 12, atau 24 jam. Bonus menit tidak digunakan.',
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
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          actions: [
            Row(
              children: [
                if (editing) ...[
                  SizedBox(
                    height: 42,
                    child: OutlinedButton(
                      onPressed: saving
                          ? null
                          : () async {
                              setDialogState(() {
                                saving = true;
                                dialogError = null;
                              });

                              try {
                                await supabase
                                    .from('tarif_sewa')
                                    .delete()
                                    .eq('id', tarif['id']);

                                if (dialogContext.mounted) {
                                  Navigator.pop(dialogContext, true);
                                }
                              } on PostgrestException catch (e) {
                                if (!dialogContext.mounted) return;

                                setDialogState(() {
                                  saving = false;
                                  dialogError =
                                      'Gagal menghapus paket: ${e.message}';
                                });
                              } catch (e) {
                                if (!dialogContext.mounted) return;

                                setDialogState(() {
                                  saving = false;
                                  dialogError = 'Gagal menghapus paket: $e';
                                });
                              }
                            },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.danger,
                        side: BorderSide(
                          color: AppColors.danger.withValues(alpha: .5),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'Hapus',
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: ElevatedButton(
                      onPressed: saving
                          ? null
                          : () async {
                              final type =
                                  typeController.text.trim().toUpperCase();

                              final d = int.tryParse(duration.text.trim());
                              final h = parsePrice(price.text);
                              final b = jenisSewa == 'Di Tempat'
                                  ? int.tryParse(bonus.text.trim())
                                  : 0;

                              final validTakeHomeDuration =
                                  [6, 12, 24].contains(d);

                              if (type.isEmpty) {
                                setDialogState(() {
                                  dialogError =
                                      'Tipe PlayStation tidak boleh kosong.';
                                });
                                return;
                              }

                              if (d == null || d <= 0) {
                                setDialogState(() {
                                  dialogError =
                                      'Masukkan durasi sewa dengan benar.';
                                });
                                return;
                              }

                              if (price.text.trim().isEmpty) {
                                setDialogState(() {
                                  dialogError = 'Harga paket wajib diisi.';
                                });
                                return;
                              }

                              if (h < 0) {
                                setDialogState(() {
                                  dialogError = 'Harga paket tidak valid.';
                                });
                                return;
                              }

                              if (jenisSewa == 'Di Tempat' &&
                                  (b == null || b < 0)) {
                                setDialogState(() {
                                  dialogError = 'Isi bonus menit dengan benar.';
                                });
                                return;
                              }

                              if (jenisSewa == 'Bawa Pulang' &&
                                  !validTakeHomeDuration) {
                                setDialogState(() {
                                  dialogError =
                                      'Bawa Pulang hanya menyediakan durasi 6, 12, atau 24 jam.';
                                });
                                return;
                              }

                              if (jenisSewa == 'Di Tempat') {
                                final hasOtherOneHour = tariffs.any(
                                  (item) =>
                                      item['jenis_ps'] == type &&
                                      item['jenis_sewa'] == 'Di Tempat' &&
                                      number(item['durasi_jam']) == 1 &&
                                      (!editing || item['id'] != tarif['id']),
                                );

                                if (d != 1 && !hasOtherOneHour) {
                                  setDialogState(() {
                                    dialogError =
                                        'Paket Main di Tempat pertama wajib dimulai dari 1 jam.';
                                  });
                                  return;
                                }
                              }

                              setDialogState(() {
                                saving = true;
                                dialogError = null;
                              });

                              try {
                                final data = <String, dynamic>{
                                  'jenis_ps': type,
                                  'jenis_sewa': jenisSewa,
                                  'durasi_jam': d,
                                  'harga': h,
                                  'bonus_menit': b ?? 0,
                                  'updated_at':
                                      DateTime.now().toUtc().toIso8601String(),
                                };

                                if (editing) {
                                  await supabase
                                      .from('tarif_sewa')
                                      .update(data)
                                      .eq('id', tarif['id']);
                                } else {
                                  await supabase
                                      .from('tarif_sewa')
                                      .insert(data);
                                }

                                if (dialogContext.mounted) {
                                  Navigator.pop(dialogContext, true);
                                }
                              } on PostgrestException catch (e) {
                                if (!dialogContext.mounted) return;

                                setDialogState(() {
                                  saving = false;
                                  dialogError =
                                      'Gagal menyimpan paket: ${e.message}';
                                });
                              } catch (e) {
                                if (!dialogContext.mounted) return;

                                setDialogState(() {
                                  saving = false;
                                  dialogError = 'Terjadi kesalahan: $e';
                                });
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: saving
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Simpan Paket',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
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

    typeController.dispose();
    duration.dispose();
    price.dispose();
    bonus.dispose();

    if (saved == true && mounted) {
      await onChanged();

      if (mounted) {
        message(
          editing ? 'Paket berhasil diperbarui.' : 'Paket berhasil disimpan.',
        );
      }
    }
  }

  // Format harga awal untuk ditampilkan di TextField.
  String _formatPriceText(String value) {
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');

    if (digits.isEmpty) return '';

    final result = StringBuffer();

    for (var i = 0; i < digits.length; i++) {
      result.write(digits[i]);

      final remaining = digits.length - i - 1;

      if (remaining > 0 && remaining % 3 == 0) {
        result.write('.');
      }
    }

    return result.toString();
  }

  Future<void> deleteUnit(Map<String, dynamic> unit) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(
          'Hapus Unit?',
          style: TextStyle(color: AppColors.text),
        ),
        content: Text(
          'Unit ${unit['nomor']} akan dihapus. Unit yang memiliki riwayat transaksi mungkin tidak dapat dihapus.',
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 12,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Hapus',
              style: TextStyle(color: AppColors.danger),
            ),
          ),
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

  static Widget _label(String text) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.text,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  static InputDecoration _decoration({
    String? hint,
    String? label,
  }) {
    return InputDecoration(
      hintText: hint,
      labelText: label,
      hintStyle: const TextStyle(
        color: AppColors.muted,
        fontSize: 11,
      ),
      labelStyle: const TextStyle(
        color: AppColors.muted,
        fontSize: 11,
      ),
      filled: true,
      fillColor: AppColors.background,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 14,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(
          color: AppColors.border,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(
          color: AppColors.primary,
          width: 1.2,
        ),
      ),
    );
  }

  static Widget _miniValue(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: AppColors.background,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.text,
          fontSize: 10,
        ),
      ),
    );
  }

  static Widget _iconButton(
    IconData icon,
    VoidCallback onTap,
  ) {
    return IconButton(
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(
        width: 30,
        height: 30,
      ),
      padding: EdgeInsets.zero,
      icon: Icon(
        icon,
        color: AppColors.muted,
        size: 17,
      ),
    );
  }

  Widget _summaryCard(
    String title,
    int count,
    Color color,
  ) {
    return Expanded(
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(
          horizontal: 7,
          vertical: 7,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$count',
              style: TextStyle(
                color: color,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 8,
              ),
            ),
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
          // Status dan tombol edit.
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .13),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      status,
                      style: TextStyle(
                        color: color,
                        fontSize: 8,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              _iconButton(
                Icons.edit_outlined,
                () => openUnitForm(unit: unit),
              ),
            ],
          ),

          // Nama dan tipe PlayStation.
          Row(
            children: [
              const Icon(
                Icons.sports_esports_outlined,
                color: AppColors.cyan,
                size: 13,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  '${unit['nomor']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 10,
                  ),
                ),
              ),
              Flexible(
                child: Text(
                  type,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 8,
                  ),
                ),
              ),
            ],
          ),

          const Divider(
            height: 8,
            color: AppColors.border,
          ),

          // Paket jam dan harga bisa di-scroll di dalam kartu.
          Expanded(
            child: packages.isEmpty
                ? const Center(
                    child: Text(
                      'Paket belum diatur',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 8,
                      ),
                    ),
                  )
                : Scrollbar(
                    child: ListView.builder(
                      padding: EdgeInsets.zero,
                      physics: const ClampingScrollPhysics(),
                      itemCount: packages.length,
                      itemBuilder: (context, index) {
                        final p = packages[index];

                        return Container(
                          margin: const EdgeInsets.only(bottom: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: AppColors.border.withValues(alpha: .7),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${p['durasi_jam']} jam',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 8,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                rupiah(p['harga']),
                                maxLines: 1,
                                style: const TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 8,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
          ),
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
                    ? const Center(
                        child: CircularProgressIndicator(),
                      )
                    : RefreshIndicator(
                        onRefresh: loadData,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(
                            16,
                            0,
                            16,
                            80,
                          ),
                          children: [
                            Row(
                              children: [
                                _summaryCard(
                                  'Total unit',
                                  units.length,
                                  AppColors.text,
                                ),
                                const SizedBox(width: 6),
                                _summaryCard(
                                  'Tersedia',
                                  availableCount,
                                  AppColors.success,
                                ),
                                const SizedBox(width: 6),
                                _summaryCard(
                                  'Disewa',
                                  rentedCount,
                                  AppColors.cyan,
                                ),
                                const SizedBox(width: 6),
                                _summaryCard(
                                  'Dijeda',
                                  pausedCount,
                                  AppColors.warning,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: searchController,
                              onChanged: (v) {
                                setState(() => searchQuery = v);
                              },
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
                                          setState(() {
                                            searchQuery = '';
                                          });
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
                                  border: Border.all(
                                    color: AppColors.border,
                                  ),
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
                                itemBuilder: (context, index) {
                                  return _unitCard(
                                    filteredUnits[index],
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
              ),
            ],
          ),

          // Tombol tambah unit tetap di kanan bawah.
          Positioned(
            right: 16,
            bottom: 16,
            child: SizedBox(
              height: 42,
              child: ElevatedButton.icon(
                onPressed: () => openUnitForm(),
                icon: const Icon(
                  Icons.add,
                  size: 17,
                ),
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                  ),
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
