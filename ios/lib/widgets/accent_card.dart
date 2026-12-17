import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/app_colors.dart';

/// Kartu besar berwarna dengan garis tepi (list) sewarna.
/// Dipakai untuk ringkasan pendapatan (biru di Dashboard, hijau di Riwayat).
class AccentSummaryCard extends StatelessWidget {
  final String title;
  final String amount;
  final String? info;
  final IconData icon;
  final Color accent;
  final VoidCallback? onTap;

  const AccentSummaryCard({
    super.key,
    required this.title,
    required this.amount,
    required this.accent,
    this.info,
    this.icon = CupertinoIcons.arrow_up_right,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final card = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: accent.withValues(alpha: 0.75),
          width: 1.3,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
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
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(icon, color: accent, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            amount,
            style: TextStyle(
              color: accent,
              fontSize: 30,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (info != null) ...[
            const SizedBox(height: 12),
            Container(height: 1, color: accent.withValues(alpha: 0.25)),
            const SizedBox(height: 12),
            Text(
              info!,
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return card;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: card,
    );
  }
}
