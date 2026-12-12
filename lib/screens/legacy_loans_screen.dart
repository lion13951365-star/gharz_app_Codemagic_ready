import 'dart:convert';
import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../utils/formatters.dart';

class LegacyLoansScreen extends StatefulWidget {
  final int fundId;
  final String currency;
  const LegacyLoansScreen({super.key,required this.fundId,required this.currency});
  @override
  State<LegacyLoansScreen> createState()=>_LegacyLoansScreenState();
}

class _LegacyLoansScreenState extends State<LegacyLoansScreen> {
  int revision=0;
  void refresh(){if(mounted)setState(()=>revision++);}

  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('سوابق وام‌های قدیمی صندوق اصلی')),
    body:FutureBuilder<Map<String,Object?>>(
      key:ValueKey(revision),
      future:_load(),
      builder:(context,s){
        if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
        if(s.hasError)return Center(child:Text('خطا در دریافت سوابق: ${s.error}'));
        final data=s.data!;
        final total=data['memberTotal'] as int;
        final rows=data['independent'] as List<Map<String,Object?>>;
        final aggregate=data['aggregate'] as int;
        final manualEntries=data['manualEntries'] as List<Map<String,Object?>>;
        final manualSum=manualEntries.fold<int>(0,(sum,row)=>sum+((row['amount'] as num?)?.toInt()??0));
        final manualTotal=manualSum>aggregate?manualSum:aggregate;
        Widget rowCard(Map<String,Object?> row)=>Card(child:ExpansionTile(
          leading:const Icon(Icons.receipt_long_outlined),
          title:Text((row['borrower_name'] as String?)??'وام‌گیرنده'),
          subtitle:Text('${row['record_kind']=='legacy_settled'?'وام تسویه‌شده قبلی':'وام متفرقه صندوق اصلی'} • ${row['source_sheet']}'),
          children:[
            ListTile(title:const Text('شرح'),subtitle:Text((row['loan_label'] as String?)??'')),
            ListTile(title:const Text('اصل وام'),trailing:Text(row['principal']==null?'ثبت نشده':money((row['principal'] as num).toInt(),widget.currency))),
            ListTile(title:const Text('مانده بدهی'),trailing:Text(row['remaining']==null?'ثبت نشده':money((row['remaining'] as num).toInt(),widget.currency))),
            if(((row['issued_at_raw'] as String?)??'').isNotEmpty)ListTile(title:const Text('تاریخ ثبت‌شده'),subtitle:Text(row['issued_at_raw'] as String)),
          ],
        ));
        return ListView(padding:const EdgeInsets.all(12),children:[
          Card(child:ListTile(
            leading:const Icon(Icons.insights,color:Colors.teal),
            title:const Text('مجموع وام‌های قبلی پرداخت‌شده به اعضا',style:TextStyle(fontWeight:FontWeight.bold)),
            subtitle:const Text('جمع مبالغ وام‌های پیشین اعضا؛ وام‌های متفرقه جداگانه نمایش داده می‌شوند.'),
            isThreeLine:true,
            trailing:Text(money(total,widget.currency),style:const TextStyle(fontWeight:FontWeight.bold)),
          )),
          const SizedBox(height:8),
          Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            const Text('ثبت مجموع وام‌های تسویه‌شده قبلی',style:TextStyle(fontWeight:FontWeight.bold,fontSize:16)),
            const SizedBox(height:6),
            const Text('اگر تعداد زیادی وام قدیمی در فایل وارد نشده‌اند، می‌توانی مجموع مبلغ آن‌ها را یکجا ثبت کنی. این مبلغ فقط شامل وام‌هایی باشد که در فهرست ثبت تکی وارد نکرده‌ای.',style:TextStyle(color:Colors.grey,fontSize:12)),
            const SizedBox(height:8),
            Row(children:[
              Expanded(child:Text('مبلغ ثبت‌شده: ${money(aggregate,widget.currency)}',style:const TextStyle(fontWeight:FontWeight.w600))),
              TextButton.icon(onPressed:()=>editAggregate(aggregate),icon:const Icon(Icons.edit_outlined),label:Text(aggregate==0?'ثبت مبلغ':'ویرایش')),
            ]),
          ]))),
          Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            const Text('ثبت تکی وام‌های تسویه‌شده قبلی',style:TextStyle(fontWeight:FontWeight.bold,fontSize:16)),
            const SizedBox(height:6),
            const Text('برای هر وام قدیمی یک ردیف جدا ثبت کن. این وام‌ها وارد فهرست وام‌های فعال و مانده مطالبات نمی‌شوند.',style:TextStyle(color:Colors.grey,fontSize:12)),
            const SizedBox(height:8),
            Row(children:[
              Expanded(child:Text('جمع ثبت‌های دستی: ${money(manualEntries.fold<int>(0,(sum,row)=>sum+((row['amount'] as num?)?.toInt()??0)),widget.currency)}',style:const TextStyle(fontWeight:FontWeight.w600))),
              FilledButton.icon(onPressed:()=>editEntry(),icon:const Icon(Icons.add),label:const Text('ثبت وام')),
            ]),
            const Divider(),
            if(manualEntries.isEmpty)const ListTile(dense:true,title:Text('هنوز وام قدیمی به‌صورت تکی ثبت نشده است.'))
            else ...manualEntries.map((entry)=>ListTile(
              contentPadding:EdgeInsets.zero,
              leading:const CircleAvatar(child:Icon(Icons.history)),
              title:Text(money((entry['amount'] as num).toInt(),widget.currency),style:const TextStyle(fontWeight:FontWeight.bold)),
              subtitle:Text([
                if(((entry['issued_date'] as String?)??'').trim().isNotEmpty)'تاریخ تقریبی: ${entry['issued_date']}',
                if(((entry['note'] as String?)??'').trim().isNotEmpty)(entry['note'] as String),
                'تسویه‌شده',
              ].join(' • ')),
              trailing:PopupMenuButton<String>(
                onSelected:(v){if(v=='edit')editEntry(entry:entry);if(v=='delete')deleteEntry(entry);},
                itemBuilder:(_)=>const [PopupMenuItem(value:'edit',child:Text('ویرایش')),PopupMenuItem(value:'delete',child:Text('حذف'))],
              ),
              onTap:()=>editEntry(entry:entry),
            )),
            const Divider(),
            ListTile(
              contentPadding:EdgeInsets.zero,
              title:const Text('جمع دو روش ثبت دستی',style:TextStyle(fontWeight:FontWeight.bold)),
              trailing:Text(money(manualTotal,widget.currency),style:const TextStyle(fontWeight:FontWeight.bold,color:Colors.teal)),
            ),
          ]))),
          const Padding(padding:EdgeInsets.fromLTRB(8,18,8,6),child:Text('وام‌های متفرقه صندوق اصلی',style:TextStyle(fontSize:16,fontWeight:FontWeight.bold))),
          if(rows.isEmpty)const ListTile(title:Text('وام متفرقه‌ای ثبت نشده است.')),
          ...rows.map(rowCard),
        ]);
      },
    ),
  );

  Future<Map<String,Object?>> _load()async{
    final db=await AppDatabase.instance.database;
    var memberTotal=0;
    final batches=await db.query('import_batches',where:'source_key=?',whereArgs:['fund-imam-hasan-1405-v1'],limit:1);
    if(batches.isNotEmpty){
      final sourceRows=await db.query('imported_source_rows',where:'batch_id=? AND row_number=0',whereArgs:[batches.first['id']]);
      for(final sourceRow in sourceRows){
        try{
          final payload=jsonDecode(sourceRow['cells_json'] as String);
          if(payload is! Map || payload['summary'] is! Map) continue;
          dynamic raw=(payload['summary'] as Map)['loanTotal'];
          while(raw is Map) raw=raw['cached'];
          final value=raw is num?raw.toInt():int.tryParse((raw?.toString()??'').replaceAll(',','').replaceAll('٬',''));
          if(value!=null) memberTotal+=value*1000;
        }catch(_){}
      }
    }else{
      final total=await AppDatabase.instance.totalLoansIssued(widget.fundId);
      final appRows=await db.rawQuery('SELECT COALESCE(SUM(principal),0) total FROM loans WHERE fund_id=?',[widget.fundId]);
      final current=(appRows.first['total'] as num).toInt();
      final ordinaryRows=await db.rawQuery("SELECT COALESCE(SUM(principal),0) total FROM legacy_loan_records WHERE fund_id=? AND auxiliary_fund_id IS NULL AND ((record_kind='legacy' AND source_sheet LIKE 'شماره%') OR record_kind='miscellaneous')",[widget.fundId]);
      final ordinary=(ordinaryRows.first['total'] as num).toInt();
      memberTotal=total-current-ordinary;
    }
    final rows=await db.query('legacy_loan_records',where:'fund_id=? AND auxiliary_fund_id IS NULL AND member_id IS NULL AND record_kind IN (?,?,?)',whereArgs:[widget.fundId,'legacy','miscellaneous','legacy_settled'],orderBy:'source_sheet,source_row');
    final aggregate=await AppDatabase.instance.historicalLoanTotal(widget.fundId);
    final manualEntries=await AppDatabase.instance.historicalLoanEntries(widget.fundId);
    return {'memberTotal':memberTotal,'independent':rows,'aggregate':aggregate,'manualEntries':manualEntries};
  }

  Future<void> editAggregate(int current)async{
    final controller=TextEditingController(text:current==0?'':current.toString());
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('مجموع وام‌های تسویه‌شده قبلی'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:controller,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مجموع مبلغ (${widget.currency})')),
        const SizedBox(height:8),
        const Text('این مبلغ در مجموع کل وام‌های پرداخت‌شده صفحه اول لحاظ می‌شود. فقط وام‌هایی را در این بخش ثبت کن که به‌صورت تکی در فهرست وام‌های قدیمی وارد نکرده‌ای؛ تا مبلغی دوبار شمرده نشود.',style:TextStyle(fontSize:12,color:Colors.grey)),
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ذخیره'))],
    ));
    final amount=parseGroupedNumber(controller.text)??0;
    controller.dispose();
    if(ok==true&&amount>=0){await AppDatabase.instance.setHistoricalLoanTotal(widget.fundId,amount);refresh();}
  }

  Future<void> editEntry({Map<String,Object?>? entry})async{
    final amount=TextEditingController(text:(entry?['amount'] as num?)?.toInt().toString()??'');
    final date=TextEditingController(text:(entry?['issued_date'] as String?)??'');
    final note=TextEditingController(text:(entry?['note'] as String?)??'');
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:Text(entry==null?'ثبت وام تسویه‌شده قدیمی':'ویرایش وام قدیمی'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'اصل مبلغ وام (${widget.currency})')),
        TextField(controller:date,decoration:const InputDecoration(labelText:'تاریخ تقریبی پرداخت (اختیاری)',hintText:'مثلاً سال ۱۴۰۰ یا مهر ۱۴۰۲')),
        TextField(controller:note,decoration:const InputDecoration(labelText:'توضیح (اختیاری)')),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ذخیره'))],
    ));
    final value=parseGroupedNumber(amount.text);
    if(ok==true&&value!=null&&value>0){
      await AppDatabase.instance.saveHistoricalLoanEntry(id:entry?['id'] as int?,fundId:widget.fundId,amount:value,issuedDate:date.text,note:note.text);
      refresh();
    }else if(ok==true&&mounted){
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مبلغ وام باید بیشتر از صفر باشد.')));
    }
    amount.dispose();date.dispose();note.dispose();
  }

  Future<void> deleteEntry(Map<String,Object?> entry)async{
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('حذف وام قدیمی'),
      content:const Text('این وام از سوابق ثبت‌شده دستی حذف شود؟'),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حذف'))],
    ));
    if(ok==true){await AppDatabase.instance.deleteHistoricalLoanEntry(entry['id'] as int,widget.fundId);refresh();}
  }
}
