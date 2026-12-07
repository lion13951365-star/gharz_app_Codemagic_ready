import 'dart:convert';
import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../utils/formatters.dart';
import '../utils/jalali_date_picker.dart';
import '../utils/loan_totals.dart';
import '../widgets/payment_history_editor.dart';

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
    final picked=await showJalaliDatePicker(context,initialDate:initial);
    if(picked!=null&&mounted)setState(()=>date.text=jalali(picked));
  }

  @override
  void initState(){
    super.initState();
    principal=TextEditingController(text:faDigits('${(widget.loan['principal'] as num?)?.toInt()??0}'));
    remaining=TextEditingController(text:faDigits('${(widget.loan['remaining'] as num?)?.toInt()??0}'));
    date=TextEditingController(text:_dateForEditor(legacy?widget.loan['issued_at_raw']:widget.loan['issued_at']));
    note=TextEditingController(text:(legacy?widget.loan['guarantor_name']:widget.loan['note'])?.toString()??'');
  }

  @override
  void didUpdateWidget(covariant _LoanHeaderEditor oldWidget){
    super.didUpdateWidget(oldWidget);
    if(oldWidget.loan['id']!=widget.loan['id']||oldWidget.loan['principal']!=widget.loan['principal']||oldWidget.loan['remaining']!=widget.loan['remaining']||oldWidget.loan['issued_at']!=widget.loan['issued_at']||oldWidget.loan['issued_at_raw']!=widget.loan['issued_at_raw']||oldWidget.loan['note']!=widget.loan['note']||oldWidget.loan['guarantor_name']!=widget.loan['guarantor_name']){
      principal.text=groupedNumber((widget.loan['principal'] as num?)?.toInt()??0);
      remaining.text=groupedNumber((widget.loan['remaining'] as num?)?.toInt()??0);
      date.text=_dateForEditor(legacy?widget.loan['issued_at_raw']:widget.loan['issued_at']);
      note.text=(legacy?widget.loan['guarantor_name']:widget.loan['note'])?.toString()??'';
    }
  }

  Future<void> save()async{
    final p=_value(principal.text),r=_value(remaining.text);
    final d=parseLegacyDate(date.text);
    if(p<=0||d==null||(legacy&&(r<0||r>p))){
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مبلغ‌ها یا تاریخ وام معتبر نیست.')));
      return;
    }
    setState(()=>saving=true);
    try{
      if(legacy){
        await AppDatabase.instance.updateMemberLegacyLoan(
          (widget.loan['id'] as num).toInt(),
          borrowerName:(widget.loan['borrower_name']??'').toString(),
          principal:p,remaining:r,issuedAt:d.toIso8601String(),note:note.text.trim(),
        );
      }else{
        await AppDatabase.instance.updateLoan(
          (widget.loan['id'] as num).toInt(),
          principal:p,issuedAt:d,note:note.text.trim(),
        );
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
      field('توضیحات',note,width:190),
      FilledButton.icon(onPressed:saving?null:save,icon:const Icon(Icons.save_outlined),label:Text(saving?'در حال ذخیره':'ذخیره اطلاعات')),
    ]),
    const SizedBox(height:10),
  ]);

  @override
  void dispose(){principal.dispose();remaining.dispose();date.dispose();note.dispose();super.dispose();}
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
        final paidAmount=(savedPaid??(paid==null?0:amount)).clamp(0,amount);
        rows.add({'legacy_index':i,'due_date':due,'amount':amount,'paid_amount':paidAmount,'paid_at':paid});
      }
      return rows;
    }catch(_){return <Map<String,Object?>>[];}
  }

  Future<List<Map<String,dynamic>>?> _findImportedSchedule(dynamic db,Map<String,Object?> loan)async{
    final batches=await db.query('import_batches',where:'source_key=?',whereArgs:['fund-imam-hasan-1405-v1'],limit:1);
    if(batches.isEmpty)return null;
    final sourceRows=await db.query('imported_source_rows',where:'batch_id=? AND row_number=0',whereArgs:[batches.first['id']]);
    final wantedName=normalizeLoanMemberName(widget.memberName);
    final wantedSheet=(loan['source_sheet']??'').toString();
    final wantedRow=_int(loan['source_row']);
    final wantedPrincipal=_int(loan['principal']);
    final wantedRemaining=_int(loan['remaining']);
    final label=(loan['loan_label']??'').toString();
    final labelNumber=RegExp(r'(\d+)\s*
    final db = await AppDatabase.instance.database;
    final currentRows = await db.query('loans', where:'fund_id=? AND member_id=?', whereArgs:[widget.fundId,widget.memberId], orderBy:'issued_at DESC');
    final current = <Map<String,Object?>>[];
    for (final loan in currentRows) {
      final loanId=(loan['id'] as num).toInt();
      final rows = await db.query('installments', where:'loan_id=?', whereArgs:[loanId], orderBy:'due_date,id');
      final remaining = rows.fold<int>(0,(sum,row)=>sum+(_int(row['amount'])-_int(row['paid_amount'])).clamp(0,1<<60));
      final history=await db.query('transactions',columns:['id','date','amount'],where:'loan_id=? AND type=?',whereArgs:[loanId,'loan_payment'],orderBy:'date,id');
     current.add({...loan,'remaining':remaining,'installments':rows,'payment_history':history,'history_type':'app'});
    }
    final oldRows = await db.query('legacy_loan_records',where:'fund_id=? AND member_id=?',whereArgs:[widget.fundId,widget.memberId],orderBy:'source_sheet,source_row');
    final old=<Map<String,Object?>>[];
    for(final source in oldRows){
      final row=Map<String,Object?>.from(source);final id=(row['id'] as num).toInt();
      final principal=_int(row['principal']),remaining=_int(row['remaining']??row['principal']);
      if(row['member_id']!=null&&principal>0&&(((row['schedule_json'] as String?)??'[]').trim().isEmpty||((row['schedule_json'] as String?)??'[]').trim()=='[]')){
        final issue=parseLegacyDate(row['issued_at_raw']?.toString());
        if(issue!=null){
          final month=DateTime(issue.year,issue.month+1,1);final last=DateTime(month.year,month.month+1,0).day;final due=DateTime(month.year,month.month,issue.day>last?last:issue.day);
          final paid=(principal-remaining).clamp(0,principal);
          final schedule=jsonEncode([{'label':'قسط ۱','amount':principal,'due':due.toIso8601String(),'paid':'','paid_amount':paid,'unit':'toman'}]);
          await db.update('legacy_loan_records',{'schedule_json':schedule},where:'id=?',whereArgs:[id]);row['schedule_json']=schedule;
        }
      }
      final history=await db.rawQuery("SELECT id,date,amount FROM transactions WHERE type='loan_payment' AND (period LIKE ? OR period LIKE ?) ORDER BY date,id",['member-legacy-loan:$id:%','managed-legacy-loan:$id:%']);
      old.add({...row,'remaining':row['remaining']??row['principal']??0,'payment_history':history,'history_type':'legacy'});
    }
    if (mounted) setState(()=>loans=[...current,...old]);
  }

  Future<void> _saveCurrentInstallment(Map<String,Object?> loan, Map<String,Object?> row, int amount, String date) async {
    final due = DateTime.tryParse(date.trim());
    final paid = _int(row['paid_amount']);
    if (amount <= 0 || amount < paid || due == null) {
      _message('مبلغ قسط باید حداقل برابر مبلغ پرداخت‌شده باشد و تاریخ به شکل YYYY-MM-DD وارد شود.');
      return;
    }
    try {
      await AppDatabase.instance.updateInstallmentSchedule(
        _int(row['id']), amount:amount, dueDate:due,
      );
      await _refresh();
    } catch (error) {
      _message('ذخیره تغییرات قسط انجام نشد: $error');
    }
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(value)));
  }

  int _lateCount(Map<String,Object?> loan) {
    final isLegacy=loan['history_type']=='legacy';
    if(isLegacy){
      final rows=_legacySchedule(loan);
      if(rows.isNotEmpty)return rows.where((r){final due=_legacyDate(r['due_date']);return due!=null&&due.isBefore(DateTime.now())&&_int(r['paid_amount'])<_int(r['amount']);}).length;
    }
    final issue=parseLegacyDate((isLegacy?loan['issued_at_raw']:loan['issued_at'])?.toString());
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

  Widget _header(Map<String,Object?> loan, int index) {
    final isLegacy = loan['history_type']=='legacy';
    final principal = _int(loan['principal']);
    final remaining = _int(loan['remaining']);
    final issue = isLegacy ? loan['issued_at_raw'] : loan['issued_at'];
    final schedule = isLegacy ? _legacySchedule(loan) : (loan['installments'] as List).cast<Map<String,Object?>>();
    final late = schedule.where((r){final due=_legacyDate(r['due_date']);return due!=null&&due.isBefore(DateTime.now())&&_int(r['paid_amount'])<_int(r['amount']);}).length;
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
          _LoanHeaderEditor(loan:loan,currency:widget.currency,onSaved:_refresh),
          PaymentHistoryEditor(
            title:'سوابق و ثبت پرداخت‌های این وام',
            currency:widget.currency,
            suggestedAmount: schedule.where((r)=>_int(r['paid_amount'])<_int(r['amount'])).isEmpty
              ? (remaining>0?remaining:0)
              : (_int(schedule.firstWhere((r)=>_int(r['paid_amount'])<_int(r['amount']))['amount'])-_int(schedule.firstWhere((r)=>_int(r['paid_amount'])<_int(r['amount']))['paid_amount'])).clamp(0,1<<60),
            history:(loan['payment_history'] as List? ?? const []).cast<Map<String,Object?>>(),
            onSave:(amount,date)async{
              if(isLegacy){await AppDatabase.instance.payMemberLegacyLoan(_int(loan['id']),amount,date);}
              else{await AppDatabase.instance.payLoanAmount(_int(loan['id']),amount,date);}
              await _refresh();
            },
            onDelete:(row)async{await AppDatabase.instance.deleteTransaction((_int(row['id'])));await _refresh();},
          ),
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
                Expanded(flex:3,child:isLegacy
                  ?Text(money(amount,widget.currency),overflow:TextOverflow.ellipsis)
                  :InkWell(onTap:()async{final c=TextEditingController(text:groupedNumber(_int(row['amount'])));final v=await showDialog<int>(context:context,builder:(ctx)=>AlertDialog(title:const Text('ویرایش مبلغ قسط'),content:TextField(controller:c,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:const InputDecoration(border:InputBorder.none)),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(ctx,_parseAmount(c.text)),child:const Text('ذخیره'))]));c.dispose();if(v==null)return;_saveCurrentInstallment(loan,row,v,row['due_date']?.toString().split('T').first??'');},child:Row(children:[Expanded(child:Text(money(amount,widget.currency),overflow:TextOverflow.ellipsis)),const Icon(Icons.edit_outlined,size:14)]))),
                Expanded(flex:2,child:Text(open==0?'پرداخت‌شده':paid>0?'جزئی':late?'معوق':'نشده',style:TextStyle(fontSize:12,color:open==0?Colors.green:paid>0?Colors.orange:late?Colors.red:Colors.blueGrey))),
              ]));
            }),
          ],
          const SizedBox(height:8),
          Text('برای ویرایش هر قسط، تاریخ و مبلغ را در همان ردیف تغییر بده و دکمه ذخیره را بزن.',style:TextStyle(color:Colors.blueGrey.shade600,fontSize:12)),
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
  void dispose(){super.dispose();}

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
              ...loans.asMap().entries.map((entry)=>_loanSummaryCard(entry.value,entry.key)),
            ],
          ),
    );
  }
}
).firstMatch(label);
    final parsedLabelNumber=labelNumber==null?null:int.tryParse(labelNumber.group(1)!);
    final preferredIndex=label.startsWith('وام اصلی')&&parsedLabelNumber!=null
        ?parsedLabelNumber-1:null;
    for(final source in sourceRows){
      try{
        final decoded=jsonDecode(source['cells_json'] as String);
        if(decoded is! Map||decoded['loanSchedules'] is! List||decoded['name']==null)continue;
        final payload=Map<String,dynamic>.from(decoded);
        if(normalizeLoanMemberName(payload['name'].toString())!=wantedName)continue;
        final sheet=(payload['sheet']??source['sheet_name']).toString();
        if(wantedSheet.isNotEmpty&&sheet!=wantedSheet)continue;
        final schedules=payload['loanSchedules'] as List;
        Map? matched;
        for(var i=0;i<schedules.length;i++){
          final raw=schedules[i];if(raw is! Map)continue;
          final candidate=Map<String,dynamic>.from(raw);
          final start=(candidate['startRow'] as num?)?.toInt()??i+1;
          if(start==wantedRow){matched=candidate;break;}
        }
        if(matched==null&&preferredIndex!=null&&preferredIndex>=0&&preferredIndex<schedules.length&&schedules[preferredIndex] is Map){
          matched=Map<String,dynamic>.from(schedules[preferredIndex] as Map);
        }
        if(matched==null){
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

  Future<void> _refresh() async {
    await AppDatabase.instance.ensureMemberLoanInstallments(widget.fundId,widget.memberId);
    final db = await AppDatabase.instance.database;
    final currentRows = await db.query('loans', where:'fund_id=? AND member_id=?', whereArgs:[widget.fundId,widget.memberId], orderBy:'issued_at DESC');
    final current = <Map<String,Object?>>[];
    for (final loan in currentRows) {
      final loanId=(loan['id'] as num).toInt();
      final rows = await db.query('installments', where:'loan_id=?', whereArgs:[loanId], orderBy:'due_date,id');
      final remaining = rows.fold<int>(0,(sum,row)=>sum+(_int(row['amount'])-_int(row['paid_amount'])).clamp(0,1<<60));
      final history=await db.query('transactions',columns:['id','date','amount'],where:'loan_id=? AND type=?',whereArgs:[loanId,'loan_payment'],orderBy:'date,id');
     current.add({...loan,'remaining':remaining,'installments':rows,'payment_history':history,'history_type':'app'});
    }
    final oldRows = await db.query('legacy_loan_records',where:'fund_id=? AND member_id=?',whereArgs:[widget.fundId,widget.memberId],orderBy:'source_sheet,source_row');
    final old=<Map<String,Object?>>[];
    for(final source in oldRows){
      final row=Map<String,Object?>.from(source);final id=(row['id'] as num).toInt();
      final principal=_int(row['principal']),remaining=_int(row['remaining']??row['principal']);
      // اگر جدول اصلی در رکورد محلی خالی یا خراب باشد، جدول واقعی همان وام را از ردیف منبع اکسل بازیابی کن.
      if(_legacySchedule(row).isEmpty){
        final sourceSchedule=await _findImportedSchedule(db,row);
        if(sourceSchedule!=null&&sourceSchedule.isNotEmpty){
          final encoded=jsonEncode(sourceSchedule);
          await db.update('legacy_loan_records',{'schedule_json':encoded},where:'id=?',whereArgs:[id]);
          row['schedule_json']=encoded;
        }
      }
      // فقط وام‌های غیر اصلیِ قدیمی که جدول مستقل ندارند، به‌صورت تک‌قسطی نمایش داده می‌شوند.
      if(_legacySchedule(row).isEmpty&&principal>0&&
          !(row['loan_label']?.toString().startsWith('وام اصلی')??false)){
        final issue=parseLegacyDate(row['issued_at_raw']?.toString());
        if(issue!=null){
          final month=DateTime(issue.year,issue.month+1,1);final last=DateTime(month.year,month.month+1,0).day;final due=DateTime(month.year,month.month,issue.day>last?last:issue.day);
          final paid=(principal-remaining).clamp(0,principal);
          final schedule=jsonEncode([{'label':'قسط ۱','amount':principal,'due':due.toIso8601String(),'paid':'','paid_amount':paid,'unit':'toman'}]);
          await db.update('legacy_loan_records',{'schedule_json':schedule},where:'id=?',whereArgs:[id]);row['schedule_json']=schedule;
        }
      }
      final history=await db.rawQuery("SELECT id,date,amount FROM transactions WHERE type='loan_payment' AND (period LIKE ? OR period LIKE ?) ORDER BY date,id",['member-legacy-loan:$id:%','managed-legacy-loan:$id:%']);
      old.add({...row,'remaining':row['remaining']??row['principal']??0,'payment_history':history,'history_type':'legacy'});
    }
    if (mounted) setState(()=>loans=[...current,...old]);
  }

  Future<void> _saveCurrentInstallment(Map<String,Object?> loan, Map<String,Object?> row, int amount, String date) async {
    final due = DateTime.tryParse(date.trim());
    final paid = _int(row['paid_amount']);
    if (amount <= 0 || amount < paid || due == null) {
      _message('مبلغ قسط باید حداقل برابر مبلغ پرداخت‌شده باشد و تاریخ به شکل YYYY-MM-DD وارد شود.');
      return;
    }
    try {
      await AppDatabase.instance.updateInstallmentSchedule(
        _int(row['id']), amount:amount, dueDate:due,
      );
      await _refresh();
    } catch (error) {
      _message('ذخیره تغییرات قسط انجام نشد: $error');
    }
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(value)));
  }

  int _lateCount(Map<String,Object?> loan) {
    final isLegacy=loan['history_type']=='legacy';
    if(isLegacy){
      final rows=_legacySchedule(loan);
      if(rows.isNotEmpty)return rows.where((r){final due=_legacyDate(r['due_date']);return due!=null&&due.isBefore(DateTime.now())&&_int(r['paid_amount'])<_int(r['amount']);}).length;
    }
    final issue=parseLegacyDate((isLegacy?loan['issued_at_raw']:loan['issued_at'])?.toString());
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

  Widget _header(Map<String,Object?> loan, int index) {
    final isLegacy = loan['history_type']=='legacy';
    final principal = _int(loan['principal']);
    final remaining = _int(loan['remaining']);
    final issue = isLegacy ? loan['issued_at_raw'] : loan['issued_at'];
    final schedule = isLegacy ? _legacySchedule(loan) : (loan['installments'] as List).cast<Map<String,Object?>>();
    final late = schedule.where((r){final due=_legacyDate(r['due_date']);return due!=null&&due.isBefore(DateTime.now())&&_int(r['paid_amount'])<_int(r['amount']);}).length;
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
          _LoanHeaderEditor(loan:loan,currency:widget.currency,onSaved:_refresh),
          PaymentHistoryEditor(
            title:'سوابق و ثبت پرداخت‌های این وام',
            currency:widget.currency,
            suggestedAmount: schedule.where((r)=>_int(r['paid_amount'])<_int(r['amount'])).isEmpty
              ? (remaining>0?remaining:0)
              : (_int(schedule.firstWhere((r)=>_int(r['paid_amount'])<_int(r['amount']))['amount'])-_int(schedule.firstWhere((r)=>_int(r['paid_amount'])<_int(r['amount']))['paid_amount'])).clamp(0,1<<60),
            history:(loan['payment_history'] as List? ?? const []).cast<Map<String,Object?>>(),
            onSave:(amount,date)async{
              if(isLegacy){await AppDatabase.instance.payMemberLegacyLoan(_int(loan['id']),amount,date);}
              else{await AppDatabase.instance.payLoanAmount(_int(loan['id']),amount,date);}
              await _refresh();
            },
            onDelete:(row)async{await AppDatabase.instance.deleteTransaction((_int(row['id'])));await _refresh();},
          ),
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
                Expanded(flex:3,child:isLegacy
                  ?Text(money(amount,widget.currency),overflow:TextOverflow.ellipsis)
                  :InkWell(onTap:()async{final c=TextEditingController(text:groupedNumber(_int(row['amount'])));final v=await showDialog<int>(context:context,builder:(ctx)=>AlertDialog(title:const Text('ویرایش مبلغ قسط'),content:TextField(controller:c,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:const InputDecoration(border:InputBorder.none)),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(ctx,_parseAmount(c.text)),child:const Text('ذخیره'))]));c.dispose();if(v==null)return;_saveCurrentInstallment(loan,row,v,row['due_date']?.toString().split('T').first??'');},child:Row(children:[Expanded(child:Text(money(amount,widget.currency),overflow:TextOverflow.ellipsis)),const Icon(Icons.edit_outlined,size:14)]))),
                Expanded(flex:2,child:Text(open==0?'پرداخت‌شده':paid>0?'جزئی':late?'معوق':'نشده',style:TextStyle(fontSize:12,color:open==0?Colors.green:paid>0?Colors.orange:late?Colors.red:Colors.blueGrey))),
              ]));
            }),
          ],
          const SizedBox(height:8),
          Text('برای ویرایش هر قسط، تاریخ و مبلغ را در همان ردیف تغییر بده و دکمه ذخیره را بزن.',style:TextStyle(color:Colors.blueGrey.shade600,fontSize:12)),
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
  void dispose(){super.dispose();}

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
              ...loans.asMap().entries.map((entry)=>_loanSummaryCard(entry.value,entry.key)),
            ],
          ),
    );
  }
}
