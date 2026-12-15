import 'package:flutter/material.dart';
import '../data/app_database.dart';
import 'formatters.dart';
Future<bool> confirmAccountMovement({required BuildContext context,required int fundId,required int accountId,required int amount,required bool incoming,required String currency,required String title}) async {
 if(amount<=0)return false;
 final rows=await AppDatabase.instance.accounts(fundId);
 final matches=rows.where((row)=>(row['id'] as num).toInt()==accountId);
 if(matches.isEmpty)throw StateError('حساب انتخاب‌شده پیدا نشد.');
 final account=matches.first;final current=(account['balance'] as num).toInt();
 if(!context.mounted)return false;
 final approved=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(title),content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
  Text('حساب انتخاب‌شده: '+account['name'].toString()),
  Text('موجودی فعلی بانک: '+money(current,currency)),
  Text((incoming?'مبلغ ثبت دفتریِ دریافت: ':'مبلغ ثبت دفتریِ پرداخت: ')+money(amount,currency)),
  const Divider(),
  Text('موجودی بانک پس از ثبت: '+money(current,currency),style:const TextStyle(fontWeight:FontWeight.bold)),
  const SizedBox(height:8),
  const Text('این عملیات فقط در دفاتر صندوق ثبت می‌شود و موجودی حساب بانکی را تغییر نمی‌دهد. برای تغییر موجودی بانک، واریز یا برداشت واقعی بانکی را جداگانه ثبت کنید.'),
 ]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('بازگشت')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('تأیید ثبت دفتری'))]));
 return approved==true;
}
