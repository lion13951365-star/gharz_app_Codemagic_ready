import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:screenshot/screenshot.dart';
import 'package:shamsi_date/shamsi_date.dart';
import '../data/app_database.dart';
import '../services/pdf_report_service.dart';
import '../utils/formatters.dart';
import '../utils/jalali_date_picker.dart';
import '../utils/report_period.dart';
import '../services/theme_settings.dart';

class ReportsScreen extends StatefulWidget {
  final int fundId;
  const ReportsScreen({super.key, required this.fundId});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final capture = ScreenshotController();
  String currency = 'تومان';
  String calendar = 'jalali';
  late int reportYear;
  late int reportMonth;
  DateTime? to;
  int? groupId;
  String periodLabel = '';
  late Future<Map<String,Object?>> reportFuture;
  final Set<String> selectedColumns = {'share','saving','grant','loanOutstanding','lateInstallments'};
  static const List<Map<String,String>> columnOptions = [
    {'key':'share','label':'سهم واریزی'},
    {'key':'saving','label':'پس‌انداز'},
    {'key':'grant','label':'بلاعوض'},
    {'key':'loanOutstanding','label':'مانده بدهی وام'},
    {'key':'lateInstallments','label':'تعداد اقساط معوق'},
    {'key':'loanDate','label':'تاریخ دریافت وام'},
    {'key':'loanAmount','label':'مبلغ وام'},
    {'key':'installment','label':'مبلغ قسط'},
    {'key':'loanTotal','label':'جمع کل وام‌های دریافتی'},
  ];
  List<Map<String,String>> get visibleColumns => [
    {'key':'memberName','label':'نام عضو'},
    ...columnOptions.where((column)=>selectedColumns.contains(column['key'])).toList(),
  ];

  @override
  void initState() {
    super.initState();
    final now = Gregorian.fromDateTime(DateTime.now()).toJalali();
    reportYear = now.year;
    reportMonth = now.month;
    to = DateTime.now();
    periodLabel = 'از ابتدای عضویت تا ${jalali(to!)}';
    reportFuture = _loadReportData();
    _loadCurrency();
  }

  Future<void> _loadCurrency() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('funds', columns: ['currency'], where: 'id=?', whereArgs: [widget.fundId], limit: 1);
    if (mounted && rows.isNotEmpty) setState(() { currency = rows.first['currency'] as String; reportFuture = _loadReportData(); });
  }

  void applySelectedPeriod() {
    final period = calendar == 'jalali'
        ? jalaliReportPeriod(reportYear, reportMonth)
        : hijriReportPeriod(reportYear, reportMonth);
    setState(() {
      to = period.endExclusive.subtract(const Duration(days: 1));
      periodLabel = 'از ابتدای عضویت تا ${jalali(to!)} (${period.label})';
      reportFuture = _loadReportData();
    });
  }

  bool _capturingExport=false;
  double get _exportScale => (ThemeSettings.fontScale.value.clamp(1.0, 1.7) * 1.15).toDouble();
  double get _previewScale => _capturingExport ? _exportScale : 1.0;

  String _moneyWithoutUnit(int value) => money(value,currency).replaceAll(currency,'').trim();

  int? _sourceNumber(dynamic value) {
    if (value is num) return value.toInt();
    if (value is Map && value['cached'] != null) return _sourceNumber(value['cached']);
    if (value is String) return int.tryParse(value.replaceAll(',', '').replaceAll('٬', '').trim());
    return null;
  }

  int _sourceLifetimeLoanTotal(Map payload) {
    final oldLoans = payload['oldLoans'] is List ? payload['oldLoans'] as List : const [];
    final schedules = payload['loanSchedules'] is List ? payload['loanSchedules'] as List : const [];
    final matchedOldRows = <int>{};
    var total = 0;
    for (final rawSchedule in schedules) {
      if (rawSchedule is! Map) continue;
      final principal = _sourceNumber(rawSchedule['principal']);
      final remaining = _sourceNumber(rawSchedule['remaining']);
      for (var i = 0; i < oldLoans.length; i++) {
        if (matchedOldRows.contains(i) || oldLoans[i] is! Map) continue;
        final mainRow = oldLoans[i] as Map;
        if (_sourceNumber(mainRow['principal']) == principal &&
            _sourceNumber(mainRow['remaining']) == remaining) {
          matchedOldRows.add(i);
          break;
        }
      }
      total += principal != null && principal > 0
          ? principal
          : (remaining != null && remaining > 0 ? remaining : 0);
    }
    for (var i = 0; i < oldLoans.length; i++) {
      if (matchedOldRows.contains(i) || oldLoans[i] is! Map) continue;
      final old = oldLoans[i] as Map;
      final principal = _sourceNumber(old['principal']);
      final remaining = _sourceNumber(old['remaining']);
      if (remaining == null && principal != null && principal > 0) {
        // مبلغ وام‌های تسویه‌شدهٔ قدیمی که ستون مانده ندارند.
        total += principal;
      } else if (remaining != null && remaining != 0) {
        // وام فعالِ قبلی؛ اگر اصل وام ثبت نشده باشد، مانده معیار حداقلی است.
        total += principal != null && principal > 0 ? principal : remaining.abs();
      }
      // ماندهٔ صفر عمداً شمرده نمی‌شود.
    }
    return total * 1000;
  }

  DateTime? _reportDate(dynamic value) {
    if (value is Map) {
      final raw = value['date'] ?? value['cached'] ?? value['value'];
      return raw == null ? null : parseLegacyDate(raw.toString());
    }
    return parseLegacyDate(value?.toString());
  }

  int _legacyLateInstallmentCount(Map<String,Object?> loan, DateTime cutoffExclusive) {
    final issue = parseLegacyDate(loan['issued_at_raw'] as String?);
    final principal = (loan['principal'] as num?)?.toInt() ?? 0;
    final remaining = (loan['remaining'] as num?)?.toInt() ?? 0;
    final label = (loan['loan_label'] ?? '').toString();
    final isMainLegacy = label.startsWith('وام اصلی') || label.startsWith('اصلی');

    // در صفحهٔ وام‌های عضو، وام‌های اصلی قدیمی با همین تابع محاسبه می‌شوند؛
    // گزارش نیز باید دقیقاً همان منطق و همان تاریخ مبنا را به کار ببرد.
    if (isMainLegacy && issue != null) {
      return legacyOverdueDueDates(
        issueDate: issue,
        principal: principal,
        remaining: remaining,
        asOf: cutoffExclusive.subtract(const Duration(milliseconds: 1)),
      ).length;
    }

    final rawSchedule = (loan['schedule_json'] as String?) ?? '[]';
    var parsedDueDates = 0;
    var lateCount = 0;
    try {
      final decoded = jsonDecode(rawSchedule);
      if (decoded is List) {
        for (final raw in decoded) {
          if (raw is! Map) continue;
          final due = _reportDate(raw['due'] ?? raw['due_date'] ?? raw['date'] ?? raw['سررسید']);
          if (due == null) continue;
          parsedDueDates++;
          final paid = _reportDate(raw['paid'] ?? raw['paid_at'] ?? raw['payment_date']);
          final rawAmount = raw['amount'] ?? raw['installment_amount'] ?? raw['value'];
          final factor = raw['unit'] == 'toman' ? 1 : 1000;
          final amount = (rawAmount is num ? rawAmount.toInt() : _sourceNumber(rawAmount) ?? 0) * factor;
          final paidAmount = (raw['paid_amount'] as num?)?.toInt() ?? (paid == null ? 0 : amount);
          if (paidAmount < amount && due.isBefore(cutoffExclusive)) lateCount++;
        }
      }
    } catch (_) {}
    if (parsedDueDates > 0) return lateCount;
    if (issue == null || principal <= 0 || remaining <= 0) return 0;
    return legacyOverdueDueDates(
      issueDate: issue,
      principal: principal,
      remaining: remaining,
      asOf: cutoffExclusive.subtract(const Duration(milliseconds: 1)),
    ).length;
  }

  Future<Map<String, Object?>> _loadReportData() async {
    final db = await AppDatabase.instance.database;
    final fundRows = await db.query('funds', where: 'id=?', whereArgs: [widget.fundId], limit: 1);
    if (fundRows.isNotEmpty) currency = fundRows.first['currency'] as String;
    final allMembers = await AppDatabase.instance.members(widget.fundId, includeInactive: true);
    final allGroups = await AppDatabase.instance.groups(widget.fundId);
    final transactions = await AppDatabase.instance.transactions(widget.fundId);
    final currentLoans = await db.query('loans', where: 'fund_id=?', whereArgs: [widget.fundId], orderBy: 'issued_at DESC,id DESC');
    final legacyLoans = await db.query('legacy_loan_records', where: 'fund_id=? AND auxiliary_fund_id IS NULL', whereArgs: [widget.fundId], orderBy: 'id DESC');
    final installmentRows = await db.rawQuery(
      'SELECT i.*,l.member_id,l.id AS parent_loan_id FROM installments i JOIN loans l ON l.id=i.loan_id WHERE l.fund_id=? ORDER BY i.due_date,i.id',
      [widget.fundId],
    );
    final legacyOutstandingRows = await AppDatabase.instance.memberOutstandingLegacyLoans(widget.fundId);
    final legacyOutstandingByMember = <int,int>{};
    for (final row in legacyOutstandingRows) {
      final memberId = (row['member_id'] as num?)?.toInt();
      if (memberId == null) continue;
      legacyOutstandingByMember[memberId] = (legacyOutstandingByMember[memberId] ?? 0) +
          ((row['remaining'] as num?)?.toInt() ?? 0);
    }
    String normalizeMemberName(String value) => value.replaceAll(' ', '').replaceAll('‌', '');
    final sourceLoanTotals = <String, int>{};
    final importBatches = await db.query('import_batches', where: 'source_key=?', whereArgs: ['fund-imam-hasan-1405-v1'], limit: 1);
    if (importBatches.isNotEmpty) {
      final sourceRows = await db.query('imported_source_rows', where: 'batch_id=? AND row_number=0', whereArgs: [importBatches.first['id']]);
      for (final sourceRow in sourceRows) {
        try {
          final payload = jsonDecode(sourceRow['cells_json'] as String);
          if (payload is! Map || payload['name'] == null || payload['summary'] is! Map) continue;
          final value = _sourceLifetimeLoanTotal(Map.from(payload));
          sourceLoanTotals[normalizeMemberName(payload['name'].toString())] = value;
        } catch (_) {}
      }
    }

    final reportGroups = <Map<String,Object?>>[...allGroups];
    final knownGroupIds = reportGroups.map((g) => (g['id'] as num).toInt()).toSet();
    for (final member in allMembers) {
      final rawId = (member['group_id'] as num?)?.toInt();
      if (rawId != null && !knownGroupIds.contains(rawId)) {
        reportGroups.add({'id': rawId, 'name': (member['group_name'] as String?) ?? 'گروه $rawId'});
        knownGroupIds.add(rawId);
      }
    }
    if (groupId != null && groupId != -1 && !reportGroups.any((g) => (g['id'] as num).toInt() == groupId)) groupId = null;
    final selectedMembers = allMembers.where((m) => groupId == null || (groupId == -1 ? m['group_id'] == null : m['group_id'] == groupId)).toList();
    final groupName = groupId == null ? 'همه گروه‌ها' : groupId == -1 ? 'بدون گروه' : (reportGroups.firstWhere((g) => g['id'] == groupId, orElse: () => {'name': 'گروه انتخاب‌شده'})['name'] as String);
    final cutoff = to ?? DateTime.now();
    final cutoffExclusive = DateTime(cutoff.year, cutoff.month, cutoff.day + 1);

    final reportRows = <Map<String, Object?>>[];
    for (final member in selectedMembers) {
      final id = (member['id'] as num).toInt();
      final joinedAt = DateTime.tryParse((member['joined_at'] as String?) ?? '') ?? DateTime(1900);
      final memberTransactions = transactions.where((t) {
        if (t['member_id'] != id) return false;
        final date = DateTime.tryParse(t['date'] as String);
        if (date == null || date.isBefore(joinedAt) || !date.isBefore(cutoffExclusive)) return false;
        return true;
      }).toList();

      int sumTypes(Set<String> types) => memberTransactions
          .where((t) => types.contains(t['type']))
          .fold<int>(0, (sum, t) => sum + (t['amount'] as num).toInt());

      final share = sumTypes({'share', 'opening_share'}) - sumTypes({'share_out'});
      final saving = sumTypes({'saving_in', 'opening_saving'}) - sumTypes({'saving_out'});
      final grant = sumTypes({'grant'}) - sumTypes({'grant_out'});

      final memberCurrentLoans = currentLoans.where((l) => l['member_id'] == id).toList();
      final activeCurrentLoans = memberCurrentLoans.where((l) => l['status'] == 'active').toList();
      final candidateCurrent = activeCurrentLoans.isNotEmpty ? activeCurrentLoans : memberCurrentLoans;
      final latestCurrent = candidateCurrent.isEmpty ? null : candidateCurrent.first;
      final memberLegacyLoans = legacyLoans.where((l) => l['member_id'] == id).toList();
      final currentOutstanding = memberCurrentLoans.fold<int>(0, (sum, loan) {
        final loanId = loan['id'];
        return sum + installmentRows.where((r) => r['parent_loan_id'] == loanId)
            .fold<int>(0, (subtotal, row) => subtotal +
              (((row['amount'] as num).toInt()) - ((row['paid_amount'] as num).toInt())).clamp(0, 1 << 60).toInt());
      });
      final loanOutstanding = currentOutstanding + (legacyOutstandingByMember[id] ?? 0);
      // معوقات وام‌های جدید از سررسید و پرداخت واقعی هر قسط محاسبه می‌شود.
      var currentLateCount=0;
      for(final currentLoan in memberCurrentLoans){
        final loanId=currentLoan['id'];
        for(final row in installmentRows.where((r)=>r['parent_loan_id']==loanId)){
          final due=DateTime.tryParse(row['due_date'] as String? ?? '');
          final amount=(row['amount'] as num).toInt();
          final paid=(row['paid_amount'] as num).toInt();
          if(due!=null&&due.isBefore(cutoffExclusive)&&paid<amount)currentLateCount++;
        }
      }
      var legacyLateCount=0;
      for(final oldLoan in memberLegacyLoans){legacyLateCount+=_legacyLateInstallmentCount(oldLoan,cutoffExclusive);}
      final lateInstallments=currentLateCount+legacyLateCount;

      final sourceMemberLoanTotal = sourceLoanTotals[normalizeMemberName(member['name'] as String)];
      var totalLoan = sourceMemberLoanTotal ??
          memberLegacyLoans.fold<int>(0, (s, l) => s + ((l['principal'] as num?)?.toInt() ?? 0));
      totalLoan += memberCurrentLoans.fold<int>(0, (s, l) => s + ((l['principal'] as num?)?.toInt() ?? 0));

      String loanDate = '—';
      String loanAmount = '—';
      String installment = '—';
      if (latestCurrent != null) {
        final rawDate = latestCurrent['issued_at'] as String;
        final parsed = DateTime.tryParse(rawDate);
        loanDate = parsed == null ? rawDate : jalali(parsed);
        loanAmount = _moneyWithoutUnit((latestCurrent['principal'] as num).toInt());
        final loanId = latestCurrent['id'];
        final installments = installmentRows.where((r) => r['parent_loan_id'] == loanId).toList();
        if (installments.isNotEmpty) {
          final unpaid = installments.where((r) => (r['paid_amount'] as num).toInt() < (r['amount'] as num).toInt()).toList();
          final chosen = unpaid.isNotEmpty ? unpaid.first : installments.first;
          installment = _moneyWithoutUnit((chosen['amount'] as num).toInt());
        }
      } else if (memberLegacyLoans.isNotEmpty) {
        final latest = memberLegacyLoans.first;
        final rawDate = (latest['issued_at_raw'] as String?) ?? '';
        loanDate = rawDate.isEmpty ? '—' : rawDate;
        final principal = (latest['principal'] as num?)?.toInt();
        loanAmount = principal == null ? '—' : _moneyWithoutUnit(principal);
        final rawSchedule = (latest['schedule_json'] as String?) ?? '[]';
        try {
          final schedule = jsonDecode(rawSchedule);
          if (schedule is List && schedule.isNotEmpty && schedule.first is Map) {
            final amount = num.tryParse('${schedule.first['amount']}');
            if (amount != null && amount > 0) installment = _moneyWithoutUnit((amount * 1000).round());
          }
        } catch (_) {}
      }

      reportRows.add({
        'memberId': id,
        'memberName': member['name'] as String,
        'shareValue': share,
        'savingValue': saving,
        'grantValue': grant,
        'loanOutstandingValue': loanOutstanding,
        'lateInstallmentsValue': lateInstallments,
        'loanDate': loanDate,
        'loanAmount': loanAmount,
        'installment': installment,
        'loanTotalValue': totalLoan,
        'share': _moneyWithoutUnit(share),
        'saving': _moneyWithoutUnit(saving),
        'grant': _moneyWithoutUnit(grant),
        'loanOutstanding': _moneyWithoutUnit(loanOutstanding),
        'lateInstallments': faDigits(lateInstallments.toString()),
        'loanTotal': _moneyWithoutUnit(totalLoan),
      });
    }

    final numericTotals = <String,int>{
      'share': reportRows.fold<int>(0, (s, r) => s + (r['shareValue'] as int)),
      'saving': reportRows.fold<int>(0, (s, r) => s + (r['savingValue'] as int)),
      'grant': reportRows.fold<int>(0, (s, r) => s + (r['grantValue'] as int)),
      'loanOutstanding': reportRows.fold<int>(0, (s, r) => s + (r['loanOutstandingValue'] as int)),
      'lateInstallments': reportRows.fold<int>(0, (s, r) => s + (r['lateInstallmentsValue'] as int)),
      'loanTotal': reportRows.fold<int>(0, (s, r) => s + (r['loanTotalValue'] as int)),
    };
    final totals = <String,Object?>{};
    for (final entry in numericTotals.entries) {
      totals[entry.key] = entry.value;
      totals['${entry.key}Text'] = entry.key == 'lateInstallments' ? faDigits(entry.value.toString()) : _moneyWithoutUnit(entry.value);
    }
    return {
      'groupName': groupName,
      'groups': reportGroups,
      'rows': reportRows,
      'totals': totals,
    };
  }

  Widget _summaryCard(String title, String value) => Expanded(
    child: Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13), side: const BorderSide(color: Color(0xFFD8E2EC))),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(title, style: TextStyle(color: const Color(0xFF64748B), fontWeight: FontWeight.w600, fontSize: 19 * _previewScale)),
          const SizedBox(height: 8),
          Text(value, textAlign: TextAlign.right, style: TextStyle(color: const Color(0xFF138A91), fontWeight: FontWeight.bold, fontSize: 23 * _previewScale)),
        ]),
      ),
    ),
  );

  Widget _tableCell(String value, {bool header = false, bool bold = false, Color? color, double? fontSize}) => Container(
    alignment: Alignment.center,
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
    decoration: BoxDecoration(
      color: color ?? (header ? const Color(0xFFEAF2F6) : Colors.white),
      border: const Border(
        left: BorderSide(color: Color(0xFFD8E2EC), width: .6),
        bottom: BorderSide(color: Color(0xFFD8E2EC), width: .6),
      ),
    ),
    child: Text(value, textAlign: TextAlign.center, style: TextStyle(
      fontSize: (fontSize ?? (_capturingExport ? (header ? 18.0 : 17.0) : (header ? 14.0 : 13.0))) * _previewScale,
      fontWeight: header || bold ? FontWeight.bold : FontWeight.w600,
      color: const Color(0xFF192F50),
    )),
  );

  Widget _reportPreview(Map<String, Object?> data) {
    final rows = data['rows'] as List<Map<String, Object?>>;
    final totals = data['totals'] as Map<String, Object?>;
    final groupName = data['groupName'] as String;
    final columns = visibleColumns;
    final tableRows = <TableRow>[
      TableRow(children: [
        _tableCell('ردیف', header: true),
        ...columns.map((column) => _tableCell(column['label']!, header: true)),
      ]),
      ...rows.asMap().entries.map((entry) {
        final r = entry.value;
        final bg = entry.key.isEven ? Colors.white : const Color(0xFFF5F7FB);
        return TableRow(children: [
          _tableCell(faDigits('${entry.key + 1}'), color: bg),
          ...columns.map((column) => _tableCell((r[column['key']] ?? '—').toString(),
            bold: column['key']=='memberName',
            fontSize: column['key']=='memberName'?13.0:15.0, color: bg)),
        ]);
      }),
      TableRow(children: [
        _tableCell(''),
        _tableCell('جمع کل گروه', bold: true, color: const Color(0xFFE8F4F3)),
        ...columns.skip(1).map((column) => _tableCell(
          (totals['${column['key']}Text'] ?? '').toString(),
          bold: true, color: const Color(0xFFE8F4F3))),
      ]),
    ];
    final widths = <int,TableColumnWidth>{0:const FlexColumnWidth(.45)};
    for (var i=0;i<columns.length;i++) {
      widths[i+1]=FlexColumnWidth(columns[i]['key']=='memberName'?2.0:1.15);
    }
    final summaryKeys = columns.skip(1).where((column) =>
      {'share','saving','grant','loanOutstanding','loanTotal'}.contains(column['key'])).toList();

    return Screenshot(
      controller: capture,
      child: SizedBox(
        width: 1400,
        child: Container(
          color: const Color(0xFFF5F7FB),
          padding: const EdgeInsets.all(14),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
                decoration: BoxDecoration(color: const Color(0xFF192F50), borderRadius: BorderRadius.circular(18)),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    decoration: BoxDecoration(color: const Color(0xFF27496D), borderRadius: BorderRadius.circular(12)),
                    child: const Text('گزارش تا تاریخ انتخاب‌شده', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('گزارش مالی اعضای صندوق', style: TextStyle(color: Colors.white, fontSize: 32 * _previewScale, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(groupName, style: TextStyle(color: const Color(0xFFD8E6F3), fontSize: 19 * _previewScale)),
                    Text(periodLabel, style: TextStyle(color: const Color(0xFFD8E6F3), fontSize: 16 * _previewScale)),
                  ]),
                ]),
              ),
              const SizedBox(height: 14),
              Row(children: [
                _summaryCard('تعداد اعضا', '${faDigits(rows.length.toString())} نفر'),
                ...summaryKeys.map((column) => _summaryCard(
                  column['label']!, (totals['${column['key']}Text'] ?? '—').toString())),
              ]),
              const SizedBox(height: 12),
              Table(
                columnWidths: widths,
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                children: tableRows,
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                decoration: BoxDecoration(color: const Color(0xFFE8F4F3), border: Border.all(color: const Color(0xFFC8E5E3)), borderRadius: BorderRadius.circular(12)),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('صندوق‌یار  |  گزارش قابل اشتراک با اعضا', style: TextStyle(color: Color(0xFF138A91), fontWeight: FontWeight.bold)),
                  Text('مبالغ از ابتدای عضویت تا تاریخ گزارش محاسبه شده‌اند.', style: TextStyle(color: const Color(0xFF64748B), fontSize: 15 * _previewScale)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('گزارش‌های مالی')),
    body: FutureBuilder<Map<String, Object?>>(
      future: reportFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return Center(child: Text('خطا در آماده‌سازی گزارش: ${snapshot.error}'));
        final data = snapshot.data!;
        final rows = data['rows'] as List<Map<String, Object?>>;
        final totals = data['totals'] as Map<String, Object?>;
        final groups = data['groups'] as List<Map<String, Object?>>;
        return ListView(
          padding: const EdgeInsets.all(14),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  const Align(alignment: Alignment.centerRight, child: Text('تنظیم گزارش دوره‌ای', style: TextStyle(fontWeight: FontWeight.bold))),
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
                  FilledButton.icon(onPressed: applySelectedPeriod, icon: const Icon(Icons.calendar_month), label: const Text('اعمال ماه انتخاب‌شده')),
                  Align(alignment: Alignment.centerRight, child: Text('دوره گزارش: $periodLabel')),
                  DropdownButtonFormField<int?>(
                    value: groupId,
                    decoration: const InputDecoration(labelText: 'گروه اعضا'),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('همه گروه‌ها')),
                      const DropdownMenuItem<int?>(value: -1, child: Text('بدون گروه')),
                      ...groups.map((g) => DropdownMenuItem<int?>(value: (g['id'] as num).toInt(), child: Text(g['name'] as String))),
                    ],
                    onChanged: (value) => setState(() { groupId = value; reportFuture = _loadReportData(); }),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showJalaliDatePicker(context: context, initialDate: to ?? DateTime.now(), firstDate: DateTime(2000), lastDate: DateTime(2100));
                      if (picked != null) setState(() {
                        to = picked;
                        periodLabel = 'از ابتدای عضویت تا ${jalali(picked)}';
                        reportFuture = _loadReportData();
                      });
                    },
                    icon: const Icon(Icons.event),
                    label: Text('تاریخ گزارش: ${to==null?'انتخاب نشده':jalali(to!)}'),
                  ),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('انتخاب ستون‌های گزارش'),
                    subtitle: const Text('نام عضو همیشه نمایش داده می‌شود؛ بقیه ستون‌ها قابل انتخاب‌اند.'),
                    children: columnOptions.map((column) => CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(column['label']!),
                      value: selectedColumns.contains(column['key']),
                      onChanged: (checked) => setState(() {
                        if (checked == true) {
                          selectedColumns.add(column['key']!);
                        } else {
                          selectedColumns.remove(column['key']);
                        }
                      }),
                    )).toList(),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(scrollDirection: Axis.horizontal, child: _reportPreview(data)),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => PdfReportService().printGroupReport(
                fundId: widget.fundId,
                groupName: data['groupName'] as String,
                periodLabel: periodLabel,
                currency: currency,
                members: rows,
                columns: visibleColumns,
                fontScale: _exportScale,
                totals: {
                  'shareText': totals['shareText'] as String,
                  'savingText': totals['savingText'] as String,
                  for (final column in visibleColumns.skip(1))
                    if (totals['${column['key']}Text'] != null)
                      '${column['key']}Text': totals['${column['key']}Text'] as String,
                },
              ),
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('دریافت گزارش PDF'),
            ),
            OutlinedButton.icon(
              onPressed: exportPng,
              icon: const Icon(Icons.image_outlined),
              label: const Text('اشتراک‌گذاری گزارش تصویری PNG'),
            ),
          ],
        );
      },
    ),
  );


  Future<void> exportPng() async {
    try {
      if(mounted)setState(()=>_capturingExport=true);
      await WidgetsBinding.instance.endOfFrame;
      final bytes = await capture.capture(pixelRatio: 1.25);
      if (bytes == null) throw StateError('تصویر گزارش ساخته نشد.');
      final directory = await getTemporaryDirectory();
      final file = File('${directory.path}/sandogh_yar_group_report.png');
      await file.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles([XFile(file.path)]);
    } catch (error) {
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('ساخت یا اشتراک‌گذاری تصویر انجام نشد: $error')));
    } finally {
      if(mounted)setState(()=>_capturingExport=false);
    }
  }
}