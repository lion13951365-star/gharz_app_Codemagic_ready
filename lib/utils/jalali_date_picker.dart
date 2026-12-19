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
  var selected = DateTime(initial.year, initial.month, initial.day);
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
                    ? () => setDialogState(() => selected = normalized)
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
          title: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              IconButton(tooltip: 'ماه قبل', onPressed: canGoBack ? () => setDialogState(() { visible = visible.month == 1 ? Jalali(visible.year - 1, 12, 1) : Jalali(visible.year, visible.month - 1, 1); }) : null, icon: const Icon(Icons.chevron_left)),
              Expanded(child: DropdownButton<int>(
                isExpanded: true, value: visible.year, underline: const SizedBox.shrink(),
                items: [for (var y = firstMonth.year; y <= lastMonth.year; y++) DropdownMenuItem(value: y, child: Center(child: Text(faDigits(y.toString()))))],
                onChanged: (y) { if (y != null) setDialogState(() { final oldDay = Gregorian.fromDateTime(selected).toJalali().day; final nextMonth = visible.month == 12 ? Jalali(y + 1, 1, 1).toDateTime() : Jalali(y, visible.month + 1, 1).toDateTime(); final days = nextMonth.difference(Jalali(y, visible.month, 1).toDateTime()).inDays; visible = Jalali(y, visible.month, 1); final dt = Jalali(y, visible.month, oldDay.clamp(1, days)).toDateTime(); selected = DateTime(dt.year, dt.month, dt.day); }); },
              )),
              const SizedBox(width: 8),
              Expanded(child: DropdownButton<int>(
                isExpanded: true, value: visible.month, underline: const SizedBox.shrink(),
                items: [for (var m = 1; m <= 12; m++) DropdownMenuItem(value: m, child: Text(months[m - 1], overflow: TextOverflow.ellipsis))],
                onChanged: (m) { if (m != null) setDialogState(() { final y = visible.year; final oldDay = Gregorian.fromDateTime(selected).toJalali().day; final start = Jalali(y, m, 1).toDateTime(); final next = m == 12 ? Jalali(y + 1, 1, 1).toDateTime() : Jalali(y, m + 1, 1).toDateTime(); final days = next.difference(start).inDays; visible = Jalali(y, m, 1); final dt = Jalali(y, m, oldDay.clamp(1, days)).toDateTime(); selected = DateTime(dt.year, dt.month, dt.day); }); },
              )),
              IconButton(tooltip: 'ماه بعد', onPressed: canGoForward ? () => setDialogState(() { visible = visible.month == 12 ? Jalali(visible.year + 1, 1, 1) : Jalali(visible.year, visible.month + 1, 1); }) : null, icon: const Icon(Icons.chevron_right)),
            ]),
            Row(children: [
              const Text('روز:'),
              const SizedBox(width: 8),
              DropdownButton<int>(
                value: Gregorian.fromDateTime(selected).toJalali().day.clamp(1, dayCount),
                items: [for (var d = 1; d <= dayCount; d++) DropdownMenuItem(value: d, child: Text(faDigits(d.toString())))],
                onChanged: (d) { if (d != null) setDialogState(() { final dt = Jalali(visible.year, visible.month, d).toDateTime(); selected = DateTime(dt.year, dt.month, dt.day); }); },
              ),
            ]),
          ]),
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
            FilledButton(onPressed: !selected.isBefore(minimum) && !selected.isAfter(maximum) ? () => Navigator.of(dialogContext).pop(selected) : null, child: const Text('انتخاب تاریخ')),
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
