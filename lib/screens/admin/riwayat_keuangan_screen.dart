import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/app_colors.dart';
import 'detail_transaksi_screen.dart';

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

  final List<String> selectedUnits = [];
  final List<String> selectedPayments = [];

  String selectedKtp = 'Semua';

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

  List<Map<String, dynamic>> get filteredTransactions {
    return transactions.where((item) {
      final query = searchQuery.toLowerCase();

      final matchesSearch =
          item['name'].toString().toLowerCase().contains(query) ||
              item['unit'].toString().toLowerCase().contains(query) ||
              item['id'].toString().toLowerCase().contains(query);

      final matchesUnit =
          selectedUnits.isEmpty || selectedUnits.contains(item['unit']);

      final matchesPayment = selectedPayments.isEmpty ||
          selectedPayments.contains(item['payment']);

      final matchesKtp = selectedKtp == 'Semua' ||
          (selectedKtp == 'Wajib' && item['ktpRequired'] == true) ||
          (selectedKtp == 'Tidak wajib' && item['ktpRequired'] == false);

      return matchesSearch && matchesUnit && matchesPayment && matchesKtp;
    }).toList();
  }

  void resetFilters() {
    setState(() {
      selectedUnits.clear();
      selectedPayments.clear();
      selectedKtp = 'Semua';
      searchQuery = '';
    });
  }

  // ============================================================
  // MODAL FILTER
  // ============================================================

  void showFilters() {
    final tempUnits = List<String>.from(selectedUnits);
    final tempPayments = List<String>.from(selectedPayments);
    String tempKtp = selectedKtp;

    showModalBottomSheet(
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
                        TextButton(
                          onPressed: () {
                            setSheetState(() {
                              tempUnits.clear();
                              tempPayments.clear();
                              tempKtp = 'Semua';
                            });
                          },
                          child: const Text(
                            'RESET',
                            style: TextStyle(
                              color: AppColors.cyan,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _filterHeading('Unit PS'),
                    const SizedBox(height: 10),
                    if (unitOptions.isEmpty)
                      const Text(
                        'Belum ada data unit PS.',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 11,
                        ),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: unitOptions.map((unit) {
                          final selected = tempUnits.contains(unit);

                          return _filterChip(
                            label: unit,
                            selected: selected,
                            onTap: () {
                              setSheetState(() {
                                if (selected) {
                                  tempUnits.remove(unit);
                                } else {
                                  tempUnits.add(unit);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    const SizedBox(height: 20),
                    _filterHeading('Pembayaran'),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: ['QRIS', 'Tunai'].map((payment) {
                        final selected = tempPayments.contains(payment);

                        return _filterChip(
                          label: payment,
                          selected: selected,
                          onTap: () {
                            setSheetState(() {
                              if (selected) {
                                tempPayments.remove(payment);
                              } else {
                                tempPayments.add(payment);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),
                    _filterHeading('Kebutuhan KTP'),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        'Semua',
                        'Wajib',
                        'Tidak wajib',
                      ].map((option) {
                        return _filterChip(
                          label: option == 'Wajib'
                              ? 'Wajib (>6 jam)'
                              : option == 'Tidak wajib'
                                  ? 'Tidak wajib'
                                  : option,
                          selected: tempKtp == option,
                          onTap: () {
                            setSheetState(() {
                              tempKtp = option;
                            });
                          },
                        );
                      }).toList(),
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

                            selectedPayments
                              ..clear()
                              ..addAll(tempPayments);

                            selectedKtp = tempKtp;
                          });

                          Navigator.pop(sheetContext);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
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

    showModalBottomSheet(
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
                                borderRadius: BorderRadius.circular(12),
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
                      label: isSaving
                          ? 'Menyimpan...'
                          : 'Simpan Pengeluaran',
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

                                ScaffoldMessenger.of(sheetContext)
                                    .showSnackBar(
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

                                ScaffoldMessenger.of(sheetContext)
                                    .showSnackBar(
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
                                await supabase.from('pengeluaran').insert({
                                  'keterangan': title,
                                  'nominal': amount,
                                  'sumber_saldo': payment,
                                  'admin_id': userId,
                                });

                                if (!mounted || !sheetContext.mounted) {
                                  return;
                                }

                                Navigator.pop(sheetContext);

                                await loadHistory();

                                if (!mounted) return;

                                ScaffoldMessenger.of(this.context)
                                    .showSnackBar(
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

                                ScaffoldMessenger.of(sheetContext)
                                    .showSnackBar(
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
        borderRadius: BorderRadius.circular(15),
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
                Icons.access_time_rounded,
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
                  Icons.receipt_long_outlined,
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
              borderRadius: BorderRadius.circular(9),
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
                  borderRadius: BorderRadius.circular(10),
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
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.expense.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.shopping_bag_outlined,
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
        borderRadius: BorderRadius.circular(15),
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
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.swap_horiz_rounded,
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
              Icons.search_rounded,
              color: AppColors.muted,
              size: 19,
            ),
            filled: true,
            fillColor: AppColors.surface,
            contentPadding: const EdgeInsets.symmetric(
              vertical: 13,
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
            top: Radius.circular(24),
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
                                      ? AppColors.primary.withValues(alpha: 0.15)
                                      : AppColors.surfaceLight,
                                  borderRadius: BorderRadius.circular(12),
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
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.arrow_forward_rounded,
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
                        label: isSaving
                            ? 'Memproses...'
                            : 'Konfirmasi Transfer',
                        icon: Icons.swap_horiz_rounded,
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

                                  if (!mounted || !sheetContext.mounted) return;

                                  Navigator.pop(sheetContext);
                                  await loadHistory();

                                  if (!mounted) return;
                                  ScaffoldMessenger.of(this.context)
                                      .showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        '${rupiah(amount)} berhasil dipindahkan dari '
                                        '$fromSource ke $toSource.',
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
    final total = expenses.fold<int>(
      0,
      (sum, item) => sum + toInt(item['amount']),
    );

    final cash = expenses
        .where((item) => item['payment'] == 'Tunai')
        .fold<int>(0, (sum, item) => sum + toInt(item['amount']));

    final dana = expenses
        .where((item) => item['payment'] == 'QRIS')
        .fold<int>(0, (sum, item) => sum + toInt(item['amount']));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _totalCard(
          title: 'Total pengeluaran · ${expenses.length} catatan',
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
              '${expenses.length} catatan',
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 11,
              ),
            ),
          ],
        ),
        const SizedBox(height: 13),
        if (expenses.isEmpty)
          _emptyState(
            'Belum ada pengeluaran',
            'Catatan pengeluaran yang disimpan akan muncul di sini.',
          )
        else
          ...expenses.map(buildExpenseCard),
        const SizedBox(height: 8),
      ],
    );
  }

  // ============================================================
  // TAB TRANSFER
  // ============================================================

  Widget _buildTransferTab() {
    final totalTransfer = transfers.fold<int>(
      0,
      (sum, item) => sum + toInt(item['amount']),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _totalCard(
          title: 'Perpindahan saldo · ${transfers.length} transfer',
          amount: totalTransfer,
          firstLabel: 'Jumlah transfer',
          firstAmount: totalTransfer,
          secondLabel: 'Catatan',
          secondAmount: transfers.length,
          color: AppColors.cyan,
          secondIsCount: true,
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
              '${transfers.length} transfer',
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 11,
              ),
            ),
          ],
        ),
        const SizedBox(height: 13),
        if (transfers.isEmpty)
          _emptyState(
            'Belum ada transfer',
            'Riwayat perpindahan saldo akan muncul di sini.',
          )
        else
          ...transfers.map(buildTransferCard),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.cyan.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: AppColors.cyan.withValues(alpha: 0.25),
            ),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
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
        borderRadius: BorderRadius.circular(16),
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
            borderRadius: BorderRadius.circular(12),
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
    required String secondLabel,
    required int secondAmount,
    required Color color,
    Color? backgroundColor,
    bool secondIsCount = false,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: backgroundColor ?? AppColors.surface,
        borderRadius: BorderRadius.circular(16),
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
              Icons.tune_rounded,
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
                borderRadius: BorderRadius.circular(11),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: resetFilters,
          child: const Text(
            'RESET',
            style: TextStyle(
              color: AppColors.cyan,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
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
        borderRadius: BorderRadius.circular(20),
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
          borderRadius: BorderRadius.circular(10),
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
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(
          color: AppColors.border,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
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
          icon ?? Icons.check_rounded,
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
            borderRadius: BorderRadius.circular(12),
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
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.inbox_outlined,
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
        width: 42,
        height: 4,
        decoration: BoxDecoration(
          color: AppColors.border,
          borderRadius: BorderRadius.circular(10),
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
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 17),
                child: Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Riwayat keuangan',
                            style: TextStyle(
                              color: AppColors.text,
                              fontSize: 23,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 5),
                          Text(
                            'Semua catatan rental dalam satu tempat.',
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 11,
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
                        onPressed: loadHistory,
                        icon: const Icon(
                          Icons.refresh_rounded,
                          color: AppColors.text,
                        ),
                        tooltip: 'Muat ulang',
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: ['Pelanggan', 'Pengeluaran', 'Transfer']
                        .map((tab) {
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
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Center(
                              child: Text(
                                tab,
                                style: TextStyle(
                                  color: selected
                                      ? Colors.white
                                      : AppColors.muted,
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
                        child: CircularProgressIndicator(
                          color: AppColors.cyan,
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
                                    Icons.error_outline_rounded,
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
                                    icon: const Icon(Icons.refresh_rounded),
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
                  icon: const Icon(Icons.add_rounded, size: 17),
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
                      borderRadius: BorderRadius.circular(10),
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
                  icon: const Icon(Icons.swap_horiz_rounded, size: 17),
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
