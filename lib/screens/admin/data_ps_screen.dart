import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/app_colors.dart';
import '../../theme/page_style.dart';
import '../../widgets/animated_gamepad.dart';
import '../../widgets/ios_widgets.dart';
import '../../widgets/page_header.dart';
import '../../widgets/top_alert.dart';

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
      selection: TextSelection.collapsed(offset: formatted.length),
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

  // Mengurutkan nomor unit secara numerik.
  int _unitNumberValue(dynamic value) {
    final match = RegExp(r'\d+').firstMatch(value?.toString() ?? '');
    return int.tryParse(match?.group(0) ?? '') ?? 1 << 30;
  }

  int _compareUnits(Map<String, dynamic> a, Map<String, dynamic> b) {
    final numberCompare = _unitNumberValue(a['nomor'])
        .compareTo(_unitNumberValue(b['nomor']));

    if (numberCompare != 0) return numberCompare;

    return (a['nomor'] ?? '').toString().compareTo(
      (b['nomor'] ?? '').toString(),
    );
  }

  List<Map<String, dynamic>> get filteredUnits {
    final q = searchQuery.trim().toLowerCase();

    final result = units.where((u) {
      if (q.isEmpty) return true;

      return (u['nomor'] ?? '').toString().toLowerCase().contains(q) ||
          (u['jenis'] ?? '').toString().toLowerCase().contains(q);
    }).toList();

    result.sort(_compareUnits);
    return result;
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

  String _normalizeType(dynamic value) {
    return (value ?? '').toString().trim().toUpperCase();
  }

  // Memuat unit dan tarif dari Supabase.
  Future<void> loadData({bool cleanupOrphanTariffs = true}) async {
    if (mounted) {
      setState(() => isLoading = true);
    }

    try {
      final results = await Future.wait([
        supabase.from('ps').select('id, nomor, jenis, status').order('nomor'),
        supabase
            .from('tarif_sewa')
            .select('id, jenis_ps, jenis_sewa, durasi_jam, harga, bonus_menit')
            .order('durasi_jam'),
      ]);

      if (!mounted) return;

      final loadedUnits = List<Map<String, dynamic>>.from(results[0]);
      loadedUnits.sort(_compareUnits);

      final loadedTariffs = List<Map<String, dynamic>>.from(results[1]);

      // Menghapus tarif yang tidak lagi memiliki unit dengan tipe yang sama.
      if (cleanupOrphanTariffs) {
        final activeTypes = loadedUnits
            .map((unit) => _normalizeType(unit['jenis']))
            .where((type) => type.isNotEmpty)
            .toSet();

        final orphanTypes = loadedTariffs
            .map((tariff) => (tariff['jenis_ps'] ?? '').toString())
            .where(
              (type) =>
                  type.trim().isNotEmpty &&
                  !activeTypes.contains(_normalizeType(type)),
            )
            .toSet();

        for (final orphanType in orphanTypes) {
          await supabase.from('tarif_sewa').delete().eq('jenis_ps', orphanType);
        }

        loadedTariffs.removeWhere(
          (tariff) => !activeTypes.contains(_normalizeType(tariff['jenis_ps'])),
        );
      }

      if (!mounted) return;

      setState(() {
        units = loadedUnits;
        tariffs = loadedTariffs;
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
    TopAlert.auto(context, text);
  }

  int number(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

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

  // Tarif diurutkan berdasarkan durasi jam terkecil.
  List<Map<String, dynamic>> tariffsFor(String type) {
    return tariffs
        .where((t) => _normalizeType(t['jenis_ps']) == _normalizeType(type))
        .toList()
      ..sort((a, b) {
        final durationCompare = number(a['durasi_jam'])
            .compareTo(number(b['durasi_jam']));

        if (durationCompare != 0) return durationCompare;

        return (a['jenis_sewa'] ?? '').toString().compareTo(
          (b['jenis_sewa'] ?? '').toString(),
        );
      });
  }

  bool _hasValidTariffForType(String type) {
    final normalizedType = _normalizeType(type);
    if (normalizedType.isEmpty) return false;

    return tariffs.any((tariff) {
      return _normalizeType(tariff['jenis_ps']) == normalizedType &&
          number(tariff['durasi_jam']) > 0 &&
          number(tariff['harga']) > 0;
    });
  }

  // Popup konfirmasi hapus unit dengan desain seragam.
  Future<bool> _confirmDeleteUnit(String unitName) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return IosAlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppColors.border),
          ),
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          actionsPadding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          title: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: AppColors.danger.withValues(alpha: 0.3),
                  ),
                ),
                child: const Icon(
                  CupertinoIcons.trash,
                  color: AppColors.danger,
                  size: 19,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Hapus Unit PS?',
                  style: TextStyle(
                    color: AppColors.text,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            'Unit $unitName akan dihapus dari data PlayStation. '
            'Tindakan ini tidak dapat dibatalkan.',
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          actions: [
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.text,
                        backgroundColor: AppColors.surface,
                        side: const BorderSide(color: AppColors.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      child: const Text(
                        'Batal',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    icon: const Icon(CupertinoIcons.trash, size: 15),
                    label: const Text('Hapus'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.danger,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );

    return result == true;
  }

  Future<void> openUnitForm({Map<String, dynamic>? unit}) async {
    final editing = unit != null;

    final originalName = (unit?['nomor'] ?? '').toString().trim().toUpperCase();
    final originalType = _normalizeType(unit?['jenis']);

    final nameController = TextEditingController(
      text: unit?['nomor']?.toString() ?? '',
    );

    final typeController = TextEditingController(
      text: unit?['jenis']?.toString() ?? '',
    );

    bool saving = false;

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
                borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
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
                                editing ? 'Edit Unit PS' : 'Tambah Unit PS',
                                style: const TextStyle(
                                  color: AppColors.text,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            _iconButton(
                              CupertinoIcons.xmark,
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
                        _label('Nama unit'),
                        const SizedBox(height: 7),
                        TextField(
                          controller: nameController,
                          textCapitalization: TextCapitalization.characters,
                          style: const TextStyle(
                            color: AppColors.text,
                            fontSize: 12,
                          ),
                          decoration: _decoration(hint: 'Contoh: PS 07'),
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
                          onChanged: (_) => setSheetState(() {}),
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
                        if (!editing) ...[
                          const SizedBox(height: 6),
                          const Text(
                            'Pilih jam lalu isi harganya. Tidak harus semua jam diisi, paket yang belum diisi tidak akan ditampilkan ke kasir. Semua unit dengan tipe yang sama memakai tarif yang sama.',
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 10,
                              height: 1.4,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        _tariffEditorPreview(
                          typeController.text.trim().toUpperCase(),
                          sheetContext,
                          () => setSheetState(() {}),
                        ),
                        const SizedBox(height: 12),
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
                                      await loadData(
                                        cleanupOrphanTariffs: false,
                                      );

                                      if (sheetContext.mounted) {
                                        setSheetState(() {});
                                      }
                                    },
                                  ),
                            icon: const Icon(CupertinoIcons.add, size: 18),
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
                              side: const BorderSide(color: AppColors.border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Tombol bawah: Hapus di kiri, Simpan di kanan.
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
                                      final confirmed =
                                          await _confirmDeleteUnit(
                                            unit['nomor'].toString(),
                                          );

                                      if (!mounted ||
                                          !sheetContext.mounted ||
                                          !confirmed) {
                                        return;
                                      }

                                      setSheetState(() => saving = true);

                                      try {
                                        await supabase
                                            .from('ps')
                                            .delete()
                                            .eq('id', unit['id']);

                                        if (!mounted || !sheetContext.mounted) {
                                          return;
                                        }

                                        Navigator.pop(sheetContext, 'deleted');
                                      } on PostgrestException catch (e) {
                                        if (!sheetContext.mounted) return;
                                        setSheetState(() => saving = false);
                                        TopAlert.error(
                                          this.context,
                                          'Unit tidak dapat dihapus: ${e.message}',
                                        );
                                      } catch (e) {
                                        if (!sheetContext.mounted) return;
                                        setSheetState(() => saving = false);
                                        TopAlert.error(
                                          this.context,
                                          'Gagal menghapus unit: $e',
                                        );
                                      }
                                    },
                              icon: const Icon(CupertinoIcons.trash, size: 15),
                              label: const Text(
                                'Hapus',
                                style: TextStyle(fontSize: 11),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.danger,
                                backgroundColor: AppColors.danger.withValues(
                                  alpha: .10,
                                ),
                                side: BorderSide(
                                  color: AppColors.danger.withValues(alpha: .3),
                                ),
                                padding: EdgeInsets.zero,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18),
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
                                        TopAlert.error(
                                          this.context,
                                          'Nama unit wajib diisi.',
                                        );
                                        return;
                                      }

                                      if (type.isEmpty) {
                                        TopAlert.error(
                                          this.context,
                                          'Tipe PlayStation wajib diisi.',
                                        );
                                        return;
                                      }

                                      // Jika tidak ada perubahan, jangan update.
                                      if (editing &&
                                          name == originalName &&
                                          _normalizeType(type) ==
                                              originalType) {
                                        Navigator.pop(
                                          sheetContext,
                                          'unchanged',
                                        );
                                        return;
                                      }

                                      if (!_hasValidTariffForType(type)) {
                                        TopAlert.error(
                                          this.context,
                                          'Tambahkan minimal satu paket tarif yang memiliki durasi jam dan harga sebelum menyimpan unit PS.',
                                        );
                                        return;
                                      }

                                      final duplicate = units.any(
                                        (u) =>
                                            (u['nomor'] ?? '')
                                                    .toString()
                                                    .trim()
                                                    .toUpperCase() ==
                                                name &&
                                            (!editing || u['id'] != unit['id']),
                                      );

                                      if (duplicate) {
                                        TopAlert.error(
                                          this.context,
                                          'Nama unit sudah digunakan.',
                                        );
                                        return;
                                      }

                                      setSheetState(() => saving = true);

                                      try {
                                        if (editing) {
                                          await supabase
                                              .from('ps')
                                              .update({
                                                'nomor': name,
                                                'jenis': type,
                                              })
                                              .eq('id', unit['id']);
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

                                        Navigator.pop(sheetContext, 'saved');
                                      } on PostgrestException catch (e) {
                                        if (!sheetContext.mounted) return;
                                        setSheetState(() => saving = false);
                                        TopAlert.error(
                                          this.context,
                                          'Gagal menyimpan unit: ${e.message}',
                                        );
                                      } catch (e) {
                                        if (!sheetContext.mounted) return;
                                        setSheetState(() => saving = false);
                                        TopAlert.error(
                                          this.context,
                                          'Terjadi kesalahan: $e',
                                        );
                                      }
                                    },
                              icon: const Icon(
                                CupertinoIcons.check_mark,
                                size: 17,
                              ),
                              label: const Text(
                                'Simpan',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                side: const BorderSide(
                                  color: AppColors.cyan,
                                  width: 1.1,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18),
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

    if (result == null || result == 'unchanged' || !mounted) return;

    await loadData();

    if (!mounted) return;

    if (result == 'deleted') {
      message('Unit berhasil dihapus.');
    } else if (result == 'saved') {
      message(
        editing
            ? 'Data unit berhasil diperbarui.'
            : 'Unit PS berhasil ditambahkan.',
      );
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
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Text(
          'Belum ada tarif untuk tipe ini. Tekan Tambah Jam untuk memilih jam dan mengisi harganya.',
          style: TextStyle(color: AppColors.muted, fontSize: 11),
        ),
      );
    }

    return Column(
      children: list.map((t) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(flex: 2, child: _miniTariffDescription(t)),
              const SizedBox(width: 7),
              Expanded(flex: 2, child: _miniValue(rupiah(t['harga']))),
              _iconButton(
                CupertinoIcons.pencil,
                () => _openTariffEditor(
                  jenisPs: type,
                  tarif: t,
                  onChanged: () async {
                    await loadData(cleanupOrphanTariffs: false);
                    if (sheetContext.mounted) refreshSheet();
                  },
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  static const List<int> _hoursInPlace = [1, 2, 3, 4, 5];
  static const List<int> _hoursTakeHome = [6, 12, 24];

  // Membuat satu tombol pilihan jam.
  // Teks jam dan status ditempatkan tepat di tengah tombol.
  Widget _hourOption({
    required int hour,
    required bool selected,
    required bool alreadySet,
    required VoidCallback? onTap,
  }) {
    return SizedBox(
      width: 78,
      height: 64,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : AppColors.background,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.border,
            ),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  '$hour jam',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: selected ? Colors.white : AppColors.text,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  alreadySet ? 'Terisi' : 'Kosong',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: selected
                        ? Colors.white70
                        : alreadySet
                        ? AppColors.success
                        : AppColors.muted,
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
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

    final price = TextEditingController(
      text: editing ? _formatPriceText('${tarif['harga']}') : '',
    );

    final bonus = TextEditingController(
      text: editing && (tarif['bonus_menit'] ?? 0) != 0
          ? '${tarif['bonus_menit']}'
          : '',
    );

    String jenisSewa = editing
        ? (tarif['jenis_sewa']?.toString() ?? 'Di Tempat')
        : initialJenisSewa;

    int? selectedHour = editing ? number(tarif['durasi_jam']) : null;

    bool saving = false;

    Map<String, dynamic>? existingFor(String type, int? hour) {
      if (hour == null) return null;

      for (final item in tariffs) {
        if (_normalizeType(item['jenis_ps']) == _normalizeType(type) &&
            item['jenis_sewa'] == jenisSewa &&
            number(item['durasi_jam']) == hour &&
            (!editing || item['id'] != tarif['id'])) {
          return item;
        }
      }

      return null;
    }

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final type = typeController.text.trim().toUpperCase();

          final hours = jenisSewa == 'Di Tempat'
              ? _hoursInPlace
              : _hoursTakeHome;

          final existingSelected = existingFor(type, selectedHour);

          Future<void> save() async {
            final d = selectedHour;
            final h = parsePrice(price.text);

            final b = jenisSewa == 'Di Tempat'
                ? (bonus.text.trim().isEmpty
                      ? 0
                      : int.tryParse(bonus.text.trim()))
                : 0;

            if (type.isEmpty) {
              TopAlert.error(
                this.context,
                'Tipe PlayStation tidak boleh kosong.',
              );
              return;
            }

            if (d == null) {
              TopAlert.error(this.context, 'Pilih jam terlebih dahulu.');
              return;
            }

            if (price.text.trim().isEmpty) {
              TopAlert.error(this.context, 'Harga paket wajib diisi.');
              return;
            }

            if (h <= 0) {
              TopAlert.error(this.context, 'Harga paket harus lebih dari 0.');
              return;
            }

            if (b == null || b < 0) {
              TopAlert.error(this.context, 'Isi bonus menit dengan benar.');
              return;
            }

            if (editing && existingSelected != null) {
              TopAlert.error(
                this.context,
                'Paket $d jam sudah ada. Pilih jam lain atau edit paket yang sudah ada.',
              );
              return;
            }

            setDialogState(() => saving = true);

            try {
              final data = <String, dynamic>{
                'jenis_ps': type,
                'jenis_sewa': jenisSewa,
                'durasi_jam': d,
                'harga': h,
                'bonus_menit': b,
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              };

              if (editing) {
                await supabase
                    .from('tarif_sewa')
                    .update(data)
                    .eq('id', tarif['id']);
              } else if (existingSelected != null) {
                await supabase
                    .from('tarif_sewa')
                    .update(data)
                    .eq('id', existingSelected['id']);
              } else {
                await supabase.from('tarif_sewa').insert(data);
              }

              if (dialogContext.mounted) {
                Navigator.pop(dialogContext, true);
              }
            } on PostgrestException catch (e) {
              if (!dialogContext.mounted) return;

              setDialogState(() => saving = false);

              TopAlert.error(
                this.context,
                'Gagal menyimpan paket: ${e.message}',
              );
            } catch (e) {
              if (!dialogContext.mounted) return;

              setDialogState(() => saving = false);

              TopAlert.error(this.context, 'Terjadi kesalahan: $e');
            }
          }

          Future<void> deletePackage() async {
            setDialogState(() => saving = true);

            try {
              await supabase.from('tarif_sewa').delete().eq('id', tarif!['id']);

              if (dialogContext.mounted) {
                Navigator.pop(dialogContext, true);
              }
            } on PostgrestException catch (e) {
              if (!dialogContext.mounted) return;

              setDialogState(() => saving = false);

              TopAlert.error(
                this.context,
                'Gagal menghapus paket: ${e.message}',
              );
            } catch (e) {
              if (!dialogContext.mounted) return;

              setDialogState(() => saving = false);

              TopAlert.error(this.context, 'Gagal menghapus paket: $e');
            }
          }

          return IosAlertDialog(
            // Popup edit memiliki judul dan tombol X.
            // Popup tambah tetap tanpa judul.
            title: editing
                ? Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Edit Paket Tarif',
                          style: TextStyle(
                            color: AppColors.text,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: saving
                            ? null
                            : () => Navigator.pop(dialogContext, false),
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints.tightFor(
                          width: 34,
                          height: 34,
                        ),
                        padding: EdgeInsets.zero,
                        icon: const Icon(
                          CupertinoIcons.xmark,
                          color: AppColors.muted,
                          size: 18,
                        ),
                      ),
                    ],
                  )
                : null,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: typeController,
                  readOnly: true,
                  style: const TextStyle(color: AppColors.text, fontSize: 12),
                  decoration: _decoration(label: 'Tipe PlayStation'),
                ),
                const SizedBox(height: 14),
                _label('Jenis sewa'),
                const SizedBox(height: 7),
                IosSegmented(
                  options: const ['Di Tempat', 'Bawa Pulang'],
                  value: jenisSewa,
                  onChanged: (value) {
                    if (saving || value == jenisSewa) return;

                    setDialogState(() {
                      jenisSewa = value;
                      selectedHour = null;
                      price.clear();
                      bonus.clear();
                    });
                  },
                ),
                const SizedBox(height: 14),
                _label(
                  jenisSewa == 'Di Tempat'
                      ? 'Pilih jam (1 - 5 jam)'
                      : 'Pilih jam (6, 12, atau 24 jam)',
                ),
                const SizedBox(height: 8),

                // Tombol pilihan jam diletakkan di tengah dialog.
                // Tinggi tombol tetap dan isinya berada di tengah agar
                // tidak menyisakan ruang kosong di bawah tulisan.
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  runAlignment: WrapAlignment.center,
                  children: hours.map((hour) {
                    final isSelected = selectedHour == hour;
                    final existing = existingFor(type, hour);

                    final alreadySet =
                        existing != null ||
                        (editing &&
                            jenisSewa == tarif['jenis_sewa'] &&
                            number(tarif['durasi_jam']) == hour);

                    return _hourOption(
                      hour: hour,
                      selected: isSelected,
                      alreadySet: alreadySet,
                      onTap: saving
                          ? null
                          : () {
                              setDialogState(() {
                                selectedHour = hour;

                                // Jika paket sudah terisi, ambil harga dan bonusnya.
                                if (existing != null && !editing) {
                                  price.text = _formatPriceText(
                                    '${existing['harga']}',
                                  );

                                  bonus.text =
                                      number(existing['bonus_menit']) == 0
                                      ? ''
                                      : '${existing['bonus_menit']}';
                                } else if (editing &&
                                    number(tarif['durasi_jam']) == hour &&
                                    jenisSewa == tarif['jenis_sewa']) {
                                  price.text = _formatPriceText(
                                    '${tarif['harga']}',
                                  );

                                  bonus.text = number(tarif['bonus_menit']) == 0
                                      ? ''
                                      : '${tarif['bonus_menit']}';
                                } else {
                                  price.clear();
                                  bonus.clear();
                                }
                              });
                            },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: price,
                  keyboardType: TextInputType.number,
                  inputFormatters: [ThousandsSeparatorInputFormatter()],
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration:
                      _decoration(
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
                ),
                if (jenisSewa == 'Di Tempat') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: bonus,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: const TextStyle(color: AppColors.text, fontSize: 12),
                    decoration: _decoration(
                      label: 'Bonus menit (opsional)',
                      hint: 'Contoh: 10',
                    ),
                  ),
                ],
                const SizedBox(height: 12),

                // Keterangan berada di tengah dan tidak diberi ruang kosong
                // tambahan di bawahnya.
                SizedBox(
                  width: double.infinity,
                  child: Text(
                    !editing && existingSelected != null
                        ? 'Paket ${selectedHour ?? ''} jam sudah ada '
                              '(${rupiah(existingSelected['harga'])}). '
                              'Menyimpan akan memperbarui harganya.'
                        : jenisSewa == 'Di Tempat'
                        ? 'Cukup isi jam yang dibutuhkan. Jam yang tidak diisi tidak akan muncul di kasir.'
                        : 'Bawa Pulang hanya menyediakan 6, 12, atau 24 jam. Bonus menit tidak digunakan.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 10,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),

            // EDIT: Hapus Paket di kiri, Simpan di kanan.
            // TAMBAH: tetap menggunakan Batal dan Simpan.
            actions: [
              if (editing)
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: OutlinedButton.icon(
                          onPressed: saving ? null : deletePackage,
                          icon: const Icon(CupertinoIcons.trash, size: 15),
                          label: const Text(
                            'Hapus Paket',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.danger,
                            backgroundColor: AppColors.danger.withValues(
                              alpha: .10,
                            ),
                            side: BorderSide(
                              color: AppColors.danger.withValues(alpha: .4),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: ElevatedButton(
                          onPressed: saving ? null : save,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            side: const BorderSide(
                              color: AppColors.cyan,
                              width: 1,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          child: saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator.adaptive(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      Colors.white,
                                    ),
                                  ),
                                )
                              : const Text(
                                  'Simpan',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ],
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: OutlinedButton(
                          onPressed: saving
                              ? null
                              : () => Navigator.pop(dialogContext, false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.text,
                            backgroundColor: AppColors.surface,
                            side: const BorderSide(color: AppColors.border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          child: const Text(
                            'Batal',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: ElevatedButton(
                          onPressed: saving ? null : save,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            side: const BorderSide(color: AppColors.cyan),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          child: saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator.adaptive(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text(
                                  'Simpan',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          );
        },
      ),
    );

    typeController.dispose();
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

  String _formatPriceText(String value) {
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');

    if (digits.isEmpty) return '';

    final result = StringBuffer();

    for (var i = 0; i < digits.length; i++) {
      result.write(digits[i]);

      final remaining = digits.length - i - 1;
      if (remaining > 0 && remaining % 3 == 0) result.write('.');
    }

    return result.toString();
  }

  Future<void> deleteUnit(Map<String, dynamic> unit) async {
    final yes = await _confirmDeleteUnit(unit['nomor'].toString());

    if (!mounted || !yes) return;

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

  static InputDecoration _decoration({String? hint, String? label}) {
    return InputDecoration(
      hintText: hint,
      labelText: label,
      hintStyle: const TextStyle(color: AppColors.muted, fontSize: 11),
      labelStyle: const TextStyle(color: AppColors.muted, fontSize: 11),
      filled: true,
      fillColor: AppColors.background,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.2),
      ),
    );
  }

  // Tinggi kotak paket tarif di daftar tarif. Dibuat tetap supaya kotak
  // keterangan dan kotak harga sama tinggi, dan isinya selalu di tengah.
  static const double _tariffRowHeight = 52;

  // Keterangan paket (jenis sewa + jam, dan bonus bila ada).
  // Isi diletakkan di tengah kotak. Untuk Bawa Pulang tidak ada baris bonus,
  // sehingga tidak ada ruang kosong di bawah tulisan.
  Widget _miniTariffDescription(Map<String, dynamic> tarif) {
    final jenisSewa = tarif['jenis_sewa']?.toString() ?? '';
    final durasi = number(tarif['durasi_jam']);
    final bonusMenit = number(tarif['bonus_menit']);
    final bonusText = jenisSewa == 'Di Tempat' ? 'Bonus $bonusMenit menit' : '';

    return Container(
      height: _tariffRowHeight,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.background,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '$jenisSewa • $durasi jam',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.text,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (bonusText.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              bonusText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.muted, fontSize: 9),
            ),
          ],
        ],
      ),
    );
  }

  // Kotak harga: tinggi sama dengan kotak keterangan, isi di tengah.
  static Widget _miniValue(String text) {
    return Container(
      height: _tariffRowHeight,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.background,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: AppColors.text,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  static Widget _iconButton(IconData icon, VoidCallback onTap) {
    return IconButton(
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 30, height: 30),
      padding: EdgeInsets.zero,
      icon: Icon(icon, color: AppColors.muted, size: 17),
    );
  }

  Widget _summaryCard(String title, int count, Color color) {
    return Expanded(
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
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
              style: const TextStyle(color: AppColors.muted, fontSize: 8),
            ),
          ],
        ),
      ),
    );
  }

  Widget _greetingCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, Color(0xFF0752B5)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Halo, Admin!',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  'Kelola unit PlayStation dan paket tarif '
                  'rental dengan mudah dan cepat.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          const AnimatedGamepad(size: 48),
        ],
      ),
    );
  }

  Widget _unitCard(Map<String, dynamic> unit) {
    final status = unit['status']?.toString() ?? 'Tersedia';
    final color = statusColor(status);
    final type = unit['jenis']?.toString() ?? '-';
    final packages = tariffsFor(type);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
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
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .13),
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
              const Spacer(),
              Transform.translate(
                offset: const Offset(6, 0),
                child: _iconButton(
                  CupertinoIcons.pencil,
                  () => openUnitForm(unit: unit),
                ),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Icon(
                CupertinoIcons.game_controller,
                color: AppColors.cyan,
                size: 17,
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 3,
                child: Text(
                  '${unit['nomor']}',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 4,
                child: Text(
                  type,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    color: AppColors.cyan,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 14, color: AppColors.border),
          Expanded(
            child: packages.isEmpty
                ? const Center(
                    child: Text(
                      'Paket belum diatur',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted, fontSize: 11),
                    ),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    physics: const ClampingScrollPhysics(),
                    itemCount: packages.length,
                    itemBuilder: (context, index) {
                      final p = packages[index];

                      return Container(
                        margin: const EdgeInsets.only(bottom: 5),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(18),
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
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              rupiah(p['harga']),
                              maxLines: 1,
                              style: const TextStyle(
                                color: AppColors.text,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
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
              const PageHeader(
                title: 'Data PlayStation',
                subtitle: 'Kelola unit dan paket rental Anda.',
              ),
              Expanded(
                child: isLoading
                    ? const Center(child: CircularProgressIndicator.adaptive())
                    : RefreshIndicator(
                        onRefresh: loadData,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(
                            PageStyle.horizontalPadding,
                            0,
                            PageStyle.horizontalPadding,
                            110,
                          ),
                          children: [
                            _greetingCard(),
                            const SizedBox(height: 14),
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
                              decoration:
                                  _decoration(
                                    hint: 'Cari nama atau tipe PS',
                                  ).copyWith(
                                    prefixIcon: const Icon(
                                      CupertinoIcons.search,
                                      color: AppColors.muted,
                                      size: 16,
                                    ),
                                    prefixIconConstraints: const BoxConstraints(
                                      minWidth: 36,
                                    ),
                                    suffixIcon: searchQuery.isEmpty
                                        ? null
                                        : IconButton(
                                            onPressed: () {
                                              searchController.clear();
                                              setState(() => searchQuery = '');
                                            },
                                            icon: const Icon(
                                              CupertinoIcons.xmark,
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
                                  borderRadius: BorderRadius.circular(18),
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
                                      mainAxisExtent: 172,
                                    ),
                                itemBuilder: (context, index) {
                                  return _unitCard(filteredUnits[index]);
                                },
                              ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
          Positioned(
            right: 16,
            bottom: 96,
            child: SizedBox(
              height: 42,
              child: ElevatedButton.icon(
                onPressed: () => openUnitForm(),
                icon: const Icon(CupertinoIcons.add, size: 17),
                label: const Text(
                  'Tambah unit PS',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 4,
                  padding: const EdgeInsets.symmetric(horizontal: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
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
