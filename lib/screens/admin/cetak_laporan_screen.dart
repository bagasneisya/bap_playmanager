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

class LaporanData {
  final String periode;
  final String tanggalCetak;
  final String adminEmail;
  final String filterLabel;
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
    required this.filterLabel,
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

  const CetakLaporanScreen({super.key, required this.data, required this.onBack});

  @override
  State<CetakLaporanScreen> createState() => _CetakLaporanScreenState();
}

class _CetakLaporanScreenState extends State<CetakLaporanScreen> {
  bool isPdf = true;
  bool isWorking = false;

  String rupiah(int value) {
    final s = value.abs().toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      b.write(s[i]);
      final left = s.length - i - 1;
      if (left > 0 && left % 3 == 0) b.write('.');
    }
    return '${value < 0 ? '-' : ''}Rp$b';
  }

  Future<Uint8List> _createPdf() async {
    final d = widget.data;
    final logoData = await rootBundle.load('assets/img/logo1.png');
    final logoImage = pw.MemoryImage(
      logoData.buffer.asUint8List(
        logoData.offsetInBytes,
        logoData.lengthInBytes,
      ),
    );
    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(34),
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.SizedBox(
            width: 112,
            height: 50,
            child: pw.Image(logoImage, fit: pw.BoxFit.contain),
          ),
          pw.Text(
            'LAPORAN INTERNAL',
            style: pw.TextStyle(
              color: PdfColor.fromHex('#087DFF'),
              fontWeight: pw.FontWeight.bold,
              fontSize: 9,
            ),
          ),
        ]),
        pw.SizedBox(height: 16),
        pw.Container(height: 2, color: PdfColor.fromHex('#087DFF')),
        pw.SizedBox(height: 20),
        pw.Text('Laporan Keuangan Rental', style: pw.TextStyle(fontSize: 21, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 5),
        pw.Text('${d.periode}  •  Dicetak ${d.tanggalCetak}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
        pw.Text('Dicetak oleh ${d.adminEmail}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
        pw.SizedBox(height: 22),
        _pdfRow('Total pemasukan', rupiah(d.totalPemasukan)),
        _pdfRow('Total pengeluaran', rupiah(d.totalPengeluaran)),
        _pdfRow('Saldo bersih', rupiah(d.saldoBersih), bold: true, blue: true),
        pw.SizedBox(height: 22),
        pw.Text('Rincian pembayaran (Rp)', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
        pw.SizedBox(height: 8),
        pw.TableHelper.fromTextArray(
          headers: ['Metode', 'Masuk', 'Keluar', 'Saldo'],
          data: [
            ['Tunai', _num(d.pemasukanTunai), _num(d.pengeluaranTunai), _num(d.saldoTunai)],
            ['QRIS', _num(d.pemasukanQRIS), _num(d.pengeluaranQRIS), _num(d.saldoQRIS)],
            ['Total', _num(d.totalPemasukan), _num(d.totalPengeluaran), _num(d.saldoBersih)],
          ],
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
          cellStyle: const pw.TextStyle(fontSize: 9),
          headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#DCE9F8')),
          cellPadding: const pw.EdgeInsets.all(8),
        ),
        pw.SizedBox(height: 22),
        pw.Text('${d.jumlahTransaksi} transaksi pelanggan · ${d.jumlahPengeluaran} pengeluaran · ${d.jumlahTransfer} transfer', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
        pw.SizedBox(height: 5),
        pw.Text('Saldo awal ${rupiah(d.saldoAwal)} · Total transfer ${rupiah(d.totalTransfer)}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
        pw.SizedBox(height: 5),
        pw.Text('Filter: ${d.filterLabel}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
        pw.Spacer(),
        pw.Divider(color: PdfColors.grey400),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [pw.Text('BAP PlayManager • Laporan internal', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)), pw.Text('1 / 1', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600))]),
      ]),
    ));
    return doc.save();
  }

  pw.Widget _pdfRow(String label, String value, {bool bold = false, bool blue = false}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 5),
    child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
      pw.Text(label, style: pw.TextStyle(fontSize: 11, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
      pw.Text(value, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: blue ? PdfColor.fromHex('#087DFF') : PdfColors.black)),
    ]),
  );

  String _num(int n) => n.toString().replaceAllMapped(RegExp(r'(?=(\d{3})+(?!\d))'), (_) => '.');

  Future<void> _printPdf() async {
    setState(() => isWorking = true);
    try {
      final bytes = await _createPdf();
      await Printing.layoutPdf(onLayout: (_) async => bytes, name: 'Laporan_BAP_PlayManager.pdf');
    } catch (e) {
      _message('Gagal membuka cetak PDF: $e');
    } finally { if (mounted) setState(() => isWorking = false); }
  }

  Future<void> _savePdf() async {
    setState(() => isWorking = true);
    try {
      final bytes = await _createPdf();
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/Laporan_BAP_PlayManager.pdf');
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], text: 'Laporan keuangan BAP PlayManager'));
    } catch (e) { _message('Gagal menyimpan PDF: $e'); }
    finally { if (mounted) setState(() => isWorking = false); }
  }

  Future<void> _saveExcel() async {
    setState(() => isWorking = true);
    try {
      final d = widget.data;
      final book = Excel.createExcel();
      final sheet = book['Laporan Keuangan'];
      sheet.appendRow([TextCellValue('LAPORAN KEUANGAN RENTAL BAP')]);
      sheet.appendRow([TextCellValue('Periode'), TextCellValue(d.periode)]);
      sheet.appendRow([TextCellValue('Dicetak'), TextCellValue(d.tanggalCetak)]);
      sheet.appendRow([TextCellValue('Admin'), TextCellValue(d.adminEmail)]);
      sheet.appendRow([TextCellValue('')]);
      sheet.appendRow([TextCellValue('Ringkasan'), TextCellValue('Nominal')]);
      sheet.appendRow([TextCellValue('Total pemasukan'), IntCellValue(d.totalPemasukan)]);
      sheet.appendRow([TextCellValue('Total pengeluaran'), IntCellValue(d.totalPengeluaran)]);
      sheet.appendRow([TextCellValue('Saldo bersih'), IntCellValue(d.saldoBersih)]);
      sheet.appendRow([TextCellValue('')]);
      sheet.appendRow([TextCellValue('Metode'), TextCellValue('Masuk'), TextCellValue('Keluar'), TextCellValue('Saldo')]);
      sheet.appendRow([TextCellValue('Tunai'), IntCellValue(d.pemasukanTunai), IntCellValue(d.pengeluaranTunai), IntCellValue(d.saldoTunai)]);
      sheet.appendRow([TextCellValue('QRIS'), IntCellValue(d.pemasukanQRIS), IntCellValue(d.pengeluaranQRIS), IntCellValue(d.saldoQRIS)]);
      sheet.appendRow([TextCellValue('Jumlah transaksi'), IntCellValue(d.jumlahTransaksi)]);
      sheet.appendRow([TextCellValue('Jumlah pengeluaran'), IntCellValue(d.jumlahPengeluaran)]);
      sheet.appendRow([TextCellValue('Jumlah transfer'), IntCellValue(d.jumlahTransfer)]);
      sheet.appendRow([TextCellValue('Filter'), TextCellValue(d.filterLabel)]);
      final bytes = book.encode();
      if (bytes == null) throw Exception('File Excel gagal dibuat.');
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/Laporan_BAP_PlayManager.xlsx');
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], text: 'Laporan Excel BAP PlayManager'));
    } catch (e) { _message('Gagal membuat Excel: $e'); }
    finally { if (mounted) setState(() => isWorking = false); }
  }

  void _message(String text) { if (!mounted) return; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text))); }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 18, 18, 12), child: Row(children: [
          IconButton(onPressed: widget.onBack, icon: const Icon(CupertinoIcons.back, color: AppColors.muted)),
          const SizedBox(width: 2),
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Cetak laporan', style: TextStyle(color: AppColors.text, fontSize: 21, fontWeight: FontWeight.bold)),
            SizedBox(height: 4), Text('Pratinjau laporan keuangan rental.', style: TextStyle(color: AppColors.muted, fontSize: 11)),
          ])),
        ])),
        Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 18), children: [
          Row(children: [Expanded(child: Text(d.periode, style: const TextStyle(color: AppColors.muted, fontSize: 10))), const Text('Pratinjau · A4', style: TextStyle(color: AppColors.cyan, fontSize: 10))]),
          const SizedBox(height: 8),
          Container(padding: const EdgeInsets.all(17), decoration: BoxDecoration(color: const Color(0xFFF4F7FC), borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.cyan, width: 1.5)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Image.asset(
                  'assets/img/logo1.png',
                  width: 112,
                  height: 50,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => Container(
                    width: 52,
                    height: 42,
                    decoration: BoxDecoration(
                      color: const Color(0xFF07172B),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'BAP',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const Icon(CupertinoIcons.game_controller, color: AppColors.primary),
              ],
            ),
            const SizedBox(height: 14), const Divider(color: AppColors.primary, thickness: 2),
            const Text('Laporan Keuangan Rental', style: TextStyle(color: Color(0xFF14243B), fontSize: 17, fontWeight: FontWeight.w600)),
            const SizedBox(height: 5),
            Text('${d.periode}\nDicetak oleh ${d.adminEmail} · ${d.tanggalCetak}', style: const TextStyle(color: Color(0xFF718096), fontSize: 9, height: 1.6)),
            const SizedBox(height: 15),
            _previewRow('Total pemasukan', rupiah(d.totalPemasukan)),
            _previewRow('Total pengeluaran', rupiah(d.totalPengeluaran)),
            _previewRow('Saldo bersih', rupiah(d.saldoBersih), blue: true),
            const SizedBox(height: 17),
            const Text('Rincian pembayaran (Rp)', style: TextStyle(color: Color(0xFF14243B), fontSize: 10, fontWeight: FontWeight.bold)),
            const SizedBox(height: 7),
            _tableHeader(), _tableRow('Tunai', d.pemasukanTunai, d.pengeluaranTunai, d.saldoTunai), _tableRow('QRIS', d.pemasukanQRIS, d.pengeluaranQRIS, d.saldoQRIS), _tableRow('Total', d.totalPemasukan, d.totalPengeluaran, d.saldoBersih, bold: true),
            const SizedBox(height: 16),
            Text('${d.jumlahTransaksi} transaksi pelanggan · ${d.jumlahPengeluaran} pengeluaran · ${d.jumlahTransfer} transfer', style: const TextStyle(color: Color(0xFF718096), fontSize: 9)),
            const SizedBox(height: 5),
            Text('Saldo awal ${rupiah(d.saldoAwal)} · Transfer ${rupiah(d.totalTransfer)}', style: const TextStyle(color: Color(0xFF718096), fontSize: 9)),
            const SizedBox(height: 5),
            Text('Filter: ${d.filterLabel}', style: const TextStyle(color: Color(0xFF718096), fontSize: 9)),
            const SizedBox(height: 22),
            const Divider(color: Color(0xFFD5DFEB)),
            const Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('BAP PlayManager • Laporan internal', style: TextStyle(color: Color(0xFF718096), fontSize: 8)), Text('1 / 1', style: TextStyle(color: Color(0xFF718096), fontSize: 8))]),
          ])),
          const SizedBox(height: 18),
          const Text('Format ekspor', style: TextStyle(color: AppColors.text, fontSize: 13, fontWeight: FontWeight.bold)),
          const SizedBox(height: 9),
          Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border)), child: Row(children: [Expanded(child: _formatButton('PDF', true)), Expanded(child: _formatButton('Excel', false))])),
          const SizedBox(height: 9),
          Text(isPdf ? 'Cetak dan simpan laporan dalam format PDF.' : 'Unduh data laporan dalam format Excel (.xlsx).', style: const TextStyle(color: AppColors.muted, fontSize: 10)),
          const SizedBox(height: 13),
          SizedBox(height: 48, child: ElevatedButton.icon(onPressed: isWorking ? null : (isPdf ? _printPdf : _saveExcel), icon: Icon(isPdf ? CupertinoIcons.printer : Icons.table_view_outlined, size: 18), label: Text(isPdf ? 'Cetak laporan' : 'Unduh Excel'), style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))))),
          const SizedBox(height: 10),
          Row(children: [Expanded(child: OutlinedButton.icon(onPressed: isWorking ? null : _savePdf, icon: const Icon(Icons.download_outlined, size: 17), label: const Text('Simpan PDF'), style: OutlinedButton.styleFrom(foregroundColor: AppColors.text, side: const BorderSide(color: AppColors.border), padding: const EdgeInsets.symmetric(vertical: 14)))), const SizedBox(width: 10), Expanded(child: OutlinedButton.icon(onPressed: isWorking ? null : _saveExcel, icon: const Icon(Icons.download_outlined, size: 17), label: const Text('Unduh Excel'), style: OutlinedButton.styleFrom(foregroundColor: AppColors.text, side: const BorderSide(color: AppColors.border), padding: const EdgeInsets.symmetric(vertical: 14))))]),
          if (isWorking) const Padding(padding: EdgeInsets.only(top: 12), child: Center(child: CircularProgressIndicator.adaptive(
valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary)))),
        ])),
      ])),
    );
  }

  Widget _previewRow(String label, String value, {bool blue = false}) => Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(children: [Expanded(child: Text(label, style: const TextStyle(color: Color(0xFF26364B), fontSize: 10))), Text(value, style: TextStyle(color: blue ? AppColors.primary : const Color(0xFF26364B), fontSize: 10, fontWeight: FontWeight.w600))]));
  Widget _tableHeader() => Container(color: const Color(0xFFDCE7F5), padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6), child: const Row(children: [Expanded(child: Text('Metode', style: TextStyle(color: Color(0xFF26364B), fontSize: 8, fontWeight: FontWeight.bold))), Expanded(child: Text('Masuk', textAlign: TextAlign.right, style: TextStyle(color: Color(0xFF26364B), fontSize: 8, fontWeight: FontWeight.bold))), Expanded(child: Text('Keluar', textAlign: TextAlign.right, style: TextStyle(color: Color(0xFF26364B), fontSize: 8, fontWeight: FontWeight.bold))), Expanded(child: Text('Saldo', textAlign: TextAlign.right, style: TextStyle(color: Color(0xFF26364B), fontSize: 8, fontWeight: FontWeight.bold)))]));
  Widget _tableRow(String name, int masuk, int keluar, int saldo, {bool bold = false}) => Container(color: bold ? const Color(0xFFE8EFF8) : Colors.transparent, padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6), child: Row(children: [Expanded(child: Text(name, style: TextStyle(color: const Color(0xFF26364B), fontSize: 8, fontWeight: bold ? FontWeight.bold : FontWeight.normal))), Expanded(child: Text(_num(masuk), textAlign: TextAlign.right, style: TextStyle(color: const Color(0xFF26364B), fontSize: 8, fontWeight: bold ? FontWeight.bold : FontWeight.normal))), Expanded(child: Text(_num(keluar), textAlign: TextAlign.right, style: TextStyle(color: const Color(0xFF26364B), fontSize: 8, fontWeight: bold ? FontWeight.bold : FontWeight.normal))), Expanded(child: Text(_num(saldo), textAlign: TextAlign.right, style: TextStyle(color: const Color(0xFF26364B), fontSize: 8, fontWeight: bold ? FontWeight.bold : FontWeight.normal)))]));
  Widget _formatButton(String label, bool pdf) { final selected = isPdf == pdf; return InkWell(onTap: () => setState(() => isPdf = pdf), borderRadius: BorderRadius.circular(18), child: Container(padding: const EdgeInsets.symmetric(vertical: 12), decoration: BoxDecoration(color: selected ? AppColors.primary : Colors.transparent, borderRadius: BorderRadius.circular(18)), child: Center(child: Text(label, style: TextStyle(color: selected ? Colors.white : AppColors.muted, fontSize: 11, fontWeight: FontWeight.w700))))); }
}
