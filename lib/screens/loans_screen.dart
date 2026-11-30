import 'dart:convert';
import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../services/credit_service.dart';
import '../utils/formatters.dart';

class LoansScreen extends StatefulWidget {
  final int fundId;
  final String currency;
  final VoidCallback onChanged;
  const LoansScreen({super.key, required this.fundId, required this.currency, required this.onChanged});
  @override
  State<LoansScreen> createState() => _LoansScreenState();
}

class _LoansScreenState extends State<LoansScreen> {
  int revision = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: addLoan,
        icon: const Icon(Icons.add),
        label: const Text('وام جدید'),
      ),
      body: FutureBuilder<List<Map<String, Object?>>>(
        key: ValueKey(revision),
        future: load(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final loans = snapshot.data ?? [];
          final currentLoans = loans.where((loan) => loan['is_legacy'] != true).toList();
          final legacyLoans = loans.where((loan) => loan['is_legacy'] == true && loan['record_kind'] != 'husseinzadeh').toList();
          final personalLoans = loans.where((loan) => loan['record_kind'] == 'husseinzadeh').toList();
          final memberLegacyLoans = legacyLoans.where((loan) => loan['member_id'] != null).toList();
          final fundLedgerLoans = legacyLoans.where((loan) => loan['member_id'] == null).toList();
          final activeCurrentLoans = currentLoans.where((loan) => (loan['remaining'] as int) > 0).toList();
          final activeMemberLegacyLoans = memberLegacyLoans.where((loan) => ((loan['remaining'] as num?)?.toInt() ?? 0) > 0).toList();
          final activeMemberLoanCount = activeCurrentLoans.length + activeMemberLegacyLoans.length;
          final activeMemberLoanBalance = activeCurrentLoans.fold<int>(0, (sum, loan) => sum + (loan['remaining'] as int)) +
              activeMemberLegacyLoans.fold<int>(0, (sum, loan) => sum + ((loan['remaining'] as num?)?.toInt() ?? 0));
          final overdue = <Map<String, Object?>>[];
          for (final loan in loans) {
            final installments = loan['installments'] as List<Map<String, Object?>>;
            for (final item in installments) {
              final unpaid = (item['amount'] as int) - (item['paid_amount'] as int);
              if (unpaid > 0 && DateTime.parse(item['due_date'] as String).isBefore(DateTime.now())) {
                overdue.add({...item, 'member_name': loan['member_name'], 'unpaid': unpaid});
              }
            }
          }
          final overdueAmount = overdue.fold<int>(0, (sum, item) => sum + (item['unpaid'] as int));
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            children: [
              Card(
                child: ListTile(
                  leading: const Icon(Icons.warning_amber_rounded),
                  title: Text('اقساط معوق: ${faDigits(overdue.length.toString())}'),
                  subtitle: Text('مانده معوق: ${money(overdueAmount, widget.currency)}'),
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      title: const Text('گزارش اقساط معوق'),
                      content: SizedBox(
                        width: 320,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: overdue.take(30).map((item) => ListTile(
                            dense: true,
                            title: Text(item['member_name'] as String),
                            subtitle: Text('سررسید ${jalali(DateTime.parse(item['due_date'] as String))}'),
                            trailing: Text(money(item['unpaid'] as int, widget.currency)),
                          )).toList(),
                        ),
                      ),
                      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('بستن'))],
                    ),
                  ),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.account_balance_wallet_outlined),
                  title: Text('وام‌های دارای مانده اعضا: ${faDigits(activeMemberLoanCount.toString())}'),
                  subtitle: Text('مانده مجموع وام اعضا: ${money(activeMemberLoanBalance, widget.currency)}\\nاین آمار شامل وام‌های قدیمی واردشده از اکسل و وام‌های ثبت‌شده در برنامه است.'),
                  isThreeLine: true,
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.insights),
                  title: const Text('ارزیابی امتیاز و برآورد وام عضو'),
                  subtitle: const Text('۸۵٪ سرمایه مؤثر و مدت نگهداری، ۱۵٪ خوش‌حسابی'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: assessMember,
                ),
              ),
              if (loans.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('وامی ثبت نشده است.')),
                ),
              if (currentLoans.isNotEmpty)
                const Padding(padding: EdgeInsets.fromLTRB(8, 12, 8, 4), child: Text('وام‌های ثبت‌شده در برنامه', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
              ...currentLoans.map((loan) {
                final installments = loan['installments'] as List<Map<String, Object?>>;
                return Card(
                  child: ExpansionTile(
                    title: Text(loan['member_name'] as String),
                    subtitle: Text('اصل وام: ${money(loan['principal'] as int, widget.currency)} • مانده: ${money(loan['remaining'] as int, widget.currency)}'),
                    children: installments.map((item) {
                      final amount = item['amount'] as int;
                      final paid = item['paid_amount'] as int;
                      final dueDate = DateTime.parse(item['due_date'] as String);
                      final status = paid >= amount ? 'پرداخت‌شده' : dueDate.isBefore(DateTime.now()) ? 'معوق' : 'سررسیدنشده';
                      return ListTile(
                        title: Text('سررسید ${jalali(dueDate)}'),
                        subtitle: Text('${money(paid, widget.currency)} از ${money(amount, widget.currency)} • $status'),
                        trailing: paid < amount ? IconButton(icon: const Icon(Icons.payment), onPressed: () => pay(item)) : const Icon(Icons.check_circle, color: Colors.green),
                      );
                    }).toList(),
                  ),
                );
              }),
              if (memberLegacyLoans.isNotEmpty)
                const Padding(padding: EdgeInsets.fromLTRB(8, 18, 8, 4), child: Text('وام‌های قبلی اعضا از پرونده‌های اکسل', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
              ...memberLegacyLoans.map((loan) => legacyLoanCard(loan, personal: false)),
              if (fundLedgerLoans.isNotEmpty)
                const Padding(padding: EdgeInsets.fromLTRB(8, 18, 8, 4), child: Text('دفترهای مستقل وام صندوق اصلی', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
              ...fundLedgerLoans.map((loan) => legacyLoanCard(loan, personal: false)),
              if (personalLoans.isNotEmpty)
                const Padding(padding: EdgeInsets.fromLTRB(8, 18, 8, 4), child: Text('وام‌های صندوق شخصی آقای حسین‌زاده', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
              ...personalLoans.map((loan) => legacyLoanCard(loan, personal: true)),
            ],
          );
        },
      ),
    );
  }

  Future<List<Map<String, Object?>>> load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery(
      'SELECT l.*, m.name member_name FROM loans l JOIN members m ON m.id=l.member_id WHERE l.fund_id=? ORDER BY l.issued_at DESC',
      [widget.fundId],
    );
    final result = <Map<String, Object?>>[];
    for (final loan in rows) {
      final installments = await db.query('installments', where: 'loan_id=?', whereArgs: [loan['id']], orderBy: 'due_date');
      final remaining = installments.fold<int>(0, (sum, item) => sum + (item['amount'] as int) - (item['paid_amount'] as int));
      result.add({...loan, 'installments': installments, 'remaining': remaining, 'is_legacy': false});
    }
    final legacyRows = await db.query(
      'legacy_loan_records',
      where: 'fund_id=? AND record_kind IN (?,?)',
      whereArgs: [widget.fundId, 'legacy', 'husseinzadeh'],
      orderBy: "CASE WHEN record_kind='husseinzadeh' THEN 1 ELSE 0 END,source_sheet,source_row",
    );
    for (final row in legacyRows) {
      result.add({...row, 'member_name': row['borrower_name'], 'installments': <Map<String,Object?>>[], 'remaining': (row['remaining'] as num?)?.toInt() ?? 0, 'is_legacy': true});
    }
    return result;
  }

  Widget legacyLoanCard(Map<String,Object?> loan, {required bool personal}) {
    final principal = (loan['principal'] as num?)?.toInt();
    final remaining = (loan['remaining'] as num?)?.toInt();
    final rawSchedule = (loan['schedule_json'] as String?) ?? '[]';
    List<dynamic> schedule = [];
    try { schedule = jsonDecode(rawSchedule) as List<dynamic>; } catch (_) {}
    final source = (loan['source_sheet'] as String?) ?? '';
    final label = (loan['loan_label'] as String?) ?? 'وام قدیمی';
    final date = (loan['issued_at_raw'] as String?) ?? '';
    final guarantor = (loan['guarantor_name'] as String?) ?? '';
    return Card(
      child: ExpansionTile(
        leading: Icon(personal ? Icons.account_balance_wallet_outlined : Icons.history, color: personal ? Colors.blue : null),
        title: Text((loan['borrower_name'] as String?) ?? 'وام‌گیرنده نامشخص'),
        subtitle: Text('${personal ? 'صندوق شخصی حسین‌زاده' : 'صندوق اصلی'} • ${source.isEmpty ? label : source} • مانده: ${remaining == null ? 'نامشخص' : money(remaining, widget.currency)}'),
        children: [
          ListTile(title: const Text('شرح وام'), subtitle: Text(label)),
          if (date.isNotEmpty) ListTile(title: const Text('تاریخ ثبت‌شده در اکسل'), subtitle: Text(date)),
          ListTile(title: const Text('اصل وام'), trailing: Text(principal == null ? 'نامشخص' : money(principal, widget.currency))),
          ListTile(title: const Text('مانده بدهی'), trailing: Text(remaining == null ? 'نامشخص' : money(remaining, widget.currency))),
          if (guarantor.isNotEmpty) ListTile(title: const Text('ضامن / توضیحات'), subtitle: Text(guarantor)),
          if (schedule.isNotEmpty)
            const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 4), child: Align(alignment: Alignment.centerRight, child: Text('جزئیات ثبت‌شده اقساط', style: TextStyle(fontWeight: FontWeight.bold)))),
          ...schedule.map((item) {
            if (item is! Map) return const SizedBox.shrink();
            final amount = item['amount'];
            final due = item['due']?.toString() ?? '';
            final paid = item['paid']?.toString() ?? '';
            final name = item['label']?.toString() ?? 'قسط';
            return ListTile(
              dense: true,
              title: Text(name),
              subtitle: Text('سررسید: ${due.isEmpty ? 'ثبت نشده' : due} • پرداخت: ${paid.isEmpty ? 'ثبت نشده' : paid}'),
              trailing: Text(amount == null ? '—' : money((amount as num).toInt() * 1000, widget.currency)),
            );
          }),
        ],
      ),
    );
  }

  Future<void> assessMember() async {
    final members = await AppDatabase.instance.members(widget.fundId);
    if (members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ابتدا عضو اضافه کنید.')));
      return;
    }
    var selected = members.first['id'] as int;
    final memberId = await showDialog<int>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('انتخاب عضو'),
          content: DropdownButtonFormField<int>(
            initialValue: selected,
            items: members.map((member) => DropdownMenuItem(value: member['id'] as int, child: Text(member['name'] as String))).toList(),
            onChanged: (value) => setDialogState(() => selected = value ?? selected),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, selected), child: const Text('محاسبه')),
          ],
        ),
      ),
    );
    if (memberId == null) return;
    try {
      final assessment = await CreditService().assess(widget.fundId, memberId);
      if (!mounted) return;
      final member = members.firstWhere((item) => item['id'] == memberId);
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('ارزیابی ${member['name']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('امتیاز نهایی: ${assessment.score.total.toStringAsFixed(1)} از ۱۰۰'),
              Text('امتیاز سرمایه و مدت نگهداری: ${assessment.score.saving.toStringAsFixed(1)}'),
              Text('امتیاز نظم پرداخت سهم: ${assessment.score.shares.toStringAsFixed(1)}'),
              Text(assessment.score.hasLoanHistory ? 'امتیاز بازپرداخت وام: ${assessment.score.repayment.toStringAsFixed(1)}' : 'سابقه وام ندارد؛ بابت آن امتیازی کسر نشد.'),
              Text('میانگین سرمایه مؤثر: ${money(assessment.averageEffectiveCapital, widget.currency)}'),
              Text('وام پیشنهادی: ${money(assessment.suggestedAmount, widget.currency)}'),
              const SizedBox(height: 6),
              const Text('سرمایه مؤثر برابر مجموع سهم و پس‌انداز، پس از کسر مانده وام است. این مبلغ در طول دوره ارزیابی و بر اساس مدت باقی‌ماندن نزد صندوق محاسبه می‌شود.', style: TextStyle(fontSize: 11, color: Colors.grey)),
              const SizedBox(height: 6),
              const Text('این مبلغ پیشنهاد محاسباتی است؛ تأیید نهایی با مدیر صندوق است.', style: TextStyle(fontSize: 11, color: Colors.grey)),
            ],
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('بستن'))],
        ),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('محاسبه ناموفق: $error')));
    }
  }

  Future<void> pay(Map<String, Object?> installment) async {
    final controller = TextEditingController();
    final remaining = (installment['amount'] as int) - (installment['paid_amount'] as int);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('پرداخت قسط'),
        content: TextField(controller: controller, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'مبلغ تا سقف ${money(remaining, widget.currency)}')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('ثبت')),
        ],
      ),
    );
    final amount = int.tryParse(controller.text.trim());
    controller.dispose();
    if (confirmed == true && amount != null) {
      try {
        await AppDatabase.instance.payInstallment(installment['id'] as int, amount, DateTime.now());
        if (mounted) setState(() => revision++);
        widget.onChanged();
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Future<void> addLoan() async {
    final members = await AppDatabase.instance.members(widget.fundId);
    if (!mounted) return;
    if (members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ابتدا عضو اضافه کنید.')));
      return;
    }
    final amountController = TextEditingController();
    final countController = TextEditingController(text: '10');
    final intervalController = TextEditingController(text: '1');
    final amountsController = TextEditingController();
    var memberId = members.first['id'] as int;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('ثبت وام جدید'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: memberId,
                  items: members.map((member) => DropdownMenuItem(value: member['id'] as int, child: Text(member['name'] as String))).toList(),
                  onChanged: (value) => setDialogState(() => memberId = value ?? memberId),
                ),
                TextField(controller: amountController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مبلغ وام')),
                TextField(controller: countController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'تعداد اقساط')),
                TextField(controller: intervalController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'فاصله اقساط به ماه')),
                TextField(controller: amountsController, decoration: const InputDecoration(labelText: 'مبالغ متغیر اقساط (اختیاری؛ با کاما جدا کنید)')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('ثبت وام')),
          ],
        ),
      ),
    );
    final amount = int.tryParse(amountController.text);
    final count = int.tryParse(countController.text);
    final interval = int.tryParse(intervalController.text);
    amountController.dispose();
    countController.dispose();
    intervalController.dispose();
    List<int>? customAmounts;
    if (amountsController.text.trim().isNotEmpty) {
      final parsed = amountsController.text.split(',').map((value) => int.tryParse(value.trim())).toList();
      if (parsed.any((value) => value == null)) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('مبالغ اقساط را با کاما و به‌صورت عددی وارد کنید.')));
        amountsController.dispose();
        return;
      }
      customAmounts = parsed.cast<int>();
    }
    amountsController.dispose();
    if (confirmed == true && amount != null && count != null && interval != null && amount > 0 && count > 0 && interval > 0) {
      try {
        await AppDatabase.instance.addLoan(widget.fundId, memberId, amount, DateTime.now(), count, interval, '', installmentAmounts: customAmounts);
        if (mounted) setState(() => revision++);
        widget.onChanged();
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }
}
