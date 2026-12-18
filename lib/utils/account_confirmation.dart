import 'package:flutter/material.dart';
import '../data/app_database.dart';
import 'formatters.dart';

/// Shared confirmation preview for operations that change a fund's stored account balance.
/// The transaction is committed only after the user approves this dialog.
Future<bool> confirmAccountMovement({required BuildContext context,required int fundId,required int accountId,required int amount,required bool incoming,required String currency,required String title}) async {
 if(amount<=0)return false;
 final rows=await AppDatabase.instance.accounts(fundId);
 final matches=rows.where((row)=>(row['id'] as num).toInt()==accountId);
 if(matches.isEmpty)throw StateError('حساب انتخاب‌شده پیدا نشد.');
 final account=matches.first;final current=(account['balance'] as num).toInt();
 final delta=incoming?amount:-amount;final projected=current+delta;
 if(!context.mounted)return false;
 final approved=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(title),content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
  Text('حساب: '+account['name'].toString()),
  Text('موجودی فعلی: '+money(current,currency)),
  Text((incoming?'مبلغ واریز: ':'مبلغ برداشت: ')+money(amount,currency)),
  const Divider(),
  Text('موجودی پس از ثبت: '+money(projected,currency),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold,color:Colors.green)),
  const SizedBox(height:8),
  const Text('پس از تأیید، ثبت در دفتر انجام می‌شود و موجودی ذخیره‌شده حساب نیز به همین میزان تغییر می‌کند.'),
  const SizedBox(height:8),
  const Text('موجودی نهایی را با پیامک یا گردش حساب بانک تطبیق بده.'),
 ]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('بازگشت')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('تأیید و ثبت'))]));
 return approved==true;
}
