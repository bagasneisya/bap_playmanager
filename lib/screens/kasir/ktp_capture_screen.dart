import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_colors.dart';

/// Alur panduan dan kamera khusus untuk memotret KTP.
/// Bingkai mengikuti rasio kartu identitas sekitar 85,6 x 54 mm.
class KtpCaptureScreen extends StatefulWidget {
  const KtpCaptureScreen({super.key});

  @override
  State<KtpCaptureScreen> createState() => _KtpCaptureScreenState();
}

class _KtpCaptureScreenState extends State<KtpCaptureScreen>
    with WidgetsBindingObserver {
  CameraController? _cameraController;
  File? _capturedFile;

  bool _isInitializing = false;
  bool _isCapturing = false;
  String? _cameraError;
  _KtpCaptureStage _stage = _KtpCaptureStage.guide;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final controller = _cameraController;
    _cameraController = null;
    if (controller != null) {
      unawaited(controller.dispose());
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_stage != _KtpCaptureStage.camera || _capturedFile != null) return;

    final controller = _cameraController;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _cameraController = null;
      if (controller != null) {
        unawaited(controller.dispose());
      }
    } else if (state == AppLifecycleState.resumed) {
      _initializeCamera();
    }
  }

  Future<void> _initializeCamera() async {
    if (_isInitializing || _cameraController != null || !mounted) return;

    setState(() {
      _isInitializing = true;
      _cameraError = null;
    });

    CameraController? newController;

    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw Exception('Kamera tidak ditemukan pada perangkat ini.');
      }

      final backCamera = cameras.where(
        (camera) => camera.lensDirection == CameraLensDirection.back,
      );
      final selectedCamera = backCamera.isNotEmpty
          ? backCamera.first
          : cameras.first;

      newController = CameraController(
        selectedCamera,
        ResolutionPreset.high,
        enableAudio: false,
      );

      await newController.initialize();

      if (!mounted) {
        await newController.dispose();
        return;
      }

      if (_stage != _KtpCaptureStage.camera) {
        await newController.dispose();
        if (mounted) {
          setState(() => _isInitializing = false);
        }
        return;
      }

      setState(() {
        _cameraController = newController;
        _isInitializing = false;
      });
    } catch (error) {
      if (newController != null) {
        await newController.dispose();
      }
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _cameraError = error.toString();
      });
    }
  }

  Future<void> _openCamera() async {
    setState(() {
      _stage = _KtpCaptureStage.camera;
      _capturedFile = null;
      _cameraError = null;
    });
    await _initializeCamera();
  }

  Future<void> _capturePhoto() async {
    final controller = _cameraController;
    if (controller == null ||
        !controller.value.isInitialized ||
        _isCapturing) {
      return;
    }

    setState(() => _isCapturing = true);

    try {
      final image = await controller.takePicture();
      final file = File(image.path);
      final length = await file.length();

      if (length < 1024) {
        throw Exception('Foto terlalu kecil atau tidak terbaca.');
      }

      await controller.dispose();
      if (!mounted) return;

      setState(() {
        _cameraController = null;
        _capturedFile = file;
        _stage = _KtpCaptureStage.review;
        _isCapturing = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _isCapturing = false);
      _showError('Gagal mengambil foto KTP: $error');
    }
  }

  Future<void> _retakePhoto() async {
    setState(() {
      _capturedFile = null;
      _stage = _KtpCaptureStage.camera;
      _cameraError = null;
    });
    await _initializeCamera();
  }

  void _usePhoto() {
    final file = _capturedFile;
    if (file == null) return;

    Navigator.of(context).pop(file);
  }

  Future<void> _handleBack() async {
    if (_stage == _KtpCaptureStage.review) {
      await _retakePhoto();
      return;
    }

    if (_stage == _KtpCaptureStage.camera) {
      final controller = _cameraController;
      _cameraController = null;
      if (controller != null) await controller.dispose();
      if (!mounted) return;
      setState(() {
        _stage = _KtpCaptureStage.guide;
        _cameraError = null;
      });
      return;
    }

    Navigator.of(context).pop();
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final step = switch (_stage) {
      _KtpCaptureStage.guide => 1,
      _KtpCaptureStage.camera => 2,
      _KtpCaptureStage.review => 3,
    };

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            _topBar(step),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: switch (_stage) {
                  _KtpCaptureStage.guide => _buildGuide(),
                  _KtpCaptureStage.camera => _buildCamera(),
                  _KtpCaptureStage.review => _buildReview(),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _topBar(int step) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 18, 8),
      child: Row(
        children: [
          IconButton(
            onPressed: _handleBack,
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
            color: AppColors.text,
            tooltip: 'Kembali',
          ),
          const SizedBox(width: 5),
          const Text(
            'Foto KTP',
            style: TextStyle(
              color: AppColors.text,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          for (var value = 1; value <= 3; value++) ...[
            _stepDot(value, step),
            if (value != 3)
              Container(
                width: 22,
                height: 1,
                margin: const EdgeInsets.symmetric(horizontal: 5),
                color: AppColors.border,
              ),
          ],
        ],
      ),
    );
  }

  Widget _stepDot(int value, int activeStep) {
    final active = value == activeStep;
    final completed = value < activeStep;
    return Container(
      width: 25,
      height: 25,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: active || completed
            ? AppColors.primary.withValues(alpha: 0.22)
            : AppColors.surfaceLight,
        border: Border.all(
          color: active ? AppColors.cyan : AppColors.border,
        ),
      ),
      child: Text(
        '$value',
        style: TextStyle(
          color: active || completed ? AppColors.cyan : AppColors.muted,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _buildGuide() {
    return Padding(
      key: const ValueKey('ktp-guide'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Panduan Foto KTP',
            style: TextStyle(
              color: AppColors.text,
              fontSize: 25,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Pastikan foto yang diambil sesuai dengan panduan berikut.',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 13,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(child: _guideCard(isGood: true)),
              const SizedBox(width: 12),
              Expanded(child: _guideCard(isGood: false)),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _GuideBullet('Siapkan KTP asli, bukan fotokopi.'),
                _GuideBullet('Posisikan HP tegak dan KTP lurus di dalam bingkai.'),
                _GuideBullet('Pastikan NIK, nama, foto, dan tulisan terbaca.'),
                _GuideBullet('Hindari pantulan cahaya, bayangan, dan foto buram.'),
              ],
            ),
          ),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _isInitializing ? null : _openCamera,
              icon: const Icon(Icons.camera_alt_rounded),
              label: const Text('Ambil Foto'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFF6849),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 17),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _guideCard({required bool isGood}) {
    final tone = isGood ? AppColors.success : AppColors.danger;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tone.withValues(alpha: 0.28)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                isGood ? Icons.check_circle : Icons.cancel,
                color: tone,
                size: 17,
              ),
              const SizedBox(width: 6),
              Text(
                isGood ? 'Benar' : 'Salah',
                style: TextStyle(
                  color: tone,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AspectRatio(
            aspectRatio: 0.78,
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Transform.rotate(
                angle: isGood ? 0 : -0.22,
                child: Container(
                  width: isGood ? 112 : 106,
                  height: isGood ? 70 : 64,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE9F0F4),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: const Color(0xFF9EAFBC)),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(7),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'PROVINSI',
                                style: TextStyle(
                                  color: Color(0xFF445462),
                                  fontSize: 5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'NIK  ············',
                                style: TextStyle(
                                  color: Color(0xFF445462),
                                  fontSize: 5,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'NAMA',
                                style: TextStyle(
                                  color: Color(0xFF445462),
                                  fontSize: 5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(width: 5),
                        Icon(Icons.person, color: Color(0xFF8093A1), size: 26),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCamera() {
    final controller = _cameraController;

    return Padding(
      key: const ValueKey('ktp-camera'),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Ambil Foto KTP',
            style: TextStyle(
              color: AppColors.text,
              fontSize: 25,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Container(
                width: double.infinity,
                color: Colors.black,
                child: _isInitializing
                    ? const Center(child: CircularProgressIndicator.adaptive())
                    : _cameraError != null
                        ? _cameraErrorView()
                        : controller != null && controller.value.isInitialized
                            ? Stack(
                                fit: StackFit.expand,
                                children: [
                                  CameraPreview(controller),
                                  const CustomPaint(
                                    painter: _KtpFramePainter(),
                                  ),
                                ],
                              )
                            : const Center(
                                child: Text(
                                  'Menyiapkan kamera...',
                                  style: TextStyle(color: Colors.white),
                                ),
                              ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Tempatkan seluruh KTP di dalam bingkai. Pastikan tidak terpotong dan semua tulisan terlihat.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 12,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: GestureDetector(
              onTap: controller == null || _isCapturing ? null : _capturePhoto,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 74,
                height: 74,
                decoration: BoxDecoration(
                  color: _isCapturing ? AppColors.muted : const Color(0xFFFF6849),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 4),
                ),
                child: _isCapturing
                    ? const Padding(
                        padding: EdgeInsets.all(22),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(
                        Icons.camera_alt_rounded,
                        color: Colors.white,
                        size: 34,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cameraErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.no_photography, color: AppColors.warning, size: 38),
            const SizedBox(height: 12),
            const Text(
              'Kamera belum bisa dibuka',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              _cameraError ?? 'Periksa izin kamera perangkat.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _initializeCamera,
              icon: const Icon(Icons.refresh),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReview() {
    final file = _capturedFile;
    return Padding(
      key: const ValueKey('ktp-review'),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Periksa Foto KTP',
            style: TextStyle(
              color: AppColors.text,
              fontSize: 25,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: Container(
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: file == null
                  ? const Center(child: Text('Foto tidak ditemukan'))
                  : Image.file(file, fit: BoxFit.contain),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Pastikan KTP asli dan data terlihat jelas. Bingkai membantu posisi foto, tetapi tidak dapat memastikan keaslian dokumen secara otomatis.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 11,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _retakePhoto,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Ulangi'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.text,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    side: const BorderSide(color: AppColors.border),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: file == null ? null : _usePhoto,
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Gunakan Foto'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _KtpCaptureStage { guide, camera, review }

class _GuideBullet extends StatelessWidget {
  final String text;
  const _GuideBullet(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('•  ', style: TextStyle(color: AppColors.cyan)),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 11,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KtpFramePainter extends CustomPainter {
  const _KtpFramePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cardWidth = size.width * 0.9;
    final cardHeight = cardWidth / 1.586;
    final cardRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: cardWidth,
      height: cardHeight,
    );
    final card = RRect.fromRectAndRadius(cardRect, const Radius.circular(12));

    final shade = Path()
      ..addRect(Offset.zero & size)
      ..addRRect(card)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      shade,
      Paint()..color = Colors.black.withValues(alpha: 0.48),
    );

    canvas.drawRRect(
      card,
      Paint()
        ..color = const Color(0xFFFF9A80)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );

    final fieldPaint = Paint()
      ..color = const Color(0xFFFFB5A2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7;

    final nikLabel = TextPainter(
      text: const TextSpan(
        text: 'NIK',
        style: TextStyle(
          color: Color(0xFFFFB5A2),
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    nikLabel.paint(
      canvas,
      Offset(cardRect.left + 14, cardRect.top + cardHeight * 0.2),
    );

    final nikRect = Rect.fromLTWH(
      cardRect.left + 58,
      cardRect.top + cardHeight * 0.18,
      cardWidth * 0.48,
      20,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(nikRect, const Radius.circular(5)),
      fieldPaint,
    );

    final photoRect = Rect.fromLTWH(
      cardRect.right - cardWidth * 0.28,
      cardRect.top + cardHeight * 0.26,
      cardWidth * 0.22,
      cardHeight * 0.48,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(photoRect, const Radius.circular(7)),
      fieldPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _KtpFramePainter oldDelegate) => false;
}
