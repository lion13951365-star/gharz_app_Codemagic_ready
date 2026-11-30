import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../utils/formatters.dart';

class LegacyLoansScreen extends StatelessWidget {
  final int fundId;
  final String currency;
  const LegacyLoansScreen({super.key,required this.fundId,required this.currency});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('سوابق وام و ضمانت‌های اکسل')),
    body: FutureBuilder<List<Map<String,Object?>>>(
      future: _load(),
      builder: (context,snapshot) {
        if(snapshot.connectionState==ConnectionState.waiting) return const Center(child:CircularProgressIndicator());
        final rows=snapshot.data??[];
        if(rows.isEmpty) return const Center(child:Text('سابقه‌ای وارد نشده است.'));
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: rows.length,
          itemBuilder:(context,index) {
            final row=rows[index];
            final recordKind=row['record_kind'] as String?; final sourceSheet=row['source_sheet'] as String; final kind=recordKind=='husseinzadeh'?'وام صندوق شخصی حسین‌زاده':recordKind=='guarantee'?'ضمانت':sourceSheet.startsWith('شماره')?'وام صندوق اصلی':'وام عضو';
            final principal=row['principal'] as int?;
            final remaining=row['remaining'] as int?;
            final schedule=(row['schedule_json'] as String?)??'[]';
            return Card(child:ExpansionTile(
              title:Text(row['borrower_name'] as String,style:const TextStyle(fontWeight:FontWeight.bold)),
              subtitle:Text('$kind • ${row['source_sheet']} • ${(row['issued_at_raw'] as String).isEmpty?'تاریخ نامشخص':row['issued_at_raw']}'),
              children:[
                ListTile(title:const Text('شرح'),subtitle:Text(row['loan_label'] as String)),
                ListTile(title:const Text('ضامن'),subtitle:Text((row['guarantor_name'] as String?)?.isEmpty==true?'ثبت نشده':row['guarantor_name'] as String)),
                ListTile(title:const Text('اصل وام'),trailing:Text(principal==null?'نامشخص':money(principal,currency))),
                ListTile(title:const Text('مانده ثبت‌شده'),trailing:Text(remaining==null?'نامشخص':money(remaining,currency))),
                ListTile(title:const Text('جزئیات اقساط خام'),subtitle:Text(schedule=='[]'?'در فایل جزئیات اقساط ثبت نشده است.':'جزئیات اقساط در سابقه واردشده نگهداری شده است.')),
              ],
            ));
          },
        );
      },
    ),
  );

  Future<List<Map<String,Object?>>> _load() async {
    final db=await AppDatabase.instance.database;
    return db.query('legacy_loan_records',where:'fund_id=?',whereArgs:[fundId],orderBy:"CASE WHEN record_kind='guarantee' THEN 0 ELSE 1 END,source_sheet,source_row");
  }
}
