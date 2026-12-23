import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/app_colors.dart';
import 'cetak_laporan_screen.dart';
import '../../theme/page_style.dart';
import '../../widgets/balance_info.dart';
import '../../widgets/ios_widgets.dart';
import '../../widgets/page_header.dart';
import '../../widgets/period_filter.dart';
import '../../widgets/top_alert.dart';
import '../../widgets/rupiah_input_formatter.dart';

class KeuanganScreen extends StatefulWidget {
  final bool isActive;
  final ValueChanged<String>? onOpenHistory;
  final ValueChanged<LaporanData>? onOpenReport;

  const KeuanganScreen({
    super.key,
    this.isActive = false,
    this.onOpenHistory,
    this.onOpenReport,
  });

  @override
  State<KeuanganScreen> createState() => _KeuanganScreenState();
}

class _KeuanganScreenState extends State<KeuanganScreen> {
  final SupabaseClient supabase = Supabase.instance.client;

  String selectedPeriod = 'Hari';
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
    if (value == null) return false;

    // 'Semua' = seluruh data tanpa batas tanggal.
    if (selectedPeriod == PeriodRange.all) return true;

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

  // Mengambil nominal pemasukan dari rincian pembayaran.
  // Transaksi lama tanpa detail_pembayaran tetap memakai metode_pembayaran lama.
  int _paymentAmountForSource(Map<String, dynamic> item, String source) {
    final details = item['payment_details'];
    if (details is List && details.isNotEmpty) {
      return details.whereType<Map>().where((detail) {
        return detail['metode_pembayaran']?.toString() == source;
      }).fold<int>(0, (total, detail) => total + _amount(detail['nominal']));
    }

    final method = item['metode_pembayaran']?.toString();
    final matches = method == source || (source == 'QRIS' && method == 'DANA');
    return matches ? _amount(item['total_harga']) : 0;
  }

  int _incomeBySource(
    List<Map<String, dynamic>> items,
    String source,
  ) {
    return items.fold<int>(
      0,
      (total, item) => total + _paymentAmountForSource(item, source),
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
        'QRIS',
      );

  int get totalIncome => cashIncome + danaIncome;

  // TOTAL PENGELUARAN PER PERIODE

  int get cashExpense => _expenseBySource(
        periodExpenses,
        'Tunai',
      );

  int get danaExpense => _expenseBySource(
        periodExpenses,
        'QRIS',
      );

  int get totalExpense => cashExpense + danaExpense;

  // TOTAL TRANSFER PER PERIODE (jumlah perpindahan antar-saldo).
  int get totalTransfer => periodTransfers.fold<int>(
        0,
        (total, item) => total + _amount(item['nominal']),
      );

  int get transferTunaiKeQris => periodTransfers
      .where((item) =>
          item['sumber_saldo'] == 'Tunai' && item['tujuan_saldo'] == 'QRIS')
      .fold<int>(0, (total, item) => total + _amount(item['nominal']));

  int get transferQrisKeTunai => periodTransfers
      .where((item) =>
          item['sumber_saldo'] == 'QRIS' && item['tujuan_saldo'] == 'Tunai')
      .fold<int>(0, (total, item) => total + _amount(item['nominal']));

  // TOTAL SALDO BERSIH PER PERIODE

  int get cashNetBalance =>
      cashIncome -
      cashExpense +
      _transferIn(periodTransfers, 'Tunai') -
      _transferOut(periodTransfers, 'Tunai');

  int get danaNetBalance =>
      danaIncome -
      danaExpense +
      _transferIn(periodTransfers, 'QRIS') -
      _transferOut(periodTransfers, 'QRIS');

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
      (item) => item['sumber_saldo'] == 'QRIS',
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
      'QRIS',
    );

    return _danaInitialBalance +
        allIncome -
        _expenseBySource(expenses, 'QRIS') +
        _transferIn(transfers, 'QRIS') -
        _transferOut(transfers, 'QRIS');
  }

  int get currentTotalBalance => cashBalance + danaBalance;

  @override
  void initState() {
    super.initState();
    loadFinancialData();
  }

  @override
  void didUpdateWidget(covariant KeuanganScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) loadFinancialData();
      });
    }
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

      final transactionRows = List<Map<String, dynamic>>.from(
        results[0] as List,
      );
      final transactionIds = transactionRows
          .map((item) => _amount(item['id']))
          .where((id) => id > 0)
          .toList();
      final paymentRows = transactionIds.isEmpty
          ? <dynamic>[]
          : await supabase
              .from('detail_pembayaran')
              .select('transaksi_id, metode_pembayaran, nominal')
              .inFilter('transaksi_id', transactionIds);
      final groupedPayments = <int, List<Map<String, dynamic>>>{};
      for (final value in paymentRows) {
        final detail = Map<String, dynamic>.from(value as Map);
        final id = _amount(detail['transaksi_id']);
        groupedPayments.putIfAbsent(id, () => []).add(detail);
      }
      transactions = transactionRows.map((item) {
        final row = Map<String, dynamic>.from(item);
        row['payment_details'] =
            groupedPayments[_amount(item['id'])] ?? <Map<String, dynamic>>[];
        return row;
      }).toList();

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

      if (mounted) TopAlert.error(context, 'Gagal memuat data keuangan.');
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

  String _dateLabel(DateTime date) {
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
      case 'Semua':
        return 'Semua waktu';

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

  void _showMessage(String message) {
    if (!mounted) return;

    TopAlert.auto(context, message);
  }

  Future<void> showExpenseForm() async {
    final descriptionController = TextEditingController();
    final amountController = TextEditingController();

    String source = 'Tunai';

    // Tanggal otomatis terisi hari ini, bisa diganti jika perlu.
    DateTime entryDate = DateTime.now();

    await showModalBottomSheet(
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
                    _fieldLabel('Tanggal'),
                    const SizedBox(height: 9),
                    ScheduleDateField(
                      date: entryDate,
                      enabled: !isSaving,
                      onChanged: (value) {
                        setSheetState(() => entryDate = value);
                      },
                    ),
                    const SizedBox(height: 20),
                    _fieldLabel('Sumber Saldo'),
                    const SizedBox(height: 9),
                    BalanceInfoRow(
                      cash: cashBalance,
                      qris: danaBalance,
                      selected: source,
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
                      inputFormatters: const [RupiahInputFormatter()],
                      style: const TextStyle(color: AppColors.text),
                      decoration: _decoration(
                        'Contoh: 15.000',
                        withRupiahPrefix: true,
                      ),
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

                              final availableBalance =
                                  source == 'Tunai' ? cashBalance : danaBalance;
                              if (availableBalance < 0 || amount > availableBalance) {
                                _showMessage(
                                  'Saldo $source tidak mencukupi. '
                                  'Saldo tersedia: ${rupiah(availableBalance)}.',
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
                                  'proses_pengeluaran_v2',
                                  params: {
                                    'p_keterangan': description,
                                    'p_nominal': amount,
                                    'p_sumber_saldo': source,
                                    'p_created_at': DateStamp.iso(entryDate),
                                  },
                                );

                                if (!mounted || !sheetContext.mounted) return;

                                Navigator.pop(sheetContext);
                                await loadFinancialData();

                                if (!mounted) return;
                                _showMessage('Pengeluaran berhasil disimpan.');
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
    String fromSource = 'QRIS';
    String toSource = 'Tunai';

    final descriptionController = TextEditingController();

    final amountController = TextEditingController();

    // Tanggal otomatis terisi hari ini, bisa diganti jika perlu.
    DateTime entryDate = DateTime.now();

    await showModalBottomSheet(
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
                    _fieldLabel('Tanggal'),
                    const SizedBox(height: 9),
                    ScheduleDateField(
                      date: entryDate,
                      enabled: !isSaving,
                      onChanged: (value) {
                        setSheetState(() => entryDate = value);
                      },
                    ),
                    const SizedBox(height: 18),
                    _fieldLabel('Dari Sumber Saldo'),
                    const SizedBox(height: 9),
                    BalanceInfoRow(
                      cash: cashBalance,
                      qris: danaBalance,
                      selected: fromSource,
                      onChanged: (value) {
                        setSheetState(() {
                          fromSource = value;
                          toSource = value == 'Tunai' ? 'QRIS' : 'Tunai';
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
                    _fieldLabel('Keterangan'),
                    const SizedBox(height: 9),
                    TextField(
                      controller: descriptionController,
                      style: const TextStyle(color: AppColors.text),
                      decoration: _decoration('Contoh: Persediaan uang kembalian'),
                    ),
                    const SizedBox(height: 18),
                    _fieldLabel('Nominal Transfer'),
                    const SizedBox(height: 9),
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      inputFormatters: const [RupiahInputFormatter()],
                      style: const TextStyle(color: AppColors.text),
                      decoration: _decoration(
                        'Contoh: 20.000',
                        withRupiahPrefix: true,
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
                                  'proses_transfer_saldo_v2',
                                  params: {
                                    'p_sumber_saldo': fromSource,
                                    'p_nominal': amount,
                                    'p_keterangan': descriptionController.text.trim().isEmpty
                                        ? 'Transfer saldo'
                                        : descriptionController.text.trim(),
                                    'p_created_at': DateStamp.iso(entryDate),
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
        return IosAlertDialog(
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

  void showReportPreview() {
    final now = DateTime.now();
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
    final printedAt = '${now.day} ${months[now.month - 1]} ${now.year}, '
        '${now.hour.toString().padLeft(2, '0')}.${now.minute.toString().padLeft(2, '0')}';
    final totalTransfer = periodTransfers.fold<int>(
      0,
      (total, item) => total + _amount(item['nominal']),
    );
    final data = LaporanData(
      periode: selectedPeriod == PeriodRange.all
          ? 'Semua waktu'
          : '${_dateLabel(selectedDate)} · $selectedPeriod',
      tanggalCetak: printedAt,
      adminEmail: supabase.auth.currentUser?.email ?? 'Admin',
      totalPemasukan: totalIncome,
      totalPengeluaran: totalExpense,
      saldoBersih: netBalance,
      pemasukanTunai: cashIncome,
      pengeluaranTunai: cashExpense,
      saldoTunai: cashNetBalance,
      pemasukanQRIS: danaIncome,
      pengeluaranQRIS: danaExpense,
      saldoQRIS: danaNetBalance,
      jumlahTransaksi: periodTransactions.length,
      jumlahPengeluaran: periodExpenses.length,
      jumlahTransfer: periodTransfers.length,
      saldoAwal: _cashInitialBalance + _danaInitialBalance,
      totalTransfer: totalTransfer,
    );
    if (widget.onOpenReport != null) {
      widget.onOpenReport!(data);
    } else {
      _showMessage('Halaman Cetak Laporan belum terhubung.');
    }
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

  static InputDecoration _decoration(
    String hint, {
    bool withRupiahPrefix = false,
  }) {
    return InputDecoration(
      prefixText: withRupiahPrefix ? 'Rp ' : null,
      prefixStyle: const TextStyle(
        color: AppColors.text,
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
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
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(
          color: AppColors.primary,
          width: 1.4,
        ),
      ),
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
            borderRadius: BorderRadius.circular(18),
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
    Color? backgroundColor,
    required IconData icon,
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(
            color: backgroundColor ?? AppColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: accent.withValues(alpha: 0.65),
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
                  if (onTap != null)
                    Icon(
                      CupertinoIcons.arrow_up_right,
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
        ),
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
                    borderRadius: BorderRadius.circular(18),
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
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildContent() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        PageStyle.horizontalPadding,
        0,
        PageStyle.horizontalPadding,
        110,
      ),
      children: [
        // FILTER PERIODE (SEMUA / HARI / MINGGU / BULAN / TAHUN)
        PeriodFilterBar(
          period: selectedPeriod,
          date: selectedDate,
          onPeriodChanged: (value) {
            setState(() => selectedPeriod = value);
          },
          onDateChanged: (value) {
            setState(() => selectedDate = value);
          },
        ),

        const SizedBox(height: 18),

        // KARTU 1: TOTAL PEMASUKAN

        _summaryCard(
          title: 'Total Pemasukan',
          total: totalIncome,
          firstLabel:
              'Tunai · ${periodTransactions.where((e) => _paymentAmountForSource(e, 'Tunai') > 0).length} transaksi',
          firstAmount: cashIncome,
          secondLabel:
              'QRIS · ${periodTransactions.where((e) => _paymentAmountForSource(e, 'QRIS') > 0).length} transaksi',
          secondAmount: danaIncome,
          accent: const Color(0xFF22C55E),
          backgroundColor: const Color(0xFF22C55E).withValues(alpha: 0.09),
          icon: CupertinoIcons.arrow_up_right,
          onTap: () => widget.onOpenHistory?.call('Pelanggan'),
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
              'QRIS · ${periodExpenses.where((e) => e['sumber_saldo'] == 'QRIS').length} catatan',
          secondAmount: danaExpense,
          accent: const Color(0xFFEF5350),
          backgroundColor: const Color(0xFFEF5350).withValues(alpha: 0.09),
          icon: CupertinoIcons.arrow_down_right,
          onTap: () => widget.onOpenHistory?.call('Pengeluaran'),
        ),

        const SizedBox(height: 13),

        // KARTU 3: TOTAL TRANSFER

        _summaryCard(
          title: 'Total Transfer',
          total: totalTransfer,
          firstLabel:
              'Tunai → QRIS · ${periodTransfers.where((e) => e['sumber_saldo'] == 'Tunai' && e['tujuan_saldo'] == 'QRIS').length} transfer',
          firstAmount: transferTunaiKeQris,
          secondLabel:
              'QRIS → Tunai · ${periodTransfers.where((e) => e['sumber_saldo'] == 'QRIS' && e['tujuan_saldo'] == 'Tunai').length} transfer',
          secondAmount: transferQrisKeTunai,
          accent: const Color(0xFF06B6D4),
          backgroundColor: const Color(0xFF06B6D4).withValues(alpha: 0.09),
          icon: CupertinoIcons.arrow_swap,
          onTap: () => widget.onOpenHistory?.call('Transfer'),
        ),

        const SizedBox(height: 13),

        // KARTU 4: TOTAL SALDO BERSIH

        _summaryCard(
          title: 'Total Saldo Bersih',
          total: currentTotalBalance,
          firstLabel: 'Tunai',
          firstAmount: cashBalance,
          secondLabel: 'QRIS',
          secondAmount: danaBalance,
          accent: const Color(0xFF3B82F6),
          backgroundColor: const Color(0xFF1D4ED8).withValues(alpha: 0.18),
          icon: CupertinoIcons.creditcard,
        ),

        const SizedBox(height: 20),

        // TOMBOL TRANSFER DAN PENGELUARAN

        Row(
          children: [
            _actionButton(
              icon: CupertinoIcons.arrow_swap,
              label: 'Transfer Saldo',
              onPressed: showTransferForm,
            ),
            const SizedBox(width: 10),
            _actionButton(
              icon: CupertinoIcons.add,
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
              CupertinoIcons.printer,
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
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
        ),

        const SizedBox(height: 11),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        children: [
          const PageHeader(
            title: 'Keuangan Rental',
            subtitle: 'Pantau arus uang, jaga saldo tetap terkendali.',
          ),
          Expanded(
            child: isLoading
                ? const Center(
                    child: CircularProgressIndicator.adaptive(
valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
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
                                icon: const Icon(CupertinoIcons.refresh),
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
