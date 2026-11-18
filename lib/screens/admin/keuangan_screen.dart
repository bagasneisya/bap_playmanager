import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/app_colors.dart';

class KeuanganScreen extends StatefulWidget {
  final ValueChanged<String>? onOpenHistory;

  const KeuanganScreen({
    super.key,
    this.onOpenHistory,
  });

  @override
  State<KeuanganScreen> createState() => _KeuanganScreenState();
}

class _KeuanganScreenState extends State<KeuanganScreen> {
  final SupabaseClient supabase = Supabase.instance.client;

  String selectedPeriod = 'Semua';
  DateTime selectedDate = DateTime.now();

  bool isLoading = true;
  bool isSaving = false;
  String? errorMessage;

  List<Map<String, dynamic>> transactions = [];
  List<Map<String, dynamic>> expenses = [];
  List<Map<String, dynamic>> transfers = [];
  List<Map<String, dynamic>> initialBalances = [];

  DateTime get periodStart {
    switch (selectedPeriod) {
      case 'Minggu':
        final date = DateTime(
          selectedDate.year,
          selectedDate.month,
          selectedDate.day,
        );
        return date.subtract(Duration(days: date.weekday - 1));

      case 'Bulan':
        return DateTime(selectedDate.year, selectedDate.month);

      case 'Tahun':
        return DateTime(selectedDate.year);

      default:
        return DateTime(
          selectedDate.year,
          selectedDate.month,
          selectedDate.day,
        );
    }
  }

  DateTime get periodEnd {
    switch (selectedPeriod) {
      case 'Minggu':
        return periodStart.add(const Duration(days: 7));

      case 'Bulan':
        return DateTime(
          selectedDate.year,
          selectedDate.month + 1,
        );

      case 'Tahun':
        return DateTime(selectedDate.year + 1);

      default:
        return periodStart.add(const Duration(days: 1));
    }
  }

  bool _isInSelectedPeriod(dynamic value) {
    if (selectedPeriod == 'Semua') return true;
    if (value == null) return false;

    final date = DateTime.tryParse(value.toString())?.toLocal();

    if (date == null) return false;

    return !date.isBefore(periodStart) && date.isBefore(periodEnd);
  }

  List<Map<String, dynamic>> get periodTransactions {
    return transactions.where((item) {
      return _isInSelectedPeriod(item['waktu_mulai']) &&
          item['status_pembayaran'] == 'Lunas' &&
          item['status'] != 'Dibatalkan';
    }).toList();
  }

  List<Map<String, dynamic>> get periodExpenses {
    return expenses.where((item) {
      return _isInSelectedPeriod(item['created_at']);
    }).toList();
  }

  List<Map<String, dynamic>> get periodTransfers {
    return transfers.where((item) {
      return _isInSelectedPeriod(item['created_at']);
    }).toList();
  }

  int _amount(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();

    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  int _incomeBySource(
    List<Map<String, dynamic>> items,
    String source,
  ) {
    return items.where((item) => item['metode_pembayaran'] == source).fold<int>(
          0,
          (total, item) => total + _amount(item['total_harga']),
        );
  }

  int _expenseBySource(
    List<Map<String, dynamic>> items,
    String source,
  ) {
    return items.where((item) => item['sumber_saldo'] == source).fold<int>(
          0,
          (total, item) => total + _amount(item['nominal']),
        );
  }

  int _transferIn(
    List<Map<String, dynamic>> items,
    String destination,
  ) {
    return items.where((item) => item['tujuan_saldo'] == destination).fold<int>(
          0,
          (total, item) => total + _amount(item['nominal']),
        );
  }

  int _transferOut(
    List<Map<String, dynamic>> items,
    String source,
  ) {
    return items.where((item) => item['sumber_saldo'] == source).fold<int>(
          0,
          (total, item) => total + _amount(item['nominal']),
        );
  }

  // TOTAL PEMASUKAN PER PERIODE

  int get cashIncome => _incomeBySource(
        periodTransactions,
        'Tunai',
      );

  int get danaIncome => _incomeBySource(
        periodTransactions,
        'DANA',
      );

  int get totalIncome => cashIncome + danaIncome;

  // TOTAL PENGELUARAN PER PERIODE

  int get cashExpense => _expenseBySource(
        periodExpenses,
        'Tunai',
      );

  int get danaExpense => _expenseBySource(
        periodExpenses,
        'DANA',
      );

  int get totalExpense => cashExpense + danaExpense;

  // TOTAL SALDO BERSIH PER PERIODE

  int get cashNetBalance =>
      cashIncome -
      cashExpense +
      _transferIn(periodTransfers, 'Tunai') -
      _transferOut(periodTransfers, 'Tunai');

  int get danaNetBalance =>
      danaIncome -
      danaExpense +
      _transferIn(periodTransfers, 'DANA') -
      _transferOut(periodTransfers, 'DANA');

  // Transfer hanya memindahkan uang antar-sumber, tidak mengubah total.
  int get netBalance => totalIncome - totalExpense;

  // SALDO BERJALAN UNTUK VALIDASI TRANSFER

  int get _cashInitialBalance {
    final item = initialBalances.where(
      (item) => item['sumber_saldo'] == 'Tunai',
    );

    if (item.isEmpty) return 0;

    return _amount(item.first['nominal']);
  }

  int get _danaInitialBalance {
    final item = initialBalances.where(
      (item) => item['sumber_saldo'] == 'DANA',
    );

    if (item.isEmpty) return 0;

    return _amount(item.first['nominal']);
  }

  int get cashBalance {
    final allIncome = _incomeBySource(
      transactions.where((item) {
        return item['status_pembayaran'] == 'Lunas' &&
            item['status'] != 'Dibatalkan';
      }).toList(),
      'Tunai',
    );

    return _cashInitialBalance +
        allIncome -
        _expenseBySource(expenses, 'Tunai') +
        _transferIn(transfers, 'Tunai') -
        _transferOut(transfers, 'Tunai');
  }

  int get danaBalance {
    final allIncome = _incomeBySource(
      transactions.where((item) {
        return item['status_pembayaran'] == 'Lunas' &&
            item['status'] != 'Dibatalkan';
      }).toList(),
      'DANA',
    );

    return _danaInitialBalance +
        allIncome -
        _expenseBySource(expenses, 'DANA') +
        _transferIn(transfers, 'DANA') -
        _transferOut(transfers, 'DANA');
  }

  int get currentTotalBalance => cashBalance + danaBalance;

  @override
  void initState() {
    super.initState();
    loadFinancialData();
  }

  Future<void> loadFinancialData() async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final results = await Future.wait([
        supabase
            .from('transaksi')
            .select(
              'id, total_harga, metode_pembayaran, '
              'status_pembayaran, status, waktu_mulai',
            )
            .order('waktu_mulai', ascending: false),
        supabase
            .from('pengeluaran')
            .select(
              'id, keterangan, nominal, sumber_saldo, created_at',
            )
            .order('created_at', ascending: false),
        supabase
            .from('transfer_saldo')
            .select(
              'id, sumber_saldo, tujuan_saldo, nominal, '
              'keterangan, created_at',
            )
            .order('created_at', ascending: false),
        supabase.from('saldo_awal').select('id, sumber_saldo, nominal'),
      ]);

      if (!mounted) return;

      transactions = List<Map<String, dynamic>>.from(
        results[0] as List,
      );

      expenses = List<Map<String, dynamic>>.from(
        results[1] as List,
      );

      transfers = List<Map<String, dynamic>>.from(
        results[2] as List,
      );

      initialBalances = List<Map<String, dynamic>>.from(
        results[3] as List,
      );

      setState(() {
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

  String _twoDigits(int value) {
    return value.toString().padLeft(2, '0');
  }

  String _dateLabel(DateTime date) {
    if (selectedPeriod == 'Semua') return 'Semua Tanggal';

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

    switch (selectedPeriod) {
      case 'Minggu':
        final lastDay = periodEnd.subtract(
          const Duration(days: 1),
        );

        return '${periodStart.day} ${months[periodStart.month - 1]}'
            ' - ${lastDay.day} ${months[lastDay.month - 1]}'
            ' ${lastDay.year}';

      case 'Bulan':
        return '${months[date.month - 1]} ${date.year}';

      case 'Tahun':
        return date.year.toString();

      default:
        return '${date.day} ${months[date.month - 1]} ${date.year}';
    }
  }

  String _dateTimeLabel(dynamic value) {
    if (value == null) return '-';

    final date = DateTime.tryParse(value.toString())?.toLocal();

    if (date == null) return '-';

    return '${_twoDigits(date.day)}/'
        '${_twoDigits(date.month)}/'
        '${date.year} · '
        '${_twoDigits(date.hour)}:'
        '${_twoDigits(date.minute)}';
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _selectDate() async {
    DateTime temporaryDate = selectedDate;

    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.muted.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Pilih Tanggal Laporan',
                        style: TextStyle(
                          color: AppColors.text,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    CalendarDatePicker(
                      initialDate: temporaryDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                      onDateChanged: (date) {
                        setSheetState(() => temporaryDate = date);
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(sheetContext),
                            child: const Text('Batal'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () => Navigator.pop(
                              sheetContext,
                              temporaryDate,
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('Terapkan'),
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

    if (picked == null || !mounted) return;

    setState(() {
      selectedDate = picked;
      if (selectedPeriod == 'Semua') selectedPeriod = 'Hari';
    });
  }

  Future<void> showExpenseForm() async {
    final descriptionController = TextEditingController();
    final amountController = TextEditingController();

    String source = 'Tunai';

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
                    _sheetHandle(),
                    const SizedBox(height: 22),
                    const Text(
                      'Tambah Pengeluaran',
                      style: TextStyle(
                        color: AppColors.text,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 7),
                    const Text(
                      'Catat biaya operasional dari saldo rental.',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _fieldLabel('Sumber Saldo'),
                    const SizedBox(height: 9),
                    _choiceRow(
                      value: source,
                      options: const ['Tunai', 'DANA'],
                      onChanged: (value) {
                        setSheetState(() => source = value);
                      },
                    ),
                    const SizedBox(height: 20),
                    _fieldLabel('Keterangan'),
                    const SizedBox(height: 9),
                    TextField(
                      controller: descriptionController,
                      style: const TextStyle(color: AppColors.text),
                      decoration: _decoration(
                        'Contoh: Beli kabel HDMI',
                      ),
                    ),
                    const SizedBox(height: 20),
                    _fieldLabel('Nominal Pengeluaran'),
                    const SizedBox(height: 9),
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: AppColors.text),
                      decoration: _decoration('Contoh: 15000'),
                    ),
                    const SizedBox(height: 24),
                    _primaryButton(
                      label: isSaving ? 'Menyimpan...' : 'Simpan Pengeluaran',
                      onPressed: isSaving
                          ? () {}
                          : () async {
                              final amount = int.tryParse(
                                amountController.text
                                    .replaceAll('.', '')
                                    .trim(),
                              );

                              final description =
                                  descriptionController.text.trim();

                              if (description.isEmpty ||
                                  amount == null ||
                                  amount <= 0) {
                                _showMessage(
                                  'Lengkapi keterangan dan nominal yang valid.',
                                );
                                return;
                              }

                              final user = supabase.auth.currentUser;

                              if (user == null) {
                                _showMessage(
                                  'Sesi Admin tidak ditemukan.',
                                );
                                return;
                              }

                              setState(() => isSaving = true);

                              try {
                                await supabase.rpc(
                                  'proses_pengeluaran',
                                  params: {
                                    'p_keterangan': description,
                                    'p_nominal': amount,
                                    'p_sumber_saldo': source,
                                  },
                                );

                                if (!mounted || !sheetContext.mounted) return;

                                Navigator.pop(sheetContext);

                                await loadFinancialData();

                                if (!mounted) return;

                                _showMessage(
                                  'Pengeluaran berhasil disimpan.',
                                );
                              } catch (error) {
                                if (!mounted) return;

                                _showMessage(
                                  'Gagal menyimpan pengeluaran: $error',
                                );
                              } finally {
                                if (mounted) {
                                  setState(() => isSaving = false);
                                }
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

    descriptionController.dispose();
    amountController.dispose();
  }

  Future<void> showTransferForm() async {
    String fromSource = 'DANA';
    String toSource = 'Tunai';

    final descriptionController = TextEditingController(
      text: 'Persediaan uang kembalian',
    );

    final amountController = TextEditingController();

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
            final fromBalance =
                fromSource == 'Tunai' ? cashBalance : danaBalance;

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
                    _sheetHandle(),
                    const SizedBox(height: 22),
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
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _fieldLabel('Dari Sumber Saldo'),
                    const SizedBox(height: 9),
                    _choiceRow(
                      value: fromSource,
                      options: const ['Tunai', 'DANA'],
                      onChanged: (value) {
                        setSheetState(() {
                          fromSource = value;
                          toSource = value == 'Tunai' ? 'DANA' : 'Tunai';
                        });
                      },
                    ),
                    const SizedBox(height: 18),
                    _fieldLabel('Ke Tujuan'),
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
                    _fieldLabel('Keterangan'),
                    const SizedBox(height: 9),
                    TextField(
                      controller: descriptionController,
                      style: const TextStyle(color: AppColors.text),
                      decoration: _decoration('Keterangan transfer'),
                    ),
                    const SizedBox(height: 18),
                    _fieldLabel('Nominal Transfer'),
                    const SizedBox(height: 9),
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: AppColors.text),
                      decoration: _decoration('Contoh: 20000'),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Saldo sumber saat ini: ${rupiah(fromBalance)}',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _primaryButton(
                      label: isSaving ? 'Memproses...' : 'Konfirmasi Transfer',
                      onPressed: isSaving
                          ? () {}
                          : () async {
                              final amount = int.tryParse(
                                amountController.text
                                    .replaceAll('.', '')
                                    .trim(),
                              );

                              if (amount == null || amount <= 0) {
                                _showMessage(
                                  'Masukkan nominal transfer yang valid.',
                                );
                                return;
                              }

                              if (amount > fromBalance) {
                                _showMessage(
                                  'Saldo sumber tidak mencukupi.',
                                );
                                return;
                              }

                              final user = supabase.auth.currentUser;

                              if (user == null) {
                                _showMessage(
                                  'Sesi Admin tidak ditemukan.',
                                );
                                return;
                              }

                              setState(() => isSaving = true);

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

                                await loadFinancialData();

                                if (!mounted) return;

                                showTransferConfirmation(
                                  fromSource,
                                  toSource,
                                  amount,
                                );
                              } catch (error) {
                                if (!mounted) return;

                                _showMessage(
                                  'Gagal menyimpan transfer: $error',
                                );
                              } finally {
                                if (mounted) {
                                  setState(() => isSaving = false);
                                }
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

    descriptionController.dispose();
    amountController.dispose();
  }

  void showTransferConfirmation(
    String from,
    String to,
    int amount,
  ) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Text(
            'Transfer Berhasil',
            style: TextStyle(
              color: AppColors.text,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text(
            '${rupiah(amount)} berhasil dipindahkan dari $from ke $to.',
            style: const TextStyle(
              color: AppColors.muted,
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text(
                'Tutup',
                style: TextStyle(color: AppColors.cyan),
              ),
            ),
          ],
        );
      },
    );
  }

  void showTransferHistory() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(24),
        ),
      ),
      builder: (context) {
        final items = periodTransfers;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: SizedBox(
              height: MediaQuery.of(context).size.height * 0.65,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sheetHandle(),
                  const SizedBox(height: 22),
                  const Text(
                    'Riwayat Transfer Saldo',
                    style: TextStyle(
                      color: AppColors.text,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _dateLabel(selectedDate),
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Expanded(
                    child: items.isEmpty
                        ? const Center(
                            child: Text(
                              'Belum ada transfer pada periode ini.',
                              style: TextStyle(
                                color: AppColors.muted,
                              ),
                            ),
                          )
                        : ListView.separated(
                            itemCount: items.length,
                            separatorBuilder: (_, __) => const Divider(
                              color: AppColors.border,
                              height: 20,
                            ),
                            itemBuilder: (context, index) {
                              final item = items[index];

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _dateTimeLabel(item['created_at']),
                                    style: const TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                  const SizedBox(height: 7),
                                  Text(
                                    item['keterangan']?.toString().isNotEmpty ==
                                            true
                                        ? item['keterangan'].toString()
                                        : 'Transfer saldo',
                                    style: const TextStyle(
                                      color: AppColors.text,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 7),
                                  Text(
                                    '${item['sumber_saldo']}  →  '
                                    '${item['tujuan_saldo']}',
                                    style: const TextStyle(
                                      color: AppColors.cyan,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    rupiah(_amount(item['nominal'])),
                                    style: const TextStyle(
                                      color: AppColors.text,
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void showReportPreview() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: AppColors.surface,
          insetPadding: const EdgeInsets.all(18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Laporan Keuangan',
                          style: TextStyle(
                            color: AppColors.text,
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Periode: ${_dateLabel(selectedDate)}',
                    style: const TextStyle(
                      color: AppColors.cyan,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Divider(
                    color: AppColors.border,
                    height: 30,
                  ),
                  _reportRow('Total pemasukan', rupiah(totalIncome)),
                  _reportRow('Total pengeluaran', rupiah(totalExpense)),
                  _reportRow(
                    'Total saldo bersih',
                    rupiah(netBalance),
                    highlight: true,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Rincian Pembayaran',
                    style: TextStyle(
                      color: AppColors.text,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _reportRow('Pemasukan Tunai', rupiah(cashIncome)),
                  _reportRow('Pemasukan DANA', rupiah(danaIncome)),
                  _reportRow('Pengeluaran Tunai', rupiah(cashExpense)),
                  _reportRow('Pengeluaran DANA', rupiah(danaExpense)),
                  const Divider(
                    color: AppColors.border,
                    height: 25,
                  ),
                  const Text(
                    'Saldo Bersih Periode',
                    style: TextStyle(
                      color: AppColors.text,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _reportRow('Saldo Bersih Tunai', rupiah(cashNetBalance)),
                  _reportRow('Saldo Bersih DANA', rupiah(danaNetBalance)),
                  _reportRow(
                    'Total saldo bersih',
                    rupiah(netBalance),
                    highlight: true,
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Ini merupakan pratinjau laporan dari data Supabase. '
                    'Fitur ekspor dan cetak PDF belum diaktifkan.',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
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

  static Widget _fieldLabel(String label) {
    return Text(
      label,
      style: const TextStyle(
        color: AppColors.text,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  static InputDecoration _decoration(String hint) {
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
        borderSide: const BorderSide(color: AppColors.border),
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

  static Widget _choiceRow({
    required String value,
    required List<String> options,
    required ValueChanged<String> onChanged,
  }) {
    return Row(
      children: options.map((option) {
        final selected = value == option;

        return Expanded(
          child: GestureDetector(
            onTap: () => onChanged(option),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              margin: EdgeInsets.only(
                right: option == options.first ? 8 : 0,
                left: option == options.last ? 8 : 0,
              ),
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.primary.withValues(alpha: 0.14)
                    : AppColors.surfaceLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: selected ? AppColors.primary : AppColors.border,
                ),
              ),
              child: Center(
                child: Text(
                  option,
                  style: TextStyle(
                    color: selected ? AppColors.cyan : AppColors.muted,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  static Widget _primaryButton({
    required String label,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 51,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _summaryCard({
    required String title,
    required int total,
    required String firstLabel,
    required int firstAmount,
    required String secondLabel,
    required int secondAmount,
    required Color accent,
    required IconData icon,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: accent.withValues(alpha: 0.8),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: accent, size: 19),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Icon(
                Icons.north_east_rounded,
                color: accent,
                size: 15,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            rupiah(total),
            style: TextStyle(
              color: accent,
              fontSize: 25,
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
                child: _miniAmount(firstLabel, firstAmount),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _miniAmount(secondLabel, secondAmount),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniAmount(String label, int amount) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 9,
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          rupiah(amount),
          style: const TextStyle(
            color: AppColors.text,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _periodSelector() {
    const periods = ['Semua', 'Hari', 'Minggu', 'Bulan', 'Tahun'];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: periods.map((period) {
          final selected = selectedPeriod == period;

          return Expanded(
            child: GestureDetector(
              onTap: () {
                setState(() {
                  selectedPeriod = period;
                  if (period != 'Semua') selectedDate = DateTime.now();
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 2),
                decoration: BoxDecoration(
                  color: selected ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      period,
                      style: TextStyle(
                        color: selected ? Colors.white : AppColors.muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _reportRow(
    String label,
    String value, {
    bool highlight = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: highlight ? AppColors.text : AppColors.muted,
                fontSize: 12,
                fontWeight: highlight ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: highlight ? AppColors.cyan : AppColors.text,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    bool outlined = false,
  }) {
    return Expanded(
      child: SizedBox(
        height: 48,
        child: outlined
            ? OutlinedButton.icon(
                onPressed: onPressed,
                icon: Icon(icon, size: 17),
                label: Text(
                  label,
                  style: const TextStyle(fontSize: 11),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.cyan,
                  side: const BorderSide(
                    color: AppColors.border,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              )
            : ElevatedButton.icon(
                onPressed: onPressed,
                icon: Icon(icon, size: 17),
                label: Text(
                  label,
                  style: const TextStyle(fontSize: 11),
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
      ),
    );
  }

  Widget _buildContent() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        _periodSelector(),
        const SizedBox(height: 17),

        // PILIH TANGGAL LAPORAN

        GestureDetector(
          onTap: _selectDate,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 13,
            ),
            decoration: BoxDecoration(
              color: AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_month_outlined,
                  color: AppColors.cyan,
                  size: 19,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _dateLabel(selectedDate),
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: AppColors.muted,
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 18),

        // KARTU 1: TOTAL PEMASUKAN

        _summaryCard(
          title: 'Total Pemasukan',
          total: totalIncome,
          firstLabel:
              'Tunai · ${periodTransactions.where((e) => e['metode_pembayaran'] == 'Tunai').length} transaksi',
          firstAmount: cashIncome,
          secondLabel:
              'DANA · ${periodTransactions.where((e) => e['metode_pembayaran'] == 'DANA').length} transaksi',
          secondAmount: danaIncome,
          accent: AppColors.income,
          icon: Icons.trending_up_rounded,
        ),

        const SizedBox(height: 13),

        // KARTU 2: TOTAL PENGELUARAN

        _summaryCard(
          title: 'Total Pengeluaran',
          total: totalExpense,
          firstLabel:
              'Tunai · ${periodExpenses.where((e) => e['sumber_saldo'] == 'Tunai').length} catatan',
          firstAmount: cashExpense,
          secondLabel:
              'DANA · ${periodExpenses.where((e) => e['sumber_saldo'] == 'DANA').length} catatan',
          secondAmount: danaExpense,
          accent: AppColors.expense,
          icon: Icons.trending_down_rounded,
        ),

        const SizedBox(height: 13),

        // KARTU 3: TOTAL SALDO BERSIH

        _summaryCard(
          title: 'Total Saldo Bersih',
          total: netBalance,
          firstLabel: 'Tunai',
          firstAmount: cashNetBalance,
          secondLabel: 'DANA',
          secondAmount: danaNetBalance,
          accent: AppColors.balance,
          icon: Icons.account_balance_wallet_outlined,
        ),

        const SizedBox(height: 20),

        // TOMBOL TRANSFER DAN PENGELUARAN

        Row(
          children: [
            _actionButton(
              icon: Icons.swap_horiz_rounded,
              label: 'Transfer Saldo',
              onPressed: showTransferForm,
            ),
            const SizedBox(width: 10),
            _actionButton(
              icon: Icons.add_rounded,
              label: 'Pengeluaran',
              onPressed: showExpenseForm,
              outlined: true,
            ),
          ],
        ),

        const SizedBox(height: 11),

        // TOMBOL CETAK / PRATINJAU LAPORAN

        SizedBox(
          width: double.infinity,
          height: 48,
          child: OutlinedButton.icon(
            onPressed: showReportPreview,
            icon: const Icon(
              Icons.print_outlined,
              size: 18,
            ),
            label: const Text(
              'Cetak laporan',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.text,
              side: const BorderSide(color: AppColors.border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),

        const SizedBox(height: 11),

        // RIWAYAT TRANSFER SALDO

        SizedBox(
          width: double.infinity,
          height: 48,
          child: TextButton.icon(
            onPressed: () => widget.onOpenHistory?.call('Transfer'),
            icon: const Icon(
              Icons.history_rounded,
              size: 18,
            ),
            label: const Text(
              'Riwayat transfer saldo',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.cyan,
            ),
          ),
        ),
      ],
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
                        'ADMIN',
                        style: TextStyle(
                          color: AppColors.cyan,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                        ),
                      ),
                      SizedBox(height: 7),
                      Text(
                        'Keuangan rental',
                        style: TextStyle(
                          color: AppColors.text,
                          fontSize: 23,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 5),
                      Text(
                        'Pantau arus uang, jaga saldo tetap terkendali.',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: loadFinancialData,
                  icon: const Icon(
                    Icons.refresh_rounded,
                    color: AppColors.text,
                  ),
                  tooltip: 'Muat ulang data',
                ),
              ],
            ),
          ),
          Expanded(
            child: isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: AppColors.primary,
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
                                Icons.cloud_off_rounded,
                                color: AppColors.muted,
                                size: 42,
                              ),
                              const SizedBox(height: 14),
                              const Text(
                                'Gagal memuat data keuangan',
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
                              ElevatedButton.icon(
                                onPressed: loadFinancialData,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Coba Lagi'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: loadFinancialData,
                        color: AppColors.primary,
                        child: _buildContent(),
                      ),
          ),
        ],
      ),
    );
  }
}
