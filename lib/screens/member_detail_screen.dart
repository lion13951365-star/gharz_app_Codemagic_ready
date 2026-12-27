import 'dart:convert';
import 'package:flutter/material.dart';

import '../data/app_database.dart';
import '../widgets/global_app_controls.dart';
import '../utils/formatters.dart';
import '../utils/jalali_date_picker.dart';
import '../utils/loan_totals.dart';
import '../utils/account_confirmation.dart';
import 'member_loans_screen.dart';
import '../widgets/payment_history_editor.dart';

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
  int? _parseMoney(String value){
  var raw=value.replaceAll(',','').replaceAll('٬','').replaceAll(' ','').replaceAll('٫','.');
  const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';
  for(var i=0;i<10;i++){raw=raw.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}
  return int.tryParse(raw);
}


  int revision = 0;
  void _globalRefresh(){if(mounted)setState(()=>revision++);}
  @override void initState(){super.initState();GlobalAppControls.dataRevision.addListener(_globalRefresh);}
  @override void dispose(){GlobalAppControls.dataRevision.removeListener(_globalRefresh);super.dispose();}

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
        final legacyLoans = data['legacyLoans'] as List<Map<String,Object?>>;
        final allLoans = <Map<String,Object?>>[...loans.map((loan)=>{...loan,'history_type':'app'}),...legacyLoans.map((loan)=>{...loan,'history_type':'legacy'})];
        final outstandingLoans = allLoans.where((loan)=>((loan['remaining'] as num?)?.toInt()??0)>0).toList();
        // اصل وام‌های جاری و همه سوابق قبلی، حتی وام‌های تسویه‌شده.
        final sourceLifetimeTotal = data['sourceLifetimeTotal'] as int?;
        final calculatedTotalLoanPrincipal = sourceLifetimeTotal == null
            ? totalMemberLoanPrincipal(allLoans)
            : sourceLifetimeTotal + loans.fold<int>(
                0, (sum, loan) => sum + ((loan['principal'] as num?)?.toInt() ?? 0),
              );
        final currentLoanDebt = totalMemberLoanOutstanding(allLoans);
        final activeLoanPrincipal=allLoans.where((loan)=>((loan['remaining'] as num?)?.toInt()??0)>0).fold<int>(0,(sum,loan)=>sum+((loan['principal'] as num?)?.toInt()??((loan['remaining'] as num?)?.toInt()??0)));
        final storedSettledPrevious=legacyLoans.where((loan)=>
          loan['record_kind']=='legacy_settled'&&((loan['loan_label']??'').toString().contains('قبلی'))
        ).fold<int>(0,(sum,loan)=>sum+((loan['principal'] as num?)?.toInt()??0));
        final sourceSettledPrevious=(data['sourceSettledPreviousTotal'] as int?)??0;
        final settledPreviousTotal=storedSettledPrevious>sourceSettledPrevious?storedSettledPrevious:sourceSettledPrevious;
        final totalLoanPrincipal=calculatedTotalLoanPrincipal>(activeLoanPrincipal+settledPreviousTotal)
            ? calculatedTotalLoanPrincipal
            : activeLoanPrincipal+settledPreviousTotal;
        final settledLoanPrincipal=(totalLoanPrincipal-activeLoanPrincipal)
            .clamp(0,1<<60).toInt();
        final lateInstallments=(data['lateInstallments'] as int?)??0;
        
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
              if((member['exit_status'] as num?)?.toInt()!=1)
                IconButton(
                  tooltip:'ثبت انصراف عضو و استرداد مانده',
                  onPressed:()=>withdrawMember(member),
                  icon:const Icon(Icons.person_remove_alt_1_outlined),
                ),
            ],
          ),
          body: ListView(padding:const EdgeInsets.all(16),children:[
            Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(member['name'] as String,style:Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.bold)),const SizedBox(height:10),_detailLine('کد عضویت',member['code']?.toString()??'—'),_detailLine('شماره تماس',(member['phone'] as String?)?.isNotEmpty==true?member['phone'] as String:'ثبت نشده'),_detailLine('تاریخ عضویت',jalali(DateTime.parse(member['joined_at'] as String))),_detailLine('وضعیت',(member['exit_status'] as num?)?.toInt()==1?'انصرافی':(member['active'] as int)==1?'فعال':'غیرفعال'),if((member['exit_status'] as num?)?.toInt()==1&&((member['exited_at'] as String?)??'').isNotEmpty)_detailLine('تاریخ انصراف',jalali(DateTime.parse(member['exited_at'] as String)))]))),
            const SizedBox(height:12),const Text('خلاصه وضعیت مالی عضو',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),const SizedBox(height:6),
            _metric('سهم',(totals['share']??0)+(totals['opening_share']??0)-(totals['share_out']??0),'share',transactions,loans,outstandingLoans),
            _metric('پس‌انداز',(totals['opening_saving']??0)+(totals['saving_in']??0)-(totals['saving_out']??0),'saving',transactions,loans,outstandingLoans),
            _metric('بلاعوض',(totals['grant']??0)-(totals['grant_out']??0),'grant',transactions,loans,outstandingLoans),
            _metric('وام',totalLoanPrincipal,'loan',transactions,allLoans,outstandingLoans,memberName:member['name'] as String,
              subtitle:'مانده بدهی فعلی: ${money(currentLoanDebt,widget.currency)} • معوق: ${faDigits(lateInstallments.toString())} قسط'),
            Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(children:[_detailLine('مجموع اصل وام‌های فعال',money(activeLoanPrincipal,widget.currency)),_detailLine('مجموع وام‌های تسویه‌شده تا امروز',money(settledLoanPrincipal,widget.currency)),_detailLine('مجموع کل وام‌های دریافتی',money(totalLoanPrincipal,widget.currency))]))),
            Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text((member['exit_status'] as num?)?.toInt()==1?'سوابق وام عضو انصرافی':'وام‌ها و بازپرداخت‌های عضو',style:const TextStyle(fontSize:17,fontWeight:FontWeight.bold)),
                const SizedBox(height:8),
                if(allLoans.isEmpty)const Text('برای این عضو سابقه وامی ثبت نشده است.'),
                ...allLoans.map(_loanCard),
              ]))),
            const SizedBox(height:8),const Card(child:ListTile(leading:Icon(Icons.info_outline),title:Text('مشاهده جزئیات'),subtitle:Text('برای دیدن گردش‌ها و ریزاطلاعات، بخش موردنظر را انتخاب کنید.'))),
          ]),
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
    final legacyLoanHistory = legacyLoans.map((row){
      final issue=parseLegacyDate(row['issued_at_raw'] as String?);
      final principal=(row['principal'] as num?)?.toInt()??0;
      final remaining=(row['remaining'] as num?)?.toInt()??0;
      var parsedDates=0;
      var overdue=0;
      final label=(row['loan_label']??'').toString();
      final isMainLegacy=label.startsWith('وام اصلی')||label.startsWith('اصلی');
      if(remaining>0&&isMainLegacy&&issue!=null){
        overdue=legacyOverdueDueDates(issueDate:issue,principal:principal,remaining:remaining,asOf:DateTime.now()).length;
      }else if(remaining>0){
        try{
          final schedule=jsonDecode((row['schedule_json'] as String?)??'[]');
          if(schedule is List){
            for(final raw in schedule){
              if(raw is! Map)continue;
              final due=raw['due'] is Map && raw['due']['date']!=null ? parseLegacyDate(raw['due']['date'].toString()) : parseLegacyDate(raw['due']?.toString());
              if(due==null)continue;
              parsedDates++;
              final paid=raw['paid'] is Map && raw['paid']['date']!=null ? parseLegacyDate(raw['paid']['date'].toString()) : parseLegacyDate(raw['paid']?.toString());
              final rawAmount=raw['amount'];
              final factor=raw['unit']=='toman'?1:1000;
              final amount=(rawAmount is num?rawAmount.toInt():_parseMoney(rawAmount?.toString()??'')??0)*factor;
              final paidAmount=(raw['paid_amount'] as num?)?.toInt()??(paid==null?0:amount);
              if(paidAmount<amount&&due.isBefore(DateTime.now()))overdue++;
            }
          }
        }catch(_){}
        if(parsedDates==0&&issue!=null){
          overdue=legacyOverdueDueDates(issueDate:issue,principal:principal,remaining:remaining,asOf:DateTime.now()).length;
        }
      }
      return {...row,'remaining':remaining,'overdue_count':overdue,'history_type':'legacy'};
    }).toList();

    // وام‌های تسویه‌شده‌ای که در اکسل ستون مانده ندارند، در فهرست وام‌های باز نیستند؛
    // اما باید از ردیف‌های خام فایل اولیه در مجموع عمر وام‌ها محاسبه شوند.
    int? sourceLifetimeTotal;
    var sourceSettledPreviousTotal=0;
    final batches = await db.query(
      'import_batches',
      where: 'source_key=?',
      whereArgs: ['fund-imam-hasan-1405-v1'],
      limit: 1,
    );
    if (batches.isNotEmpty) {
      final sourceRows = await db.query(
        'imported_source_rows',
        where: 'batch_id=? AND row_number=0',
        whereArgs: [batches.first['id']],
      );
      for (final sourceRow in sourceRows) {
        try {
          final payload = jsonDecode(sourceRow['cells_json'] as String);
          if (payload is! Map || payload['name'] == null || payload['summary'] is! Map) continue;
          final payloadName=payload['name'].toString()
              .replaceAll(RegExp(r'\s*\(\s*\d+\s*سهم\s*\)'), '').trim();
          if (normalizeLoanMemberName(payloadName) ==
              normalizeLoanMemberName(member['name'] as String)) {
            final source=Map.from(payload);
            sourceLifetimeTotal = sourceLifetimeLoanTotal(source);
            sourceSettledPreviousTotal=sourceSettledPreviousLoanTotal(source);
            break;
          }
        } catch (_) {}
      }
    }
    // تعداد معوقات وام‌های جدید مستقیماً از جدول اقساط واقعی خوانده می‌شود.
    var lateInstallments=0;
    final asOf=DateTime.now();
    for(final loan in loans){
      final installments=loan['installments'] as List<Map<String,Object?>>? ?? const [];
      for(final installment in installments){
        final due=DateTime.tryParse(installment['due_date'] as String? ?? '');
        final amount=(installment['amount'] as num?)?.toInt()??0;
        final paid=(installment['paid_amount'] as num?)?.toInt()??0;
        if(due!=null&&due.isBefore(asOf)&&amount>paid)lateInstallments++;
      }
    }
    for(final loan in legacyLoanHistory){lateInstallments+=(loan['overdue_count'] as int?)??0;}

    return {
      'member': member,
      'transactions': transactionRows,
      'totals': totals,
      'loans': loans,
      'legacyLoans': legacyLoanHistory,
      'sourceLifetimeTotal': sourceLifetimeTotal,
      'sourceSettledPreviousTotal': sourceSettledPreviousTotal,
      'lateInstallments': lateInstallments,
    };
  }

  Widget _loanCard(Map<String,Object?> loan){
    final isLegacy=loan['history_type']=='legacy';
    final principal=(loan['principal'] as num?)?.toInt()??0;
    final remaining=(loan['remaining'] as num?)?.toInt()??0;
    final date=isLegacy?parseLegacyDate(loan['issued_at_raw'] as String?):parseLegacyDate(loan['issued_at'] as String?);
    final installments=loan['installments'] as List<Map<String,Object?>>? ?? const [];
    final defaultPayment=installments.where((i)=>(i['amount'] as num).toInt()>(i['paid_amount'] as num).toInt()).map((i)=>(i['amount'] as num).toInt()-(i['paid_amount'] as num).toInt()).firstOrNull??remaining;
    final overdue=isLegacy?(loan['overdue_count'] as int?)??0:installments.where((i){final due=DateTime.tryParse(i['due_date'] as String? ?? '');return due!=null&&due.isBefore(DateTime.now())&&(i['paid_amount'] as num)<(i['amount'] as num);}).length;
    return Card(child:ExpansionTile(
      leading:Icon(Icons.account_balance_wallet_outlined,color:remaining>0?Colors.teal:Colors.grey),
      title:Text(isLegacy?(loan['loan_label'] as String? ?? 'وام قبلی شماره ${loan['id']}'):'وام شماره ${loan['id']}',style:const TextStyle(fontWeight:FontWeight.bold)),
      subtitle:Text('اصل: ${money(principal,widget.currency)} • مانده: ${money(remaining,widget.currency)}\\nتاریخ: ${date==null?'ثبت نشده':jalali(date)} • معوق: ${faDigits(overdue.toString())} قسط'),
      trailing:PopupMenuButton<String>(onSelected:(v){if(isLegacy){if(v=='pay')payLegacyLoan(loan);if(v=='settle')settleMemberLoan(loan);if(v=='edit')editLegacyLoan(loan);if(v=='delete')deleteLegacyLoan(loan);}else{if(v=='pay')payCurrentLoan(loan);if(v=='settle')settleMemberLoan(loan);if(v=='edit')editCurrentLoan(loan);if(v=='delete')deleteCurrentLoan(loan);}},itemBuilder:(_)=>const [PopupMenuItem(value:'pay',child:Text('ثبت پرداخت')),PopupMenuItem(value:'settle',child:Text('تسویه وام')),PopupMenuItem(value:'edit',child:Text('ویرایش وام')),PopupMenuItem(value:'delete',child:Text('حذف وام'))]),
      children:[
        _detailLine('اصل وام',money(principal,widget.currency)),
        _detailLine('مانده بدهی',money(remaining,widget.currency)),
        _detailLine('اقساط معوق','${faDigits(overdue.toString())} قسط'),
        if(!isLegacy&&remaining>0)_memberLoanPaymentPanel(loan,defaultPayment,remaining),
        if(!isLegacy)...installments.map((i){final amount=(i['amount'] as num).toInt(),paid=(i['paid_amount'] as num).toInt();final due=DateTime.parse(i['due_date'] as String);return ListTile(title:Text('قسط ${jalali(due)}'),subtitle:Text('${money(paid,widget.currency)} از ${money(amount,widget.currency)}'),trailing:paid<amount?const Icon(Icons.hourglass_bottom):const Icon(Icons.check_circle,color:Colors.green));}),
      ],
    ));
  }

  Widget _memberLoanPaymentPanel(Map<String,Object?> loan,int defaultPayment,int remaining){
    final amount=TextEditingController(text:groupedNumber(defaultPayment>remaining?remaining:defaultPayment));
    var affectAccount=true;
    var paymentDate=DateTime.now();
    return StatefulBuilder(builder:(context,setPanelState)=>Padding(
      padding:const EdgeInsets.fromLTRB(14,12,14,16),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('پرداخت اقساط',style:TextStyle(fontSize:16,fontWeight:FontWeight.bold)),
        const SizedBox(height:8),
        TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ پرداخت به ${widget.currency}',helperText:'مبلغ پیش‌فرض برابر مانده اولین قسط پرداخت‌نشده است؛ قابل تغییر است.')),
        const SizedBox(height:6),
        OutlinedButton.icon(onPressed:()async{final picked=await showJalaliDatePicker(context:context,initialDate:paymentDate,firstDate:DateTime(2000),lastDate:DateTime(2100));if(picked!=null)setPanelState(()=>paymentDate=picked);},icon:const Icon(Icons.calendar_month),label:Text('تاریخ پرداخت: ${jalali(paymentDate)}')),
        CheckboxListTile(contentPadding:EdgeInsets.zero,value:affectAccount,onChanged:(v)=>setPanelState(()=>affectAccount=v??true),title:const Text('تأثیر در موجودی حساب صندوق')),
        SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:()async{
          final value=_parseMoney(amount.text);
          if(value==null||value<=0||value>remaining){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('مبلغ باید بیشتر از صفر و حداکثر ${money(remaining,widget.currency)} باشد.')));return;}
          final accountId=await _chooseFundAccount();if(accountId==null)return;
          if(affectAccount){final approved=await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:accountId,amount:value,incoming:true,currency:widget.currency,title:'تأیید دریافت بازپرداخت وام عضو');if(!approved)return;}
          try{await AppDatabase.instance.payLoanRecord(source:'standard',id:loan['id'] as int,amount:value,date:paymentDate,accountId:accountId,affectAccountBalance:affectAccount);if(mounted)setState(()=>revision++);}
          catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('ثبت پرداخت ناموفق بود: $e')));}
        },icon:const Icon(Icons.save),label:const Text('ثبت پرداخت اقساط'))),
      ]),
    ));
  }
  Future<int?> _chooseFundAccount()async{
    var accounts=await AppDatabase.instance.accounts(widget.fundId);
    if(accounts.isEmpty){await AppDatabase.instance.defaultAccountId(widget.fundId);accounts=await AppDatabase.instance.accounts(widget.fundId);}
    if(!mounted||accounts.isEmpty)return null;
    var selected=accounts.first['id'] as int;
    return showDialog<int>(context:context,builder:(c)=>StatefulBuilder(builder:(c,setS)=>AlertDialog(
      title:const Text('انتخاب حساب صندوق'),
      content:DropdownButtonFormField<int>(value:selected,decoration:const InputDecoration(labelText:'حساب مورد استفاده'),items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'].toString()))).toList(),onChanged:(v)=>setS(()=>selected=v??selected)),
      actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,selected),child:const Text('تأیید'))],
    )));
  }
  Future<void> payInstallmentFromMember(Map<String,Object?> row)async{final accountId=await _chooseFundAccount();if(accountId==null)return;final amount=TextEditingController(text:groupedNumber((row['amount'] as num).toInt()-(row['paid_amount'] as num).toInt()));final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('پرداخت قسط'),content:TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ به ${widget.currency}')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ثبت'))]));final value=_parseMoney(amount.text);amount.dispose();if(ok==true&&value!=null){final approved=await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:accountId,amount:value,incoming:true,currency:widget.currency,title:'تأیید دریافت قسط عضو');if(!approved)return;try{await AppDatabase.instance.payLoanRecord(source:'standard',id:row['loan_id'] as int,installmentId:row['id'] as int,amount:value,date:DateTime.now(),accountId:accountId);if(mounted)setState(()=>revision++);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}}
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
          TextField(controller: principal, keyboardType: TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()], decoration: InputDecoration(labelText: 'مبلغ وام به ${widget.currency}')),
          TextField(controller: count, keyboardType: TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()], decoration: const InputDecoration(labelText: 'تعداد اقساط')),
          TextField(controller: interval, keyboardType: TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()], decoration: const InputDecoration(labelText: 'فاصله اقساط به ماه')),
          TextField(controller: note, decoration: const InputDecoration(labelText: 'توضیحات')),
          DropdownButtonFormField<int>(value: accountId, decoration: const InputDecoration(labelText: 'حساب پرداخت وام'), items: accounts.map((a) => DropdownMenuItem(value: a['id'] as int, child: Text(a['name'] as String))).toList(), onChanged: (v) => setDialogState(() => accountId = v ?? accountId)),
          OutlinedButton(onPressed: () async { final picked = await showJalaliDatePicker(context: dialogContext, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100)); if (picked != null) setDialogState(() => date = picked); }, child: Text('تاریخ وام: ${jalali(date)}')),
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
          final approved=await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:accountId,amount:amount,incoming:false,currency:widget.currency,title:'تأیید پرداخت وام به عضو');if(!approved)return;await AppDatabase.instance.addLoan(widget.fundId, widget.memberId, amount, date, installments, months, note.text.trim(), accountId: accountId);
          if (mounted) setState(() => revision++);
        } catch (error) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ثبت وام ناموفق بود: $error')));
        }
      }
    }
    principal.dispose(); count.dispose(); interval.dispose(); note.dispose();
  }

  Future<void> editLegacyLoan(Map<String,Object?> loan)async{
    final principal=TextEditingController(text:((loan['principal'] as num?)?.toInt()??0).toString());final remaining=TextEditingController(text:((loan['remaining'] as num?)?.toInt()??0).toString());final note=TextEditingController(text:(loan['guarantor_name'] as String?)??'');var date=parseLegacyDate(loan['issued_at_raw'] as String?)??DateTime.now();
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,setS)=>AlertDialog(title:const Text('ویرایش وام'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:principal,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'اصل وام (${widget.currency})')),TextField(controller:remaining,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مانده بدهی (${widget.currency})')),TextField(controller:note,decoration:const InputDecoration(labelText:'توضیحات')),TextButton(onPressed:()async{final d=await showJalaliDatePicker(context:c,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(d!=null)setS(()=>date=d);},child:Text('تاریخ وام: ${jalali(date)}'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ذخیره'))])));
    final p=_parseMoney(principal.text),r=_parseMoney(remaining.text);if(ok==true&&p!=null&&r!=null){try{await AppDatabase.instance.updateLoanRecord(source:'member_legacy',id:loan['id'] as int,borrowerName:(loan['borrower_name']??'').toString(),principal:p,remaining:r,issuedAt:date,note:note.text);if(mounted)setState(()=>revision++);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}principal.dispose();remaining.dispose();note.dispose();
  }
  Future<void> payLegacyLoan(Map<String,Object?> loan)async{final accountId=await _chooseFundAccount();if(accountId==null)return;final amount=TextEditingController();final remaining=(loan['remaining'] as num?)?.toInt()??0;final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('دریافت قسط وام'),content:Column(mainAxisSize:MainAxisSize.min,children:[Text('مانده وام: ${money(remaining,widget.currency)}'),TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ دریافتی (حداکثر ${money(remaining,widget.currency)})'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ثبت پرداخت'))]));final value=_parseMoney(amount.text);amount.dispose();if(ok==true&&value!=null){try{await AppDatabase.instance.payLoanRecord(source:'member_legacy',id:loan['id'] as int,amount:value,date:DateTime.now(),accountId:accountId);if(mounted)setState(()=>revision++);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}}
  Future<void> deleteLegacyLoan(Map<String,Object?> loan)async{final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('حذف وام'),content:Text('وام «${loan['loan_label']??'وام قبلی'}» حذف شود؟'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حذف'))]));if(ok==true){await AppDatabase.instance.deleteLoanRecord(source:'member_legacy',id:loan['id'] as int);if(mounted)setState(()=>revision++);}}

  Future<void> editCurrentLoan(Map<String, Object?> loan) async {
    final principal = TextEditingController(text: (loan['principal'] as num).toInt().toString());
    final note = TextEditingController(text: (loan['note'] as String?) ?? '');
    var date = DateTime.parse(loan['issued_at'] as String);
    final ok = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AlertDialog(
        title: Text('ویرایش وام شماره ${loan['id']}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: principal, keyboardType: TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()], decoration: InputDecoration(labelText: 'اصل وام به ${widget.currency}')),
          TextField(controller: note, decoration: const InputDecoration(labelText: 'توضیحات')),
          OutlinedButton(onPressed: () async { final picked = await showJalaliDatePicker(context: dialogContext, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100)); if (picked != null) setDialogState(() => date = picked); }, child: Text('تاریخ وام: ${jalali(date)}')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')), FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('ذخیره'))],
      ),
    ));
    final amount = _parseMoney(principal.text);
    if (ok == true && amount != null) {
      try {
        await AppDatabase.instance.updateLoanRecord(source:'standard',id:loan['id'] as int,principal:amount,remaining:(loan['remaining'] as num?)?.toInt()??0,issuedAt:date,note:note.text.trim());
        if (mounted) setState(() => revision++);
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ویرایش وام ناموفق بود: $error')));
      }
    }
    principal.dispose(); note.dispose();
  }


  Future<void> settleMemberLoan(Map<String,Object?> loan)async{
    final accountId=await _chooseFundAccount();if(accountId==null)return;
    final remaining=(loan['remaining'] as num?)?.toInt()??0;
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('تسویه کامل وام'),content:Text('مانده ${money(remaining,widget.currency)} به‌عنوان بازپرداخت کامل ثبت شود؟'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('تأیید تسویه'))]));
    if(ok==true){try{await AppDatabase.instance.settleLoanRecord(source:loan['history_type']=='legacy'?'member_legacy':'standard',id:loan['id'] as int,date:DateTime.now(),accountId:accountId);if(mounted)setState(()=>revision++);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تسویه وام انجام نشد: $e')));}}
  }

  Future<void> payCurrentLoan(Map<String, Object?> loan) async {
    final accountId = await _chooseFundAccount();
    if (accountId == null) return;
    final amount = TextEditingController();
    final remaining = (loan['remaining'] as num?)?.toInt() ?? 0;
    var paymentDate = DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setDialogState) => AlertDialog(
          title: Text('ثبت بازپرداخت وام شماره ${loan['id']}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('مانده وام: ${money(remaining, widget.currency)}'),
            TextField(controller: amount, keyboardType: TextInputType.number, inputFormatters: [ThousandsSeparatorInputFormatter()], decoration: InputDecoration(labelText: 'مبلغ پرداخت (حداکثر ${money(remaining, widget.currency)})')),
            OutlinedButton(onPressed: () async {
              final picked = await showJalaliDatePicker(context: c, initialDate: paymentDate, firstDate: DateTime(2000), lastDate: DateTime(2100));
              if (picked != null) setDialogState(() => paymentDate = picked);
            }, child: Text('تاریخ بازپرداخت: ${jalali(paymentDate)}')),
          ]),
          actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('انصراف')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ثبت پرداخت'))],
        ),
      ),
    );
    final value = _parseMoney(amount.text);
    amount.dispose();
    if (ok == true && value != null && value > 0) {
      final approved = await confirmAccountMovement(context: context, fundId: widget.fundId, accountId: accountId, amount: value, incoming: true, currency: widget.currency, title: 'تأیید ثبت بازپرداخت وام عضو');
      if (!approved) return;
      try {
        await AppDatabase.instance.payLoanRecord(source: 'standard', id: loan['id'] as int, amount: value, date: paymentDate, accountId: accountId);
        if (mounted) setState(() => revision++);
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ثبت بازپرداخت وام ناموفق بود: $e')));
      }
    }
  }
  Future<void> deleteCurrentLoan(Map<String, Object?> loan) async {
    final ok = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('حذف کامل وام'),
      content: Text('وام شماره ${loan['id']} حذف شود؟ تمام اقساط و تراکنش پرداخت و بازپرداخت همین وام نیز به‌صورت یکپارچه حذف و گردش حساب اصلاح می‌شود.'),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')), FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('حذف و اصلاح حساب'))],
    ));
    if (ok == true) {
      try {
        await AppDatabase.instance.deleteLoanRecord(source:'standard',id:loan['id'] as int);
        if (mounted) setState(() => revision++);
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('حذف وام ناموفق بود: $error')));
      }
    }
  }

  Widget _detailLine(String label,String value)=>Padding(padding:const EdgeInsets.symmetric(vertical:3),child:Row(children:[SizedBox(width:112,child:Text(label,style:const TextStyle(color:Colors.grey))),Expanded(child:Text(value,style:const TextStyle(fontWeight:FontWeight.w600)))]));
  Widget _metric(String title,int amount,String section,List<Map<String,Object?>> transactions,List<Map<String,Object?>> loans,List<Map<String,Object?>> outstandingLoans,{String? subtitle,String memberName='عضو'})=>Card(child:InkWell(borderRadius:BorderRadius.circular(18),onTap:()=>_openSection(section,title,transactions,loans,outstandingLoans,memberName),child:Padding(padding:const EdgeInsets.symmetric(horizontal:16,vertical:15),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Row(children:[Expanded(child:Text(title,style:const TextStyle(fontWeight:FontWeight.w700,fontSize:16))),Text(money(amount,widget.currency),style:const TextStyle(fontWeight:FontWeight.w900,fontSize:16)),const SizedBox(width:8),const Icon(Icons.chevron_left,color:Colors.grey)]),if(subtitle!=null)...[const SizedBox(height:6),Text(subtitle,style:const TextStyle(color:Colors.grey,fontSize:12))]]))));
  Future<void> _openSection(String section,String title,List<Map<String,Object?>> transactions,List<Map<String,Object?>> loans,List<Map<String,Object?>> outstandingLoans,String memberName)async{
    if(section=='loan'){
      await Navigator.push(context,MaterialPageRoute(builder:(_)=>MemberLoansScreen(
        fundId:widget.fundId,memberId:widget.memberId,
        memberName: memberName,
        currency:widget.currency,loans:loans,
      )));
      if(mounted)setState(()=>revision++);
      return;
    }
    const types={'share':{'share','opening_share','share_out'},'saving':{'opening_saving','saving_in','saving_out'},'grant':{'grant','grant_out','donation'},'loan':{'loan_given','loan_payment'}};
    final rows=transactions.where((r)=>(types[section]??{}).contains(r['type'])).toList();
    if(section=='share'){
            final suggested=await AppDatabase.instance.shareAmountForDate(widget.fundId,DateTime.now());
      final history=rows.where((r)=>r['type']=='share').toList();
      await Navigator.push(context,MaterialPageRoute(builder:(_)=>Scaffold(
        appBar:AppBar(title:const Text('سابقه و ثبت سهم ماهانه')),
        body:ListView(padding:const EdgeInsets.all(12),children:[
          PaymentHistoryEditor(
            fundId:widget.fundId,
            memberId:widget.memberId,
            title:'واریزی‌های سهم ماهانه',
            currency:widget.currency,
            suggestedAmount:suggested,
            history:history,
            onSave:(amount,date,accountId,affect)async{await AppDatabase.instance.addTransaction(
              fundId:widget.fundId,memberId:widget.memberId,accountId:accountId,type:'share',amount:amount,date:date,
              note:'واریز سهم ماهانه',method:'ثبت از پرونده عضو',affectAccountBalance:affect,
            );},
            onDelete:(row,affectAccountBalance)async{await AppDatabase.instance.deleteTransaction((row['id'] as num).toInt(),affectAccountBalance:affectAccountBalance);if(mounted)setState(()=>revision++);},
          ),
        ]),
      )));
      if(mounted)setState(()=>revision++);
      return;
    }
    await Navigator.push(context,MaterialPageRoute(builder:(pageContext)=>Scaffold(
      appBar:AppBar(title:Text('جزئیات $title')),
      body:section=='loan'?ListView(padding:const EdgeInsets.all(12),children:[
        if(loans.isEmpty)const ListTile(title:Text('سابقه وامی ثبت نشده است')),
        ...loans.map(_loanCard),
      ]):rows.isEmpty?const Center(child:Text('گردشی برای این بخش ثبت نشده است.')):ListView.separated(
        padding:const EdgeInsets.all(12),itemCount:rows.length,separatorBuilder:(_,__)=>const Divider(height:1),
        itemBuilder:(ctx,i){final r=rows[i];return Card(child:ListTile(
          title:Text(labels[r['type']]??r['type'] as String,style:const TextStyle(fontWeight:FontWeight.w600)),
          subtitle:Text(jalali(DateTime.parse(r['date'] as String))),
          trailing:Row(mainAxisSize:MainAxisSize.min,children:[Text(money(r['amount'] as int,widget.currency),style:const TextStyle(fontWeight:FontWeight.bold)),IconButton(tooltip:'ویرایش تراکنش',visualDensity:VisualDensity.compact,icon:const Icon(Icons.edit_outlined,size:20),onPressed:(){Navigator.pop(ctx);editMemberTransaction(r);}),IconButton(tooltip:'حذف تراکنش',visualDensity:VisualDensity.compact,icon:const Icon(Icons.delete_outline,color:Colors.redAccent,size:20),onPressed:()async{final ok=await showDialog<bool>(context:ctx,builder:(dc)=>AlertDialog(title:const Text('حذف تراکنش عضو'),content:const Text('این ثبت مالی حذف شود و مانده حساب و عضو اصلاح گردد؟'),actions:[TextButton(onPressed:()=>Navigator.pop(dc,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(dc,true),child:const Text('حذف'))]));if(ok==true){await AppDatabase.instance.deleteTransaction((r['id'] as num).toInt());if(ctx.mounted)Navigator.pop(ctx);if(mounted)setState(()=>revision++);}})]),
          onTap:(){Navigator.pop(ctx);editMemberTransaction(r);},
        ));},
      ),
    )));
  }

  Future<void> editMemberTransaction(Map<String,Object?> row)async{
    const choices={'share':'سهم ماهانه','opening_share':'مانده قبلی سهم','share_out':'اصلاح کاهشی سهم','opening_saving':'مانده قبلی پس‌انداز','donation':'نذر حضرت مهدی','opening_loan':'مانده قبلی بدهی','saving_in':'واریز پس‌انداز','saving_out':'برداشت پس‌انداز','grant':'بلاعوض','grant_out':'اصلاح کاهشی بلاعوض','adjustment_in':'اصلاحیه افزایشی','adjustment_out':'اصلاحیه کاهشی'};
    var type=row['type'] as String;
    if(!choices.containsKey(type))type='share';
    final amount=TextEditingController(text:(row['amount'] as int).toString());
    final note=TextEditingController(text:(row['note'] as String?)??'');
    var date=DateTime.parse(row['date'] as String);
    var affectAccountBalance=true;
    final accounts=await AppDatabase.instance.accounts(widget.fundId);
    var accountId=(row['account_id'] as num?)?.toInt()??(accounts.isEmpty?null:accounts.first['id'] as int);
    final ok=await showDialog<bool>(context:context,builder:(dc)=>StatefulBuilder(builder:(dc,setStateDialog)=>AlertDialog(
      title:const Text('ویرایش تراکنش مالی'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButtonFormField<String>(initialValue:type,items:choices.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),onChanged:(v)=>setStateDialog(()=>type=v??type)),
        TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ به ${widget.currency}')),
        if(affectAccountBalance&&accounts.isNotEmpty)DropdownButtonFormField<int>(initialValue:accountId,decoration:const InputDecoration(labelText:'حساب اثر اصلاح'),items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'].toString()))).toList(),onChanged:(v)=>setStateDialog(()=>accountId=v??accountId)),
        CheckboxListTile(value:affectAccountBalance,contentPadding:EdgeInsets.zero,title:const Text('اصلاح دفتر بدون تغییر موجودی حساب'),subtitle:const Text('خاموش باشد، فقط سابقه عضو اصلاح می‌شود و موجودی بانکی تغییر نمی‌کند.'),onChanged:(v)=>setStateDialog(()=>affectAccountBalance=v??false)),
        TextField(controller:note,decoration:const InputDecoration(labelText:'توضیحات')),
        OutlinedButton(onPressed:()async{final picked=await showJalaliDatePicker(context:dc,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(picked!=null)setStateDialog(()=>date=picked);},child:Text('تاریخ: ${jalali(date)}')),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(dc,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(dc,true),child:const Text('ذخیره'))],
    )));
    final value=_parseMoney(amount.text);
    if(ok==true&&value!=null&&value>0){
      if(affectAccountBalance){final approved=await showDialog<bool>(context:context,builder:(dc)=>AlertDialog(title:const Text('تأیید اصلاح حساب'),content:Text('حساب اثر اصلاح: '+(accounts.firstWhere((a)=>(a['id'] as num).toInt()==accountId)['name'].toString())+'\\nبا تأیید، فقط اختلاف مبلغ جدید و قبلی در حساب اعمال می‌شود.'),actions:[TextButton(onPressed:()=>Navigator.pop(dc,false),child:const Text('بازگشت')),FilledButton(onPressed:()=>Navigator.pop(dc,true),child:const Text('تأیید اصلاح'))]));if(approved!=true){amount.dispose();note.dispose();return;}}
      await AppDatabase.instance.updateTransaction(row['id'] as int,{'type':type,'amount':value,'date':date.toIso8601String(),'note':note.text.trim(),'account_id':affectAccountBalance?accountId:row['account_id'],'skip_account_balance_update':!affectAccountBalance});if(mounted)setState(()=>revision++);
    }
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
        TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ به ${widget.currency}')),
        TextField(controller:note,decoration:const InputDecoration(labelText:'توضیحات')),
        OutlinedButton(onPressed:()async{final picked=await showJalaliDatePicker(context:dialogContext,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(picked!=null)setDialogState(()=>date=picked);},child:Text('تاریخ: ${jalali(date)}')),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:const Text('ثبت'))],
    )));
    var raw=amount.text.trim();const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';for(var i=0;i<10;i++){raw=raw.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}
    final value=_parseMoney(raw);
    if(ok==true&&value!=null&&value>0){
      if(selectedAccountId==null){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('ابتدا حساب بانکی را انتخاب کنید')));return;}
      final incoming={'share','saving_in','grant','loan_payment'}.contains(type);final approved=await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:selectedAccountId!,amount:value,incoming:incoming,currency:widget.currency,title:incoming?'تأیید واریز عضو و تغییر موجودی حساب':'تأیید برداشت عضو و تغییر موجودی حساب');if(!approved)return;
      if(type=='loan_payment'){
        final matches=paymentOptions.where((x)=>x['id']==installmentId).toList();
        if(matches.isNotEmpty&&value<=(matches.first['remaining'] as int))await AppDatabase.instance.payLoanRecord(source:'standard',id:matches.first['loan_id'] as int,installmentId:installmentId!,amount:value,date:date,accountId:selectedAccountId);
      }else{
        await AppDatabase.instance.addTransaction(fundId:widget.fundId,memberId:widget.memberId,accountId:selectedAccountId,type:type,amount:value,date:date,note:note.text.trim(),method:'ثبت از پرونده عضو');
      }
      if(mounted)setState(()=>revision++);
    }
    amount.dispose();note.dispose();
  }


  Future<void> withdrawMember(Map<String,Object?> member)async{
    try{
      var accounts=await AppDatabase.instance.accounts(widget.fundId);if(accounts.isEmpty){await AppDatabase.instance.defaultAccountId(widget.fundId);accounts=await AppDatabase.instance.accounts(widget.fundId);}
      var accountId=accounts.first['id'] as int;
      final preview=await AppDatabase.instance.memberExitPreview(widget.fundId,widget.memberId);
      if(!mounted)return;
      final debt=(preview['current_debt']??0)+(preview['legacy_debt']??0);
      final fmt=(int value)=>money(value,widget.currency);
      final ok=await showDialog<bool>(context:context,builder:(dc)=>AlertDialog(
        title:const Text('انصراف عضو از صندوق'),
        content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('با ثبت انصراف، عضو از فهرست اعضای جاری خارج می‌شود و سوابق مالی و وام‌های او حفظ خواهد شد.'),
          const SizedBox(height:10),
          _detailLine('استرداد سهم',fmt(preview['share']??0)),
          _detailLine('استرداد پس‌انداز',fmt(preview['saving']??0)),
          _detailLine('استرداد بلاعوض',fmt(preview['grant']??0)),
          _detailLine('جمع استرداد',fmt((preview['share']??0)+(preview['saving']??0)+(preview['grant']??0))),
          const SizedBox(height:8),
          const Text('حق عضویت اولیه مسترد نمی‌شود و در تنخواه صندوق باقی می‌ماند.'),
          DropdownButtonFormField<int>(value:accountId,decoration:const InputDecoration(labelText:'حساب استرداد وجه'),items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'].toString()))).toList(),onChanged:(v)=>accountId=v??accountId),
          if(debt>0)...[
            const SizedBox(height:10),
            Text('انصراف فعلاً امکان‌پذیر نیست؛ مانده وام تسویه‌نشده: ${fmt(debt)}',style:const TextStyle(color:Colors.red,fontWeight:FontWeight.bold)),
          ],
        ]),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(dc,false),child:const Text('بازگشت')),
          if(debt==0)FilledButton(onPressed:()=>Navigator.pop(dc,true),child:const Text('تأیید انصراف و استرداد')),
        ],
      ));
      if(ok==true){
        final total=(preview['share']??0)+(preview['saving']??0)+(preview['grant']??0);final approved=await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:accountId,amount:total,incoming:false,currency:widget.currency,title:'تأیید استرداد سهم و خروج عضو');if(!approved)return;
        final result=await AppDatabase.instance.exitMember(widget.fundId,widget.memberId,accountId:accountId);
        if(!mounted)return;
        setState(()=>revision++);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('انصراف ثبت شد؛ مبلغ ${fmt(result['total']??0)} مسترد شد.')));
      }
    }catch(e){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));
    }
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
          if((member['exit_status'] as num?)?.toInt()!=1)
          TextButton(
            onPressed: () async {
              if(active){
                final preview=await AppDatabase.instance.memberExitPreview(widget.fundId,widget.memberId);
                final debt=(preview['current_debt']??0)+(preview['legacy_debt']??0);
                if(debt>0){
                  final confirm=await showDialog<bool>(context:dialogContext,builder:(warningContext)=>AlertDialog(
                    title:const Text('هشدار بدهی عضو'),
                    content:Text('این عضو هنوز ${money(debt,widget.currency)} وام تسویه‌نشده دارد. با غیرفعال‌سازی، اقساط و بدهی همچنان باقی می‌ماند و باید پیگیری شود. آیا غیرفعال شود؟'),
                    actions:[
                      TextButton(onPressed:()=>Navigator.pop(warningContext,false),child:const Text('انصراف')),
                      FilledButton(onPressed:()=>Navigator.pop(warningContext,true),child:const Text('غیرفعال‌سازی')),
                    ],
                  ));
                  if(confirm!=true)return;
                }
              }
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
