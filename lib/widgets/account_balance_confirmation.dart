import 'package:flutter/material.dart';
import '../utils/formatters.dart';

Future<bool> confirmAccountBalanceChange({required BuildContext context,required String accountName,required int currentBalance,required int amount,required int balanceDelta,required String currency,String title='تأیید ثبت و تغییر موجودی حساب',String extraNote='پس از تأیید، موجودی ذخیره‌شده حساب به همین میزان تغییر می‌کند.'}) async {
 final projected=currentBalance+balanceDelta;
 final result=await showDialog<bool>(context:context,builder:(dialogContext)=>AlertDialog(title:Text(title),content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[Text('حساب: $accountName'),Text('موجودی فعلی: '+money(currentBalance,currency)),Text((balanceDelta<0?'مبلغ برداشت: ':'مبلغ واریز: ')+money(amount,currency)),const SizedBox(height:12),Text('موجودی پس از ثبت: '+money(projected,currency),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold,color:Colors.green)),const SizedBox(height:12),Text(extraNote),const SizedBox(height:8),const Text('عدد نهایی را با موجودی واقعی بانک تطبیق بده.')]),actions:[TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:const Text('بازگشت')),FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:const Text('تأیید و ثبت'))]));
 return result==true;
}
