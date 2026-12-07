import 'package:flutter/material.dart';
import 'package:shamsi_date/shamsi_date.dart';

import 'formatters.dart';

/// انتخاب‌گر تقویم شمسی؛ مقدار خروجی DateTime میلادی متناظر با روز انتخاب‌شده است.
Future<DateTime?> showJalaliDatePicker({
  required BuildContext context,
  DateTime? initialDate,
  DateTime? firstDate,
  DateTime? lastDate,
}) async {
  final minimum = DateTime(
    (firstDate ?? DateTime(2000)).year,
    (firstDate ?? DateTime(2000)).month,
    (firstDate ?? DateTime(2000)).day,
  );
  final maximum = DateTime(
    (lastDate ?? DateTime(2100, 12, 31)).year,
    (lastDate ?? DateTime(2100, 12, 31)).month,
    (lastDate ?? DateTime(2100, 12, 31)).day,
  );
  final initial = initialDate ?? DateTime.now();
  var visible = Gregorian.fromDateTime(initial).toJalali();
  final selected = DateTime(initial.year, initial.month, initial.day);
  const months = [
    'فروردین', 'اردیبهشت', 'خرداد', 'تیر', 'مرداد', 'شهریور',
    'مهر', 'آبان', 'آذر', 'دی', 'بهمن', 'اسفند',
  ];
  const weekdays = ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'];

  return showDialog<DateTime>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) {
        final monthStart = Jalali(visible.year, visible.month, 1).toDateTime();
        final nextMonthStart = visible.month == 12
            ? Jalali(visible.year + 1, 1, 1).toDateTime()
            : Jalali(visible.year, visible.month + 1, 1).toDateTime();
        final dayCount = nextMonthStart.difference(monthStart).inDays;
        final leadingEmpty = (monthStart.weekday + 1) % 7;
        final visibleMonth = visible.year * 12 + visible.month;
        final firstMonth = Gregorian.fromDateTime(minimum).toJalali();
        final lastMonth = Gregorian.fromDateTime(maximum).toJalali();
        final canGoBack = visibleMonth > firstMonth.year * 12 + firstMonth.month;
        final canGoForward = visibleMonth < lastMonth.year * 12 + lastMonth.month;

        final cells = <Widget>[
          for (var i = 0; i < leadingEmpty; i++) const SizedBox.shrink(),
          for (var day = 1; day <= dayCount; day++)
            Builder(builder: (context) {
              final date = Jalali(visible.year, visible.month, day).toDateTime();
              final normalized = DateTime(date.year, date.month, date.day);
              final enabled = !normalized.isBefore(minimum) && !normalized.isAfter(maximum);
              final isSelected = normalized == selected;
              return InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: enabled
                    ? () => Navigator.of(dialogContext).pop(normalized)
                    : null,
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected ? Theme.of(context).colorScheme.primary : null,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Text(
                    faDigits(day.toString()),
                    style: TextStyle(
                      color: isSelected
                          ? Theme.of(context).colorScheme.onPrimary
                          : enabled
                              ? Theme.of(context).colorScheme.onSurface
                              : Theme.of(context).disabledColor,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
              );
            }),
        ];

        return AlertDialog(
          titlePadding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          contentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          title: Row(
            children: [
              IconButton(
                tooltip: 'ماه قبل',
                onPressed: canGoBack
                    ? () => setDialogState(() {
                          visible = visible.month == 1
                              ? Jalali(visible.year - 1, 12, 1)
                              : Jalali(visible.year, visible.month - 1, 1);
                        })
                    : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  '${months[visible.month - 1]} ${faDigits(visible.year.toString())}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                tooltip: 'ماه بعد',
                onPressed: canGoForward
                    ? () => setDialogState(() {
                          visible = visible.month == 12
                              ? Jalali(visible.year + 1, 1, 1)
                              : Jalali(visible.year, visible.month + 1, 1);
                        })
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          content: SizedBox(
            width: 310,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: weekdays
                      .map((day) => Expanded(
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Text(day,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.blueGrey)),
                              ),
                            ),
                          ))
                      .toList(),
                ),
                GridView.count(
                  crossAxisCount: 7,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                  children: cells,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('انصراف'),
            ),
          ],
        );
      },
    ),
  );
}
