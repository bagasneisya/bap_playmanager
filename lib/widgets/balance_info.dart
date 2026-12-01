import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Pilihan sumber saldo dengan nominal yang langsung terlihat pada tombol.
/// Dipakai bersama pada popup pengeluaran dan transfer saldo.
class BalanceInfoRow extends StatelessWidget {
  final int cash;
  final int qris;
  final String selected;
  final ValueChanged<String> onChanged;
  final bool enabled;

  const BalanceInfoRow({
    super.key,
    required this.cash,
    required this.qris,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
  });

  String _rupiah(int value) {
    final text = value.abs().toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    return '${value < 0 ? '-' : ''}Rp$text';
  }

  Widget _sourceButton(String label, int balance) {
    final active = selected == label;
    final isNegative = balance < 0;

    return Expanded(
      child: GestureDetector(
        onTap: enabled ? () => onChanged(label) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          decoration: BoxDecoration(
            color: active
                ? AppColors.primary.withValues(alpha: 0.18)
                : AppColors.surfaceLight.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: active ? AppColors.primary : AppColors.border,
              width: active ? 1.5 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: active ? AppColors.cyan : AppColors.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                _rupiah(balance),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isNegative
                      ? AppColors.danger
                      : active
                          ? AppColors.cyan
                          : AppColors.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (active) ...[
                const SizedBox(height: 4),
                const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.cyan,
                  size: 14,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _sourceButton('Tunai', cash),
        const SizedBox(width: 10),
        _sourceButton('QRIS', qris),
      ],
    );
  }
}
