import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/app_colors.dart';

/// Indikator kekuatan password beranimasi: 4 batang yang terisi bertahap,
/// label tingkat kekuatan, dan daftar syarat yang berubah centang saat
/// terpenuhi. Mengikuti isi [controller] secara otomatis.
class PasswordStrengthMeter extends StatelessWidget {
  final TextEditingController controller;

  const PasswordStrengthMeter({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _StrengthView(password: controller.text),
    );
  }
}

class _StrengthView extends StatelessWidget {
  final String password;

  const _StrengthView({required this.password});

  static final RegExp _letter = RegExp(r'[A-Za-z]');
  static final RegExp _digit = RegExp(r'[0-9]');
  static final RegExp _upper = RegExp(r'[A-Z]');
  static final RegExp _lower = RegExp(r'[a-z]');
  static final RegExp _symbol = RegExp(r'[^A-Za-z0-9]');

  @override
  Widget build(BuildContext context) {
    final hasLength = password.length >= 8;
    final hasLetterDigit = _letter.hasMatch(password) && _digit.hasMatch(password);
    final hasMixedCase = _upper.hasMatch(password) && _lower.hasMatch(password);
    final hasSymbol = _symbol.hasMatch(password);

    final points = [hasLength, hasLetterDigit, hasMixedCase, hasSymbol]
        .where((ok) => ok)
        .length;

    // Syarat wajib aplikasi: minimal 8 karakter + huruf dan angka.
    // Selama belum terpenuhi, kekuatan tertahan di "Lemah".
    final meetsMinimum = hasLength && hasLetterDigit;
    final int level =
        !meetsMinimum ? 1 : (points < 2 ? 2 : points).clamp(2, 4).toInt();

    final labels = ['', 'Lemah', 'Sedang', 'Kuat', 'Sangat kuat'];
    final colors = [
      AppColors.border,
      AppColors.danger,
      AppColors.warning,
      AppColors.cyan,
      AppColors.success,
    ];

    final color = colors[level];

    return AnimatedSize(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: password.isEmpty
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Empat batang kekuatan.
                  Row(
                    children: List.generate(4, (index) {
                      final filled = index < level;

                      return Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 350),
                          curve: Curves.easeOutCubic,
                          height: 6,
                          margin: EdgeInsets.only(right: index == 3 ? 0 : 5),
                          decoration: BoxDecoration(
                            color: filled ? color : AppColors.border,
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Kekuatan password',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.4),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        child: Text(
                          labels[level],
                          key: ValueKey(level),
                          style: TextStyle(
                            color: color,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 14,
                    runSpacing: 7,
                    children: [
                      _Rule('Minimal 8 karakter', hasLength),
                      _Rule('Huruf dan angka', hasLetterDigit),
                      _Rule('Huruf besar & kecil', hasMixedCase),
                      _Rule('Simbol (!@#\$)', hasSymbol),
                    ],
                  ),
                ],
              ),
            ),
    );
  }
}

class _Rule extends StatelessWidget {
  final String label;
  final bool ok;

  const _Rule(this.label, this.ok);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          transitionBuilder: (child, animation) =>
              ScaleTransition(scale: animation, child: child),
          child: Icon(
            ok
                ? CupertinoIcons.checkmark_circle_fill
                : CupertinoIcons.circle,
            key: ValueKey(ok),
            size: 15,
            color: ok ? AppColors.success : AppColors.muted,
          ),
        ),
        const SizedBox(width: 5),
        AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 220),
          style: TextStyle(
            color: ok ? AppColors.text : AppColors.muted,
            fontSize: 11,
          ),
          child: Text(label),
        ),
      ],
    );
  }
}
