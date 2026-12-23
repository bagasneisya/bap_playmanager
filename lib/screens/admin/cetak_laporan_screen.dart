import 'dart:io';

import 'package:excel/excel.dart' hide Border;
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../theme/app_colors.dart';
import '../../widgets/ios_widgets.dart';
import '../../widgets/top_alert.dart';

class LaporanData {
  final String periode;
  final String tanggalCetak;
  final String adminEmail;
  final int totalPemasukan;
  final int totalPengeluaran;
  final int saldoBersih;
  final int pemasukanTunai;
  final int pengeluaranTunai;
  final int saldoTunai;
  final int pemasukanQRIS;
  final int pengeluaranQRIS;
  final int saldoQRIS;
  final int jumlahTransaksi;
  final int jumlahPengeluaran;
  final int jumlahTransfer;
  final int saldoAwal;
  final int totalTransfer;

  const LaporanData({
    required this.periode,
    required this.tanggalCetak,
    required this.adminEmail,
    required this.totalPemasukan,
    required this.totalPengeluaran,
    required this.saldoBersih,
    required this.pemasukanTunai,
    required this.pengeluaranTunai,
    required this.saldoTunai,
    required this.pemasukanQRIS,
    required this.pengeluaranQRIS,
    required this.saldoQRIS,
    required this.jumlahTransaksi,
    required this.jumlahPengeluaran,
    required this.jumlahTransfer,
    required this.saldoAwal,
    required this.totalTransfer,
  });
}

class CetakLaporanScreen extends StatefulWidget {
  final LaporanData data;
  final VoidCallback onBack;

  const CetakLaporanScreen({
    super.key,
    required this.data,
    required this.onBack,
  });

  @override
  State<CetakLaporanScreen> createState() => _CetakLaporanScreenState();
}

class _CetakLaporanScreenState extends State<CetakLaporanScreen> {
  static const String _logoPath = 'assets/img/logo2.png';
  static const String _logoFallbackPath = 'assets/img/logo2.png';

  // Warna laporan.
  static const String _blue = '#087DFF';
  static const String _ink = '#14243B';
  static const String _muted = '#6B7A90';
  static const String _line = '#D5DFEB';
  static const String _soft = '#F1F6FD';

  bool isPdf = true;
  bool isWorking = false;

  // =========================================================
  // FORMAT ANGKA
  // =========================================================

  String _num(int n) {
    final s = n.abs().toString();
    final b = StringBuffer();

    for (var i = 0; i < s.length; i++) {
      b.write(s[i]);
      final left = s.length - i - 1;
      if (left > 0 && left % 3 == 0) b.write('.');
    }

    return '${n < 0 ? '-' : ''}$b';
  }

  String rupiah(int value) => '${value < 0 ? '-' : ''}Rp${_num(value.abs())}';

  // =========================================================
  // PDF
  // =========================================================

  Future<pw.MemoryImage?> _loadLogo() async {
    for (final path in [_logoPath, _logoFallbackPath]) {
      try {
        final data = await rootBundle.load(path);

        return pw.MemoryImage(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      } catch (_) {
        // Coba logo cadangan.
      }
    }

    return null;
  }

  pw.Widget _pdfStat(String label, String value, String colorHex) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: pw.BoxDecoration(
          color: PdfColor.fromHex(_soft),
          borderRadius: pw.BorderRadius.circular(8),
          border: pw.Border.all(color: PdfColor.fromHex(_line), width: 0.8),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              label,
              style: pw.TextStyle(
                fontSize: 8.5,
                color: PdfColor.fromHex(_muted),
              ),
            ),
            pw.SizedBox(height: 5),
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 11,
                fontWeight: pw.FontWeight.bold,
                color: PdfColor.fromHex(colorHex),
              ),
            ),
          ],
        ),
      ),
    );
  }

  pw.Widget _pdfInfoRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 110,
            child: pw.Text(
              label,
              style: pw.TextStyle(fontSize: 9, color: PdfColor.fromHex(_muted)),
            ),
          ),
          pw.Expanded(
            child: pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                color: PdfColor.fromHex(_ink),
              ),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _pdfSectionTitle(String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 8),
      child: pw.Row(
        children: [
          pw.Container(width: 3, height: 12, color: PdfColor.fromHex(_blue)),
          pw.SizedBox(width: 6),
          pw.Text(
            text,
            style: pw.TextStyle(
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromHex(_ink),
            ),
          ),
        ],
      ),
    );
  }

  Future<Uint8List> _createPdf() async {
    final d = widget.data;
    final logo = await _loadLogo();
    final doc = pw.Document();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(36, 32, 36, 36),
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                if (logo != null)
                  pw.SizedBox(
                    width: 120,
                    height: 46,
                    child: pw.Image(logo, fit: pw.BoxFit.contain),
                  )
                else
                  pw.Text(
                    'BAP PlayManager',
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColor.fromHex(_blue),
                    ),
                  ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'LAPORAN INTERNAL',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColor.fromHex(_blue),
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      'Dicetak ${d.tanggalCetak}',
                      style: pw.TextStyle(
                        fontSize: 8,
                        color: PdfColor.fromHex(_muted),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Container(height: 2, color: PdfColor.fromHex(_blue)),
            pw.SizedBox(height: 18),
          ],
        ),
        footer: (context) => pw.Column(
          children: [
            pw.Divider(color: PdfColor.fromHex(_line), thickness: 0.8),
            pw.SizedBox(height: 4),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'BAP PlayManager • Laporan internal',
                  style: pw.TextStyle(
                    fontSize: 8,
                    color: PdfColor.fromHex(_muted),
                  ),
                ),
                pw.Text(
                  'Halaman ${context.pageNumber} / ${context.pagesCount}',
                  style: pw.TextStyle(
                    fontSize: 8,
                    color: PdfColor.fromHex(_muted),
                  ),
                ),
              ],
            ),
          ],
        ),
        build: (context) => [
          pw.Text(
            'Laporan Keuangan Rental',
            style: pw.TextStyle(
              fontSize: 22,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromHex(_ink),
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            d.periode,
            style: pw.TextStyle(fontSize: 11, color: PdfColor.fromHex(_muted)),
          ),
          pw.SizedBox(height: 20),

          // Ringkasan keuangan.
          pw.Row(
            children: [
              _pdfStat('Total pemasukan', rupiah(d.totalPemasukan), '#16A34A'),
              pw.SizedBox(width: 8),
              _pdfStat(
                'Total pengeluaran',
                rupiah(d.totalPengeluaran),
                '#DC2626',
              ),
              pw.SizedBox(width: 8),
              _pdfStat('Total transfer', rupiah(d.totalTransfer), '#0891B2'),
              pw.SizedBox(width: 8),
              _pdfStat('Saldo bersih', rupiah(d.saldoBersih), _blue),
            ],
          ),
          pw.SizedBox(height: 24),

          // Rincian pembayaran.
          _pdfSectionTitle('Rincian pembayaran'),
          pw.TableHelper.fromTextArray(
            headers: ['Metode', 'Masuk', 'Keluar', 'Saldo'],
            data: [
              [
                'Tunai',
                rupiah(d.pemasukanTunai),
                rupiah(d.pengeluaranTunai),
                rupiah(d.saldoTunai),
              ],
              [
                'QRIS',
                rupiah(d.pemasukanQRIS),
                rupiah(d.pengeluaranQRIS),
                rupiah(d.saldoQRIS),
              ],
              [
                'Total',
                rupiah(d.totalPemasukan),
                rupiah(d.totalPengeluaran),
                rupiah(d.saldoBersih),
              ],
            ],
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 9,
              color: PdfColors.white,
            ),
            headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex(_blue)),
            cellStyle: pw.TextStyle(fontSize: 9, color: PdfColor.fromHex(_ink)),
            cellAlignments: {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.centerRight,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
            },
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 8,
            ),
            border: pw.TableBorder(
              horizontalInside: pw.BorderSide(
                color: PdfColor.fromHex(_line),
                width: 0.7,
              ),
              bottom: pw.BorderSide(color: PdfColor.fromHex(_line), width: 0.7),
            ),
            oddRowDecoration: pw.BoxDecoration(color: PdfColor.fromHex(_soft)),
          ),
          pw.SizedBox(height: 24),

          // Statistik aktivitas.
          _pdfSectionTitle('Statistik aktivitas'),
          pw.Row(
            children: [
              _pdfStat('Transaksi pelanggan', '${d.jumlahTransaksi}', _ink),
              pw.SizedBox(width: 10),
              _pdfStat('Pengeluaran', '${d.jumlahPengeluaran}', _ink),
              pw.SizedBox(width: 10),
              _pdfStat('Transfer saldo', '${d.jumlahTransfer}', _ink),
            ],
          ),
          pw.SizedBox(height: 24),

          // Informasi laporan.
          // Saldo awal dan total transfer sengaja tidak ditampilkan di sini.
          _pdfSectionTitle('Informasi laporan'),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: pw.BoxDecoration(
              borderRadius: pw.BorderRadius.circular(8),
              border: pw.Border.all(color: PdfColor.fromHex(_line), width: 0.8),
            ),
            child: pw.Column(
              children: [
                _pdfInfoRow('Periode', d.periode),
                _pdfInfoRow('Dicetak oleh', d.adminEmail),
                _pdfInfoRow('Tanggal cetak', d.tanggalCetak),
              ],
            ),
          ),
        ],
      ),
    );

    return doc.save();
  }

  // =========================================================
  // CETAK / SIMPAN
  // =========================================================

  Future<void> _printPdf() async {
    setState(() => isWorking = true);

    try {
      final bytes = await _createPdf();

      await Printing.layoutPdf(
        onLayout: (_) async => bytes,
        name: 'Laporan_BAP_PlayManager.pdf',
      );
    } catch (e) {
      _message('Gagal membuka cetak PDF: $e');
    } finally {
      if (mounted) setState(() => isWorking = false);
    }
  }

  Future<void> _savePdf() async {
    setState(() => isWorking = true);

    try {
      final bytes = await _createPdf();
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/Laporan_BAP_PlayManager.pdf');

      await file.writeAsBytes(bytes, flush: true);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'Laporan keuangan BAP PlayManager',
        ),
      );
    } catch (e) {
      _message('Gagal menyimpan PDF: $e');
    } finally {
      if (mounted) setState(() => isWorking = false);
    }
  }

  // =========================================================
  // EXCEL
  // =========================================================

  Future<void> _saveExcel() async {
    setState(() => isWorking = true);

    try {
      final d = widget.data;
      final book = Excel.createExcel();

      // Gunakan sheet pertama agar file langsung membuka laporan,
      // bukan lembar kosong bawaan Excel.
      book.rename('Sheet1', 'Laporan Keuangan');
      final sheet = book['Laporan Keuangan'];
      book.setDefaultSheet('Laporan Keuangan');

      // Palet warna mengikuti laporan PDF/pratinjau.
      final blue = ExcelColor.fromHexString('#087DFF');
      final ink = ExcelColor.fromHexString('#14243B');
      final muted = ExcelColor.fromHexString('#6B7A90');
      final softBlue = ExcelColor.fromHexString('#F1F6FD');
      final paleGreen = ExcelColor.fromHexString('#EAF7EF');
      final green = ExcelColor.fromHexString('#15803D');
      final white = ExcelColor.fromHexString('#FFFFFF');

      // Helper untuk memberi gaya pada alamat sel tertentu.
      void styleCell(String address, CellStyle style) {
        sheet.cell(CellIndex.indexByString(address)).cellStyle = style;
      }

      // Lebar kolom dibuat lega agar nominal dan label tidak terpotong.
      sheet.setColumnWidth(0, 32);
      sheet.setColumnWidth(1, 22);
      sheet.setColumnWidth(2, 22);
      sheet.setColumnWidth(3, 22);

      // ---------------------------------------------------------
      // IDENTITAS LAPORAN
      // ---------------------------------------------------------

      sheet.appendRow([TextCellValue('LAPORAN KEUANGAN RENTAL BAP')]);
      sheet.merge(CellIndex.indexByString('A1'), CellIndex.indexByString('D1'));

      sheet.appendRow([TextCellValue('Periode'), TextCellValue(d.periode)]);
      sheet.appendRow([
        TextCellValue('Dicetak'),
        TextCellValue(d.tanggalCetak),
      ]);
      sheet.appendRow([TextCellValue('Admin'), TextCellValue(d.adminEmail)]);

      sheet.appendRow([TextCellValue('')]);

      // ---------------------------------------------------------
      // RINGKASAN KEUANGAN
      // ---------------------------------------------------------

      sheet.appendRow([
        TextCellValue('RINGKASAN KEUANGAN'),
        TextCellValue('NOMINAL'),
      ]);
      sheet.appendRow([
        TextCellValue('Total pemasukan'),
        IntCellValue(d.totalPemasukan),
      ]);
      sheet.appendRow([
        TextCellValue('Total pengeluaran'),
        IntCellValue(d.totalPengeluaran),
      ]);
      sheet.appendRow([
        TextCellValue('Total transfer saldo'),
        IntCellValue(d.totalTransfer),
      ]);
      sheet.appendRow([
        TextCellValue('Saldo bersih'),
        IntCellValue(d.saldoBersih),
      ]);

      sheet.appendRow([TextCellValue('')]);

      // ---------------------------------------------------------
      // RINCIAN PEMBAYARAN
      // ---------------------------------------------------------

      sheet.appendRow([TextCellValue('RINCIAN PEMBAYARAN')]);
      sheet.appendRow([
        TextCellValue('Metode'),
        TextCellValue('Masuk'),
        TextCellValue('Keluar'),
        TextCellValue('Saldo'),
      ]);
      sheet.appendRow([
        TextCellValue('Tunai'),
        IntCellValue(d.pemasukanTunai),
        IntCellValue(d.pengeluaranTunai),
        IntCellValue(d.saldoTunai),
      ]);
      sheet.appendRow([
        TextCellValue('QRIS'),
        IntCellValue(d.pemasukanQRIS),
        IntCellValue(d.pengeluaranQRIS),
        IntCellValue(d.saldoQRIS),
      ]);
      sheet.appendRow([
        TextCellValue('TOTAL'),
        IntCellValue(d.totalPemasukan),
        IntCellValue(d.totalPengeluaran),
        IntCellValue(d.saldoBersih),
      ]);

      sheet.appendRow([TextCellValue('')]);

      // ---------------------------------------------------------
      // STATISTIK AKTIVITAS
      // ---------------------------------------------------------

      sheet.appendRow([
        TextCellValue('STATISTIK AKTIVITAS'),
        TextCellValue('JUMLAH'),
      ]);
      sheet.appendRow([
        TextCellValue('Jumlah transaksi'),
        IntCellValue(d.jumlahTransaksi),
      ]);
      sheet.appendRow([
        TextCellValue('Jumlah pengeluaran'),
        IntCellValue(d.jumlahPengeluaran),
      ]);
      sheet.appendRow([
        TextCellValue('Jumlah transfer'),
        IntCellValue(d.jumlahTransfer),
      ]);

      sheet.appendRow([TextCellValue('')]);

      // ---------------------------------------------------------
      // CATATAN
      // ---------------------------------------------------------

      sheet.appendRow([
        TextCellValue(
          'Catatan: Total transfer saldo merupakan perpindahan saldo '
          'antara Tunai dan QRIS, bukan pemasukan baru.',
        ),
      ]);
      sheet.merge(
        CellIndex.indexByString('A23'),
        CellIndex.indexByString('D23'),
      );

      // ---------------------------------------------------------
      // GAYA JUDUL DAN IDENTITAS
      // ---------------------------------------------------------

      final titleStyle = CellStyle(
        backgroundColorHex: blue,
        fontColorHex: white,
        bold: true,
        fontSize: 16,
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );
      styleCell('A1', titleStyle);
      sheet.setMergedCellStyle(CellIndex.indexByString('A1'), titleStyle);
      sheet.setRowHeight(0, 32);

      for (final address in ['A2', 'A3', 'A4']) {
        styleCell(
          address,
          CellStyle(
            fontColorHex: muted,
            bold: true,
            verticalAlign: VerticalAlign.Center,
          ),
        );
      }

      for (final address in ['B2', 'B3', 'B4']) {
        styleCell(
          address,
          CellStyle(fontColorHex: ink, verticalAlign: VerticalAlign.Center),
        );
      }

      // ---------------------------------------------------------
      // GAYA HEADER BAGIAN
      // ---------------------------------------------------------

      final sectionHeaderStyle = CellStyle(
        backgroundColorHex: blue,
        fontColorHex: white,
        bold: true,
        fontSize: 10,
        verticalAlign: VerticalAlign.Center,
      );

      for (final address in ['A6', 'B6', 'A12', 'A18', 'B18']) {
        styleCell(address, sectionHeaderStyle);
      }

      // Bagian judul satu baris diberi warna sampai kolom D.
      for (final address in ['B12', 'C12', 'D12']) {
        styleCell(address, sectionHeaderStyle);
      }

      sheet.setRowHeight(5, 22);
      sheet.setRowHeight(11, 22);
      sheet.setRowHeight(17, 22);

      // Header rincian pembayaran.
      for (final address in ['A13', 'B13', 'C13', 'D13']) {
        styleCell(
          address,
          sectionHeaderStyle.copyWith(
            horizontalAlignVal: address == 'A13'
                ? HorizontalAlign.Left
                : HorizontalAlign.Center,
          ),
        );
      }
      sheet.setRowHeight(12, 24);

      // ---------------------------------------------------------
      // GAYA BARIS ISI DAN TOTAL
      // ---------------------------------------------------------

      final normalTextStyle = CellStyle(
        fontColorHex: ink,
        verticalAlign: VerticalAlign.Center,
      );

      for (final address in [
        'A7',
        'A8',
        'A9',
        'A10',
        'A14',
        'A15',
        'A19',
        'A20',
        'A21',
      ]) {
        styleCell(address, normalTextStyle);
      }

      final totalStyle = CellStyle(
        backgroundColorHex: softBlue,
        fontColorHex: ink,
        bold: true,
        verticalAlign: VerticalAlign.Center,
      );

      for (final address in ['A16', 'B16', 'C16', 'D16']) {
        styleCell(address, totalStyle);
      }

      // Saldo bersih dibuat sedikit lebih menonjol.
      styleCell(
        'A10',
        CellStyle(
          backgroundColorHex: paleGreen,
          fontColorHex: green,
          bold: true,
          verticalAlign: VerticalAlign.Center,
        ),
      );
      styleCell(
        'B10',
        CellStyle(
          backgroundColorHex: paleGreen,
          fontColorHex: green,
          bold: true,
          horizontalAlign: HorizontalAlign.Right,
          verticalAlign: VerticalAlign.Center,
        ),
      );

      // Baris selang-seling agar rincian mudah dibaca.
      for (final address in ['A15', 'B15', 'C15', 'D15']) {
        styleCell(
          address,
          CellStyle(
            backgroundColorHex: softBlue,
            fontColorHex: ink,
            verticalAlign: VerticalAlign.Center,
          ),
        );
      }

      // ---------------------------------------------------------
      // FORMAT NOMINAL RUPIAH
      // ---------------------------------------------------------

      // Nilai tetap berupa angka, bukan teks "Rp...".
      // Dengan demikian, pengguna masih bisa melakukan SUM dan rumus Excel.
      const moneyFormat = '"Rp" #,##0;[Red]-"Rp" #,##0';

      for (final address in [
        'B7',
        'B8',
        'B9',
        'B10',
        'B14',
        'C14',
        'D14',
        'B15',
        'C15',
        'D15',
        'B16',
        'C16',
        'D16',
      ]) {
        final cell = sheet.cell(CellIndex.indexByString(address));
        cell.cellStyle = (cell.cellStyle ?? CellStyle()).copyWith(
          numberFormat: NumFormat.custom(formatCode: moneyFormat),
          horizontalAlignVal: HorizontalAlign.Right,
          verticalAlignVal: VerticalAlign.Center,
        );
      }

      // Nomor statistik tetap berbentuk angka biasa, bukan Rupiah.
      for (final address in ['B19', 'B20', 'B21']) {
        styleCell(
          address,
          CellStyle(
            fontColorHex: ink,
            horizontalAlign: HorizontalAlign.Right,
            verticalAlign: VerticalAlign.Center,
          ),
        );
      }

      // Catatan transfer dibuat menyatu dan dapat membungkus teks.
      final noteStyle = CellStyle(
        backgroundColorHex: softBlue,
        fontColorHex: muted,
        italic: true,
        fontSize: 9,
        textWrapping: TextWrapping.WrapText,
        verticalAlign: VerticalAlign.Center,
      );
      styleCell('A23', noteStyle);
      sheet.setMergedCellStyle(CellIndex.indexByString('A23'), noteStyle);
      sheet.setRowHeight(22, 34);

      final bytes = book.encode();
      if (bytes == null || bytes.isEmpty) {
        throw Exception('File Excel gagal dibuat atau tidak berisi data.');
      }

      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/Laporan_BAP_PlayManager.xlsx');

      await file.writeAsBytes(bytes, flush: true);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'Laporan Excel BAP PlayManager',
        ),
      );
    } catch (e) {
      _message('Gagal membuat Excel: $e');
    } finally {
      if (mounted) setState(() => isWorking = false);
    }
  }

  void _message(String text) {
    if (!mounted) return;
    TopAlert.auto(context, text);
  }

  // =========================================================
  // PRATINJAU
  // =========================================================

  static const Color _pInk = Color(0xFF14243B);
  static const Color _pMuted = Color(0xFF6B7A90);
  static const Color _pLine = Color(0xFFD5DFEB);
  static const Color _pSoft = Color(0xFFF1F6FD);
  static const Color _pBlue = Color(0xFF087DFF);

  Widget _previewLogo() {
    return Image.asset(
      _logoPath,
      width: 120,
      height: 46,
      fit: BoxFit.contain,
      alignment: Alignment.centerLeft,
      errorBuilder: (context, error, stackTrace) => Image.asset(
        _logoFallbackPath,
        width: 120,
        height: 46,
        fit: BoxFit.contain,
        alignment: Alignment.centerLeft,
        errorBuilder: (context, error, stackTrace) => const Text(
          'BAP PlayManager',
          style: TextStyle(
            color: _pBlue,
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _previewStat(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
        decoration: BoxDecoration(
          color: _pSoft,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _pLine),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _pMuted, fontSize: 8),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _previewSection(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(width: 3, height: 12, color: _pBlue),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(
              color: _pInk,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: const TextStyle(color: _pMuted, fontSize: 9),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: _pInk,
                fontSize: 9,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tableHeader() {
    Widget cell(String t, {bool left = false}) => Expanded(
      child: Text(
        t,
        textAlign: left ? TextAlign.left : TextAlign.right,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 8,
          fontWeight: FontWeight.bold,
        ),
      ),
    );

    return Container(
      color: _pBlue,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      child: Row(
        children: [
          cell('Metode', left: true),
          cell('Masuk'),
          cell('Keluar'),
          cell('Saldo'),
        ],
      ),
    );
  }

  Widget _tableRow(
    String name,
    int masuk,
    int keluar,
    int saldo, {
    bool shaded = false,
    bool bold = false,
  }) {
    Widget cell(String t, {bool left = false}) => Expanded(
      child: Text(
        t,
        textAlign: left ? TextAlign.left : TextAlign.right,
        style: TextStyle(
          color: _pInk,
          fontSize: 8,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: shaded ? _pSoft : Colors.transparent,
        border: const Border(bottom: BorderSide(color: _pLine, width: 0.7)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      child: Row(
        children: [
          cell(name, left: true),
          cell(rupiah(masuk)),
          cell(rupiah(keluar)),
          cell(rupiah(saldo)),
        ],
      ),
    );
  }

  Widget _formatButton(String label, bool pdf) {
    final selected = isPdf == pdf;

    return GestureDetector(
      onTap: () => setState(() => isPdf = pdf),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : AppColors.muted,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 18, 10),
              child: Row(
                children: [
                  IconButton(
                    onPressed: widget.onBack,
                    icon: const Icon(
                      CupertinoIcons.back,
                      color: AppColors.muted,
                    ),
                  ),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cetak laporan',
                          style: TextStyle(
                            color: AppColors.text,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Pratinjau laporan keuangan rental.',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 130),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          d.periode,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 10,
                          ),
                        ),
                      ),
                      const Text(
                        'Pratinjau · A4',
                        style: TextStyle(color: AppColors.cyan, fontSize: 10),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Kertas laporan.
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.cyan, width: 1.5),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _previewLogo(),
                            const Spacer(),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                const Text(
                                  'LAPORAN INTERNAL',
                                  style: TextStyle(
                                    color: _pBlue,
                                    fontSize: 8,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Dicetak ${d.tanggalCetak}',
                                  style: const TextStyle(
                                    color: _pMuted,
                                    fontSize: 7,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(height: 2, color: _pBlue),
                        const SizedBox(height: 16),
                        const Text(
                          'Laporan Keuangan Rental',
                          style: TextStyle(
                            color: _pInk,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          d.periode,
                          style: const TextStyle(color: _pMuted, fontSize: 10),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            _previewStat(
                              'Pemasukan',
                              rupiah(d.totalPemasukan),
                              const Color(0xFF16A34A),
                            ),
                            const SizedBox(width: 6),
                            _previewStat(
                              'Pengeluaran',
                              rupiah(d.totalPengeluaran),
                              const Color(0xFFDC2626),
                            ),
                            const SizedBox(width: 6),
                            _previewStat(
                              'Transfer',
                              rupiah(d.totalTransfer),
                              const Color(0xFF0891B2),
                            ),
                            const SizedBox(width: 6),
                            _previewStat(
                              'Saldo bersih',
                              rupiah(d.saldoBersih),
                              _pBlue,
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        _previewSection('Rincian pembayaran'),
                        _tableHeader(),
                        _tableRow(
                          'Tunai',
                          d.pemasukanTunai,
                          d.pengeluaranTunai,
                          d.saldoTunai,
                        ),
                        _tableRow(
                          'QRIS',
                          d.pemasukanQRIS,
                          d.pengeluaranQRIS,
                          d.saldoQRIS,
                          shaded: true,
                        ),
                        _tableRow(
                          'Total',
                          d.totalPemasukan,
                          d.totalPengeluaran,
                          d.saldoBersih,
                          bold: true,
                        ),
                        const SizedBox(height: 18),
                        _previewSection('Statistik aktivitas'),
                        Row(
                          children: [
                            _previewStat(
                              'Transaksi',
                              '${d.jumlahTransaksi}',
                              _pInk,
                            ),
                            const SizedBox(width: 8),
                            _previewStat(
                              'Pengeluaran',
                              '${d.jumlahPengeluaran}',
                              _pInk,
                            ),
                            const SizedBox(width: 8),
                            _previewStat(
                              'Transfer',
                              '${d.jumlahTransfer}',
                              _pInk,
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        _previewSection('Informasi laporan'),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _pLine),
                          ),
                          child: Column(
                            children: [
                              _infoRow('Periode', d.periode),
                              _infoRow('Dicetak oleh', d.adminEmail),
                              _infoRow('Tanggal cetak', d.tanggalCetak),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Divider(color: _pLine, height: 1),
                        const SizedBox(height: 6),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'BAP PlayManager • Laporan internal',
                              style: TextStyle(color: _pMuted, fontSize: 7),
                            ),
                            Text(
                              'Halaman 1 / 1',
                              style: TextStyle(color: _pMuted, fontSize: 7),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),
                  const Text(
                    'Format ekspor',
                    style: TextStyle(
                      color: AppColors.text,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 9),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(child: _formatButton('PDF', true)),
                        Expanded(child: _formatButton('Excel', false)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    isPdf
                        ? 'Cetak dan simpan laporan dalam format PDF.'
                        : 'Unduh data laporan dalam format Excel (.xlsx).',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 10,
                    ),
                  ),
                  const SizedBox(height: 13),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: isWorking
                          ? null
                          : (isPdf ? _printPdf : _saveExcel),
                      icon: Icon(
                        isPdf ? CupertinoIcons.printer : CupertinoIcons.table,
                        size: 18,
                      ),
                      label: Text(
                        isPdf ? 'Cetak laporan' : 'Unduh Excel',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (isPdf) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 46,
                      child: OutlinedButton.icon(
                        onPressed: isWorking ? null : _savePdf,
                        icon: const Icon(
                          CupertinoIcons.arrow_down_doc,
                          size: 17,
                        ),
                        label: const Text(
                          'Simpan / bagikan PDF',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.text,
                          side: const BorderSide(color: AppColors.border),
                        ),
                      ),
                    ),
                  ],
                  if (isWorking)
                    const Padding(
                      padding: EdgeInsets.only(top: 14),
                      child: Center(
                        child: IosSpinner(color: AppColors.primary, size: 26),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
