import 'package:flutter/material.dart';
import '../data/app_database.dart';
import 'formatters.dart';
Future<bool> confirmAccountMovement({required BuildContext context,required int fundId,required int accountId,required int amount,required bool incoming,required String currency,required String title}) async {
 if(amount<=0)return false;
 final rows=await AppDatabase.instance.accounts(fundId);
 final matches=rows.where((row)=>(row['id'] as num).toInt()==accountId);
 if(matches.isEmpty)throw StateError('حساب انتخاب‌شده پیدا نشد.');
 final account=matches.first;final current=(account['balance'] as num).toInt();final projected=current+(incoming?amount:-amount);
 if(!context.mounted)return false;
 final approved=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(title),content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
  Text('حساب انتخاب‌شده: '+account['name'].toString()),Text('موجودی فعلی: '+money(current,currency)),
  Text((incoming?'مبلغ واریز / دریافت: ':'مبلغ برداشت / پرداخت: ')+money(amount,currency)),const Divider(),
  Text('موجودی حساب پس از ثبت: '+money(projected,currency),style:const TextStyle(fontWeight:FontWeight.bold)),
  const SizedBox(height:8),const Text('موجودی پیشنهادی را با پیامک بانک یا موجودی واقعی حساب تطبیق بده.'),
 ]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('بازگشت و اصلاح')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('تأیید و ثبت'))]));
 return approved==true;
}
