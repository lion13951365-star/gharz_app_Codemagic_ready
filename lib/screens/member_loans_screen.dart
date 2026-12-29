import 'dart:convert';
import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../utils/formatters.dart';
import '../utils/jalali_date_picker.dart';
import '../utils/loan_totals.dart';
import '../widgets/payment_history_editor.dart';
import '../widgets/global_app_controls.dart';

class _LoanHeaderEditor extends StatefulWidget {
  final Map<String,Object?> loan;
  final String currency;
  final Future<void> Function() onSaved;
  const _LoanHeaderEditor({required this.loan,required this.currency,required this.onSaved});
  @override
  State<_LoanHeaderEditor> createState()=>_LoanHeaderEditorState();
}

class _LoanHeaderEditorState extends State<_LoanHeaderEditor> {
  late final TextEditingController principal;
  late final TextEditingController remaining;
  late final TextEditingController date;
  late final TextEditingController note;
  late final TextEditingController installmentCount;
  bool saving=false;
  bool get legacy=>widget.loan['history_type']=='legacy';
  int _value(String text){var v=text.replaceAll(',','').replaceAll('٬','').replaceAll(' ','').trim();const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';for(var i=0;i<10;i++){v=v.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}return int.tryParse(v)??0;}
  String _dateForEditor(dynamic value){
    final raw=value?.toString()??'';
    final parsed=parseLegacyDate(raw)??DateTime.tryParse(raw);
    return parsed==null?faDigits(raw):jalali(parsed);
  }
  Future<void> _pickLoanDate()async{
    final initial=parseLegacyDate(date.text)??DateTime.tryParse(date.text)??DateTime.now();
    final picked=await showJalaliDatePicker(context:context,initialDate:initial);
    if(picked!=null&&mounted)setState(()=>date.text=jalali(picked));
  }

  @override
  void initState(){
    super.initState();
    principal=TextEditingController(text:faDigits('${(widget.loan['principal'] as num?)?.toInt()??0}'));
    remaining=TextEditingController(text:faDigits('${(widget.loan['remaining'] as num?)?.toInt()??0}'));
    date=TextEditingController(text:_dateForEditor(legacy?widget.loan['issued_at_raw']:widget.loan['issued_at']));
    note=TextEditingController(text:(legacy?widget.loan['guarantor_name']:widget.loan['note'])?.toString()??'');
    var count=legacy?0:((widget.loan['installment_count'] as num?)?.toInt()??0);
    if(legacy){try{final decoded=jsonDecode((widget.loan['schedule_json'] as String?)??'[]');if(decoded is List)count=decoded.length;}catch(_){}}
    installmentCount=TextEditingController(text:faDigits('$count'));
  }

  @override
  void didUpdateWidget(covariant _LoanHeaderEditor oldWidget){
    super.didUpdateWidget(oldWidget);
    if(oldWidget.loan['id']!=widget.loan['id']||oldWidget.loan['principal']!=widget.loan['principal']||oldWidget.loan['remaining']!=widget.loan['remaining']||oldWidget.loan['issued_at']!=widget.loan['issued_at']||oldWidget.loan['issued_at_raw']!=widget.loan['issued_at_raw']||oldWidget.loan['note']!=widget.loan['note']||oldWidget.loan['guarantor_name']!=widget.loan['guarantor_name']){
      principal.text=groupedNumber((widget.loan['principal'] as num?)?.toInt()??0);
      remaining.text=groupedNumber((widget.loan['remaining'] as num?)?.toInt()??0);
      date.text=_dateForEditor(legacy?widget.loan['issued_at_raw']:widget.loan['issued_at']);
      note.text=(legacy?widget.loan['guarantor_name']:widget.loan['note'])?.toString()??'';
      var count=legacy?0:((widget.loan['installment_count'] as num?)?.toInt()??0);if(legacy){try{final decoded=jsonDecode((widget.loan['schedule_json'] as String?)??'[]');if(decoded is List)count=decoded.length;}catch(_){}}
      installmentCount.text=faDigits('$count');
    }
  }

  Future<void> save()async{
    final p=_value(principal.text),r=_value(remaining.text),count=_value(installmentCount.text);
    final d=parseLegacyDate(date.text);
    if(p<=0||d==null||count<=0||(legacy&&(r<0||r>p))){
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مبلغ‌ها یا تاریخ وام معتبر نیست.')));
      return;
    }
    setState(()=>saving=true);
    try{
      if(legacy){
        final id=(widget.loan['id'] as num).toInt();
        await AppDatabase.instance.updateLoanRecord(source:'member_legacy',id:id,borrowerName:(widget.loan['borrower_name']??'').toString(),principal:p,remaining:r,issuedAt:d,note:note.text.trim());
        final schedule=<Map<String,Object?>>[];final base=p~/count,extra=p%count;var paidLeft=(p-r).clamp(0,p);
        for(var i=0;i<count;i++){final month=DateTime(d.year,d.month+i+1,1);final last=DateTime(month.year,month.month+1,0).day;final due=DateTime(month.year,month.month,d.day>last?last:d.day);final amount=base+(i==count-1?extra:0);final paid=paidLeft>=amount?amount:paidLeft;paidLeft-=paid;schedule.add({'label':'قسط ${i+1}','amount':amount,'due':due.toIso8601String(),'paid':'','paid_amount':paid,'unit':'toman'});}
        await AppDatabase.instance.updateMemberLegacyLoanSchedule(id,scheduleJson:jsonEncode(schedule),principal:p,remaining:r);
      }else{
        final id=(widget.loan['id'] as num).toInt();final oldCount=(widget.loan['installment_count'] as num?)?.toInt()??0;
        if(count!=oldCount)await AppDatabase.instance.changeLoanInstallmentCount(id,count);
        await AppDatabase.instance.updateLoanRecord(source:'standard',id:id,principal:p,remaining:(widget.loan['remaining'] as num?)?.toInt()??0,issuedAt:d,note:note.text.trim());
      }
      await widget.onSaved();
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('اطلاعات وام ذخیره شد.')));
    }catch(error){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('ذخیره انجام نشد: $error')));
    }finally{if(mounted)setState(()=>saving=false);}
  }

  Widget field(String label,TextEditingController c,{double width=150,bool numeric=false,bool readOnly=false,VoidCallback? onTap})=>SizedBox(
    width:width,
    child:TextField(controller:c,readOnly:readOnly,onTap:onTap,keyboardType:numeric?TextInputType.number:TextInputType.text,inputFormatters:numeric?[ThousandsSeparatorInputFormatter()]:null,
      decoration:InputDecoration(labelText:label,isDense:true,suffixIcon:readOnly?const Icon(Icons.calendar_month_outlined,size:18):null,border:OutlineInputBorder(borderRadius:BorderRadius.circular(10)),contentPadding:const EdgeInsets.symmetric(horizontal:9,vertical:10))),
  );

  @override
  Widget build(BuildContext context)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    const Text('اطلاعات اصلی وام • قابل ویرایش',style:TextStyle(fontWeight:FontWeight.w700)),
    const SizedBox(height:8),
    Wrap(spacing:8,runSpacing:10,children:[
      field('اصل وام (${widget.currency})',principal,width:145,numeric:true),
      if(legacy)field('مانده بدهی',remaining,width:145,numeric:true),
      field('تاریخ وام',date,width:155,readOnly:true,onTap:_pickLoanDate),
      field('تعداد اقساط',installmentCount,width:110,numeric:true),
      field('توضیحات',note,width:190),
      FilledButton.icon(onPressed:saving?null:save,icon:const Icon(Icons.save_outlined),label:Text(saving?'در حال ذخیره':'ذخیره اطلاعات')),
    ]),
    const SizedBox(height:10),
  ]);

  @override
  void dispose(){principal.dispose();remaining.dispose();date.dispose();note.dispose();installmentCount.dispose();super.dispose();}
}

class MemberLoansScreen extends StatefulWidget {
  final int fundId;
  final int memberId;
  final String memberName;
  final String currency;
  final List<Map<String,Object?>> loans;

  const MemberLoansScreen({
    super.key,
    required this.fundId,
    required this.memberId,
    required this.memberName,
    required this.currency,
    required this.loans,
  });

  @override
  State<MemberLoansScreen> createState() => _MemberLoansScreenState();
}

class _MemberLoansScreenState extends State<MemberLoansScreen> {
  late List<Map<String,Object?>> loans;
  String? selectedLoanKey;
  String _loanKey(Map<String,Object?> loan)=>'${loan['history_type']}:${loan['id']}';

  @override
  void initState() {
    super.initState();
    loans = widget.loans.map((e) => Map<String,Object?>.from(e)).toList();
    GlobalAppControls.dataRevision.addListener(_globalRefresh);
    WidgetsBinding.instance.addPostFrameCallback((_)=>_refresh());
  }

  int _int(dynamic value) => value is num ? value.toInt() : int.tryParse('$value') ?? 0;
  DateTime? _legacyDate(dynamic value) {
    if(value is Map){
      final date=value['date']??value['cached']??value['value'];
      return date==null?null:parseLegacyDate(date.toString());
    }
    return parseLegacyDate(value?.toString());
  }
  int _parseAmount(String value){var v=value.replaceAll(',','').replaceAll('٬','').replaceAll(' ','').trim();const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';for(var i=0;i<10;i++){v=v.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}return int.tryParse(v)??0;}
  String _date(dynamic value) {
    final parsed = _legacyDate(value);
    return parsed == null ? '—' : jalali(parsed);
  }

  int _legacyRawAmount(dynamic value){
    if(value is Map && value['cached']!=null)return _legacyRawAmount(value['cached']);
    if(value is num)return value.toInt();
    return _parseAmount(value?.toString()??'');
  }

  List<Map<String,Object?>> _legacySchedule(Map<String,Object?> loan){
    try{
      final decoded=jsonDecode((loan['schedule_json'] as String?)??'[]');
      if(decoded is! List)return <Map<String,Object?>>[];
      final rows=<Map<String,Object?>>[];
      for(var i=0;i<decoded.length;i++){
        final raw=decoded[i];if(raw is! Map)continue;
        final due=raw['due']??raw['due_date']??raw['date']??raw['سررسید'];
        final paid=raw['paid']??raw['paid_at']??raw['payment_date'];
        final amount=_legacyRawAmount(raw['amount']??raw['installment_amount']??raw['value'])*(raw['unit']=='toman'?1:1000);
        if(amount<=0||_legacyDate(due)==null)continue;
        final savedPaid=(raw['paid_amount'] as num?)?.toInt();
        final paidDate=paid is Map?(paid['date']??paid['cached']):paid;
        final hasPaidDate=paidDate!=null&&paidDate.toString().trim().isNotEmpty;
        final paidAmount=(savedPaid??(hasPaidDate?amount:0)).clamp(0,amount);
        rows.add({'legacy_index':i,'due_date':due,'amount':amount,'paid_amount':paidAmount,'paid_at':paid});
      }
      return rows;
    }catch(_){return <Map<String,Object?>>[];}
  }

  Future<List<Map<String,dynamic>>?> _findImportedSchedule(dynamic db,Map<String,Object?> loan)async{
    final batches=await db.query('import_batches',where:'source_key=?',whereArgs:['fund-imam-hasan-1405-v1'],limit:1);
    if(batches.isEmpty)return null;
    final sourceRows=await db.query('imported_source_rows',where:'batch_id=? AND row_number=0',whereArgs:[batches.first['id']]);
    String cleanName(String value)=>normalizeLoanMemberName(
      value.replaceAll(RegExp(r'\s*\(\s*\d+\s*سهم\s*\)'), '').trim(),
    );
    final wantedName=cleanName(widget.memberName);
    final wantedSheet=(loan['source_sheet']??'').toString();
    final wantedRow=_int(loan['source_row']);
    final wantedPrincipal=_int(loan['principal']);
    final wantedRemaining=_int(loan['remaining']);
    final label=(loan['loan_label']??'').toString();
    final labelNumberText=label.replaceAll(RegExp(r'[^0-9۰-۹٠-٩]'),'');
    final parsedLabelNumber=_parseAmount(labelNumberText);
    final isMainLoan=label.startsWith('وام اصلی')||label.startsWith('اصلی');
    final preferredIndex=isMainLoan?(parsedLabelNumber<=0?0:parsedLabelNumber-1):null;
    for(final source in sourceRows){
      try{
        final decoded=jsonDecode(source['cells_json'] as String);
        if(decoded is! Map||decoded['loanSchedules'] is! List||decoded['name']==null)continue;
        final payload=Map<String,dynamic>.from(decoded);
        if(cleanName(payload['name'].toString())!=wantedName)continue;
        final sheet=(payload['sheet']??source['sheet_name']).toString();
        if(wantedSheet.isNotEmpty&&sheet!=wantedSheet)continue;
        final schedules=payload['loanSchedules'] as List;
        Map? matched;
        // ابتدا ردیف دقیق جدول را مبنا قرار می‌دهیم؛ شماره وام فقط جایگزین است.
        final matchedIndex=importedMainLoanScheduleIndex(
          loanLabel:label,
          sourceRow:wantedRow,
          schedules:schedules,
        );
        if(matchedIndex!=null&&schedules[matchedIndex] is Map){
          matched=Map<String,dynamic>.from(schedules[matchedIndex] as Map);
        }
        if(matched==null&&preferredIndex==null){
          for(final raw in schedules){
            if(raw is! Map)continue;
            final candidate=Map<String,dynamic>.from(raw);
            final p=_legacyRawAmount(candidate['principal']);
            final r=_legacyRawAmount(candidate['remaining']);
            if(p==wantedPrincipal&&r==wantedRemaining){matched=candidate;break;}
          }
        }
        final installments=matched?['installments'];
        if(installments is List&&installments.isNotEmpty){
          return installments.whereType<Map>().map((item)=>Map<String,dynamic>.from(item)).toList();
        }
      }catch(_){}
    }
    return null;
  }

  void _globalRefresh(){if(mounted)_refresh();}

  Future<void> _refresh() async {
    await AppDatabase.instance.ensureMemberLoanInstallments(widget.fundId,widget.memberId);
    final db = await AppDatabase.instance.database;
    final currentRows = await db.query('loans', where:'fund_id=? AND member_id=?', whereArgs:[widget.fundId,widget.memberId], orderBy:'issued_at DESC');
    final current = <Map<String,Object?>>[];
    for (final loan in currentRows) {
      final loanId=(loan['id'] as num).toInt();
      final rows = await db.query('installments', where:'loan_id=?', whereArgs:[loanId], orderBy:'due_date,id');
      final remaining = rows.fold<int>(0,(sum,row)=>sum+(_int(row['amount'])-_int(row['paid_amount'])).clamp(0,1<<60));
      final history=await db.query('transactions',columns:['id','date','amount','loan_id','installment_id','period','account_id'],where:'fund_id=? AND member_id=? AND loan_id=? AND type=?',whereArgs:[widget.fundId,widget.memberId,loanId,'loan_payment'],orderBy:'id ASC');
     current.add({...loan,'remaining':remaining,'installments':rows,'payment_history':history,'history_type':'app'});
    }
    final oldRows = await db.query('legacy_loan_records',where:'fund_id=? AND member_id=?',whereArgs:[widget.fundId,widget.memberId],orderBy:'source_sheet,source_row');
    final old=<Map<String,Object?>>[];
    for(final source in oldRows){
      final row=Map<String,Object?>.from(source);final id=(row['id'] as num).toInt();
      final principal=_int(row['principal']),remaining=_int(row['remaining']??row['principal']);
      final isMainLoan=(row['loan_label']?.toString().startsWith('وام اصلی')??false)||
          (row['loan_label']?.toString().startsWith('اصلی')??false);
      if(row['record_kind']!='legacy_settled'&&(isMainLoan||_legacySchedule(row).isEmpty)){
        final sourceSchedule=await _findImportedSchedule(db,row);
        if(sourceSchedule!=null&&sourceSchedule.isNotEmpty){
          final encoded=jsonEncode(sourceSchedule);
          await db.update('legacy_loan_records',{'schedule_json':encoded},where:'id=?',whereArgs:[id]);
          row['schedule_json']=encoded;
        }
      }
      final mainOrdinal=mainLoanOrdinal((row['loan_label']??'').toString());
      if(row['record_kind']!='legacy_settled'&&(mainOrdinal==2||mainOrdinal==3)&&principal>0){
        final issue=parseLegacyDate(row['issued_at_raw']?.toString());
        if(issue!=null){
          var decoded=<dynamic>[];
          try{final value=jsonDecode((row['schedule_json'] as String?)??'[]');if(value is List)decoded=value;}catch(_){}
          final alreadySynthetic=decoded.length==25&&decoded.every((item)=>item is Map&&item['synthetic_25']==true);
          if(!alreadySynthetic){
            final generated=buildLegacy25InstallmentSchedule(issueDate:issue,principal:principal,remaining:remaining);
            final encoded=jsonEncode(generated);
            await db.update('legacy_loan_records',{'schedule_json':encoded},where:'id=?',whereArgs:[id]);
            row['schedule_json']=encoded;
          }
        }
      }
      // برای وام‌های اصلی ۲ و ۳ در صورت نبود برنامه معتبر، جدول محاسباتی ۲۵ قسطی ذخیره می‌شود.
      if(row['record_kind']!='legacy_settled'&&_legacySchedule(row).isEmpty&&principal>0&&
          !(row['loan_label']?.toString().startsWith('وام اصلی')??false)&&
          !(row['loan_label']?.toString().startsWith('اصلی')??false)){
        final issue=parseLegacyDate(row['issued_at_raw']?.toString());
        if(issue!=null){
          final month=DateTime(issue.year,issue.month+1,1);final last=DateTime(month.year,month.month+1,0).day;final due=DateTime(month.year,month.month,issue.day>last?last:issue.day);
          final paid=(principal-remaining).clamp(0,principal);
          final schedule=jsonEncode([{'label':'قسط ۱','amount':principal,'due':due.toIso8601String(),'paid':'','paid_amount':paid,'unit':'toman'}]);
          await db.update('legacy_loan_records',{'schedule_json':schedule},where:'id=?',whereArgs:[id]);row['schedule_json']=schedule;
        }
      }
      final history=await db.rawQuery("SELECT id,date,amount,period,account_id FROM transactions WHERE fund_id=? AND member_id=? AND type='loan_payment' AND (period LIKE ? OR period LIKE ?) ORDER BY id ASC",[widget.fundId,widget.memberId,'member-legacy-loan:$id:%','managed-legacy-loan:$id:%']);
      old.add({...row,'remaining':row['remaining']??row['principal']??0,'payment_history':history,'history_type':'legacy'});
    }
    if (mounted) setState(()=>loans=[...current,...old]);
  }

  Future<void> _addPreviousLoan() async {
    final principal=TextEditingController();
    final remaining=TextEditingController();
    final label=TextEditingController(text:'وام قبلی');
    final note=TextEditingController();
    var date=DateTime.now();
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setS)=>AlertDialog(
      title:const Text('افزودن وام قبلی عضو'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:label,decoration:const InputDecoration(labelText:'عنوان وام')),
        TextField(controller:principal,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'اصل وام به ${widget.currency}')),
        TextField(controller:remaining,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مانده فعلی به ${widget.currency}')),
        TextField(controller:note,decoration:const InputDecoration(labelText:'توضیحات')),
        OutlinedButton.icon(onPressed:()async{final picked=await showJalaliDatePicker(context:ctx,initialDate:date);if(picked!=null)setS(()=>date=picked);},icon:const Icon(Icons.calendar_month),label:Text('تاریخ دریافت: ${jalali(date)}')),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('ثبت وام قبلی'))],
    )));
    final p=_parseAmount(principal.text),r=_parseAmount(remaining.text);
    if(ok==true){
      if(p<=0||r<0||r>p||label.text.trim().isEmpty){_message('عنوان و مبلغ‌ها را درست وارد کنید.');}
      else{
        try{
          await AppDatabase.instance.addMemberLegacyLoan(fundId:widget.fundId,memberId:widget.memberId,principal:p,remaining:r,issuedAt:date,label:label.text.trim(),note:note.text.trim());
          selectedLoanKey=null;await _refresh();_message('وام قبلی ثبت شد.');
        }catch(e){_message('ثبت وام قبلی انجام نشد: $e');}
      }
    }
    principal.dispose();remaining.dispose();label.dispose();note.dispose();
  }

  Future<void> _deleteSelectedLoan(Map<String,Object?> loan) async {
    final legacy=loan['history_type']=='legacy';
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('حذف کامل وام'),
      content:Text('«${legacy?(loan['loan_label']??'وام قبلی'):'وام شماره ${_int(loan['id'])}'}» و تمام سوابق پرداخت و اقساط وابسته به آن حذف شود؟ مانده حساب عضو و گردش مالی نیز متناسب با همین وام اصلاح می‌شود.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حذف و اصلاح حساب'))],
    ));
    if(ok!=true)return;
    try{
      await AppDatabase.instance.deleteLoanRecord(source:legacy?'member_legacy':'standard',id:_int(loan['id']));
      selectedLoanKey=null;await _refresh();_message('وام حذف شد و محاسبات اصلاح شد.');
    }catch(e){_message('حذف وام انجام نشد: $e');}
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(value)));
  }
  Future<void> _transferZeroBalance(Map<String,Object?> loan) async {
    final remaining=_int(loan['remaining']);
    if(remaining!=0){_message('فقط وام با مانده صفر قابل انتقال است.');return;}
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('انتقال به وام‌های تسویه‌شده'),
      content:const Text('این وام بدون ثبت تراکنش مالی به فهرست وام‌های تسویه‌شده منتقل شود؟'),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('انصراف')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('انتقال')),
      ],
    ));
    if(ok!=true||!mounted)return;
    try{
      if(loan['history_type']=='legacy'){
        await AppDatabase.instance.settleLoanRecord(source:'member_legacy',id:_int(loan['id']),date:DateTime.now());
      }else{
        await AppDatabase.instance.settleLoanRecord(source:'standard',id:_int(loan['id']),date:DateTime.now());
      }
      selectedLoanKey=null;
      await _refresh();
      _message('وام به فهرست تسویه‌شده منتقل شد؛ موجودی صندوق تغییری نکرد.');
    }catch(error){_message('انتقال انجام نشد: $error');}
  }

  int _lateCount(Map<String,Object?> loan) {
    final isLegacy=loan['history_type']=='legacy';
    final issue=parseLegacyDate((isLegacy?loan['issued_at_raw']:loan['issued_at'])?.toString());
    final label=(loan['loan_label']??'').toString();
    final isMainLegacy=isLegacy&&(label.startsWith('وام اصلی')||label.startsWith('اصلی'));
    if(isMainLegacy&&issue!=null){
      return legacyOverdueDueDates(issueDate:issue,principal:_int(loan['principal']),
        remaining:_int(loan['remaining']),asOf:DateTime.now()).length;
    }
    if(isLegacy){
      final rows=_legacySchedule(loan);
      if(rows.isNotEmpty)return rows.where((r){final due=_legacyDate(r['due_date']);return due!=null&&due.isBefore(DateTime.now())&&_int(r['paid_amount'])<_int(r['amount']);}).length;
    }
    final principal=_int(loan['principal']);
    final remaining=_int(loan['remaining']);
    if(issue==null||principal<=0)return 0;
    return legacyOverdueDueDates(issueDate:issue,principal:principal,remaining:remaining,asOf:DateTime.now()).length;
  }

  Widget _loanSummaryCard(Map<String,Object?> loan,int index) {
    final isLegacy=loan['history_type']=='legacy';
    final late=_lateCount(loan);
    final principal=_int(loan['principal']);
    final remaining=_int(loan['remaining']);
    final issue=isLegacy?loan['issued_at_raw']:loan['issued_at'];
    final title=isLegacy
      ? ((loan['loan_label']?.toString().isNotEmpty==true)?loan['loan_label'].toString():'وام قبلی')
      : 'وام شماره ${faDigits('${loan['id']}')}';
    return Card(
      margin:const EdgeInsets.only(bottom:12),
      clipBehavior:Clip.antiAlias,
      child:InkWell(
        onTap:()=>setState((){selectedLoanKey=_loanKey(loan);}),
        child:Padding(
          padding:const EdgeInsets.all(14),
          child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Row(children:[
              CircleAvatar(backgroundColor:const Color(0xFFE2F2EF),child:Text(faDigits('${index+1}'),style:const TextStyle(color:Color(0xFF147D72),fontWeight:FontWeight.bold))),
              const SizedBox(width:10),
              Expanded(child:Text(title,style:const TextStyle(fontWeight:FontWeight.bold,fontSize:17))),
              if(remaining==0&&loan['record_kind']!='legacy_settled'&&!(loan['history_type']!='legacy'&&loan['status']=='closed'))IconButton(
                tooltip:'انتقال به وام‌های تسویه‌شده',
                icon:const Icon(Icons.move_to_inbox_outlined,color:Colors.teal),
                onPressed:()=>_transferZeroBalance(loan),
              ),
              Icon(Icons.chevron_left,color:Colors.blueGrey.shade400),
            ]),
            const SizedBox(height:12),
            Wrap(spacing:18,runSpacing:12,children:[
              _summary('مقدار وام',money(principal,widget.currency)),
              _summary('مانده وام',money(remaining,widget.currency)),
              _summary('تاریخ دریافت وام',_date(issue)),
              _summary('تعداد معوقات',faDigits(late.toString()),),
            ]),
            const SizedBox(height:8),
            Align(alignment:AlignmentDirectional.centerEnd,child:Text('برای مشاهده و ویرایش جدول اقساط انتخاب کنید',style:TextStyle(fontSize:12,color:Colors.blueGrey.shade600))),
          ]),
        ),
      ),
    );
  }

  Future<void> _editInstallmentPayments(Map<String,Object?> loan,Map<String,Object?> installment,int index)async{
    final legacy=loan['history_type']=='legacy';
    final loanId=_int(loan['id']);
    final installmentId=legacy?null:_int(installment['id']);
    final legacyIndex=_int(installment['legacy_index']??index);
    final all=(loan['payment_history'] as List? ?? const []).cast<Map<String,Object?>>();
    final history=legacy
      ? all.where((r)=>(r['period']??'').toString().startsWith('managed-legacy-loan:$loanId:installment:$legacyIndex:payment:')||(r['period']??'').toString().startsWith('member-legacy-loan:$loanId:installment:$legacyIndex:payment:')).toList()
      : all.where((r)=>(_int(r['installment_id'])==installmentId)).toList();
    final amount=_int(installment['amount']);
    final paid=_int(installment['paid_amount']);
    if(!mounted)return;
    await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(
      title:Text('پرداخت قسط ${faDigits((index+1).toString())}'),
      content:SingleChildScrollView(child:PaymentHistoryEditor(
        title:'ویرایش یا حذف پرداخت‌های همین قسط',
        currency:widget.currency,
        fundId:widget.fundId,
        memberId:widget.memberId,
        reloadHistory:()=>AppDatabase.instance.database.then((db)=>db.query('transactions',where:'fund_id=? AND member_id=? AND type=? AND installment_id=?',whereArgs:[widget.fundId,widget.memberId,'loan_payment',installmentId],orderBy:'date DESC,id DESC')),
        suggestedAmount:(amount-paid).clamp(0,1<<60),
        history:history,
        onSave:(value,date,accountId,affect)async{
          await AppDatabase.instance.payLoanRecord(source:legacy?'member_legacy':'standard',id:loanId,amount:value,date:date,accountId:accountId,installmentId:installmentId,installmentIndex:legacy?legacyIndex:null,affectAccountBalance:affect);
          await _refresh();
          if(ctx.mounted)Navigator.of(ctx).pop();
        },
        onEdit:(row,value,date,accountId,affect)async{
          await AppDatabase.instance.editLoanPaymentTransaction(transactionId:_int(row['id']),amount:value,date:date,accountId:accountId,affectAccountBalance:affect);
          await _refresh();
          if(ctx.mounted)Navigator.of(ctx).pop();
        },
        onDelete:(row,affect)async{
          await AppDatabase.instance.deleteTransaction(_int(row['id']),affectAccountBalance:affect);
          await _refresh();
          if(ctx.mounted)Navigator.of(ctx).pop();
        },
      )),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('بستن'))],
    ));
    await _refresh();
  }

  Future<void> _editLoanPaymentHistory(Map<String,Object?> loan) async {
    final legacy=loan['history_type']=='legacy';
    final id=_int(loan['id']);
    Future<List<Map<String,Object?>>> loadHistory() async {
      final db=await AppDatabase.instance.database;
      if(!legacy){
        return db.query('transactions',where:'fund_id=? AND member_id=? AND loan_id=? AND type=?',whereArgs:[widget.fundId,widget.memberId,id,'loan_payment'],orderBy:'id DESC');
      }
      return db.rawQuery("SELECT id,date,amount,loan_id,installment_id,period,account_id FROM transactions WHERE fund_id=? AND member_id=? AND type='loan_payment' AND (period LIKE ? OR period LIKE ?) ORDER BY id DESC",[widget.fundId,widget.memberId,'member-legacy-loan:$id:%','managed-legacy-loan:$id:%']);
    }
    final history=(loan['payment_history'] as List? ?? const []).cast<Map<String,Object?>>();
    if(!mounted)return;
    await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('سوابق پرداخت و حذف آخرین ثبت'),
      content:SingleChildScrollView(child:PaymentHistoryEditor(
        title:'تمام پرداخت‌های این وام',
        currency:widget.currency,
        fundId:widget.fundId,
        memberId:widget.memberId,
        reloadHistory:loadHistory,
        suggestedAmount:0,
        history:history,
        onSave:(value,date,accountId,affect)async{
          await AppDatabase.instance.payLoanRecord(source:legacy?'member_legacy':'standard',id:id,amount:value,date:date,accountId:accountId,affectAccountBalance:affect);
          await _refresh();
        },
        onEdit:(row,value,date,accountId,affect)async{
          await AppDatabase.instance.editLoanPaymentTransaction(transactionId:_int(row['id']),amount:value,date:date,accountId:accountId,affectAccountBalance:affect);
          await _refresh();
        },
        onDelete:(row,affect)async{
          await AppDatabase.instance.deleteTransaction(_int(row['id']),affectAccountBalance:affect);
          await _refresh();
        },
      )),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('بستن'))],
    ));
    await _refresh();
  }

  Future<void> _openLoanPayment(Map<String,Object?> loan) async {
    final legacy=loan['history_type']=='legacy';
    final id=_int(loan['id']);
    final remaining=_int(loan['remaining']);
    if(remaining<=0){_message('این وام مانده‌ای برای پرداخت ندارد.');return;}
    final accounts=await AppDatabase.instance.accounts(widget.fundId);
    if(accounts.isEmpty){_message('برای این صندوق حساب فعالی تعریف نشده است.');return;}
    final schedule=legacy?_legacySchedule(loan):(loan['installments'] as List).cast<Map<String,Object?>>();
    final firstOpen=schedule.where((row)=>_int(row['amount'])>_int(row['paid_amount'])).toList();
    final suggested=firstOpen.isEmpty?remaining:(_int(firstOpen.first['amount'])-_int(firstOpen.first['paid_amount']));
    final amountController=TextEditingController(text:groupedNumber(suggested.clamp(1,remaining)));
    var accountId=_int(accounts.first['id']);
    final defaultRows=accounts.where((a)=>_int(a['is_default'])==1).toList();
    if(defaultRows.isNotEmpty)accountId=_int(defaultRows.first['id']);
    var affect=true; var date=DateTime.now();
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setS)=>AlertDialog(
      title:const Text('ثبت پرداخت اقساط وام'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text('مانده کل وام: '+money(remaining,widget.currency)),
        const SizedBox(height:8),
        TextField(controller:amountController,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ پرداخت ('+widget.currency+')',helperText:'پیش‌فرض برابر مانده اولین قسط پرداخت‌نشده است.')),
        const SizedBox(height:10),
        DropdownButtonFormField<int>(value:accountId,decoration:const InputDecoration(labelText:'حساب صندوق'),items:accounts.map((a)=>DropdownMenuItem<int>(value:_int(a['id']),child:Text((a['name']??'حساب').toString()))).toList(),onChanged:(v){if(v!=null)setS(()=>accountId=v);}),
        CheckboxListTile(contentPadding:EdgeInsets.zero,title:const Text('تأثیر در موجودی حساب'),value:affect,onChanged:(v)=>setS(()=>affect=v??true)),
        OutlinedButton.icon(onPressed:()async{final picked=await showJalaliDatePicker(context:ctx,initialDate:date);if(picked!=null)setS(()=>date=picked);},icon:const Icon(Icons.calendar_month),label:Text('تاریخ پرداخت: '+jalali(date))),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('ثبت پرداخت'))],
    )));
    if(ok==true){
      final amount=_parseAmount(amountController.text);
      if(amount<=0||amount>remaining){_message('مبلغ پرداخت باید بیشتر از صفر و حداکثر برابر مانده کل وام باشد.');}
      else{try{
        await AppDatabase.instance.payLoanRecord(source:legacy?'member_legacy':'standard',id:id,amount:amount,date:date,accountId:accountId,affectAccountBalance:affect);
        await _refresh(); _message('پرداخت ثبت شد؛ اقساط و گردش مالی صندوق به‌روزرسانی شدند.');
      }catch(error){_message('ثبت پرداخت انجام نشد: '+error.toString());}}
    }
    amountController.dispose();
  }
  Widget _header(Map<String,Object?> loan, int index) {
    final isLegacy = loan['history_type']=='legacy';
    final principal = _int(loan['principal']);
    final remaining = _int(loan['remaining']);
    final issue = isLegacy ? loan['issued_at_raw'] : loan['issued_at'];
    final schedule = isLegacy ? _legacySchedule(loan) : (loan['installments'] as List).cast<Map<String,Object?>>();
    final late = _lateCount(loan);
    return Card(
      margin:const EdgeInsets.only(bottom:16),
      child:Padding(
        padding:const EdgeInsets.all(14),
        child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Row(children:[
            CircleAvatar(backgroundColor:const Color(0xFFE2F2EF),child:Text(faDigits('${index+1}'),style:const TextStyle(color:Color(0xFF147D72),fontWeight:FontWeight.bold))),
            const SizedBox(width:10),
            Expanded(child:Text(isLegacy?(loan['loan_label']?.toString().isNotEmpty==true?loan['loan_label'].toString():'وام قبلی'): 'وام شماره ${faDigits('${loan['id']}')}',style:const TextStyle(fontWeight:FontWeight.bold,fontSize:17))),
            Chip(label:Text(late>0?'${faDigits('$late')} قسط معوق':'بدون معوق'),backgroundColor:late>0?const Color(0xFFFFE8E5):const Color(0xFFE4F4E9)),
          ]),
          const SizedBox(height:8),
          Wrap(spacing:18,runSpacing:8,children:[
            _summary('اصل وام',money(principal,widget.currency)),
            _summary('مانده بدهی',money(remaining,widget.currency)),
            _summary('تاریخ وام',_date(issue)),
            _summary('تعداد اقساط',faDigits(schedule.length.toString())),
          ]),
          const Divider(height:24),
          FilledButton.icon(onPressed:remaining>0?()=>_openLoanPayment(loan):null,icon:const Icon(Icons.payments_outlined),label:const Text('ثبت پرداخت اقساط'),style:FilledButton.styleFrom(minimumSize:const Size.fromHeight(48))),
          const SizedBox(height:6),
          OutlinedButton.icon(onPressed:()=>_editLoanPaymentHistory(loan),icon:const Icon(Icons.history),label:const Text('سوابق و ویرایش / حذف پرداخت‌ها')),
          const SizedBox(height:8),
          Align(alignment:AlignmentDirectional.centerEnd,child:OutlinedButton.icon(
            onPressed:()=>_deleteSelectedLoan(loan),
            icon:const Icon(Icons.delete_outline,color:Colors.red),
            label:const Text('حذف کامل این وام',style:TextStyle(color:Colors.red)),
          )),
          _LoanHeaderEditor(loan:loan,currency:widget.currency,onSaved:_refresh),
          if(schedule.isEmpty)
            Padding(padding:const EdgeInsets.all(12),child:Text(isLegacy?'این وام از سوابق قبلی است و جدول اقساط ندارد.':'برای این وام جدول اقساط ثبت نشده است.'))
          else ...[
            const Row(children:[Expanded(flex:1,child:Text('قسط',style:TextStyle(fontWeight:FontWeight.bold))),Expanded(flex:2,child:Text('سررسید',style:TextStyle(fontWeight:FontWeight.bold))),Expanded(flex:3,child:Text('مبلغ قسط',style:TextStyle(fontWeight:FontWeight.bold))),Expanded(flex:2,child:Text('وضعیت پرداخت',style:TextStyle(fontWeight:FontWeight.bold)))]),
            ...List.generate(schedule.length,(i){
              final row=schedule[i];
              final amount=_int(row['amount']);
              final paid=_int(row['paid_amount']).clamp(0,amount);
              final due=_legacyDate(row['due_date']);
              final open=(amount-paid).clamp(0,1<<60);
              final late=due!=null&&due.isBefore(DateTime.now())&&open>0;
              return Padding(padding:const EdgeInsets.symmetric(vertical:5),child:Row(children:[
                Expanded(flex:1,child:Text(faDigits('${i+1}'))),
                Expanded(flex:2,child:Text(_date(row['due_date']),style:const TextStyle(fontSize:12))),
                Expanded(flex:3,child:Text(money(amount,widget.currency),overflow:TextOverflow.ellipsis)),
                Expanded(flex:2,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Text('پرداخت: ${money(paid,widget.currency)}',style:TextStyle(fontSize:11,color:paid>0?Colors.orange:Colors.blueGrey)),
                  Text('مانده: ${money(open,widget.currency)}',style:TextStyle(fontSize:11,color:open==0?Colors.green:Colors.blueGrey)),
                  Text(open==0?'تسویه‌شده':paid>0?'جزئی':late?'معوق':'نشده',style:TextStyle(fontSize:11,color:open==0?Colors.green:paid>0?Colors.orange:late?Colors.red:Colors.blueGrey,fontWeight:FontWeight.w600)),
                ])),
                IconButton(tooltip:'ویرایش / حذف پرداخت همین قسط',icon:const Icon(Icons.edit_note),onPressed:()=>_editInstallmentPayments(loan,row,i)),
              ]));
            }),
          ],
          const SizedBox(height:8),
          Text('در هر ردیف، مبلغ ماهانه قسط، مبلغ پرداخت‌شده تا امروز و مانده همان قسط جدا نمایش داده می‌شود. پرداخت اضافه به قسط بعد منتقل و در همان قسط به‌صورت مبلغ پرداخت‌شده دیده می‌شود.',style:TextStyle(color:Colors.blueGrey.shade600,fontSize:12)),
        ]),
      ),
    );
  }

  Widget _summary(String label,String value)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(label,style:const TextStyle(fontSize:11,color:Colors.blueGrey)),
    const SizedBox(height:3),
    Text(value,style:const TextStyle(fontSize:14,fontWeight:FontWeight.w700)),
  ]);

  @override
  @override
  void dispose(){GlobalAppControls.dataRevision.removeListener(_globalRefresh);super.dispose();}

  @override
  Widget build(BuildContext context) {
    final selectedIndex=selectedLoanKey==null?-1:loans.indexWhere((loan)=>_loanKey(loan)==selectedLoanKey);
    final selected=selectedIndex<0?null:loans[selectedIndex];
    return Scaffold(
      appBar:AppBar(
        leading:selected==null?null:IconButton(
          tooltip:'بازگشت به خلاصه وام‌ها',
          icon:const Icon(Icons.arrow_back),
          onPressed:()=>setState(()=>selectedLoanKey=null),
        ),
        title:Text(selected==null?'خلاصه وام‌های ${widget.memberName}':'جزئیات ${selected['loan_label']??'وام شماره ${faDigits('${selected['id']}')}'}'),
        actions:selected==null?[IconButton(tooltip:'افزودن وام قبلی',onPressed:_addPreviousLoan,icon:const Icon(Icons.add_business))]:null,
      ),
      body:loans.isEmpty
        ?const Center(child:Text('برای این عضو وامی ثبت نشده است.'))
        :selected!=null
          ?ListView(padding:const EdgeInsets.all(12),children:[_header(selected,selectedIndex)])
          :ListView(
            padding:const EdgeInsets.all(12),
            children:[
              const Padding(
                padding:EdgeInsets.only(bottom:12),
                child:Text('برای مشاهده جزئیات و ویرایش هر وام، خلاصه همان وام را انتخاب کنید.',style:TextStyle(color:Colors.blueGrey)),
              ),
              ...loans.where((loan)=>loan['record_kind']!='legacy_settled'&&
                    !(loan['history_type']!='legacy'&&loan['status']=='closed')).toList()
                  .asMap().entries.map((entry)=>_loanSummaryCard(entry.value,entry.key)),
              if(loans.any((loan)=>loan['record_kind']=='legacy_settled'||
                    (loan['history_type']!='legacy'&&loan['status']=='closed')))...[
                const Padding(padding:EdgeInsets.only(top:10,bottom:8),
                  child:Text('وام‌های تسویه‌شده',style:TextStyle(fontSize:16,fontWeight:FontWeight.bold))),
                ...loans.where((loan)=>loan['record_kind']=='legacy_settled'||
                    (loan['history_type']!='legacy'&&loan['status']=='closed')).toList()
                    .asMap().entries.map((entry)=>_loanSummaryCard(entry.value,entry.key)),
              ],
            ],
          ),
    );
  }
}
