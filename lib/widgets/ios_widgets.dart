
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/app_colors.dart';

// =========================================================
// NAMA BULAN & HARI (BAHASA INDONESIA)
// =========================================================

const List<String> kBulanPanjang = [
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

const List<String> kBulanPendek = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

const List<String> kHari = [
  'Senin',
  'Selasa',
  'Rabu',
  'Kamis',
  'Jumat',
  'Sabtu',
  'Minggu',
];

// =========================================================
// DIALOG GAYA iOS (PENGGANTI AlertDialog)
// =========================================================

/// Dialog bergaya iOS: sudut membulat, judul di tengah,
/// tombol aksi dipisah garis tipis.
///
/// Parameternya dibuat kompatibel dengan [AlertDialog] sehingga
/// dapat dipakai sebagai pengganti langsung.
class IosAlertDialog extends StatelessWidget {
  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;

  // Diterima agar kompatibel dengan AlertDialog (diabaikan).
  final Color? backgroundColor;
  final ShapeBorder? shape;
  final EdgeInsetsGeometry? actionsPadding;
  final EdgeInsetsGeometry? contentPadding;
  final EdgeInsetsGeometry? titlePadding;

  const IosAlertDialog({
    super.key,
    this.title,
    this.content,
    this.actions,
    this.backgroundColor,
    this.shape,
    this.actionsPadding,
    this.contentPadding,
    this.titlePadding,
  });

  @override
  Widget build(BuildContext context) {
    final items = actions ?? const <Widget>[];

    final buttonTheme = TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.primary,
        minimumSize: const Size.fromHeight(46),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: const RoundedRectangleBorder(),
        textStyle: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w500,
        ),
      ),
    );

    final bool useRow = items.length == 2 &&
        items.every((widget) => widget is TextButton);

    Widget actionArea = const SizedBox.shrink();

    if (items.isNotEmpty) {
      if (useRow) {
        actionArea = IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: items[0]),
              Container(width: 0.5, color: AppColors.border),
              Expanded(child: items[1]),
            ],
          ),
        );
      } else {
        actionArea = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0)
                Container(height: 0.5, color: AppColors.border),
              items[i] is TextButton
                  ? items[i]
                  : Padding(
                      padding: const EdgeInsets.all(12),
                      child: items[i],
                    ),
            ],
          ],
        );
      }
    }

    return Dialog(
      backgroundColor: AppColors.surfaceLight,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: 28,
        vertical: 24,
      ),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  20,
                  20,
                  content == null ? 18 : 6,
                ),
                child: DefaultTextStyle(
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: title is Text ? TextAlign.center : TextAlign.start,
                  child: title!,
                ),
              ),
            if (content != null)
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    title == null ? 20 : 4,
                    20,
                    18,
                  ),
                  child: DefaultTextStyle(
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 13,
                      height: 1.4,
                    ),
                    textAlign:
                        content is Text ? TextAlign.center : TextAlign.start,
                    child: content!,
                  ),
                ),
              ),
            if (items.isNotEmpty) ...[
              Container(height: 0.5, color: AppColors.border),
              TextButtonTheme(
                data: buttonTheme,
                child: actionArea,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// =========================================================
// GRABBER SHEET (GARIS KECIL DI ATAS POPUP)
// =========================================================

class IosSheetGrabber extends StatelessWidget {
  const IosSheetGrabber({super.key});

  @override
  Widget build(BuildContext context) {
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
}

// =========================================================
// SEGMENTED CONTROL GAYA iOS
// =========================================================

class IosSegmented extends StatelessWidget {
  final List<String> options;
  final String value;
  final ValueChanged<String> onChanged;
  final double height;
  final double fontSize;

  const IosSegmented({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.height = 36,
    this.fontSize = 12,
  });

  @override
  Widget build(BuildContext context) {
    // Berbingkai (list) agar jelas terlihat seperti deretan tombol.
    return Container(
      height: height,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: options.map((option) {
          final selected = option == value;

          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(option),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                decoration: BoxDecoration(
                  color: selected ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Center(
                  child: Text(
                    option,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? Colors.white : AppColors.muted,
                      fontSize: fontSize,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

// =========================================================
// PEMILIH TANGGAL GAYA iOS (RODA)
// =========================================================

Future<DateTime?> showIosDatePicker(
  BuildContext context, {
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  String title = 'Pilih Tanggal',
}) {
  return showModalBottomSheet<DateTime>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      return _IosDatePickerSheet(
        title: title,
        initialDate: initialDate,
        firstDate: firstDate,
        lastDate: lastDate,
      );
    },
  );
}

class _IosDatePickerSheet extends StatefulWidget {
  final String title;
  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;

  const _IosDatePickerSheet({
    required this.title,
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
  });

  @override
  State<_IosDatePickerSheet> createState() => _IosDatePickerSheetState();
}

class _IosDatePickerSheetState extends State<_IosDatePickerSheet> {
  late int year;
  late int month;
  late int day;

  late FixedExtentScrollController dayController;
  late FixedExtentScrollController monthController;
  late FixedExtentScrollController yearController;

  int get daysInMonth => DateTime(year, month + 1, 0).day;

  @override
  void initState() {
    super.initState();

    final initial = DateTime(
      widget.initialDate.year,
      widget.initialDate.month,
      widget.initialDate.day,
    );

    year = initial.year
        .clamp(widget.firstDate.year, widget.lastDate.year)
        .toInt();
    month = initial.month;
    day = initial.day;

    dayController = FixedExtentScrollController(initialItem: day - 1);
    monthController = FixedExtentScrollController(initialItem: month - 1);
    yearController = FixedExtentScrollController(
      initialItem: year - widget.firstDate.year,
    );
  }

  @override
  void dispose() {
    dayController.dispose();
    monthController.dispose();
    yearController.dispose();
    super.dispose();
  }

  DateTime _clampToRange(DateTime value) {
    final first = DateTime(
      widget.firstDate.year,
      widget.firstDate.month,
      widget.firstDate.day,
    );
    final last = DateTime(
      widget.lastDate.year,
      widget.lastDate.month,
      widget.lastDate.day,
    );

    if (value.isBefore(first)) return first;
    if (value.isAfter(last)) return last;
    return value;
  }

  void _syncDayAfterChange(int previousDaysInMonth) {
    final maxDay = daysInMonth;

    if (day > maxDay) {
      day = maxDay;
    }

    // Pastikan hasil akhir tidak keluar dari rentang tanggal.
    final clamped = _clampToRange(DateTime(year, month, day));

    year = clamped.year;
    month = clamped.month;
    day = clamped.day;

    // Jumlah hari berubah: roda hari dibuat ulang dengan controller baru.
    if (previousDaysInMonth != daysInMonth) {
      final oldController = dayController;

      dayController = FixedExtentScrollController(initialItem: day - 1);

      WidgetsBinding.instance.addPostFrameCallback((_) {
        oldController.dispose();
      });
    }
  }

  Widget _wheel({
    required FixedExtentScrollController controller,
    required List<String> labels,
    required ValueChanged<int> onChanged,
    required Key key,
    int flex = 1,
  }) {
    return Expanded(
      flex: flex,
      child: ListWheelScrollView(
        key: key,
        controller: controller,
        itemExtent: 38,
        diameterRatio: 1.7,
        perspective: 0.004,
        physics: const FixedExtentScrollPhysics(),
        onSelectedItemChanged: onChanged,
        children: labels.map((label) {
          return Center(
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 18,
                fontWeight: FontWeight.w500,
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dayLabels = List<String>.generate(
      daysInMonth,
      (index) => '${index + 1}',
    );

    final yearLabels = List<String>.generate(
      widget.lastDate.year - widget.firstDate.year + 1,
      (index) => '${widget.firstDate.year + index}',
    );

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text(
                      'Batal',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(
                        context,
                        _clampToRange(DateTime(year, month, day)),
                      );
                    },
                    child: const Text(
                      'Selesai',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(height: 0.5, color: AppColors.border),
            SizedBox(
              height: 200,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Penanda baris terpilih seperti di iOS.
                  IgnorePointer(
                    child: Container(
                      height: 38,
                      margin: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceLight,
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(
                      children: [
                        _wheel(
                          key: ValueKey('day-$daysInMonth'),
                          controller: dayController,
                          labels: dayLabels,
                          onChanged: (index) {
                            day = index + 1;
                          },
                        ),
                        _wheel(
                          key: const ValueKey('month'),
                          controller: monthController,
                          labels: kBulanPanjang,
                          flex: 2,
                          onChanged: (index) {
                            setState(() {
                              final before = daysInMonth;
                              month = index + 1;
                              _syncDayAfterChange(before);
                            });
                          },
                        ),
                        _wheel(
                          key: const ValueKey('year'),
                          controller: yearController,
                          labels: yearLabels,
                          onChanged: (index) {
                            setState(() {
                              final before = daysInMonth;
                              year = widget.firstDate.year + index;
                              _syncDayAfterChange(before);
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

// =========================================================
// TAB BAR BAWAH GAYA iOS
// =========================================================

/// Tab bar berbentuk kapsul melayang. Menu aktif ditandai kapsul biru yang
/// bergeser; menu lain berupa ikon saja. Warna padat (tidak transparan).
class IosTabBar extends StatelessWidget {
  final List<IconData> icons;
  final List<String> labels;
  final int currentIndex;
  final ValueChanged<int> onTap;

  const IosTabBar({
    super.key,
    required this.icons,
    required this.labels,
    required this.currentIndex,
    required this.onTap,
  });

  static const double _height = 64;
  static const double _inset = 6;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
        // Kapsul melayang: abu gelap semi-transparan + blur ringan,
        // sehingga konten halaman terlihat samar di belakangnya.
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_height / 2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.40),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(_height / 2),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: Container(
          height: _height,
          padding: const EdgeInsets.all(_inset),
          decoration: BoxDecoration(
            color: const Color(0xFF2B2D33).withValues(alpha: 0.74),
            borderRadius: BorderRadius.circular(_height / 2),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.20),
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final itemWidth = constraints.maxWidth / labels.length;

              return Stack(
                children: [
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    left: itemWidth * currentIndex,
                    top: 0,
                    bottom: 0,
                    width: itemWidth,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(
                          (_height - _inset * 2) / 2,
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: List.generate(labels.length, (index) {
                      final selected = currentIndex == index;

                      return Expanded(
                        child: Semantics(
                          button: true,
                          selected: selected,
                          label: labels[index],
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => onTap(index),
                            child: Center(
                              child: Icon(
                                icons[index],
                                size: 26,
                                color: selected
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: 0.62),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              );
            },
          ),
        ),
            ),
          ),
        ),
      ),
    );
  }
}

// =========================================================
// PEMILIH PILIHAN GAYA iOS (ACTION SHEET)
// =========================================================

/// Menampilkan daftar pilihan sebagai action sheet iOS.
Future<T?> showIosPicker<T>(
  BuildContext context, {
  required String title,
  required List<MapEntry<T, String>> options,
  T? selected,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Text(
                          title,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          padding: EdgeInsets.zero,
                          itemCount: options.length,
                          separatorBuilder: (_, __) => Container(
                            height: 0.5,
                            color: AppColors.border,
                          ),
                          itemBuilder: (context, index) {
                            final option = options[index];
                            final isSelected = option.key == selected;

                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => Navigator.pop(
                                sheetContext,
                                option.key,
                              ),
                              child: Container(
                                height: 52,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                ),
                                alignment: Alignment.center,
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        option.value,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: isSelected
                                              ? AppColors.primary
                                              : AppColors.text,
                                          fontSize: 17,
                                          fontWeight: isSelected
                                              ? FontWeight.w600
                                              : FontWeight.w400,
                                        ),
                                      ),
                                    ),
                                    if (isSelected)
                                      const Icon(
                                        CupertinoIcons.check_mark,
                                        color: AppColors.primary,
                                        size: 18,
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.pop(sheetContext),
                child: Container(
                  height: 52,
                  width: double.infinity,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceLight,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Text(
                    'Batal',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Kolom pilihan yang membuka action sheet iOS saat disentuh.
class IosPickerField<T> extends StatelessWidget {
  final String hint;
  final String title;
  final T? value;
  final List<MapEntry<T, String>> options;
  final ValueChanged<T>? onChanged;

  const IosPickerField({
    super.key,
    required this.hint,
    required this.title,
    required this.options,
    this.value,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    String? label;

    for (final option in options) {
      if (option.key == value) {
        label = option.value;
        break;
      }
    }

    final enabled = onChanged != null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: !enabled
          ? null
          : () async {
              final picked = await showIosPicker<T>(
                context,
                title: title,
                options: options,
                selected: value,
              );

              if (picked != null) {
                onChanged!(picked);
              }
            },
      child: Opacity(
        opacity: enabled ? 1 : 0.55,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border, width: 0.8),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label ?? hint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: label == null ? AppColors.muted : AppColors.text,
                    fontSize: 13,
                  ),
                ),
              ),
              const Icon(
                CupertinoIcons.chevron_up_chevron_down,
                color: AppColors.muted,
                size: 15,
              ),
            ],
          ),
        ),
      ),
    );
  }
}


// =========================================================
// LOADING SPINNER GAYA iOS
// =========================================================

/// Indikator proses bergaya iOS yang digunakan pada halaman Kasir.
class IosSpinner extends StatelessWidget {
  final Color color;
  final double size;

  const IosSpinner({
    super.key,
    this.color = AppColors.primary,
    this.size = 20,
  });

  @override
  Widget build(BuildContext context) {
    return CupertinoActivityIndicator(
      radius: size / 2,
      color: color,
    );
  }
}
