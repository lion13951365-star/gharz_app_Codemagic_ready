import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../utils/formatters.dart';

class LegacyLoansScreen extends StatelessWidget {
  final int fundId;
  final String currency;
  const LegacyLoansScreen({super.key,required this.fundId,required this.currency});

  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('خلاصه سوابق وام اکسل')),
    body:FutureBuilder<Map<String,Object?>>(
      future:_load(),
      builder:(context,s){
        if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
        if(s.hasError)return Center(child:Text('خطا در دریافت سوابق: ${s.error}'));
        final data=s.data!;
        final total=data['memberTotal'] as int;
        final rows=data['independent'] as List<Map<String,Object?>>;
        final main=rows.where((x)=>x['record_kind']!='husseinzadeh').toList();
        final personal=rows.where((x)=>x['record_kind']=='husseinzadeh').toList();
        Widget rowCard(Map<String,Object?> row,bool isPersonal)=>Card(child:ExpansionTile(
          leading:Icon(isPersonal?Icons.account_balance_wallet_outlined:Icons.receipt_long_outlined),
          title:Text((row['borrower_name'] as String?)??'وام‌گیرنده'),
          subtitle:Text('${isPersonal?'صندوق شخصی حسین‌زاده':'وام متفرقه صندوق'} • ${row['source_sheet']}'),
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
            subtitle:const Text('سوابق قدیمی اعضا به‌صورت یک مبلغ تجمیعی نمایش داده می‌شود تا نام‌ها و برگه‌های تکراری دیده نشوند.'),
            isThreeLine:true,
            trailing:Text(money(total,currency),style:const TextStyle(fontWeight:FontWeight.bold)),
          )),
          const Padding(padding:EdgeInsets.fromLTRB(8,18,8,6),child:Text('وام‌های متفرقه صندوق اصلی',style:TextStyle(fontSize:16,fontWeight:FontWeight.bold))),
          if(main.isEmpty)const ListTile(title:Text('وام متفرقه‌ای ثبت نشده است.')),
          ...main.map((x)=>rowCard(x,false)),
          const Padding(padding:EdgeInsets.fromLTRB(8,18,8,6),child:Text('وام‌های صندوق شخصی آقای حسین‌زاده',style:TextStyle(fontSize:16,fontWeight:FontWeight.bold))),
          if(personal.isEmpty)const ListTile(title:Text('وامی ثبت نشده است.')),
          ...personal.map((x)=>rowCard(x,true)),
        ]);
      },
    ),
  );

  Future<Map<String,Object?>> _load()async{
    final db=await AppDatabase.instance.database;
    final total=await AppDatabase.instance.totalLoansIssued(fundId);
    final appRows=await db.rawQuery('SELECT COALESCE(SUM(principal),0) total FROM loans WHERE fund_id=?',[fundId]);
    final current=(appRows.first['total'] as num).toInt();
    final ordinaryRows=await db.rawQuery("SELECT COALESCE(SUM(principal),0) total FROM legacy_loan_records WHERE fund_id=? AND ((record_kind='legacy' AND source_sheet LIKE 'شماره%') OR record_kind='miscellaneous')",[fundId]);
    final ordinary=(ordinaryRows.first['total'] as num).toInt();
    final rows=await db.query('legacy_loan_records',where:'fund_id=? AND member_id IS NULL AND record_kind IN (?,?)',whereArgs:[fundId,'legacy','husseinzadeh'],orderBy:"CASE WHEN record_kind='husseinzadeh' THEN 1 ELSE 0 END,source_sheet,source_row");
    return {'memberTotal':total-current-ordinary,'independent':rows};
  }
}
