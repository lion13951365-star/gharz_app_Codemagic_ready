import 'dart:convert';

import 'package:flutter/material.dart';

import '../data/app_database.dart';
import '../utils/formatters.dart';

class MemberDetailScreen extends StatefulWidget {
  final int fundId;
  final int memberId;
  final String currency;

  const MemberDetailScreen({
    super.key,
    required this.fundId,
    required this.memberId,
    required this.currency,
  });

  @override
  State<MemberDetailScreen> createState() => _MemberDetailScreenState();
}

class _MemberDetailScreenState extends State<MemberDetailScreen> {
  int revision = 0;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, Object?>>(
      key: ValueKey(revision),
      future: load(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return Scaffold(
            appBar: AppBar(title: const Text('پرونده عضو')),
            body: Center(child: Text('خطا در دریافت اطلاعات عضو: ${snapshot.error}')),
          );
        }

        final data = snapshot.data!;
        final member = data['member'] as Map<String, Object?>;
        final totals = data['totals'] as Map<String, int>;
        final transactions = data['transactions'] as List<Map<String, Object?>>;
        final loans = data['loans'] as List<Map<String, Object?>>;
        final outstandingLegacyLoans =
            data['outstandingLegacyLoans'] as List<Map<String, Object?>>;
        final legacyDebtWarnings =
            outstandingLegacyLoans.where((loan) => loan['detail_mismatch'] == true).toList();
        final outstandingLoans = <Map<String, Object?>>[
          ...loans.where((loan) => ((loan['remaining'] as num?)?.toInt() ?? 0) > 0)
              .map((loan) => {...loan, 'history_type': 'app'}),
          ...outstandingLegacyLoans.where((loan) =>
              ((loan['remaining'] as num?)?.toInt() ?? 0) > 0)
              .map((loan) => {...loan, 'history_type': 'legacy'}),
        ];

        final legacyLoanTotal = (data['legacyLoanTotal'] as int?) ?? 0;
        // Only loans created in the app are listed individually and receive their own loan number.
        final history = loans;
        final cumulativeLoanTotal = legacyLoanTotal + loans.fold<int>(0, (sum, loan) => sum + ((loan['principal'] as num?)?.toInt() ?? 0));
        
        return Scaffold(
          appBar: AppBar(
            title: Text(member['name'] as String),
            actions: [
              IconButton(tooltip: 'ثبت وام برای این عضو', onPressed: addMemberLoan, icon: const Icon(Icons.add_business)),
              IconButton(tooltip: 'ثبت واریزی یا اصلاح مانده', onPressed: () => addFinancialEntry(), icon: const Icon(Icons.add_card)),
              IconButton(
                onPressed: () => edit(member),
                icon: const Icon(Icons.edit),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('کد عضویت: ${member['code']}'),
                      Text('تماس: ${member['phone']}'),
                      Text('تاریخ عضویت: ${jalali(DateTime.parse(member['joined_at'] as String))}'),
                      Text('وضعیت: ${(member['active'] as int) == 1 ? 'فعال' : 'غیرفعال'}'),
                      if ((member['note'] as String).isNotEmpty)
                        Text('توضیحات: ${member['note']}'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              _metric('سهم پرداختی',
                  (totals['share'] ?? 0) + (totals['opening_share'] ?? 0) - (totals['share_out'] ?? 0)),
              _metric('پس‌انداز خالص',
                  (totals['opening_saving'] ?? 0) + (totals['saving_in'] ?? 0) - (totals['saving_out'] ?? 0)),
              _metric('بلاعوض', (totals['grant'] ?? 0) - (totals['grant_out'] ?? 0)),
              _metric('کل وام‌های دریافت‌شده', cumulativeLoanTotal),
              _metric('اقساط پرداختی', totals['loan_payment'] ?? 0),
              _metric('تعداد اقساط معوق', data['lateInstallments'] as int? ?? 0),
              const SizedBox(height: 14),
              const Text(
                'وام‌های دارای مانده',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              if (outstandingLoans.isEmpty && legacyDebtWarnings.isEmpty)
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.check_circle_outline),
                    title: Text('وام دارای مانده‌ای برای این عضو ثبت نشده است.'),
                  ),
                ),
              if (legacyDebtWarnings.isNotEmpty)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.warning_amber_rounded, color: Colors.deepOrange),
                    title: const Text('مغایرت در سوابق وام قبلی'),
                    subtitle: Text(legacyDebtWarnings.map((loan) =>
                      'مانده خلاصه: ${money((loan['remaining'] as num?)?.toInt() ?? 0, widget.currency)} • جمع ریز سوابق: ${money((loan['detail_balance'] as num?)?.toInt() ?? 0, widget.currency)}'
                    ).join('\n')),
                  ),
                ),
              ...outstandingLoans.map(_outstandingLoanCard),
              const SizedBox(height: 14),
              const Text(
                'سوابق وام‌های قبلی و جدید عضو',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 4, bottom: 8),
                child: Text(
                  'مجموع وام‌های قبلی طبق اکسل یک‌جا نمایش داده می‌شود؛ وام‌های جدید با شماره مستقل در ادامه ثبت می‌شوند.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
              if (history.isEmpty && legacyLoanTotal <= 0)
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.history),
                    title: Text('هنوز سابقه وامی برای این عضو ثبت نشده است.'),
                  ),
                ),
              if (legacyLoanTotal > 0) Card(child: ListTile(leading: const Icon(Icons.history), title: const Text('جمع وام‌های قبلی'), subtitle: const Text('سوابق قدیمی به‌صورت یک مبلغ تجمیعی نمایش داده می‌شود.'), trailing: Text(money(legacyLoanTotal, widget.currency), style: const TextStyle(fontWeight: FontWeight.bold)))),
              ...history.map(_historyLoanCard),
              const SizedBox(height: 14),
              const Text(
                'آخرین تراکنش‌ها',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              ...transactions.take(50).map((row) => ListTile(
                    dense: true,
                    title: Text(labels[row['type']] ?? row['type'] as String),
                    subtitle: Text(jalali(DateTime.parse(row['date'] as String))),
                    trailing: Text(money(row['amount'] as int, widget.currency)),
                    onTap: row['type']=='loan_payment'||row['type']=='loan_given'?null:()=>editMemberTransaction(row),
                  )),
            ],
          ),
        );
      },
    );
  }

  Future<Map<String, Object?>> load() async {
    final db = await AppDatabase.instance.database;
    final member = (await db.query(
      'members',
      where: 'id=? AND fund_id=?',
      whereArgs: [widget.memberId, widget.fundId],
    )).first;

    final transactionRows = await db.query(
      'transactions',
      where: 'fund_id=? AND member_id=?',
      whereArgs: [widget.fundId, widget.memberId],
      orderBy: 'date DESC,id DESC',
    );
    final totals = <String, int>{};
    for (final row in transactionRows) {
      final type = row['type'] as String;
      totals[type] = (totals[type] ?? 0) + (row['amount'] as int);
    }

    final loanRows = await db.query(
      'loans',
      where: 'fund_id=? AND member_id=?',
      whereArgs: [widget.fundId, widget.memberId],
      orderBy: 'issued_at DESC',
    );
    final loans = <Map<String, Object?>>[];
    for (final loan in loanRows) {
      final installments = await db.query(
        'installments',
        where: 'loan_id=?',
        whereArgs: [loan['id']],
        orderBy: 'due_date',
      );
      final remaining = installments.fold<int>(
        0,
        (sum, installment) =>
            sum + (installment['amount'] as int) - (installment['paid_amount'] as int),
      );
      loans.add({...loan, 'remaining': remaining, 'installments': installments});
    }

    final legacyLoans = await db.query(
      'legacy_loan_records',
      where: 'fund_id=? AND member_id=?',
      whereArgs: [widget.fundId, widget.memberId],
      orderBy: 'source_sheet,source_row',
    );
    var legacyLoanTotal = 0;
    var hasLegacyLoanSummary = false;
    final batches = await db.query('import_batches', where: 'source_key=?', whereArgs: ['fund-imam-hasan-1405-v1'], limit: 1);
    if (batches.isNotEmpty) {
      final sourceRows = await db.query('imported_source_rows', where: 'batch_id=? AND row_number=0', whereArgs: [batches.first['id']]);
      String normalize(String value) => value.replaceAll(' ', '').replaceAll('‌', '').trim();
      for (final source in sourceRows) {
        try {
          final payload = jsonDecode(source['cells_json'] as String) as Map<String,dynamic>;
          if (normalize(payload['name']?.toString() ?? '') == normalize(member['name'] as String)) {
            final summary = payload['summary'] as Map<String,dynamic>?;
            dynamic raw = summary?['loanTotal'];
            while (raw is Map) { raw = raw['cached']; }
            final value = raw is num ? raw.toInt() : int.tryParse((raw?.toString() ?? '').replaceAll(',', '').replaceAll('٬', ''));
            if (value != null) { legacyLoanTotal = value * 1000; hasLegacyLoanSummary = true; }
            break;
          }
        } catch (_) {}
      }
    }
    if (!hasLegacyLoanSummary) {
      legacyLoanTotal = legacyLoans.fold<int>(0, (sum, row) => sum + ((row['principal'] as num?)?.toInt() ?? 0));
    }

    final outstandingLegacyLoans =
        await AppDatabase.instance.memberOutstandingLegacyLoans(widget.fundId, memberId: widget.memberId);
    var lateInstallments=0;
    final now=DateTime.now();
    for(final loan in loans){for(final installment in (loan['installments'] as List<Map<String,Object?>>)){final due=DateTime.tryParse(installment['due_date'] as String);if(due!=null&&due.isBefore(now)&&(installment['paid_amount'] as num)<(installment['amount'] as num))lateInstallments++;}}
    DateTime? scheduleDate(dynamic value){if(value is Map&&value['date']!=null)return parseLegacyDate(value['date'].toString());return parseLegacyDate(value?.toString());}
    for(final loan in legacyLoans){final issue=parseLegacyDate(loan['issued_at_raw'] as String?);final principal=(loan['principal'] as num?)?.toInt()??0;final remaining=(loan['remaining'] as num?)?.toInt();if(issue==null||remaining==null)continue;lateInstallments+=legacyOverdueDueDates(issueDate:issue,principal:principal,remaining:remaining,asOf:now).length;}

    return {
      'member': member,
      'outstandingLegacyLoans': outstandingLegacyLoans,
      'legacyLoanTotal': legacyLoanTotal,
      'transactions': transactionRows,
      'totals': totals,
      'loans': loans,
      'legacyLoans': legacyLoans,
      'lateInstallments': lateInstallments,
    };
  }

  Widget _outstandingLoanCard(Map<String, Object?> loan) {
    final isLegacy = loan['history_type'] == 'legacy';
    final principal = (loan['principal'] as num?)?.toInt();
    final remaining = (loan['remaining'] as num?)?.toInt() ?? 0;
    final title = isLegacy
        ? (loan['loan_label'] as String? ?? 'وام قبلی')
        : 'وام شماره ${loan['id']}';
    return Card(
      child: ListTile(
        leading: const Icon(Icons.account_balance_wallet_outlined),
        title: Text(title),
        subtitle: Text(isLegacy
            ? (loan['is_summary'] == true
                ? ((loan['detail_mismatch'] == true)
                    ? 'مانده مبنا: خلاصه اکسل • ریز سوابق با جمع کل مغایرت دارد'
                    : 'مانده مبنا: خلاصه اکسل')
                : 'وام ثبت‌شده قبلی')
            : 'وام ثبت‌شده در برنامه'),
        trailing: isLegacy ? Text(money(remaining, widget.currency)) : PopupMenuButton<String>(onSelected: (v) { if(v=='pay')payCurrentLoan(loan); if(v=='edit')editCurrentLoan(loan); if(v=='delete')deleteCurrentLoan(loan); }, itemBuilder: (_) => const [PopupMenuItem(value:'pay',child:Text('پرداخت چند قسط یکجا')),PopupMenuItem(value:'edit',child:Text('ویرایش وام')),PopupMenuItem(value:'delete',child:Text('حذف وام'))]),
      ),
    );
  }

  Widget _historyLoanCard(Map<String, Object?> loan) {
    final isLegacy = loan['history_type'] == 'legacy';
    final principal = (loan['principal'] as num?)?.toInt();
    final remaining = (loan['remaining'] as num?)?.toInt();
    final date = isLegacy
        ? ((loan['issued_at_raw'] as String?) ?? '')
        : _safeJalali(loan['issued_at'] as String?);
    final status = remaining == null
        ? 'مانده در فایل ثبت نشده'
        : remaining > 0
            ? 'دارای مانده: ${money(remaining, widget.currency)}'
            : 'تسویه‌شده';

    List<dynamic> schedule = [];
    if (isLegacy) {
      try {
        schedule = jsonDecode((loan['schedule_json'] as String?) ?? '[]') as List<dynamic>;
      } catch (_) {
        schedule = [];
      }
    }

    return Card(
      child: ExpansionTile(
        leading: Icon(isLegacy ? Icons.history : Icons.receipt_long_outlined),
        title: Text(isLegacy
            ? ((loan['loan_label'] as String?) ?? 'وام قبلی')
            : 'وام شماره ${loan['id']}'),
        subtitle: Text(
          '${date.isEmpty ? 'تاریخ ثبت نشده' : 'تاریخ: $date'} • $status',
        ),
        trailing: isLegacy ? null : PopupMenuButton<String>(
          onSelected: (value) { if (value == 'pay') payCurrentLoan(loan); if (value == 'edit') editCurrentLoan(loan); if (value == 'delete') deleteCurrentLoan(loan); },
          itemBuilder: (_) => const [PopupMenuItem(value: 'pay', child: Text('پرداخت چند قسط یکجا')), PopupMenuItem(value: 'edit', child: Text('ویرایش وام')), PopupMenuItem(value: 'delete', child: Text('حذف وام'))],
        ),
        children: [
          if (principal != null)
            ListTile(
              dense: true,
              title: const Text('اصل وام'),
              trailing: Text(money(principal, widget.currency)),
            ),
          if (remaining != null)
            ListTile(
              dense: true,
              title: const Text('مانده وام'),
              trailing: Text(money(remaining, widget.currency)),
            ),
          if (isLegacy) ...[
            ListTile(
              dense: true,
              title: const Text('منبع ثبت'),
              subtitle: Text((loan['source_sheet'] as String?) ?? 'اکسل'),
            ),
            if (((loan['guarantor_name'] as String?) ?? '').isNotEmpty)
              ListTile(
                dense: true,
                title: const Text('ضامن / توضیحات'),
                subtitle: Text(loan['guarantor_name'] as String),
              ),
            ...schedule.whereType<Map>().map((item) => ListTile(
                  dense: true,
                  title: Text(item['label']?.toString() ?? 'قسط'),
                  subtitle: Text(
                    'سررسید: ${item['due'] ?? 'ثبت نشده'} • پرداخت: ${item['paid'] ?? 'ثبت نشده'}',
                  ),
                  trailing: Text(item['amount'] == null
                      ? '—'
                      : money((item['amount'] as num).toInt() * 1000, widget.currency)),
                )),
          ] else
            ListTile(
              dense: true,
              title: const Text('تعداد اقساط'),
              trailing: Text('${loan['installment_count']}'),
            ),
        ],
      ),
    );
  }

  int? _parseMoney(String value) {
    var raw = value.trim().replaceAll(',', '').replaceAll('٬', '').replaceAll(' ', '');
    const fa = '۰۱۲۳۴۵۶۷۸۹', ar = '٠١٢٣٤٥٦٧٨٩', en = '0123456789';
    for (var i = 0; i < 10; i++) { raw = raw.replaceAll(fa[i], en[i]).replaceAll(ar[i], en[i]); }
    return int.tryParse(raw);
  }

  Future<void> addMemberLoan() async {
    var accounts = await AppDatabase.instance.accounts(widget.fundId);
    if(accounts.isEmpty){await AppDatabase.instance.defaultAccountId(widget.fundId);accounts=await AppDatabase.instance.accounts(widget.fundId);}
    final defaultId = accounts.first['id'] as int;
    if (!mounted) return;
    final principal = TextEditingController();
    final count = TextEditingController(text: '25');
    final interval = TextEditingController(text: '1');
    final note = TextEditingController();
    var date = DateTime.now();
    var accountId = defaultId;
    final ok = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AlertDialog(
        title: const Text('ثبت وام برای این عضو'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: principal, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'مبلغ وام به ${widget.currency}')),
          TextField(controller: count, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'تعداد اقساط')),
          TextField(controller: interval, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'فاصله اقساط به ماه')),
          TextField(controller: note, decoration: const InputDecoration(labelText: 'توضیحات')),
          DropdownButtonFormField<int>(value: accountId, decoration: const InputDecoration(labelText: 'حساب پرداخت وام'), items: accounts.map((a) => DropdownMenuItem(value: a['id'] as int, child: Text(a['name'] as String))).toList(), onChanged: (v) => setDialogState(() => accountId = v ?? accountId)),
          OutlinedButton(onPressed: () async { final picked = await showDatePicker(context: dialogContext, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100)); if (picked != null) setDialogState(() => date = picked); }, child: Text('تاریخ وام: ${jalali(date)}')),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')), FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('ثبت وام'))],
      ),
    ));
    final amount = _parseMoney(principal.text), installments = _parseMoney(count.text), months = _parseMoney(interval.text);
    if (ok == true) {
      if (amount == null || amount <= 0 || installments == null || installments <= 0 || months == null || months <= 0) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('مبلغ و تعداد اقساط را درست وارد کنید.')));
      } else {
        try {
          await AppDatabase.instance.addLoan(widget.fundId, widget.memberId, amount, date, installments, months, note.text.trim(), accountId: accountId);
          if (mounted) setState(() => revision++);
        } catch (error) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ثبت وام ناموفق بود: $error')));
        }
      }
    }
    principal.dispose(); count.dispose(); interval.dispose(); note.dispose();
  }

  Future<void> editCurrentLoan(Map<String, Object?> loan) async {
    final principal = TextEditingController(text: (loan['principal'] as num).toInt().toString());
    final note = TextEditingController(text: (loan['note'] as String?) ?? '');
    var date = DateTime.parse(loan['issued_at'] as String);
    final ok = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AlertDialog(
        title: Text('ویرایش وام شماره ${loan['id']}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: principal, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'اصل وام به ${widget.currency}')),
          TextField(controller: note, decoration: const InputDecoration(labelText: 'توضیحات')),
          OutlinedButton(onPressed: () async { final picked = await showDatePicker(context: dialogContext, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100)); if (picked != null) setDialogState(() => date = picked); }, child: Text('تاریخ وام: ${jalali(date)}')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')), FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('ذخیره'))],
      ),
    ));
    final amount = _parseMoney(principal.text);
    if (ok == true && amount != null) {
      try {
        await AppDatabase.instance.updateLoan(loan['id'] as int, principal: amount, issuedAt: date, note: note.text.trim());
        if (mounted) setState(() => revision++);
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ویرایش وام ناموفق بود: $error')));
      }
    }
    principal.dispose(); note.dispose();
  }


  Future<void> payCurrentLoan(Map<String,Object?> loan) async {
    final amount=TextEditingController();
    final remaining=(loan['remaining'] as num?)?.toInt()??0;
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:Text('پرداخت چند قسط • \${loan['id']}'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[Text('مانده وام: \${money(remaining,widget.currency)}'),TextField(controller:amount,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:'مبلغ پرداخت (حداکثر \${money(remaining,widget.currency)})'))]),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ثبت پرداخت'))],
    ));
    final value=_parseMoney(amount.text);amount.dispose();
    if(ok==true&&value!=null){try{await AppDatabase.instance.payLoanAmount(loan['id'] as int,value,DateTime.now());if(mounted)setState(()=>revision++);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
  }

  Future<void> deleteCurrentLoan(Map<String, Object?> loan) async {
    final ok = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('حذف کامل وام'),
      content: Text('وام شماره ${loan['id']} حذف شود؟ تمام اقساط و تراکنش پرداخت و بازپرداخت همین وام نیز به‌صورت یکپارچه حذف و گردش حساب اصلاح می‌شود.'),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')), FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('حذف و اصلاح حساب'))],
    ));
    if (ok == true) {
      try {
        await AppDatabase.instance.deleteLoan(loan['id'] as int);
        if (mounted) setState(() => revision++);
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('حذف وام ناموفق بود: $error')));
      }
    }
  }

  String _safeJalali(String? value) {
    if (value == null || value.isEmpty) return '';
    try {
      return jalali(DateTime.parse(value));
    } catch (_) {
      return value;
    }
  }

  Widget _metric(String title, int amount) => Card(
        child: ListTile(
          title: Text(title),
          trailing: Text(
            money(amount, widget.currency),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      );

  Future<void> editMemberTransaction(Map<String,Object?> row)async{
    const choices={'share':'سهم ماهانه','opening_share':'مانده قبلی سهم','share_out':'اصلاح کاهشی سهم','opening_saving':'مانده قبلی پس‌انداز','donation':'نذر حضرت مهدی','opening_loan':'مانده قبلی بدهی','saving_in':'واریز پس‌انداز','saving_out':'برداشت پس‌انداز','grant':'بلاعوض','grant_out':'اصلاح کاهشی بلاعوض','adjustment_in':'اصلاحیه افزایشی','adjustment_out':'اصلاحیه کاهشی'};
    var type=row['type'] as String;
    if(!choices.containsKey(type))type='share';
    final amount=TextEditingController(text:(row['amount'] as int).toString());
    final note=TextEditingController(text:(row['note'] as String?)??'');
    var date=DateTime.parse(row['date'] as String);
    final ok=await showDialog<bool>(context:context,builder:(dc)=>StatefulBuilder(builder:(dc,setStateDialog)=>AlertDialog(
      title:const Text('ویرایش تراکنش مالی'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButtonFormField<String>(initialValue:type,items:choices.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),onChanged:(v)=>setStateDialog(()=>type=v??type)),
        TextField(controller:amount,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:'مبلغ به ${widget.currency}')),
        TextField(controller:note,decoration:const InputDecoration(labelText:'توضیحات')),
        OutlinedButton(onPressed:()async{final picked=await showDatePicker(context:dc,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(picked!=null)setStateDialog(()=>date=picked);},child:Text('تاریخ: ${jalali(date)}')),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(dc,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(dc,true),child:const Text('ذخیره'))],
    )));
    final value=int.tryParse(amount.text.replaceAll(',','').replaceAll('٬','').trim());
    if(ok==true&&value!=null&&value>0){await AppDatabase.instance.updateTransaction(row['id'] as int,{'type':type,'amount':value,'date':date.toIso8601String(),'note':note.text.trim()});if(mounted)setState(()=>revision++);}
    amount.dispose();note.dispose();
  }

  Future<void> addFinancialEntry() async {
    final accountRows=await AppDatabase.instance.accounts(widget.fundId);
    int? selectedAccountId=accountRows.isEmpty?await AppDatabase.instance.defaultAccountId(widget.fundId):accountRows.first['id'] as int;
    final db=await AppDatabase.instance.database;
    final options=await db.rawQuery('SELECT i.*,l.id loan_id FROM installments i JOIN loans l ON l.id=i.loan_id WHERE l.fund_id=? AND l.member_id=? AND i.paid_amount<i.amount ORDER BY i.due_date',[widget.fundId,widget.memberId]);
    final paymentOptions=options.map((x)=>({...x,'remaining':(x['amount'] as int)-(x['paid_amount'] as int)})).toList();
    const choices={'share':'سهم ماهانه','share_out':'اصلاح کاهشی سهم','saving_in':'واریز پس‌انداز','saving_out':'برداشت پس‌انداز','grant':'بلاعوض جدید','grant_out':'اصلاح کاهشی بلاعوض','loan_payment':'پرداخت قسط وام'};
    int? installmentId;
    var type='share';
    final amount=TextEditingController();
    final note=TextEditingController();
    var date=DateTime.now();
    final ok=await showDialog<bool>(context:context,builder:(dialogContext)=>StatefulBuilder(builder:(dialogContext,setDialogState)=>AlertDialog(
      title:const Text('ثبت واریزی یا اصلاح مالی عضو'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButtonFormField<String>(initialValue:type,decoration:const InputDecoration(labelText:'نوع عملیات'),items:choices.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),onChanged:(v)=>setDialogState(()=>type=v??type)),
        DropdownButtonFormField<int>(initialValue:selectedAccountId,decoration:const InputDecoration(labelText:'حساب صندوق'),items:accountRows.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'] as String))).toList(),onChanged:(v)=>setDialogState(()=>selectedAccountId=v??selectedAccountId)),
        if(type=='loan_payment')DropdownButtonFormField<int>(initialValue:installmentId,decoration:const InputDecoration(labelText:'قسط وام'),items:paymentOptions.map((x)=>DropdownMenuItem(value:x['id'] as int,child:Text('وام ${x['loan_id']} • ${jalali(DateTime.parse(x['due_date'] as String))} • ${money(x['remaining'] as int,widget.currency)}'))).toList(),onChanged:(v)=>setDialogState(()=>installmentId=v)),
        TextField(controller:amount,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:'مبلغ به ${widget.currency}')),
        TextField(controller:note,decoration:const InputDecoration(labelText:'توضیحات')),
        OutlinedButton(onPressed:()async{final picked=await showDatePicker(context:dialogContext,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(picked!=null)setDialogState(()=>date=picked);},child:Text('تاریخ: ${jalali(date)}')),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:const Text('ثبت'))],
    )));
    var raw=amount.text.trim();const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';for(var i=0;i<10;i++){raw=raw.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}
    final value=int.tryParse(raw.replaceAll(',','').replaceAll('٬','').replaceAll(' ',''));
    if(ok==true&&value!=null&&value>0){
      if(type=='loan_payment'){
        final matches=paymentOptions.where((x)=>x['id']==installmentId).toList();
        if(matches.isNotEmpty&&value<=(matches.first['remaining'] as int))await AppDatabase.instance.payInstallment(installmentId!,value,date,accountId:selectedAccountId);
      }else{
        await AppDatabase.instance.addTransaction(fundId:widget.fundId,memberId:widget.memberId,accountId:selectedAccountId,type:type,amount:value,date:date,note:note.text.trim(),method:'ثبت از پرونده عضو');
      }
      if(mounted)setState(()=>revision++);
    }
    amount.dispose();note.dispose();
  }

  Future<void> edit(Map<String, Object?> member) async {
    final name = TextEditingController(text: member['name'] as String);
    final phone = TextEditingController(text: member['phone'] as String);
    final note = TextEditingController(text: member['note'] as String);
    final active = (member['active'] as int) == 1;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ویرایش عضو'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'نام')),
            TextField(controller: phone, decoration: const InputDecoration(labelText: 'تلفن')),
            TextField(controller: note, decoration: const InputDecoration(labelText: 'توضیحات')),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('انصراف'),
          ),
          TextButton(
            onPressed: () async {
              await AppDatabase.instance.updateMember(
                widget.memberId,
                {'active': active ? 0 : 1},
              );
              if (dialogContext.mounted) Navigator.pop(dialogContext, true);
            },
            child: Text(active ? 'غیرفعال‌سازی' : 'فعال‌سازی'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('ذخیره'),
          ),
        ],
      ),
    );

    if (ok == true) {
      await AppDatabase.instance.updateMember(widget.memberId, {
        'name': name.text.trim(),
        'phone': phone.text.trim(),
        'note': note.text.trim(),
      });
      if (mounted) setState(() => revision++);
    }
    name.dispose();
    phone.dispose();
    note.dispose();
  }
}
