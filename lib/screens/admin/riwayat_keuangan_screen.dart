import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/app_colors.dart';
import 'detail_transaksi_screen.dart';
import '../../widgets/page_header.dart';
import '../../widgets/period_filter.dart';

class RiwayatKeuanganScreen extends StatefulWidget {
  final String initialTab;

  const RiwayatKeuanganScreen({super.key, this.initialTab = 'Pelanggan'});

  @override
  State<RiwayatKeuanganScreen> createState() => _RiwayatKeuanganScreenState();
}

class _RiwayatKeuanganScreenState extends State<RiwayatKeuanganScreen> {
  final SupabaseClient supabase = Supabase.instance.client;

  late String selectedTab;
  String searchQuery = '';

  // Filter transaksi pelanggan.
  final List<String> selectedUnits = [];
  final List<String> selectedTypes = [];
  final List<String> selectedRentals = [];
  final List<String> selectedPayments = [];

  String incomePeriod = PeriodRange.all;
  DateTime incomeDate = DateTime.now();

  // Filter tab pengeluaran.
  final TextEditingController expenseSearchController =
      TextEditingController();
  String expenseSearch = '';
  String expensePeriod = PeriodRange.all;
  DateTime expenseDate = DateTime.now();

  // Filter tab transfer.
  String transferPeriod = PeriodRange.all;
  DateTime transferDate = DateTime.now();

  bool isLoading = true;
  String? errorMessage;

  List<Map<String, dynamic>> transactions = [];
  List<Map<String, dynamic>> expenses = [];
  List<Map<String, dynamic>> transfers = [];
  List<Map<String, dynamic>> initialBalances = [];

  @override
  void initState() {
    super.initState();
    selectedTab = widget.initialTab;
    loadHistory();
  }

  @override
  void dispose() {
    expenseSearchController.dispose();
    super.dispose();
  }

  // ============================================================
  // FORMAT DATA
  // ============================================================

  int toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String rupiah(int value) {
    final text = value.abs().toString();
    final buffer = StringBuffer();

    for (int i = 0; i < text.length; i++) {
      buffer.write(text[i]);

      final remaining = text.length - i - 1;

      if (remaining > 0 && remaining % 3 == 0) {
        buffer.write('.');
      }
    }

    return '${value < 0 ? '-' : ''}Rp$buffer';
  }

  DateTime? parseLocalDate(dynamic value) {
    if (value == null) return null;

    final parsed = DateTime.tryParse(value.toString());
    return parsed?.toLocal();
  }

  String formatDate(dynamic value) {
    final date = parseLocalDate(value);
    if (date == null) return '-';

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];

    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  String formatTime(dynamic value) {
    final date = parseLocalDate(value);
    if (date == null) return '-';

    return '${date.hour.toString().padLeft(2, '0')}.'
        '${date.minute.toString().padLeft(2, '0')}';
  }

  Map<String, dynamic> nestedMap(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    if (value is List && value.isNotEmpty && value.first is Map) {
      return Map<String, dynamic>.from(value.first);
    }

    return {};
  }

  List<Map<String, dynamic>> nestedList(dynamic value) {
    if (value is! List) return [];

    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  // ============================================================
  // PERHITUNGAN SALDO TERKINI UNTUK FORM TRANSFER
  // ============================================================

  int _initialBalance(String source) {
    final matches = initialBalances.where(
      (item) => item['sumber_saldo'] == source,
    );
    if (matches.isEmpty) return 0;
    return toInt(matches.first['nominal']);
  }

  int _incomeBySource(String source) {
    return transactions.where((item) {
      return item['status_pembayaran'] == 'Lunas' &&
          item['status'] != 'Dibatalkan' &&
          item['metode_pembayaran'] == source;
    }).fold<int>(0, (total, item) => total + toInt(item['total_harga']));
  }

  int _expenseBySource(String source) {
    return expenses
        .where((item) => item['sumber_saldo'] == source)
        .fold<int>(0, (total, item) => total + toInt(item['nominal']));
  }

  int _transferInBySource(String source) {
    return transfers
        .where((item) => item['tujuan_saldo'] == source)
        .fold<int>(0, (total, item) => total + toInt(item['nominal']));
  }

  int _transferOutBySource(String source) {
    return transfers
        .where((item) => item['sumber_saldo'] == source)
        .fold<int>(0, (total, item) => total + toInt(item['nominal']));
  }

  int get cashBalance =>
      _initialBalance('Tunai') +
      _incomeBySource('Tunai') -
      _expenseBySource('Tunai') +
      _transferInBySource('Tunai') -
      _transferOutBySource('Tunai');

  int get danaBalance =>
      _initialBalance('QRIS') +
      _incomeBySource('QRIS') -
      _expenseBySource('QRIS') +
      _transferInBySource('QRIS') -
      _transferOutBySource('QRIS');

  // ============================================================
  // MEMUAT DATA SUPABASE
  // ============================================================

  Future<void> loadHistory() async {
    if (mounted) {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });
    }

    try {
      final results = await Future.wait([
        supabase.from('transaksi').select('''
          *,
          pelanggan(nama),
          ps(nomor, jenis),
          bukti_penyewaan(jenis_bukti, storage_path)
        ''').order('waktu_mulai', ascending: false),
        supabase
            .from('pengeluaran')
            .select()
            .order('created_at', ascending: false),
        supabase
            .from('transfer_saldo')
            .select()
            .order('created_at', ascending: false),
        supabase.from('saldo_awal').select('id, sumber_saldo, nominal'),
      ]);

      final transactionRows = List<Map<String, dynamic>>.from(results[0]);

      final expenseRows = List<Map<String, dynamic>>.from(results[1]);

      final transferRows = List<Map<String, dynamic>>.from(results[2]);
      final initialBalanceRows = List<Map<String, dynamic>>.from(results[3]);

      final formattedTransactions = transactionRows.map((row) {
        final customer = nestedMap(row['pelanggan']);
        final ps = nestedMap(row['ps']);
        final evidence = nestedList(row['bukti_penyewaan']);

        final durationHours = toInt(row['durasi_jam']);

        final hasKtp = evidence.any(
          (item) => item['jenis_bukti'] == 'KTP',
        );

        final hasPaymentProof = evidence.any(
          (item) => item['jenis_bukti'] == 'Bukti Pembayaran',
        );

        final startTime = row['waktu_mulai'];

        return <String, dynamic>{
          ...row,

          // Data pelanggan
          'name': customer['nama'] ?? 'Pelanggan',
          'phone': '-',

          // Identitas transaksi
          'id': row['kode_transaksi'] ?? row['id'].toString(),

          // Data unit
          'unit': ps['nomor'] ?? '-',
          'type': ps['jenis'] ?? '-',

          // Jenis sewa: Di Tempat atau Bawa Pulang
          'rental': row['jenis_sewa'] ?? '-',

          // Durasi dan pembayaran
          'duration': '$durationHours jam',
          'amount': toInt(row['total_harga']),
          'payment': row['metode_pembayaran'] ?? '-',

          // Tanggal dan waktu
          'time': formatTime(startTime),
          'date': formatDate(startTime),

          // Informasi KTP
          'ktpRequired': durationHours > 6,
          'ktp': hasKtp,
          'hasKtp': hasKtp,

          // Bukti pembayaran
          'hasPaymentProof': hasPaymentProof,

          // Relasi bukti tetap disimpan untuk halaman detail
          'bukti_penyewaan': evidence,
        };
      }).toList();

      final formattedExpenses = expenseRows.map((row) {
        return <String, dynamic>{
          ...row,
          'title': row['keterangan'] ?? '-',
          'payment': row['sumber_saldo'] ?? '-',
          'amount': toInt(row['nominal']),
          'date': formatDate(row['created_at']),
          'time': formatTime(row['created_at']),
        };
      }).toList();

      final formattedTransfers = transferRows.map((row) {
        return <String, dynamic>{
          ...row,
          'from': row['sumber_saldo'] ?? '-',
          'to': row['tujuan_saldo'] ?? '-',
          'amount': toInt(row['nominal']),
          'description': row['keterangan'] ?? 'Transfer saldo',
          'date': formatDate(row['created_at']),
          'time': formatTime(row['created_at']),
        };
      }).toList();

      if (!mounted) return;

      setState(() {
        transactions = formattedTransactions;
        expenses = formattedExpenses;
        transfers = formattedTransfers;
        initialBalances = initialBalanceRows;
        isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
        errorMessage = error.toString();
      });
    }
  }

  // ============================================================
  // FILTER TRANSAKSI
  // ============================================================

  List<String> get unitOptions {
    final units = transactions
        .map((item) => item['unit'].toString())
        .where((unit) => unit != '-')
        .toSet()
        .toList();

    units.sort();
    return units;
  }

  List<String> get typeOptions {
    final types = transactions
        .map((item) => item['type'].toString())
        .where((type) => type != '-')
        .toSet()
        .toList();

    types.sort();
    return types;
  }

  List<Map<String, dynamic>> get filteredTransactions {
    return transactions.where((item) {
      final query = searchQuery.toLowerCase();

      final matchesSearch =
          item['name'].toString().toLowerCase().contains(query) ||
              item['unit'].toString().toLowerCase().contains(query) ||
              item['id'].toString().toLowerCase().contains(query);

      final matchesUnit =
          selectedUnits.isEmpty || selectedUnits.contains(item['unit']);

      final matchesType =
          selectedTypes.isEmpty || selectedTypes.contains(item['type']);

      final matchesRental =
          selectedRentals.isEmpty || selectedRentals.contains(item['rental']);

      final matchesPayment = selectedPayments.isEmpty ||
          selectedPayments.contains(item['payment']);

      final matchesPeriod = PeriodRange.contains(
        incomePeriod,
        incomeDate,
        item['waktu_mulai'],
      );

      return matchesSearch &&
          matchesUnit &&
          matchesType &&
          matchesRental &&
          matchesPayment &&
          matchesPeriod;
    }).toList();
  }

  List<Map<String, dynamic>> get filteredExpenses {
    final query = expenseSearch.trim().toLowerCase();

    return expenses.where((item) {
      final matchesSearch = query.isEmpty ||
          item['title'].toString().toLowerCase().contains(query) ||
          item['payment'].toString().toLowerCase().contains(query) ||
          item['amount'].toString().contains(query) ||
          item['date'].toString().toLowerCase().contains(query);

      final matchesPeriod = PeriodRange.contains(
        expensePeriod,
        expenseDate,
        item['created_at'],
      );

      return matchesSearch && matchesPeriod;
    }).toList();
  }

  List<Map<String, dynamic>> get filteredTransfers {
    return transfers.where((item) {
      return PeriodRange.contains(
        transferPeriod,
        transferDate,
        item['created_at'],
      );
    }).toList();
  }

  void resetFilters() {
    setState(() {
      selectedUnits.clear();
      selectedTypes.clear();
      selectedRentals.clear();
      selectedPayments.clear();
      incomePeriod = PeriodRange.all;
      incomeDate = DateTime.now();
      searchQuery = '';
    });
  }

  // ============================================================
  // MODAL FILTER
  // ============================================================

  void showFilters() {
    final tempUnits = List<String>.from(selectedUnits);
    final tempTypes = List<String>.from(selectedTypes);
    final tempRentals = List<String>.from(selectedRentals);
    final tempPayments = List<String>.from(selectedPayments);
    String tempPeriod = incomePeriod;
    DateTime tempDate = incomeDate;

    // Mengubah pilihan banyak (chip) menjadi daftar yang bisa dicentang.
    Widget chipGroup({
      required List<String> options,
      required List<String> selectedList,
      required StateSetter setSheetState,
      String emptyText = '',
      String Function(String)? labelOf,
    }) {
      if (options.isEmpty) {
        return Text(
          emptyText,
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 11,
          ),
        );
      }

      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: options.map((option) {
          final selected = selectedList.contains(option);

          return _filterChip(
            label: labelOf == null ? option : labelOf(option),
            selected: selected,
            onTap: () {
              setSheetState(() {
                if (selected) {
                  selectedList.remove(option);
                } else {
                  selectedList.add(option);
                }
              });
            },
          );
        }).toList(),
      );
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(18),
        ),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                22,
                14,
                22,
                MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _sheetHandle(),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Filter Transaksi',
                            style: TextStyle(
                              color: AppColors.text,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),

                        // Tombol reset dengan garis tepi agar terlihat
                        // seperti tombol.
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            setSheetState(() {
                              tempUnits.clear();
                              tempTypes.clear();
                              tempRentals.clear();
                              tempPayments.clear();
                              tempPeriod = PeriodRange.all;
                              tempDate = DateTime.now();
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.cyan.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: AppColors.cyan,
                                width: 1,
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  CupertinoIcons.refresh,
                                  color: AppColors.cyan,
                                  size: 14,
                                ),
                                SizedBox(width: 5),
                                Text(
                                  'Reset',
                                  style: TextStyle(
                                    color: AppColors.cyan,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // PEMASUKAN: HARI / MINGGU / BULAN / TAHUN
                    _filterHeading('Pemasukan'),
                    const SizedBox(height: 10),
                    PeriodFilterBar(
                      period: tempPeriod,
                      date: tempDate,
                      onPeriodChanged: (value) {
                        setSheetState(() => tempPeriod = value);
                      },
                      onDateChanged: (value) {
                        setSheetState(() => tempDate = value);
                      },
                    ),
                    const SizedBox(height: 22),

                    // NOMOR PS
                    _filterHeading('Nomor PS'),
                    const SizedBox(height: 10),
                    chipGroup(
                      options: unitOptions,
                      selectedList: tempUnits,
                      setSheetState: setSheetState,
                      emptyText: 'Belum ada data unit PS.',
                    ),
                    const SizedBox(height: 20),

                    // TIPE PS
                    _filterHeading('Tipe PS'),
                    const SizedBox(height: 10),
                    chipGroup(
                      options: typeOptions,
                      selectedList: tempTypes,
                      setSheetState: setSheetState,
                      emptyText: 'Belum ada data tipe PS.',
                    ),
                    const SizedBox(height: 20),

                    // MAIN DI TEMPAT / BAWA PULANG
                    _filterHeading('Jenis Sewa'),
                    const SizedBox(height: 10),
                    chipGroup(
                      options: const ['Di Tempat', 'Bawa Pulang'],
                      selectedList: tempRentals,
                      setSheetState: setSheetState,
                      labelOf: (value) =>
                          value == 'Di Tempat' ? 'Main di Tempat' : value,
                    ),
                    const SizedBox(height: 20),

                    // PEMBAYARAN
                    _filterHeading('Pembayaran'),
                    const SizedBox(height: 10),
                    chipGroup(
                      options: const ['QRIS', 'Tunai'],
                      selectedList: tempPayments,
                      setSheetState: setSheetState,
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: () {
                          setState(() {
                            selectedUnits
                              ..clear()
                              ..addAll(tempUnits);

                            selectedTypes
                              ..clear()
                              ..addAll(tempTypes);

                            selectedRentals
                              ..clear()
                              ..addAll(tempRentals);

                            selectedPayments
                              ..clear()
                              ..addAll(tempPayments);

                            incomePeriod = tempPeriod;
                            incomeDate = tempDate;
                          });

                          Navigator.pop(sheetContext);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        child: const Text(
                          'Terapkan Filter',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ============================================================
  // DETAIL TRANSAKSI
  // ============================================================

  void showTransactionDetail(
    Map<String, dynamic> transaction,
  ) {
    final detailData = <String, dynamic>{
      ...transaction,
      'amount': rupiah(toInt(transaction['amount'])),
      'date': transaction['date'] ?? '-',
      'time': transaction['time'] ?? '-',
    };

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) {
          return DetailTransaksiScreen(
            transaction: detailData,
          );
        },
      ),
    );
  }

  // ============================================================
  // TAMBAH PENGELUARAN
  // ============================================================

  void showAddExpenseForm() {
    final titleController = TextEditingController();
    final amountController = TextEditingController();

    String payment = 'Tunai';
    bool isSaving = false;

    // Tanggal otomatis terisi hari ini, bisa diganti jika perlu.
    DateTime entryDate = DateTime.now();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(18),
        ),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                22,
                22,
                22,
                MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _sheetHandle(),
                    const SizedBox(height: 20),
                    const Text(
                      'Tambah Pengeluaran',
                      style: TextStyle(
                        color: AppColors.text,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 20),
                    _filterHeading('Tanggal'),
                    const SizedBox(height: 9),
                    ScheduleDateField(
                      date: entryDate,
                      enabled: !isSaving,
                      onChanged: (value) {
                        setSheetState(() => entryDate = value);
                      },
                    ),
                    const SizedBox(height: 18),
                    _filterHeading('Keterangan'),
                    const SizedBox(height: 9),
                    TextField(
                      controller: titleController,
                      style: const TextStyle(
                        color: AppColors.text,
                      ),
                      decoration: _inputDecoration(
                        'Contoh: Beli perlengkapan',
                      ),
                    ),
                    const SizedBox(height: 18),
                    _filterHeading('Sumber Pembayaran'),
                    const SizedBox(height: 9),
                    Row(
                      children: ['Tunai', 'QRIS'].map((option) {
                        final selected = payment == option;

                        return Expanded(
                          child: GestureDetector(
                            onTap: () {
                              setSheetState(() {
                                payment = option;
                              });
                            },
                            child: Container(
                              margin: EdgeInsets.only(
                                right: option == 'Tunai' ? 6 : 0,
                                left: option == 'QRIS' ? 6 : 0,
                              ),
                              padding: const EdgeInsets.symmetric(
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? AppColors.primary.withValues(
                                        alpha: 0.15,
                                      )
                                    : AppColors.surfaceLight,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: selected
                                      ? AppColors.primary
                                      : AppColors.border,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  option,
                                  style: TextStyle(
                                    color: selected
                                        ? AppColors.cyan
                                        : AppColors.muted,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 18),
                    _filterHeading('Nominal'),
                    const SizedBox(height: 9),
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(
                        color: AppColors.text,
                      ),
                      decoration: _inputDecoration('Contoh: 15000'),
                    ),
                    const SizedBox(height: 22),
                    _primaryButton(
                      label: isSaving ? 'Menyimpan...' : 'Simpan Pengeluaran',
                      onPressed: isSaving
                          ? () {}
                          : () async {
                              final title = titleController.text.trim();

                              final amount = int.tryParse(
                                amountController.text.trim(),
                              );

                              if (title.isEmpty ||
                                  amount == null ||
                                  amount <= 0) {
                                if (!sheetContext.mounted) return;

                                ScaffoldMessenger.of(sheetContext).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Isi keterangan dan nominal dengan benar.',
                                    ),
                                  ),
                                );
                                return;
                              }

                              final userId = supabase.auth.currentUser?.id;

                              if (userId == null) {
                                if (!sheetContext.mounted) return;

                                ScaffoldMessenger.of(sheetContext).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Sesi admin tidak ditemukan.',
                                    ),
                                  ),
                                );
                                return;
                              }

                              setSheetState(() {
                                isSaving = true;
                              });

                              try {
                                final row = <String, dynamic>{
                                  'keterangan': title,
                                  'nominal': amount,
                                  'sumber_saldo': payment,
                                  'admin_id': userId,
                                };

                                // Hari ini memakai waktu server; tanggal lain
                                // disimpan sesuai tanggal pilihan.
                                if (!DateStamp.isToday(entryDate)) {
                                  row['created_at'] = DateStamp.iso(entryDate);
                                }

                                await supabase.from('pengeluaran').insert(row);

                                if (!mounted || !sheetContext.mounted) {
                                  return;
                                }

                                Navigator.pop(sheetContext);

                                await loadHistory();

                                if (!mounted) return;

                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Pengeluaran berhasil disimpan.',
                                    ),
                                  ),
                                );
                              } catch (error) {
                                if (!sheetContext.mounted) return;

                                setSheetState(() {
                                  isSaving = false;
                                });

                                ScaffoldMessenger.of(sheetContext).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Gagal menyimpan pengeluaran: $error',
                                    ),
                                  ),
                                );
                              }
                            },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      titleController.dispose();
      amountController.dispose();
    });
  }

  // ============================================================
  // KARTU TRANSAKSI PELANGGAN
  // ============================================================

  Widget buildTransactionCard(Map<String, dynamic> item) {
    final payment = item['payment'].toString();
    final isQRIS = payment == 'QRIS';

    final ktpRequired = item['ktpRequired'] == true;
    final ktpAvailable = item['hasKtp'] == true;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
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
                  item['name'].toString(),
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
          const SizedBox(height: 6),
          Text(
            'ID: ${item['id']}',
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${item['unit']} · ${item['type']} · ${item['duration']}',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 11,
                  ),
                ),
              ),
              Text(
                rupiah(toInt(item['amount'])),
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              const Icon(
                CupertinoIcons.clock,
                color: AppColors.muted,
                size: 13,
              ),
              const SizedBox(width: 5),
              Text(
                '${item['date']} · ${item['time']}',
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 10,
                ),
              ),
            ],
          ),
          if (isQRIS) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  CupertinoIcons.doc_text,
                  color: item['hasPaymentProof'] == true
                      ? AppColors.cyan
                      : AppColors.muted,
                  size: 15,
                ),
                const SizedBox(width: 6),
                Text(
                  item['hasPaymentProof'] == true
                      ? 'Bukti pembayaran tersedia'
                      : 'Belum ada bukti pembayaran',
                  style: TextStyle(
                    color: item['hasPaymentProof'] == true
                        ? AppColors.cyan
                        : AppColors.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 9,
            ),
            decoration: BoxDecoration(
              color: AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              !ktpRequired
                  ? 'KTP tidak diwajibkan untuk durasi ini'
                  : ktpAvailable
                      ? 'KTP wajib · Foto sudah tersedia'
                      : 'KTP wajib · Foto belum tersedia',
              style: TextStyle(
                color: ktpRequired && !ktpAvailable
                    ? AppColors.expense
                    : AppColors.muted,
                fontSize: 10,
              ),
            ),
          ),
          const SizedBox(height: 11),
          SizedBox(
            width: double.infinity,
            height: 38,
            child: OutlinedButton(
              onPressed: () => showTransactionDetail(item),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.cyan,
                side: const BorderSide(
                  color: AppColors.border,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: const Text(
                'Lihat detail transaksi',
                style: TextStyle(fontSize: 11),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // KARTU PENGELUARAN
  // ============================================================

  Widget buildExpenseCard(Map<String, dynamic> item) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.expense.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              CupertinoIcons.bag,
              color: AppColors.expense,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item['title'].toString(),
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${item['payment']} · ${item['date']} · ${item['time']}',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '−${rupiah(toInt(item['amount']))}',
            style: const TextStyle(
              color: AppColors.expense,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // KARTU TRANSFER
  // ============================================================

  Widget buildTransferCard(Map<String, dynamic> item) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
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
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.cyan.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(
                  CupertinoIcons.arrow_swap,
                  color: AppColors.cyan,
                  size: 21,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  '${item['from']} → ${item['to']}',
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                rupiah(toInt(item['amount'])),
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            item['description'].toString(),
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${item['date']} · ${item['time']}',
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // TAB PELANGGAN
  // ============================================================

  Widget _buildCustomerTab() {
    final filtered = filteredTransactions;

    final filteredTotal = filtered.fold<int>(
      0,
      (sum, item) => sum + toInt(item['amount']),
    );

    final filteredCash = filtered
        .where((item) => item['payment'] == 'Tunai')
        .fold<int>(0, (sum, item) => sum + toInt(item['amount']));

    final filteredQRIS = filtered
        .where((item) => item['payment'] == 'QRIS')
        .fold<int>(0, (sum, item) => sum + toInt(item['amount']));

    final filteredCashCount =
        filtered.where((item) => item['payment'] == 'Tunai').length;

    final filteredQRISCount =
        filtered.where((item) => item['payment'] == 'QRIS').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _filterButton(),
        const SizedBox(height: 17),
        _incomeSummary(
          total: filteredTotal,
          cash: filteredCash,
          dana: filteredQRIS,
          cashCount: filteredCashCount,
          danaCount: filteredQRISCount,
          count: filtered.length,
        ),
        const SizedBox(height: 20),
        const Text(
          'Pemasukan per unit PS',
          style: TextStyle(
            color: AppColors.text,
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        _unitIncomeGrid(filtered),
        const SizedBox(height: 20),
        TextField(
          onChanged: (value) {
            setState(() {
              searchQuery = value;
            });
          },
          style: const TextStyle(
            color: AppColors.text,
            fontSize: 12,
          ),
          decoration: InputDecoration(
            hintText: 'Cari nama pelanggan atau unit PS',
            hintStyle: const TextStyle(
              color: AppColors.muted,
              fontSize: 11,
            ),
            prefixIcon: const Icon(
              CupertinoIcons.search,
              color: AppColors.muted,
              size: 19,
            ),
            filled: true,
            fillColor: AppColors.surface,
            contentPadding: const EdgeInsets.symmetric(
              vertical: 13,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: const BorderSide(
                color: AppColors.border,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: const BorderSide(
                color: AppColors.primary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 19),
        Row(
          children: [
            Expanded(
              child: Text(
                '${filtered.length} transaksi',
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const Text(
              'Terbaru',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 11,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          _emptyState(
            'Transaksi tidak ditemukan',
            'Belum ada transaksi atau data tidak sesuai filter.',
          )
        else
          ...filtered.map(buildTransactionCard),
      ],
    );
  }

  // ============================================================
  // TAMBAH TRANSFER SALDO
  // ============================================================

  Future<void> showAddTransferForm() async {
    String fromSource = 'QRIS';
    String toSource = 'Tunai';
    bool isSaving = false;

    // Tanggal otomatis terisi hari ini, bisa diganti jika perlu.
    DateTime entryDate = DateTime.now();

    final descriptionController = TextEditingController(
      text: 'Persediaan uang kembalian',
    );
    final amountController = TextEditingController();

    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(18),
          ),
        ),
        builder: (sheetContext) {
          return StatefulBuilder(
            builder: (context, setSheetState) {
              final fromBalance =
                  fromSource == 'Tunai' ? cashBalance : danaBalance;

              return Padding(
                padding: EdgeInsets.fromLTRB(
                  22,
                  22,
                  22,
                  MediaQuery.of(context).viewInsets.bottom + 24,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _sheetHandle(),
                      const SizedBox(height: 20),
                      const Text(
                        'Transfer Saldo',
                        style: TextStyle(
                          color: AppColors.text,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 7),
                      const Text(
                        'Pindahkan saldo tanpa mengubah total uang.',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 22),
                      _filterHeading('Tanggal'),
                      const SizedBox(height: 9),
                      ScheduleDateField(
                        date: entryDate,
                        enabled: !isSaving,
                        onChanged: (value) {
                          setSheetState(() => entryDate = value);
                        },
                      ),
                      const SizedBox(height: 18),
                      _filterHeading('Dari Sumber Saldo'),
                      const SizedBox(height: 9),
                      Row(
                        children: ['Tunai', 'QRIS'].map((option) {
                          final selected = fromSource == option;
                          return Expanded(
                            child: GestureDetector(
                              onTap: isSaving
                                  ? null
                                  : () {
                                      setSheetState(() {
                                        fromSource = option;
                                        toSource = option == 'Tunai'
                                            ? 'QRIS'
                                            : 'Tunai';
                                      });
                                    },
                              child: Container(
                                margin: EdgeInsets.only(
                                  right: option == 'Tunai' ? 6 : 0,
                                  left: option == 'QRIS' ? 6 : 0,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? AppColors.primary
                                          .withValues(alpha: 0.15)
                                      : AppColors.surfaceLight,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: selected
                                        ? AppColors.primary
                                        : AppColors.border,
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    option,
                                    style: TextStyle(
                                      color: selected
                                          ? AppColors.cyan
                                          : AppColors.muted,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 18),
                      _filterHeading('Ke Tujuan'),
                      const SizedBox(height: 9),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 15,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              CupertinoIcons.arrow_right,
                              color: AppColors.cyan,
                              size: 19,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              toSource,
                              style: const TextStyle(
                                color: AppColors.text,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const Spacer(),
                            const Text(
                              'Otomatis',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      _filterHeading('Keterangan'),
                      const SizedBox(height: 9),
                      TextField(
                        controller: descriptionController,
                        enabled: !isSaving,
                        style: const TextStyle(color: AppColors.text),
                        decoration: _inputDecoration('Keterangan transfer'),
                      ),
                      const SizedBox(height: 18),
                      _filterHeading('Nominal Transfer'),
                      const SizedBox(height: 9),
                      TextField(
                        controller: amountController,
                        enabled: !isSaving,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: AppColors.text),
                        decoration: _inputDecoration('Contoh: 20000'),
                      ),
                      const SizedBox(height: 11),
                      Text(
                        'Saldo $fromSource saat ini: ${rupiah(fromBalance)}',
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 22),
                      _primaryButton(
                        label:
                            isSaving ? 'Memproses...' : 'Konfirmasi Transfer',
                        icon: CupertinoIcons.arrow_swap,
                        onPressed: isSaving
                            ? () {}
                            : () async {
                                final amount = int.tryParse(
                                  amountController.text
                                      .replaceAll('.', '')
                                      .trim(),
                                );

                                if (amount == null || amount <= 0) {
                                  ScaffoldMessenger.of(sheetContext)
                                      .showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Masukkan nominal transfer yang valid.',
                                      ),
                                    ),
                                  );
                                  return;
                                }

                                if (amount > fromBalance) {
                                  ScaffoldMessenger.of(sheetContext)
                                      .showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Saldo sumber tidak mencukupi.',
                                      ),
                                    ),
                                  );
                                  return;
                                }

                                if (supabase.auth.currentUser == null) {
                                  ScaffoldMessenger.of(sheetContext)
                                      .showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Sesi Admin tidak ditemukan.',
                                      ),
                                    ),
                                  );
                                  return;
                                }

                                setSheetState(() => isSaving = true);

                                try {
                                  await supabase.rpc(
                                    'proses_transfer_saldo',
                                    params: {
                                      'p_sumber_saldo': fromSource,
                                      'p_nominal': amount,
                                      'p_keterangan':
                                          descriptionController.text.trim(),
                                    },
                                  );

                                  // Menyimpan ke tanggal pilihan.
                                  final dateSaved =
                                      await DateStamp.applyToLatestRow(
                                    supabase,
                                    table: 'transfer_saldo',
                                    match: {
                                      'sumber_saldo': fromSource,
                                      'nominal': amount,
                                    },
                                    date: entryDate,
                                  );

                                  if (!mounted || !sheetContext.mounted) return;

                                  Navigator.pop(sheetContext);
                                  await loadHistory();

                                  if (!mounted) return;
                                  ScaffoldMessenger.of(this.context)
                                      .showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        dateSaved
                                            ? '${rupiah(amount)} berhasil dipindahkan dari '
                                                '$fromSource ke $toSource.'
                                            : 'Transfer tersimpan, tetapi '
                                                'tanggalnya belum dapat diubah.',
                                      ),
                                    ),
                                  );
                                } catch (error) {
                                  if (!sheetContext.mounted) return;
                                  setSheetState(() => isSaving = false);
                                  ScaffoldMessenger.of(sheetContext)
                                      .showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Gagal menyimpan transfer: $error',
                                      ),
                                    ),
                                  );
                                }
                              },
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );
    } finally {
      descriptionController.dispose();
      amountController.dispose();
    }
  }

  // ============================================================
  // TAB PENGELUARAN
  // ============================================================

  Widget _buildExpenseTab() {
    final list = filteredExpenses;

    final total = list.fold<int>(
      0,
      (sum, item) => sum + toInt(item['amount']),
    );

    final cash = list
        .where((item) => item['payment'] == 'Tunai')
        .fold<int>(0, (sum, item) => sum + toInt(item['amount']));

    final dana = list
        .where((item) => item['payment'] == 'QRIS')
        .fold<int>(0, (sum, item) => sum + toInt(item['amount']));

    final isFiltering =
        expenseSearch.trim().isNotEmpty || expensePeriod != PeriodRange.all;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // FILTER TANGGAL (SAMA SEPERTI KEUANGAN RENTAL)
        PeriodFilterBar(
          period: expensePeriod,
          date: expenseDate,
          onPeriodChanged: (value) {
            setState(() => expensePeriod = value);
          },
          onDateChanged: (value) {
            setState(() => expenseDate = value);
          },
        ),
        const SizedBox(height: 12),

        // PENCARIAN BARANG / KETERANGAN
        _searchField(
          controller: expenseSearchController,
          hint: 'Cari barang atau keterangan pengeluaran',
          onChanged: (value) {
            setState(() => expenseSearch = value);
          },
          onClear: () {
            expenseSearchController.clear();
            setState(() => expenseSearch = '');
          },
          showClear: expenseSearch.isNotEmpty,
        ),
        const SizedBox(height: 17),
        _totalCard(
          title: 'Total pengeluaran · ${list.length} catatan',
          amount: total,
          firstLabel: 'Tunai',
          firstAmount: cash,
          secondLabel: 'QRIS',
          secondAmount: dana,
          color: const Color(0xFFEF5350),
          backgroundColor: const Color(0xFFEF5350).withValues(alpha: 0.09),
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Pengeluaran operasional',
                style: TextStyle(
                  color: AppColors.text,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Text(
              '${list.length} catatan',
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 11,
              ),
            ),
          ],
        ),
        const SizedBox(height: 13),
        if (list.isEmpty)
          _emptyState(
            isFiltering
                ? 'Pengeluaran tidak ditemukan'
                : 'Belum ada pengeluaran',
            isFiltering
                ? 'Tidak ada catatan yang cocok dengan pencarian atau tanggal ini.'
                : 'Catatan pengeluaran yang disimpan akan muncul di sini.',
          )
        else
          ...list.map(buildExpenseCard),
        const SizedBox(height: 8),
      ],
    );
  }

  // ============================================================
  // TAB TRANSFER
  // ============================================================

  Widget _buildTransferTab() {
    final list = filteredTransfers;

    final totalTransfer = list.fold<int>(
      0,
      (sum, item) => sum + toInt(item['amount']),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // FILTER TANGGAL (SAMA SEPERTI KEUANGAN RENTAL)
        PeriodFilterBar(
          period: transferPeriod,
          date: transferDate,
          onPeriodChanged: (value) {
            setState(() => transferPeriod = value);
          },
          onDateChanged: (value) {
            setState(() => transferDate = value);
          },
        ),
        const SizedBox(height: 17),

        // Kartu hanya menampilkan total jumlah transfer.
        _totalCard(
          title: 'Perpindahan saldo · ${list.length} transfer',
          amount: totalTransfer,
          firstLabel: 'Jumlah transfer',
          firstAmount: totalTransfer,
          color: AppColors.cyan,
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Transfer antar saldo',
                style: TextStyle(
                  color: AppColors.text,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Text(
              '${list.length} transfer',
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 11,
              ),
            ),
          ],
        ),
        const SizedBox(height: 13),
        if (list.isEmpty)
          _emptyState(
            transferPeriod == PeriodRange.all
                ? 'Belum ada transfer'
                : 'Transfer tidak ditemukan',
            transferPeriod == PeriodRange.all
                ? 'Riwayat perpindahan saldo akan muncul di sini.'
                : 'Tidak ada transfer pada tanggal yang dipilih.',
          )
        else
          ...list.map(buildTransferCard),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.cyan.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AppColors.cyan.withValues(alpha: 0.25),
            ),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                CupertinoIcons.info,
                color: AppColors.cyan,
                size: 18,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Transfer tidak menambah pemasukan atau pengeluaran. '
                  'Total saldo tetap sama; hanya sumbernya berpindah.',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ============================================================
  // RINGKASAN PEMASUKAN
  // ============================================================

  Widget _incomeSummary({
    required int total,
    required int cash,
    required int dana,
    required int cashCount,
    required int danaCount,
    required int count,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: const Color(0xFF22C55E).withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFF22C55E).withValues(alpha: 0.55),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Total pemasukan',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 9),
          Text(
            rupiah(total),
            style: const TextStyle(
              color: Color(0xFF22C55E),
              fontSize: 27,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '$count transaksi pelanggan',
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 16),
          const Divider(
            color: AppColors.border,
            height: 1,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _smallTotal('Tunai', cash, cashCount),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _smallTotal('QRIS', dana, danaCount),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _smallTotal(String title, int amount, int count) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$title · $count transaksi',
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 9,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          rupiah(amount),
          style: const TextStyle(
            color: AppColors.text,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // PEMASUKAN PER UNIT PS
  // ============================================================

  Widget _unitIncomeGrid(List<Map<String, dynamic>> data) {
    final unitIncome = <String, int>{};

    for (final item in data) {
      final unit = item['unit'].toString();

      unitIncome[unit] = (unitIncome[unit] ?? 0) + toInt(item['amount']);
    }

    if (unitIncome.isEmpty) {
      return _emptyState(
        'Belum ada pemasukan',
        'Pemasukan per unit akan tampil setelah transaksi tercatat.',
      );
    }

    final units = unitIncome.keys.toList()..sort();

    return GridView.builder(
      itemCount: units.length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 9,
        crossAxisSpacing: 9,
        childAspectRatio: 2.8,
      ),
      itemBuilder: (context, index) {
        final unit = units[index];

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  unit,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 11,
                  ),
                ),
              ),
              Text(
                rupiah(unitIncome[unit]!),
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ============================================================
  // KARTU TOTAL
  // ============================================================

  Widget _totalCard({
    required String title,
    required int amount,
    required String firstLabel,
    required int firstAmount,
    String? secondLabel,
    int secondAmount = 0,
    required Color color,
    Color? backgroundColor,
    bool secondIsCount = false,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: backgroundColor ?? AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: backgroundColor == null
              ? AppColors.border
              : color.withValues(alpha: 0.55),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 9),
          Text(
            rupiah(amount),
            style: TextStyle(
              color: color,
              fontSize: 26,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 15),
          const Divider(
            color: AppColors.border,
            height: 1,
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: _smallDetail(
                  firstLabel,
                  rupiah(firstAmount),
                ),
              ),
              if (secondLabel != null) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: _smallDetail(
                    secondLabel,
                    secondIsCount
                        ? '$secondAmount catatan'
                        : rupiah(secondAmount),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _smallDetail(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 10,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.text,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // TOMBOL FILTER
  // ============================================================

  Widget _filterButton() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: showFilters,
            icon: const Icon(
              CupertinoIcons.slider_horizontal_3,
              size: 17,
            ),
            label: const Text(
              'Filter transaksi',
              style: TextStyle(fontSize: 11),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.text,
              side: const BorderSide(
                color: AppColors.border,
              ),
              minimumSize: const Size.fromHeight(43),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // KOLOM PENCARIAN
  // ============================================================

  Widget _searchField({
    required TextEditingController controller,
    required String hint,
    required ValueChanged<String> onChanged,
    required VoidCallback onClear,
    required bool showClear,
  }) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: const TextStyle(
        color: AppColors.text,
        fontSize: 12,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(
          color: AppColors.muted,
          fontSize: 11,
        ),
        prefixIcon: const Icon(
          CupertinoIcons.search,
          color: AppColors.muted,
          size: 19,
        ),
        suffixIcon: showClear
            ? IconButton(
                onPressed: onClear,
                icon: const Icon(
                  CupertinoIcons.xmark,
                  color: AppColors.muted,
                  size: 17,
                ),
              )
            : null,
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(vertical: 13),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: AppColors.primary),
        ),
      ),
    );
  }

  // ============================================================
  // BADGE PEMBAYARAN
  // ============================================================

  Widget _paymentBadge(String payment) {
    final isQRIS = payment == 'QRIS';

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: (isQRIS ? AppColors.cyan : AppColors.success)
            .withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        payment,
        style: TextStyle(
          color: isQRIS ? AppColors.cyan : AppColors.success,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  // ============================================================
  // KOMPONEN UMUM
  // ============================================================

  Widget _filterHeading(String text) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.text,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 13,
          vertical: 10,
        ),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.14)
              : AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? AppColors.cyan : AppColors.muted,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        color: AppColors.muted,
        fontSize: 12,
      ),
      filled: true,
      fillColor: AppColors.surfaceLight,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 15,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(
          color: AppColors.border,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(
          color: AppColors.primary,
        ),
      ),
    );
  }

  Widget _primaryButton({
    required String label,
    required VoidCallback onPressed,
    IconData? icon,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 49,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(
          icon ?? CupertinoIcons.check_mark,
          size: 18,
        ),
        label: Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
    );
  }

  Widget _emptyState(
    String title,
    String description,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          const Icon(
            CupertinoIcons.tray,
            color: AppColors.muted,
            size: 35,
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.text,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            description,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 11,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  static Widget _sheetHandle() {
    return Center(
      child: Container(
        width: 36,
        height: 5,
        decoration: BoxDecoration(
          color: AppColors.muted.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
  }

  // ============================================================
  // BUILD UTAMA
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Stack(
        children: [
          Column(
            children: [
              const PageHeader(
                title: 'Riwayat Keuangan',
                subtitle: 'Semua catatan rental dalam satu tempat.',
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children:
                        ['Pelanggan', 'Pengeluaran', 'Transfer'].map((tab) {
                      final selected = selectedTab == tab;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () {
                            setState(() {
                              selectedTab = tab;
                            });
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              color: selected
                                  ? AppColors.primary
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Center(
                              child: Text(
                                tab,
                                style: TextStyle(
                                  color:
                                      selected ? Colors.white : AppColors.muted,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(height: 15),
              Expanded(
                child: isLoading
                    ? const Center(
                        child: CircularProgressIndicator.adaptive(
valueColor: AlwaysStoppedAnimation<Color>(AppColors.cyan),
                        ),
                      )
                    : errorMessage != null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    CupertinoIcons.exclamationmark_circle,
                                    color: AppColors.expense,
                                    size: 38,
                                  ),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'Gagal memuat riwayat',
                                    style: TextStyle(
                                      color: AppColors.text,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    errorMessage!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  OutlinedButton.icon(
                                    onPressed: loadHistory,
                                    icon: const Icon(CupertinoIcons.refresh),
                                    label: const Text('Coba lagi'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: loadHistory,
                            color: AppColors.cyan,
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(
                                20,
                                0,
                                20,
                                92,
                              ),
                              children: [
                                if (selectedTab == 'Pelanggan')
                                  _buildCustomerTab()
                                else if (selectedTab == 'Pengeluaran')
                                  _buildExpenseTab()
                                else
                                  _buildTransferTab(),
                              ],
                            ),
                          ),
              ),
            ],
          ),
          if (selectedTab == 'Pengeluaran')
            Positioned(
              right: 16,
              bottom: 16,
              child: SizedBox(
                height: 42,
                child: ElevatedButton.icon(
                  onPressed: showAddExpenseForm,
                  icon: const Icon(CupertinoIcons.add, size: 17),
                  label: const Text(
                    'Tambah Pengeluaran',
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
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                ),
              ),
            ),
          if (selectedTab == 'Transfer')
            Positioned(
              right: 16,
              bottom: 16,
              child: SizedBox(
                height: 42,
                child: ElevatedButton.icon(
                  onPressed: showAddTransferForm,
                  icon: const Icon(CupertinoIcons.arrow_swap, size: 17),
                  label: const Text(
                    'Transfer',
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
