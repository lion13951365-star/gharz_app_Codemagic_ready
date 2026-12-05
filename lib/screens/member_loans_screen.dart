import 'dart:convert';
import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../utils/formatters.dart';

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

  @override
  void initState() {
    super.initState();
    loans = widget.loans.map((e) => Map<String,Object?>.from(e)).toList();
  }

  int _int(dynamic value) => value is num ? value.toInt() : int.tryParse('$value') ?? 0;
  String _date(dynamic value) {
    final parsed = parseLegacyDate(value?.toString());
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

  Future<void> _editCurrentInstallment(Map<String,Object?> loan, Map<String,Object?> row) async {
    final amount = TextEditingController(text:'${_int(row['amount'])}');
    final due = TextEditingController(text:(row['due_date'] as String).substring(0,10));
    final paid = _int(row['paid_amount']);
    final newAmount = int.tryParse(amount.text.replaceAll(',','').trim());
    final newDue = DateTime.tryParse(due.text);
    // ویرایش سلول‌ها در همان ردیف جدول انجام می‌شود؛ این متد فقط ذخیره نهایی را انجام می‌دهد.
    if (newAmount == null || newAmount < paid || newAmount <= 0 || newDue == null) {
      amount.dispose(); due.dispose();
      return;
    }
    final db = await AppDatabase.instance.database;
    await db.transaction((tx) async {
      await tx.update('installments',{'amount':newAmount,'due_date':newDue.toIso8601String()},where:'id=? AND loan_id=?',whereArgs:[row['id'],loan['id']]);
      await tx.insert('audit_log',{'entity':'installment','entity_id':row['id'],'action':'update','details':'amount:$newAmount • due:${newDue.toIso8601String()}','created_at':DateTime.now().toIso8601String()});
    });
    amount.dispose(); due.dispose();
    await _refresh();
  }

  Future<void> _saveCurrentInstallment(Map<String,Object?> loan, Map<String,Object?> row, int amount, String date) async {
    final due = DateTime.tryParse(date.trim());
    final paid = _int(row['paid_amount']);
    if (amount <= 0 || amount < paid || due == null) {
      _message('مبلغ قسط باید حداقل برابر مبلغ پرداخت‌شده باشد و تاریخ به شکل YYYY-MM-DD وارد شود.');
      return;
    }
    final db = await AppDatabase.instance.database;
    await db.transaction((tx) async {
      await tx.update('installments',{'amount':amount,'due_date':due.toIso8601String()},where:'id=? AND loan_id=?',whereArgs:[row['id'],loan['id']]);
      await tx.insert('audit_log',{'entity':'installment','entity_id':row['id'],'action':'update','details':'amount:$amount • due:${due.toIso8601String()}','created_at':DateTime.now().toIso8601String()});
    });
    await _refresh();
  }

  Future<void> _saveLegacySchedule(Map<String,Object?> loan, List<Map<String,Object?>> schedule) async {
    final encoded = jsonEncode(schedule);
    final db = await AppDatabase.instance.database;
    await db.update('legacy_loan_records',{'schedule_json':encoded},where:'id=? AND member_id=?',whereArgs:[loan['id'],widget.memberId]);
    await db.insert('audit_log',{'entity':'member_legacy_loan','entity_id':loan['id'],'action':'schedule_update','details':'ویرایش جدول اقساط وام قبلی','created_at':DateTime.now().toIso8601String()});
    await _refresh();
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(value)));
  }

  Widget _editableCell(String value, TextEditingController controller, {double width=110}) =>
    SizedBox(width:width,child:TextField(controller:controller,keyboardType:TextInputType.number,decoration:const InputDecoration(isDense:true,border:OutlineInputBorder(),contentPadding:EdgeInsets.symmetric(horizontal:7,vertical:8))));

  Widget _header(Map<String,Object?> loan, int index) {
    final isLegacy = loan['history_type']=='legacy';
    final principal = _int(loan['principal']);
    final remaining = _int(loan['remaining']);
    final issue = isLegacy ? loan['issued_at_raw'] : loan['issued_at'];
    final schedule = isLegacy ? _legacyRows(loan) : (loan['installments'] as List).cast<Map<String,Object?>>();
    final late = isLegacy
      ? schedule.where((r){final due=parseLegacyDate(r['due']?.toString());return due!=null&&due.isBefore(DateTime.now())&&parseLegacyDate(r['paid']?.toString())==null;}).length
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
                  DataColumn(label:Text('مانده قسط')),
                  DataColumn(label:Text('وضعیت')),
                  DataColumn(label:Text('ذخیره')),
                ],
                rows:List.generate(schedule.length,(i){
                  final row=schedule[i];
                  final legacy=isLegacy;
                  final rawAmount=legacy?_int(row['amount'])*1000:_int(row['amount']);
                  final rawPaid=legacy?(parseLegacyDate(row['paid']?.toString())==null?0:rawAmount):_int(row['paid_amount']);
                  final due=legacy?parseLegacyDate(row['due']?.toString()):parseLegacyDate(row['due_date']?.toString());
                  final dateController=TextEditingController(text:legacy?(row['due']?.toString()??''):(row['due_date']?.toString().split('T').first??''));
                  final amountController=TextEditingController(text:legacy?' ${_int(row['amount'])}':'$rawAmount');
                  final outstanding=(rawAmount-rawPaid).clamp(0,1<<60);
                  final late=due!=null&&due.isBefore(DateTime.now())&&outstanding>0;
                  final status=outstanding==0?'پرداخت‌شده':late?'معوق':'سررسیدنشده';
                  return DataRow(cells:[
                    DataCell(Text(faDigits('${i+1}'))),
                    DataCell(SizedBox(width:125,child:TextField(controller:dateController,decoration:const InputDecoration(isDense:true,border:OutlineInputBorder(),hintText:'YYYY-MM-DD'),style:const TextStyle(fontSize:12)))),
                    DataCell(SizedBox(width:105,child:TextField(controller:amountController,keyboardType:TextInputType.number,decoration:const InputDecoration(isDense:true,border:OutlineInputBorder()),style:const TextStyle(fontSize:12)))),
                    DataCell(Text(money(rawPaid,widget.currency))),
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
  Widget build(BuildContext context) => Scaffold(
    appBar:AppBar(title:Text('وام‌های ${widget.memberName}')),
    body:loans.isEmpty?const Center(child:Text('برای این عضو وامی ثبت نشده است.')):ListView(
      padding:const EdgeInsets.all(12),
      children:loans.asMap().entries.map((e)=>_header(e.value,e.key)).toList(),
    ),
  );
}
