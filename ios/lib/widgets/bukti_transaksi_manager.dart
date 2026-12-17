import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

import '../services/bukti_penyewaan_service.dart';
import '../theme/app_colors.dart';
import 'top_alert.dart';

Future<void> showBuktiTransaksiManager({
  required BuildContext context,
  required int transaksiId,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetContext) {
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.95,
        builder: (context, scrollController) {
          return SafeArea(
            child: BuktiTransaksiManager(
              transaksiId: transaksiId,
              scrollController: scrollController,
            ),
          );
        },
      );
    },
  );
}

class BuktiTransaksiManager extends StatefulWidget {
  final int transaksiId;
  final ScrollController? scrollController;
  final bool embedded;

  const BuktiTransaksiManager({
    super.key,
    required this.transaksiId,
    this.scrollController,
    this.embedded = false,
  });

  @override
  State<BuktiTransaksiManager> createState() => _BuktiTransaksiManagerState();
}

class _BuktiTransaksiManagerState extends State<BuktiTransaksiManager> {
  List<Map<String, dynamic>> _bukti = [];
  final Set<int> _deletingIds = {};
  bool _loading = true;
  bool _canDelete = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadBukti();
  }

  Future<void> _loadBukti() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final role = await BuktiPenyewaanService.getCurrentUserRole();
      final rows = await BuktiPenyewaanService.getBukti(widget.transaksiId);
      if (!mounted) return;
      setState(() {
        _canDelete = role == 'kasir';
        _bukti = rows;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  String _label(String jenis) {
    return jenis == 'KTP' ? 'Foto KTP' : 'Bukti Pembayaran QRIS';
  }

  Future<void> _hapus(Map<String, dynamic> row) async {
    if (!_canDelete) {
      TopAlert.error(context, 'Hanya Kasir yang dapat menghapus foto bukti.');
      return;
    }

    final id = int.tryParse(row['id']?.toString() ?? '');
    if (id == null) {
      TopAlert.error(context, 'ID bukti tidak valid.');
      return;
    }

    final jenis = row['jenis_bukti']?.toString() ?? 'bukti';
    final konfirmasi = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(
          'Hapus foto?',
          style: TextStyle(color: AppColors.text),
        ),
        content: Text(
          jenis == 'KTP'
              ? 'Foto bukti KTP akan dihapus.'
              : 'Bukti pembayaran akan dihapus.',
          style: const TextStyle(color: AppColors.muted),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.text,
              side: const BorderSide(color: AppColors.border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Batal'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              side: const BorderSide(color: AppColors.danger),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (konfirmasi != true || !mounted) return;

    setState(() => _deletingIds.add(id));
    try {
      await BuktiPenyewaanService.deleteBukti(buktiId: id);
      if (!mounted) return;
      setState(() {
        _bukti.removeWhere(
          (item) => int.tryParse(item['id']?.toString() ?? '') == id,
        );
        _deletingIds.remove(id);
      });
      TopAlert.success(
        context,
        '${_label(jenis)} berhasil dihapus.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _deletingIds.remove(id));
      debugPrint('Gagal menghapus bukti: $error');
      TopAlert.error(
        context,
        'Gagal menghapus ${_label(jenis).toLowerCase()}. '
        'Periksa koneksi atau izin akses Kasir.',
      );
    }
  }

  Future<void> _showFullImage(String imageUrl, String title) async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.88),
      builder: (dialogContext) => Dialog(
        backgroundColor: AppColors.surface,
        insetPadding: const EdgeInsets.all(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    icon: const Icon(CupertinoIcons.xmark, color: AppColors.text),
                  ),
                ],
              ),
              Flexible(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 5,
                  child: Image.network(
                    imageUrl,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Foto tidak dapat ditampilkan.',
                        style: TextStyle(color: AppColors.muted),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEvidence(Map<String, dynamic> row) {
    final jenis = row['jenis_bukti']?.toString() ?? '';
    final path = row['storage_path']?.toString() ?? '';
    final id = int.tryParse(row['id']?.toString() ?? '');

    return Container(
      margin: const EdgeInsets.only(bottom: 13),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                CupertinoIcons.doc_text_viewfinder,
                color: AppColors.cyan,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _label(jenis),
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (path.isEmpty)
            const Text(
              'Path foto tidak tersedia.',
              style: TextStyle(color: AppColors.muted, fontSize: 11),
            )
          else
            FutureBuilder<String>(
              future: BuktiPenyewaanService.getBuktiUrl(
                jenisBukti: jenis,
                storagePath: path,
              ),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Container(
                    height: 170,
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Center(
                      child: CircularProgressIndicator.adaptive(),
                    ),
                  );
                }

                if (!snapshot.hasData || snapshot.hasError) {
                  return Container(
                    height: 110,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Text(
                      'Foto tidak dapat dimuat.',
                      style: TextStyle(color: AppColors.muted, fontSize: 11),
                    ),
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(13),
                      child: Image.network(
                        snapshot.data!,
                        width: double.infinity,
                        height: 180,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const SizedBox(
                          height: 110,
                          child: Center(
                            child: Text(
                              'Foto tidak dapat ditampilkan.',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _showFullImage(
                              snapshot.data!,
                              _label(jenis),
                            ),
                            icon: const Icon(CupertinoIcons.zoom_in, size: 16),
                            label: const Text(
                              'Perbesar',
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                            ),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 44),
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                              foregroundColor: AppColors.cyan,
                              side: const BorderSide(color: AppColors.border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        if (_canDelete) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: id == null || _deletingIds.contains(id)
                                  ? null
                                  : () => _hapus(row),
                              icon: const Icon(CupertinoIcons.trash, size: 16),
                              label: const Text(
                                'Hapus',
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                              ),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 44),
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                                foregroundColor: AppColors.danger,
                                side: const BorderSide(color: AppColors.danger),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildEvidenceContent() {
    if (_loading) {
      final loading = const Center(
        child: CircularProgressIndicator.adaptive(),
      );
      return widget.embedded
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator.adaptive()),
            )
          : Expanded(child: loading);
    }

    if (_error != null) {
      final errorWidget = Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Text(
          'Gagal memuat bukti: $_error',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.danger, fontSize: 12),
        ),
      );
      return widget.embedded
          ? errorWidget
          : Expanded(child: Center(child: errorWidget));
    }

    if (_bukti.isEmpty) {
      const emptyWidget = Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: Text(
            'Belum ada foto bukti pada transaksi ini.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ),
      );
      return widget.embedded ? emptyWidget : const Expanded(child: emptyWidget);
    }

    if (widget.embedded) {
      return Column(children: _bukti.map(_buildEvidence).toList());
    }

    return Expanded(
      child: ListView.builder(
        controller: widget.scrollController,
        itemCount: _bukti.length,
        itemBuilder: (context, index) => _buildEvidence(_bukti[index]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _canDelete ? 'Kelola Bukti Transaksi' : 'Bukti Transaksi',
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Muat ulang',
                onPressed: _loading ? null : _loadBukti,
                icon: const Icon(CupertinoIcons.refresh, color: AppColors.cyan),
              ),
            ],
          ),
          _buildEvidenceContent(),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.muted,
                borderRadius: BorderRadius.circular(9),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  _canDelete ? 'Kelola Bukti Transaksi' : 'Lihat Bukti Transaksi',
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Muat ulang',
                onPressed: _loading ? null : _loadBukti,
                icon: const Icon(CupertinoIcons.refresh, color: AppColors.cyan),
              ),
            ],
          ),
          Text(
            'ID transaksi: ${widget.transaksiId}',
            style: const TextStyle(color: AppColors.muted, fontSize: 11),
          ),
          const SizedBox(height: 14),
          _buildEvidenceContent(),
        ],
      ),
    );
  }
}
