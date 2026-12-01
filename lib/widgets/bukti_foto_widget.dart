import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

import '../services/bukti_foto_picker.dart';
import '../screens/kasir/ktp_capture_screen.dart';
import './top_alert.dart';

class BuktiFotoWidget extends StatefulWidget {
  final String judul;
  final File? foto;
  final ValueChanged<File?> onFotoChanged;
  final bool hanyaLihat;
  final bool tampilkanJudul;
  final bool ktpCameraGuide;

  const BuktiFotoWidget({
    super.key,
    required this.judul,
    required this.foto,
    required this.onFotoChanged,
    this.hanyaLihat = false,
    this.tampilkanJudul = true,
    this.ktpCameraGuide = false,
  });

  @override
  State<BuktiFotoWidget> createState() => _BuktiFotoWidgetState();
}

class _BuktiFotoWidgetState extends State<BuktiFotoWidget> {
  bool _isLoading = false;

  Future<void> _pilihSumberFoto() async {
    if (widget.hanyaLihat || _isLoading) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(18),
        ),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey,
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Pilih Sumber Foto',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: const Icon(CupertinoIcons.camera),
                  title: const Text('Ambil dari Kamera'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _ambilFoto(kamera: true);
                  },
                ),
                ListTile(
                  leading: const Icon(CupertinoIcons.photo),
                  title: const Text('Pilih dari Galeri'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _ambilFoto(kamera: false);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _ambilFoto({required bool kamera}) async {
    setState(() => _isLoading = true);

    try {
      final foto = kamera
          ? widget.ktpCameraGuide
              ? await Navigator.of(context).push<File?>(
                  MaterialPageRoute<File?>(
                    builder: (_) => const KtpCaptureScreen(),
                  ),
                )
              : await BuktiFotoPicker.ambilDariKamera()
          : await BuktiFotoPicker.pilihDariGaleri();

      if (!mounted) return;

      if (foto != null) {
        widget.onFotoChanged(foto);
      }
    } catch (error) {
      if (!mounted) return;

      TopAlert.auto(context, 'Gagal memilih foto: $error');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final warnaUtama = Theme.of(context).colorScheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.tampilkanJudul) ...[
          Text(
            widget.judul,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
        ],
        Container(
          width: double.infinity,
          height: 190,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Theme.of(context).dividerColor,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: widget.foto != null
              ? Image.file(
                  widget.foto!,
                  fit: BoxFit.cover,
                  width: double.infinity,
                )
              : InkWell(
                  onTap: _pilihSumberFoto,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        CupertinoIcons.camera,
                        size: 38,
                        color: warnaUtama,
                      ),
                      const SizedBox(height: 10),
                      const Text('Belum ada foto dipilih'),
                      const SizedBox(height: 5),
                      Text(
                        'Tekan untuk memilih foto',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).textTheme.bodySmall?.color,
                        ),
                      ),
                    ],
                  ),
                ),
        ),
        const SizedBox(height: 10),
        if (!widget.hanyaLihat)
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isLoading ? null : _pilihSumberFoto,
                  icon: _isLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator.adaptive(
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(CupertinoIcons.camera),
                  label: Text(
                    widget.foto == null ? 'Pilih Foto' : 'Ganti Foto',
                  ),
                ),
              ),
              if (widget.foto != null) ...[
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Hapus pilihan foto',
                  onPressed:
                      _isLoading ? null : () => widget.onFotoChanged(null),
                  icon: const Icon(
                    CupertinoIcons.trash,
                    color: Colors.red,
                  ),
                ),
              ],
            ],
          ),
      ],
    );
  }
}
