import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Garis-garis dekorasi di pojok halaman Login dan Splash.
/// Dipakai bersama agar tampilannya persis sama dan lebih jelas terlihat.
class DiagonalLines extends StatelessWidget {
  const DiagonalLines({super.key});

  static const int _count = 9;
  static const double _gap = 22;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _gap * _count + 20,
      height: 200,
      child: Stack(
        children: List.generate(_count, (index) {
          // Garis makin ke ujung makin pudar.
          final alpha = 0.80 - (index * 0.07);

          return Positioned(
            left: index * _gap,
            child: Container(
              width: 2.5,
              height: 200,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: alpha),
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// Dua kelompok garis (pojok kiri atas dan kanan bawah) dengan posisi dan
/// sudut yang sama untuk Login dan Splash.
class DiagonalBackground extends StatelessWidget {
  const DiagonalBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned(
          top: -65,
          left: -75,
          child: Transform.rotate(
            angle: -0.55,
            child: const DiagonalLines(),
          ),
        ),
        Positioned(
          bottom: -75,
          right: -85,
          child: Transform.rotate(
            angle: -0.55,
            child: const DiagonalLines(),
          ),
        ),
      ],
    );
  }
}
