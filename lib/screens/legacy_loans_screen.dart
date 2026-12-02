import 'dart:convert';
import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../utils/formatters.dart';

class LegacyLoansScreen extends StatelessWidget {
  final int fundId;
  final String currency;
  const LegacyLoansScreen({super.key,required this.fundId,required this.currency});

  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('سوابق وام‌های قدیمی صندوق اصلی')),
    body:FutureBuilder<Map<String,Object?>>(
      future:_load(),
      builder:(context,s){
        if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
        if(s.hasError)return Center(child:Text('خطا در دریافت سوابق: ${s.error}'));
        final data=s.data!;
        final total=data['memberTotal'] as int;
        final rows=data['independent'] as List<Map<String,Object?>>;
        Widget rowCard(Map<String,Object?> row)=>Card(child:ExpansionTile(
          leading:const Icon(Icons.receipt_long_outlined),
          title:Text((row['borrower_name'] as String?)??'وام‌گیرنده'),
          subtitle:Text('وام متفرقه صندوق اصلی • ${row['source_sheet']}'),
          children:[
            ListTile(title:const Text('شرح'),subtitle:Text((row['loan_label'] as String?)??'')),
            ListTile(title:const Text('اصل وام'),trailing:Text(row['principal']==null?'ثبت نشده':money((row['principal'] as num).toInt(),currency))),
            ListTile(title:const Text('مانده بدهی'),trailing:Text(row['remaining']==null?'ثبت نشده':money((row['remaining'] as num).toInt(),currency))),
            if(((row['issued_at_raw'] as String?)??'').isNotEmpty)ListTile(title:const Text('تاریخ ثبت‌شده'),subtitle:Text(row['issued_at_raw'] as String)),
          ],
        ));
        return ListView(padding:const EdgeInsets.all(12),children:[
          Card(child:ListTile(
            leading:const Icon(Icons.insights,color:Colors.teal),
            title:const Text('مجموع وام‌های قبلی پرداخت‌شده به اعضا طبق اکسل',style:TextStyle(fontWeight:FontWeight.bold)),
            subtitle:const Text('سوابق وام اعضا به‌صورت مبلغ تجمیعی محاسبه شده است. وام‌های صندوق‌های متفرقه در گزارش صندوق اصلی محاسبه نمی‌شوند.'),
            isThreeLine:true,
            trailing:Text(money(total,currency),style:const TextStyle(fontWeight:FontWeight.bold)),
          )),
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
      final total=await AppDatabase.instance.totalLoansIssued(fundId);
      final appRows=await db.rawQuery('SELECT COALESCE(SUM(principal),0) total FROM loans WHERE fund_id=?',[fundId]);
      final current=(appRows.first['total'] as num).toInt();
      final ordinaryRows=await db.rawQuery("SELECT COALESCE(SUM(principal),0) total FROM legacy_loan_records WHERE fund_id=? AND auxiliary_fund_id IS NULL AND ((record_kind='legacy' AND source_sheet LIKE 'شماره%') OR record_kind='miscellaneous')",[fundId]);
      final ordinary=(ordinaryRows.first['total'] as num).toInt();
      memberTotal=total-current-ordinary;
    }
    final rows=await db.query('legacy_loan_records',where:'fund_id=? AND auxiliary_fund_id IS NULL AND member_id IS NULL AND record_kind IN (?,?)',whereArgs:[fundId,'legacy','miscellaneous'],orderBy:'source_sheet,source_row');
    return {'memberTotal':memberTotal,'independent':rows};
  }
}
