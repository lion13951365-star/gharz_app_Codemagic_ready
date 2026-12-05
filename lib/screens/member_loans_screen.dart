import 'dart:convert';
import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../utils/formatters.dart';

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
  int _value(String text)=>int.tryParse(text.replaceAll(',','').replaceAll('٬','').replaceAll(' ','').trim())??0;

  @override
  void initState(){
    super.initState();
    principal=TextEditingController(text:'${(widget.loan['principal'] as num?)?.toInt()??0}');
    remaining=TextEditingController(text:'${(widget.loan['remaining'] as num?)?.toInt()??0}');
    date=TextEditingController(text:(legacy?widget.loan['issued_at_raw']:widget.loan['issued_at'])?.toString().split('T').first??'');
    note=TextEditingController(text:(legacy?widget.loan['guarantor_name']:widget.loan['note'])?.toString()??'');
  }

  @override
  void didUpdateWidget(covariant _LoanHeaderEditor oldWidget){
    super.didUpdateWidget(oldWidget);
    if(oldWidget.loan['id']!=widget.loan['id']||oldWidget.loan['principal']!=widget.loan['principal']||oldWidget.loan['remaining']!=widget.loan['remaining']||oldWidget.loan['issued_at']!=widget.loan['issued_at']||oldWidget.loan['issued_at_raw']!=widget.loan['issued_at_raw']||oldWidget.loan['note']!=widget.loan['note']||oldWidget.loan['guarantor_name']!=widget.loan['guarantor_name']){
      principal.text='${(widget.loan['principal'] as num?)?.toInt()??0}';
      remaining.text='${(widget.loan['remaining'] as num?)?.toInt()??0}';
      date.text=(legacy?widget.loan['issued_at_raw']:widget.loan['issued_at'])?.toString().split('T').first??'';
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

  Widget field(String label,TextEditingController c,{double width=150,bool numeric=false})=>SizedBox(
    width:width,
    child:TextField(controller:c,keyboardType:numeric?TextInputType.number:TextInputType.text,
      decoration:InputDecoration(labelText:label,isDense:true,border:const OutlineInputBorder(),contentPadding:const EdgeInsets.symmetric(horizontal:9,vertical:10))),
  );

  @override
  Widget build(BuildContext context)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    const Text('اطلاعات اصلی وام • قابل ویرایش',style:TextStyle(fontWeight:FontWeight.w700)),
    const SizedBox(height:8),
    SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:[
      field('اصل وام (${widget.currency})',principal,numeric:true),
      const SizedBox(width:8),
      if(legacy)...[field('مانده بدهی',remaining,numeric:true),const SizedBox(width:8)],
      field('تاریخ وام',date,width:135),
      const SizedBox(width:8),
      field('توضیحات',note,width:190),
      const SizedBox(width:8),
      FilledButton.icon(onPressed:saving?null:save,icon:const Icon(Icons.save_outlined),label:Text(saving?'در حال ذخیره':'ذخیره اطلاعات')),
    ])),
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
  }

  int _int(dynamic value) => value is num ? value.toInt() : int.tryParse('$value') ?? 0;
  DateTime? _legacyDate(dynamic value) {
    if(value is Map && value['date']!=null) return parseLegacyDate(value['date'].toString());
    return parseLegacyDate(value?.toString());
  }
  String _dateInput(dynamic value) {
    if(value is Map && value['date']!=null)return value['date'].toString();
    return value?.toString()??'';
  }
  String _date(dynamic value) {
    final parsed = _legacyDate(value);
    return parsed == null ? '—' : jalali(parsed);
  }

  Future<void> _refresh() async {
    final db = await AppDatabase.instance.database;
    final currentRows = await db.query('loans', where:'fund_id=? AND member_id=?', whereArgs:[widget.fundId,widget.memberId], orderBy:'issued_at DESC');
    final current = <Map<String,Object?>>[];
    for (final loan in currentRows) {
      final rows = await db.query('installments', where:'loan_id=?', whereArgs:[loan['id']], orderBy:'due_date,id');
      final remaining = rows.fold<int>(0,(sum,row)=>sum+_int(row['amount'])-_int(row['paid_amount']));
      current.add({...loan,'remaining':remaining,'installments':rows,'history_type':'app'});
    }
    final oldRows = await db.query('legacy_loan_records',where:'fund_id=? AND member_id=?',whereArgs:[widget.fundId,widget.memberId],orderBy:'source_sheet,source_row');
    final old = oldRows.map((row)=>{...row,'history_type':'legacy'}).toList();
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

  Future<void> _saveLegacySchedule(Map<String,Object?> loan, List<Map<String,Object?>> schedule) async {
    final encoded = jsonEncode(schedule);
    final principal = schedule.fold<int>(0,(sum,row)=>sum+_int(row['amount'])*1000);
    final remaining = schedule.fold<int>(0,(sum,row){
      final paid = _legacyDate(row['paid']) != null;
      return sum + (paid ? 0 : _int(row['amount']) * 1000);
    });
    try {
      await AppDatabase.instance.updateMemberLegacyLoanSchedule(
        _int(loan['id']), scheduleJson:encoded, principal:principal, remaining:remaining,
      );
      await _refresh();
    } catch (error) {
      _message('ذخیره جدول اقساط انجام نشد: $error');
    }
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(value)));
  }

  Widget _editableCell(String value, TextEditingController controller, {double width=110}) =>
    SizedBox(width:width,child:TextField(controller:controller,keyboardType:TextInputType.number,decoration:const InputDecoration(isDense:true,border:OutlineInputBorder(),contentPadding:EdgeInsets.symmetric(horizontal:7,vertical:8))));

  int _lateCount(Map<String,Object?> loan) {
    final isLegacy=loan['history_type']=='legacy';
    final schedule=isLegacy?_legacyRows(loan):(loan['installments'] as List).cast<Map<String,Object?>>();
    return isLegacy
      ? schedule.where((r){final due=_legacyDate(r['due']);return due!=null&&due.isBefore(DateTime.now())&&_legacyDate(r['paid'])==null;}).length
      : schedule.where((r){final due=parseLegacyDate(r['due_date']?.toString());return due!=null&&due.isBefore(DateTime.now())&&_int(r['paid_amount'])<_int(r['amount']);}).length;
  }

  Widget _loanSummaryCard(Map<String,Object?> loan,int index) {
    final isLegacy=loan['history_type']=='legacy';
    final late=_lateCount(loan);
    final principal=_int(loan['principal']);
    final remaining=_int(loan['remaining']);
    final issue=isLegacy?loan['issued_at_raw']:loan['issued_at'];
    final title=isLegacy
      ? ((loan['loan_label']?.toString().isNotEmpty==true)?loan['loan_label'].toString():'وام قبلی')
      : 'وام شماره ${loan['id']}';
    return Card(
      margin:const EdgeInsets.only(bottom:12),
      clipBehavior:Clip.antiAlias,
      child:InkWell(
        onTap:()=>setState(()=>selectedLoanKey=_loanKey(loan)),
        child:Padding(
          padding:const EdgeInsets.all(14),
          child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Row(children:[
              CircleAvatar(backgroundColor:const Color(0xFFE2F2EF),child:Text('${index+1}',style:const TextStyle(color:Color(0xFF147D72),fontWeight:FontWeight.bold))),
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
    final schedule = isLegacy ? _legacyRows(loan) : (loan['installments'] as List).cast<Map<String,Object?>>();
    final late = isLegacy
      ? schedule.where((r){final due=_legacyDate(r['due']);return due!=null&&due.isBefore(DateTime.now())&&_legacyDate(r['paid'])==null;}).length
      : schedule.where((r){final due=parseLegacyDate(r['due_date']?.toString());return due!=null&&due.isBefore(DateTime.now())&&_int(r['paid_amount'])<_int(r['amount']);}).length;
    return Card(
      margin:const EdgeInsets.only(bottom:16),
      child:Padding(
        padding:const EdgeInsets.all(14),
        child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Row(children:[
            CircleAvatar(backgroundColor:const Color(0xFFE2F2EF),child:Text('${index+1}',style:const TextStyle(color:Color(0xFF147D72),fontWeight:FontWeight.bold))),
            const SizedBox(width:10),
            Expanded(child:Text(isLegacy?(loan['loan_label']?.toString().isNotEmpty==true?loan['loan_label'].toString():'وام قبلی'): 'وام شماره ${loan['id']}',style:const TextStyle(fontWeight:FontWeight.bold,fontSize:17))),
            Chip(label:Text(late>0?'$late قسط معوق':'بدون معوق'),backgroundColor:late>0?const Color(0xFFFFE8E5):const Color(0xFFE4F4E9)),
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
          if(schedule.isEmpty)
            const Padding(padding:EdgeInsets.all(12),child:Text('برای این وام جدول اقساط ثبت نشده است.'))
          else
            SingleChildScrollView(
              scrollDirection:Axis.horizontal,
              child:DataTable(
                headingRowColor:WidgetStateProperty.all(const Color(0xFFEAF2F6)),
                columns:const [
                  DataColumn(label:Text('ردیف')),
                  DataColumn(label:Text('تاریخ سررسید')),
                  DataColumn(label:Text('مبلغ قسط')),
                  DataColumn(label:Text('پرداخت‌شده')),
                  DataColumn(label:Text('تاریخ پرداخت')),
                  DataColumn(label:Text('مانده قسط')),
                  DataColumn(label:Text('وضعیت')),
                  DataColumn(label:Text('ذخیره')),
                ],
                rows:List.generate(schedule.length,(i){
                  final row=schedule[i];
                  final legacy=isLegacy;
                  final rawAmount=legacy?_int(row['amount'])*1000:_int(row['amount']);
                  final rawPaid=legacy?(parseLegacyDate(row['paid']?.toString())==null?0:rawAmount):_int(row['paid_amount']);
                  final due=legacy?_legacyDate(row['due']):parseLegacyDate(row['due_date']?.toString());
                  final dateController=TextEditingController(text:legacy?_dateInput(row['due']):(row['due_date']?.toString().split('T').first??''));
                  final amountController=TextEditingController(text:legacy?' ${_int(row['amount'])}':'$rawAmount');
                  final outstanding=(rawAmount-rawPaid).clamp(0,1<<60);
                  final late=due!=null&&due.isBefore(DateTime.now())&&outstanding>0;
                  final status=outstanding==0?'پرداخت‌شده':late?'معوق':'سررسیدنشده';
                  return DataRow(cells:[
                    DataCell(Text(faDigits('${i+1}'))),
                    DataCell(SizedBox(width:125,child:TextField(controller:dateController,decoration:const InputDecoration(isDense:true,border:OutlineInputBorder(),hintText:'YYYY-MM-DD'),style:const TextStyle(fontSize:12)))),
                    DataCell(SizedBox(width:105,child:TextField(controller:amountController,keyboardType:TextInputType.number,decoration:const InputDecoration(isDense:true,border:OutlineInputBorder()),style:const TextStyle(fontSize:12)))),
                    DataCell(Text(money(rawPaid,widget.currency))),
                    DataCell(Text(legacy?_date(row['paid']):_date(row['paid_at']))),
                    DataCell(Text(money(outstanding,widget.currency))),
                    DataCell(Text(status,style:TextStyle(color:late?Colors.red:outstanding==0?Colors.green:Colors.blueGrey))),
                    DataCell(IconButton(tooltip:'ذخیره تغییرات این قسط',icon:const Icon(Icons.save_outlined),onPressed:(){
                      final updatedAmount=int.tryParse(amountController.text.replaceAll(' ','').replaceAll(',','').trim());
                      if(updatedAmount==null){_message('مبلغ قسط معتبر نیست.');return;}
                      if(legacy){
                        final next=List<Map<String,Object?>>.from(schedule);
                        next[i]={...next[i],'due':dateController.text.trim(),'amount':updatedAmount};
                        _saveLegacySchedule(loan,next);
                      }else{
                        _saveCurrentInstallment(loan,row,updatedAmount,dateController.text.trim());
                      }
                    })),
                  ]);
                }),
              ),
            ),
          const SizedBox(height:8),
          Text('برای ویرایش هر قسط، تاریخ و مبلغ را در همان ردیف تغییر بده و دکمه ذخیره را بزن.',style:TextStyle(color:Colors.blueGrey.shade600,fontSize:12)),
        ]),
      ),
    );
  }

  List<Map<String,Object?>> _legacyRows(Map<String,Object?> loan) {
    try {
      final raw=jsonDecode((loan['schedule_json'] as String?)??'[]');
      if(raw is List) return raw.whereType<Map>().map((e)=>Map<String,Object?>.from(e)).toList();
    } catch (_) {}
    return [];
  }

  Widget _summary(String label,String value)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(label,style:const TextStyle(fontSize:11,color:Colors.blueGrey)),
    const SizedBox(height:3),
    Text(value,style:const TextStyle(fontSize:14,fontWeight:FontWeight.w700)),
  ]);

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
        title:Text(selected==null?'خلاصه وام‌های ${widget.memberName}':'جزئیات ${selected['loan_label']??'وام شماره ${selected['id']}'}'),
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
