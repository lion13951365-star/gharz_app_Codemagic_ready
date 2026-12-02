import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:screenshot/screenshot.dart';
import '../data/app_database.dart';
import '../services/pdf_report_service.dart';
import '../utils/formatters.dart';
import '../utils/report_period.dart';
import 'package:shamsi_date/shamsi_date.dart';

class ReportsScreen extends StatefulWidget {
  final int fundId;
  const ReportsScreen({super.key, required this.fundId});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final capture = ScreenshotController();
  DateTime? from;
  DateTime? to;
  int? memberId;
  String type = 'all';
  String currency = 'تومان';
  String calendar = 'jalali';
  int reportYear = Gregorian.fromDateTime(DateTime.now()).toJalali().year;
  int reportMonth = Gregorian.fromDateTime(DateTime.now()).toJalali().month;
  String periodLabel = 'همه دوره‌ها';
  int? groupId;
  List<Map<String, Object?>> members = [];
  List<Map<String, Object?>> groups = [];

  @override
  void initState() {
    super.initState();
    loadMembers();
  }

  Future<void> loadMembers() async {
    final db = await AppDatabase.instance.database;
    final fund = (await db.query('funds', where: 'id=?', whereArgs: [widget.fundId])).first;
    final rows = await AppDatabase.instance.members(widget.fundId);
    final groupRows = await AppDatabase.instance.groups(widget.fundId);
    if (mounted) setState(() {
      currency = fund['currency'] as String;
      members = rows;
      groups = groupRows;
    });
  }

  void applySelectedPeriod() {
    final period = calendar == 'jalali'
        ? jalaliReportPeriod(reportYear, reportMonth)
        : hijriReportPeriod(reportYear, reportMonth);
    setState(() {
      from = period.start;
      to = period.endExclusive.subtract(const Duration(days: 1));
      periodLabel = period.label;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('گزارش‌های مالی')),
      body: FutureBuilder<List<Map<String, Object?>>>(
        future: AppDatabase.instance.transactions(widget.fundId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          final allRows = snapshot.data ?? [];
          final rows = allRows.where((row) {
            final date = DateTime.parse(row['date'] as String);
            return (from == null || !date.isBefore(from!)) &&
                (to == null || date.isBefore(to!.add(const Duration(days: 1)))) &&
                (memberId == null || row['member_id'] == memberId) &&
                (groupId == null || members.any((m) => m['id'] == row['member_id'] && m['group_id'] == groupId)) &&
                (type == 'all' || row['type'] == type);
          }).toList();
          final incoming = rows.where((row) => {'share', 'opening_share', 'saving_in', 'opening_saving', 'grant', 'donation', 'misc_donation', 'loan_payment', 'adjustment_in'}.contains(row['type']))
              .fold<int>(0, (sum, row) => sum + (row['amount'] as int));
          final outgoing = rows.where((row) => {'saving_out', 'share_out', 'grant_out', 'misc_donation_out', 'loan_given', 'adjustment_out'}.contains(row['type']))
              .fold<int>(0, (sum, row) => sum + (row['amount'] as int));
          return ListView(
            padding: const EdgeInsets.all(14),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      const Align(alignment: Alignment.centerRight, child: Text('گزارش ماهانه', style: TextStyle(fontWeight: FontWeight.bold))),
                      const SizedBox(height: 8),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'jalali', label: Text('شمسی')),
                          ButtonSegment(value: 'hijri', label: Text('قمری')),
                        ],
                        selected: {calendar},
                        onSelectionChanged: (v) => setState(() {
                          calendar = v.first;
                          reportMonth = 1;
                          reportYear = calendar == 'jalali' ? Gregorian.fromDateTime(DateTime.now()).toJalali().year : 1448;
                        }),
                      ),
                      Row(children: [
                        Expanded(child: DropdownButtonFormField<int>(
                          value: reportMonth,
                          decoration: const InputDecoration(labelText: 'ماه'),
                          items: (calendar == 'jalali' ? jalaliMonths : hijriMonths).asMap().entries
                              .map((e) => DropdownMenuItem(value: e.key + 1, child: Text(e.value))).toList(),
                          onChanged: (v) => setState(() => reportMonth = v ?? reportMonth),
                        )),
                        const SizedBox(width: 8),
                        Expanded(child: DropdownButtonFormField<int>(
                          value: reportYear,
                          decoration: const InputDecoration(labelText: 'سال'),
                          items: List.generate(31, (i) => (calendar == 'jalali' ? 1395 : 1435) + i)
                              .map((y) => DropdownMenuItem(value: y, child: Text(faDigits('$y')))).toList(),
                          onChanged: (v) => setState(() => reportYear = v ?? reportYear),
                        )),
                      ]),
                      FilledButton.icon(
                        onPressed: applySelectedPeriod,
                        icon: const Icon(Icons.calendar_month),
                        label: const Text('اعمال ماه انتخاب‌شده'),
                      ),
                      Align(alignment: Alignment.centerRight, child: Text('دوره گزارش: $periodLabel')),
                      Row(
                        children: [
                          Expanded(child: OutlinedButton(
                            onPressed: () async {
                              final picked = await showDatePicker(context: context, initialDate: from ?? DateTime.now(), firstDate: DateTime(2000), lastDate: DateTime(2100));
                              if (picked != null) setState(() { from = picked; periodLabel = 'از ' + jalali(picked) + ' تا ' + (to == null ? 'انتهای دوره' : jalali(to!)); });
                            },
                            child: Text(from == null ? 'از تاریخ' : jalali(from!)),
                          )),
                          const SizedBox(width: 8),
                          Expanded(child: OutlinedButton(
                            onPressed: () async {
                              final picked = await showDatePicker(context: context, initialDate: to ?? DateTime.now(), firstDate: DateTime(2000), lastDate: DateTime(2100));
                              if (picked != null) setState(() { to = picked; periodLabel = 'از ' + (from == null ? 'ابتدای دوره' : jalali(from!)) + ' تا ' + jalali(picked); });
                            },
                            child: Text(to == null ? 'تا تاریخ' : jalali(to!)),
                          )),
                        ],
                      ),
                      DropdownButtonFormField<int?>(
                        initialValue: groupId,
                        decoration: const InputDecoration(labelText: 'گروه اعضا'),
                        items: [
                          const DropdownMenuItem<int?>(value: null, child: Text('همه گروه‌ها')),
                          ...groups.map((g) => DropdownMenuItem<int?>(value: g['id'] as int, child: Text(g['name'] as String))),
                        ],
                        onChanged: (value) => setState(() { groupId = value; memberId = null; }),
                      ),
                      DropdownButtonFormField<int?>(
                        initialValue: memberId,
                        decoration: const InputDecoration(labelText: 'عضو'),
                        items: [
                          const DropdownMenuItem<int?>(value: null, child: Text('همه اعضا')),
                          ...members.where((m) => groupId == null || m['group_id'] == groupId).map((m) => DropdownMenuItem<int?>(value: m['id'] as int, child: Text(m['name'] as String))),
                        ],
                        onChanged: (value) => setState(() => memberId = value),
                      ),
                      DropdownButtonFormField<String>(
                        initialValue: type,
                        decoration: const InputDecoration(labelText: 'نوع تراکنش'),
                        items: const [
                          DropdownMenuItem(value: 'all', child: Text('همه انواع')),
                          DropdownMenuItem(value: 'share', child: Text('سهم ماهانه')),
                          DropdownMenuItem(value: 'opening_saving', child: Text('موجودی ابتدای دوره')),
                          DropdownMenuItem(value: 'saving_in', child: Text('واریز پس‌انداز')),
                          DropdownMenuItem(value: 'saving_out', child: Text('برداشت پس‌انداز')),
                          DropdownMenuItem(value: 'grant', child: Text('بلاعوض اعضا')),
                          DropdownMenuItem(value: 'misc_donation', child: Text('دریافت بلاعوض متفرقه')),
                          DropdownMenuItem(value: 'misc_donation_out', child: Text('هزینه بلاعوض متفرقه')),
                          DropdownMenuItem(value: 'loan_given', child: Text('پرداخت وام')),
                          DropdownMenuItem(value: 'loan_payment', child: Text('بازپرداخت وام')),
                        ],
                        onChanged: (value) => setState(() => type = value ?? 'all'),
                      ),
                    ],
                  ),
                ),
              ),
              Screenshot(
                controller: capture,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('گزارش مالی ${groupId == null ? 'همه گروه‌ها' : (groups.firstWhere((g) => g['id'] == groupId, orElse: () => {'name':'گروه'})['name'] as String)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        Text('دوره گزارش: $periodLabel', style: const TextStyle(fontWeight: FontWeight.bold)),
                        Text('تعداد تراکنش‌ها: ${faDigits(rows.length.toString())}'),
                        Text('ورودی‌ها: ${money(incoming, currency)}'),
                        Text('خروجی‌ها: ${money(outgoing, currency)}'),
                        Text('خالص: ${money(incoming - outgoing, currency)}'),
                        const Divider(),
                        ...rows.take(100).map((row) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(labels[row['type']] ?? row['type'] as String),
                          subtitle: Text('${row['member_name'] ?? 'بدون عضو'} • ${jalali(DateTime.parse(row['date'] as String))}'),
                          trailing: Text(money(row['amount'] as int, currency)),
                        )),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => PdfReportService().printTransactions(widget.fundId, from: from, to: to, memberId: memberId, groupId: groupId, type: type == 'all' ? null : type, periodLabel: periodLabel),
                icon: const Icon(Icons.picture_as_pdf),
                label: const Text('خروجی PDF'),
              ),
              OutlinedButton.icon(
                onPressed: exportPng,
                icon: const Icon(Icons.image),
                label: const Text('خروجی PNG'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> exportPng() async {
    final bytes = await capture.capture();
    if (bytes == null) return;
    final directory = await getTemporaryDirectory();
    final file = File('${directory.path}/sandogh_yar_report.png');
    await file.writeAsBytes(bytes, flush: true);
    await Share.shareXFiles([XFile(file.path)]);
  }
}
