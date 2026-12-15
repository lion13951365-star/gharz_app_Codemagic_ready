import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../utils/formatters.dart';

class ReconciliationScreen extends StatefulWidget {
 final int fundId; final String currency; final VoidCallback onChanged;
 const ReconciliationScreen({super.key,required this.fundId,required this.currency,required this.onChanged});
 @override State<ReconciliationScreen> createState()=>_ReconciliationScreenState();
}
class _ReconciliationScreenState extends State<ReconciliationScreen>{
 final shortage=TextEditingController(); int revision=0;
 @override void initState(){super.initState();loadShortage();}
 @override void dispose(){shortage.dispose();super.dispose();}
 int parse(String value){var s=value.replaceAll(',','').replaceAll('٬','').replaceAll(' ','');const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';for(var i=0;i<10;i++){s=s.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}return int.tryParse(s)??0;}
 Future<void> loadShortage()async{
  final db=AppDatabase.instance;final settings=await db.fundControlSettings(widget.fundId);var amount=settings['accepted_shortage']??0;
  if(amount<0){amount=amount.abs();await db.saveAcceptedShortage(widget.fundId,amount);}
  if(amount==0){final funds=await db.funds();final matches=funds.where((x)=>(x['id'] as num).toInt()==widget.fundId);final name=matches.isEmpty?'':(matches.first['name']??'').toString();
   if(name.contains('امام حسن مجتبی'))amount=205000;else if(name.contains('جوانان جوشقان'))amount=2580000;
   if(amount>0)await db.saveAcceptedShortage(widget.fundId,amount);
  }
  if(mounted)setState(()=>shortage.text=groupedNumber(amount));
 }
 Future<void> refresh()async{if(mounted)setState(()=>revision++);widget.onChanged();}
 Future<List<Map<String,Object?>>> getAccounts()async{var rows=await AppDatabase.instance.accounts(widget.fundId);if(rows.isEmpty){await AppDatabase.instance.defaultAccountId(widget.fundId);rows=await AppDatabase.instance.accounts(widget.fundId);}return rows;}

 @override Widget build(BuildContext context)=>Scaffold(
  appBar:AppBar(title:const Text('کنترل تراز و پول‌های بی‌صاحب')),
  floatingActionButton:FloatingActionButton.extended(onPressed:addUnclaimed,icon:const Icon(Icons.add),label:const Text('ثبت پول بی‌صاحب')),
  body:FutureBuilder<Map<String,int>>(key:ValueKey(revision),future:AppDatabase.instance.fundReconciliation(widget.fundId),builder:(context,s){
   if(!s.hasData)return const Center(child:CircularProgressIndicator());final r=s.data!;final diff=r['difference']??0;final accepted=r['acceptedShortage']??0;
   return ListView(padding:const EdgeInsets.all(16),children:[
    Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     Text(diff==0?'تراز صندوق متعادل است':'هشدار: اختلاف جدید صندوق '+money(diff.abs(),widget.currency),style:TextStyle(fontSize:18,fontWeight:FontWeight.bold,color:diff==0?Colors.green:Colors.red)),
     const SizedBox(height:8),Text('موجودی حساب‌ها: '+money(r['bankBalance']??0,widget.currency)),
     Text('اختلاف خام پیش از لحاظ کسری قدیمی: '+money(r['rawDifference']??0,widget.currency)),
     Text('مانده کسری قدیمی: '+money(accepted,widget.currency)),
     Text('پول بی‌صاحب تعیین‌تکلیف‌نشده: '+money(r['unclaimedLedger']??0,widget.currency)),
     const SizedBox(height:6),const Text('کسری قدیمی قبلاً در مبنای تراز اعمال شده است؛ این عدد فقط مانده قابل جبران را نشان می‌دهد و دوباره از صندوق کم نمی‌شود.',style:TextStyle(fontSize:12,color:Colors.grey)),
    ]))),
    Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     const Text('مدیریت کسری قدیمی',style:TextStyle(fontWeight:FontWeight.bold,fontSize:16)),const SizedBox(height:6),
     const Text('مبلغ زیر مانده کسری پذیرفته‌شده است. برای ثبت واریز واقعی از گزینه جبران کسری استفاده کن.'),
     TextField(controller:shortage,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مانده کسری ('+widget.currency+')')),
     const SizedBox(height:8),Wrap(spacing:8,children:[
      FilledButton(onPressed:()async{final amount=parse(shortage.text);await AppDatabase.instance.saveAcceptedShortage(widget.fundId,amount);await refresh();if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مانده کسری ذخیره شد.')));},child:const Text('ذخیره مانده کسری')),
      OutlinedButton.icon(onPressed:accepted>0?()=>repayShortage(accepted):null,icon:const Icon(Icons.account_balance_wallet_outlined),label:const Text('ثبت جبران کسری')),
     ]),
    ]))),
    const SizedBox(height:8),const Text('سوابق جبران کسری',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
    FutureBuilder<List<Map<String,Object?>>>(future:AppDatabase.instance.shortageRepayments(widget.fundId),builder:(context,items){
     if(!items.hasData)return const LinearProgressIndicator();final rows=items.data!;if(rows.isEmpty)return const Card(child:ListTile(title:Text('هنوز جبرانی ثبت نشده است.')));
     return Column(children:rows.map((x)=>Card(child:ListTile(leading:const Icon(Icons.check_circle_outline,color:Colors.teal),title:Text(money((x['amount'] as num).toInt(),widget.currency),style:const TextStyle(fontWeight:FontWeight.bold)),subtitle:Text(jalali(DateTime.parse(x['date'] as String))+' • '+(x['note']??'').toString())))).toList());
    }),
    const SizedBox(height:12),const Text('دفتر پول‌های بی‌صاحب',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
    FutureBuilder<List<Map<String,Object?>>>(future:AppDatabase.instance.unclaimedMoney(widget.fundId),builder:(context,items){
     if(!items.hasData)return const LinearProgressIndicator();final rows=items.data!;if(rows.isEmpty)return const Card(child:ListTile(title:Text('موردی ثبت نشده است.')));
     return Column(children:rows.map((x){final remain=(x['remaining'] as num).toInt();final amount=(x['amount'] as num).toInt();return Card(child:Column(children:[
      ListTile(title:Text('مبلغ اولیه: '+money(amount,widget.currency),style:const TextStyle(fontWeight:FontWeight.bold)),
       subtitle:Text('مانده: '+money(remain,widget.currency)+' • '+jalali(DateTime.parse(x['date'] as String))+'\nحساب: '+x['account_name'].toString()+'\n'+(x['note']??'').toString()),isThreeLine:true,
       trailing:PopupMenuButton<String>(onSelected:(v){if(v=='edit')editUnclaimed(x);if(v=='delete')deleteUnclaimed(x);if(v=='assign')allocate(x);},itemBuilder:(_)=>[
        const PopupMenuItem(value:'edit',child:Text('ویرایش مورد')),const PopupMenuItem(value:'delete',child:Text('حذف مورد')),
        if(remain>0)const PopupMenuItem(value:'assign',child:Text('انتقال به عضو واقعی')),
       ])),
      if(remain>0)Align(alignment:Alignment.centerLeft,child:TextButton.icon(onPressed:()=>allocate(x),icon:const Icon(Icons.person_add_alt_1),label:const Text('تعیین صاحب پول'))),
     ]));}).toList());
    }),
   ]);
  }),
 );

 Future<void> addUnclaimed()async{
  final accounts=await getAccounts();if(accounts.isEmpty||!mounted)return;int accountId=accounts.first['id'] as int;
  final amount=TextEditingController(),note=TextEditingController();var date=DateTime.now();
  final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,set)=>AlertDialog(title:const Text('ثبت واریز پول بی‌صاحب'),
   content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
    DropdownButtonFormField<int>(initialValue:accountId,items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'] as String))).toList(),onChanged:(v)=>set(()=>accountId=v??accountId),decoration:const InputDecoration(labelText:'حساب مقصد')),
    TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ ('+widget.currency+')')),
    TextField(controller:note,decoration:const InputDecoration(labelText:'توضیح / شماره پیگیری')),
    TextButton(onPressed:()async{final d=await showDatePicker(context:c,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(d!=null)set(()=>date=d);},child:Text('تاریخ واریز: '+jalali(date))),
   ])),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('بررسی موجودی'))])));
  final value=parse(amount.text);
  if(ok==true&&value>0){final a=accounts.firstWhere((x)=>x['id']==accountId);final current=(a['balance'] as num).toInt();
   final approve=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('تأیید واریز پول بی‌صاحب'),
    content:Text('حساب: '+a['name'].toString()+'\nموجودی فعلی: '+money(current,widget.currency)+'\nمبلغ واریز: '+money(value,widget.currency)+'\n\nموجودی پس از ثبت: '+money(current+value,widget.currency)+'\n\nعدد را با پیامک بانک تطبیق بده.'),
    actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('بازگشت')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('تأیید و ثبت'))]));
   if(approve==true){await AppDatabase.instance.addUnclaimedMoney(fundId:widget.fundId,accountId:accountId,amount:value,date:date,note:note.text);await refresh();}
  }
  amount.dispose();note.dispose();
 }

 Future<void> editUnclaimed(Map<String,Object?> item)async{
  final accounts=await getAccounts();if(accounts.isEmpty||!mounted)return;int accountId=(item['account_id'] as num).toInt();
  final amount=TextEditingController(text:groupedNumber((item['amount'] as num).toInt())),note=TextEditingController(text:(item['note']??'').toString());
  var date=DateTime.parse(item['date'] as String);
  final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,set)=>AlertDialog(title:const Text('ویرایش پول بی‌صاحب'),
   content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
    DropdownButtonFormField<int>(initialValue:accountId,items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'] as String))).toList(),onChanged:(v)=>set(()=>accountId=v??accountId),decoration:const InputDecoration(labelText:'حساب مقصد')),
    TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ کل ('+widget.currency+')')),
    TextField(controller:note,decoration:const InputDecoration(labelText:'توضیحات')),
    TextButton(onPressed:()async{final d=await showDatePicker(context:c,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(d!=null)set(()=>date=d);},child:Text('تاریخ: '+jalali(date))),
   ])),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ذخیره'))])));
  final value=parse(amount.text);if(ok==true&&value>0){try{await AppDatabase.instance.updateUnclaimedMoney(id:item['id'] as int,amount:value,accountId:accountId,date:date,note:note.text);await refresh();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
  amount.dispose();note.dispose();
 }

 Future<void> deleteUnclaimed(Map<String,Object?> item)async{
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('حذف پول بی‌صاحب'),content:const Text('این مورد و واریز بانکی متناظر آن حذف شود؟ اگر بخشی تخصیص یافته باشد، حذف مجاز نیست.'),
   actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حذف'))]));
  if(ok==true){try{await AppDatabase.instance.deleteUnclaimedMoney(item['id'] as int);await refresh();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
 }

 Future<void> allocate(Map<String,Object?> item)async{
  final members=await AppDatabase.instance.members(widget.fundId);if(members.isEmpty||!mounted)return;int memberId=members.first['id'] as int;String type='share';
  final amount=TextEditingController(text:groupedNumber((item['remaining'] as num).toInt()));
  final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,set)=>AlertDialog(title:const Text('انتقال پول به عضو واقعی'),
   content:Column(mainAxisSize:MainAxisSize.min,children:[
    DropdownButtonFormField<int>(initialValue:memberId,items:members.map((m)=>DropdownMenuItem(value:m['id'] as int,child:Text(m['name'] as String))).toList(),onChanged:(v)=>set(()=>memberId=v??memberId),decoration:const InputDecoration(labelText:'عضو واقعی')),
    DropdownButtonFormField<String>(initialValue:type,items:const [DropdownMenuItem(value:'share',child:Text('سهم عضو')),DropdownMenuItem(value:'saving_in',child:Text('پس‌انداز عضو')),DropdownMenuItem(value:'grant',child:Text('بلاعوض عضو'))],onChanged:(v)=>set(()=>type=v??type),decoration:const InputDecoration(labelText:'محل ثبت در پرونده عضو')),
    TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ تخصیص ('+widget.currency+')')),
   ]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('انتقال دفتری'))])));
  final value=parse(amount.text);if(ok==true&&value>0){try{await AppDatabase.instance.allocateUnclaimedMoney(id:item['id'] as int,memberId:memberId,type:type,amount:value);await refresh();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
  amount.dispose();
 }

 Future<void> repayShortage(int remaining)async{
  final accounts=await getAccounts();if(accounts.isEmpty||!mounted)return;int accountId=accounts.first['id'] as int;
  final amount=TextEditingController(text:groupedNumber(remaining)),note=TextEditingController();var date=DateTime.now();
  final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,set)=>AlertDialog(title:const Text('ثبت جبران واقعی کسری'),
   content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
    Text('مانده کسری: '+money(remaining,widget.currency)),
    DropdownButtonFormField<int>(initialValue:accountId,items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'] as String))).toList(),onChanged:(v)=>set(()=>accountId=v??accountId),decoration:const InputDecoration(labelText:'حسابی که پول به آن واریز شده')),
    TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ جبران ('+widget.currency+')')),
    TextField(controller:note,decoration:const InputDecoration(labelText:'توضیحات')),
    TextButton(onPressed:()async{final d=await showDatePicker(context:c,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(d!=null)set(()=>date=d);},child:Text('تاریخ واریز: '+jalali(date))),
   ])),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('بررسی موجودی حساب'))])));
  final value=parse(amount.text);
  if(ok==true&&value>0&&value<=remaining){final a=accounts.firstWhere((x)=>x['id']==accountId);final current=(a['balance'] as num).toInt();
   final approve=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('تأیید جبران کسری'),
    content:Text('حساب: '+a['name'].toString()+'\nموجودی فعلی: '+money(current,widget.currency)+'\nواریز جبران کسری: '+money(value,widget.currency)+'\n\nموجودی پس از ثبت: '+money(current+value,widget.currency)+'\nمانده کسری پس از ثبت: '+money(remaining-value,widget.currency)+'\n\nموجودی پیشنهادی را با پیامک بانک تطبیق بده.'),
    actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('بازگشت')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('تأیید و ثبت'))]));
   if(approve==true){await AppDatabase.instance.recordShortageRepayment(fundId:widget.fundId,accountId:accountId,amount:value,date:date,note:note.text);await refresh();}
  }else if(ok==true&&value>remaining&&mounted){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مبلغ جبران نمی‌تواند از مانده کسری بیشتر باشد.')));}
  amount.dispose();note.dispose();
 }
}
