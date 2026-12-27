import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../widgets/global_app_controls.dart';
import '../utils/formatters.dart';
import '../utils/account_confirmation.dart';

class PettyCashScreen extends StatefulWidget {
  final int fundId;
  final String currency;
  final VoidCallback onChanged;
  const PettyCashScreen({super.key,required this.fundId,required this.currency,required this.onChanged});
  @override State<PettyCashScreen> createState()=>_PettyCashScreenState();
}
class _PettyCashScreenState extends State<PettyCashScreen>{
  int revision=0;
  void _globalRefresh(){if(mounted)setState(()=>revision++);}
  @override void initState(){super.initState();GlobalAppControls.dataRevision.addListener(_globalRefresh);}
  @override void dispose(){GlobalAppControls.dataRevision.removeListener(_globalRefresh);super.dispose();}
  void refresh(){if(mounted)setState(()=>revision++);widget.onChanged();}
  int? parse(String value){
    var s=value.trim().replaceAll(',','').replaceAll('٬','').replaceAll(' ','');
    const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';
    for(var i=0;i<10;i++){s=s.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}
    return int.tryParse(s);
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('مدیریت تنخواه'),actions:[IconButton(tooltip:'تأمین تنخواه از سهم اعضا',onPressed:fundFromShares,icon:const Icon(Icons.groups_2_outlined))]),
    floatingActionButton:FloatingActionButton.extended(onPressed:()=>edit(),icon:const Icon(Icons.add),label:const Text('ثبت گردش')),
    body:FutureBuilder<List<Object?>>(
      key:ValueKey('${widget.fundId}-$revision'),
      future:Future.wait([AppDatabase.instance.pettyCashSummary(widget.fundId),AppDatabase.instance.pettyCashTransactions(widget.fundId)]),
      builder:(context,s){
        if(!s.hasData)return const Center(child:CircularProgressIndicator());
        final summary=s.data![0] as Map<String,int>;
        final rows=s.data![1] as List<Map<String,Object?>>;
        return ListView(padding:const EdgeInsets.fromLTRB(14,12,14,90),children:[
          Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            const Text('مانده تنخواه',style:TextStyle(color:Colors.grey)),
            const SizedBox(height:8),
            Text(money(summary['balance']??0,widget.currency),style:const TextStyle(fontSize:27,fontWeight:FontWeight.w900,color:Color(0xFF147D72))),
            const SizedBox(height:14),
            Row(children:[
              Expanded(child:_metric('مجموع دریافت‌ها',summary['incoming']??0,Colors.teal)),
              const SizedBox(width:10),
              Expanded(child:_metric('مجموع هزینه‌ها',summary['outgoing']??0,Colors.red)),
            ]),
          ]))),
          const SizedBox(height:12),
          Row(children:[const Expanded(child:Text('گردش تنخواه',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold))),Text('${rows.length} تراکنش',style:const TextStyle(color:Colors.grey))]),
          const SizedBox(height:8),
          if(rows.isEmpty)const Card(child:Padding(padding:EdgeInsets.all(24),child:Center(child:Text('هنوز گردش تنخواهی ثبت نشده است.')))),
          ...rows.map((r){
            final incoming=r['type']=='in';
            final title=(incoming?(r['source'] as String? ?? '').trim():(r['title'] as String? ??'').trim());
            return Card(child:ListTile(
              leading:CircleAvatar(backgroundColor:incoming?Colors.teal.shade50:Colors.red.shade50,child:Icon(incoming?Icons.south_west:Icons.north_east,color:incoming?Colors.teal:Colors.red)),
              title:Text(title.isEmpty?(incoming?'افزایش تنخواه':'هزینه صندوق') : title,style:const TextStyle(fontWeight:FontWeight.bold)),
              subtitle:Text('${jalali(DateTime.parse(r['date'] as String))}${(r['account_name'] as String?)==null?'':' • حساب: ${r['account_name']}'}${(r['note'] as String? ??'').isEmpty?'':' • ${r['note']}'}'),
              trailing:Text('${incoming?'+':'−'} ${money(r['amount'] as int,widget.currency)}',style:TextStyle(fontWeight:FontWeight.bold,color:incoming?Colors.teal:Colors.red)),
              onTap:()=>edit(row:r),
              onLongPress:()=>remove(r['id'] as int),
            ));
          }),
        ]);
      },
    ),
  );
  Widget _metric(String label,int amount,Color color)=>Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:color.withOpacity(.07),borderRadius:BorderRadius.circular(14)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(label,style:const TextStyle(fontSize:12,color:Colors.grey)),const SizedBox(height:5),Text(money(amount,widget.currency),style:TextStyle(fontWeight:FontWeight.bold,color:color))]));
  Future<void> edit({Map<String,Object?>? row})async{
    var accounts=await AppDatabase.instance.accounts(widget.fundId);if(accounts.isEmpty){await AppDatabase.instance.defaultAccountId(widget.fundId);accounts=await AppDatabase.instance.accounts(widget.fundId);}
    var accountId=(row?['account_id'] as num?)?.toInt()??(accounts.first['id'] as int);
    var type=(row?['type'] as String?)??'in';
    final amount=TextEditingController(text:row==null?'':(row['amount'] as num).toInt().toString());
    final source=TextEditingController(text:(row?['source'] as String?)??'');
    final title=TextEditingController(text:(row?['title'] as String?)??'');
    final note=TextEditingController(text:(row?['note'] as String?)??'');
    final receipt=TextEditingController(text:(row?['receipt_ref'] as String?)??'');
    var date=row==null?DateTime.now():DateTime.parse(row['date'] as String);
    final ok=await showModalBottomSheet<bool>(context:context,isScrollControlled:true,showDragHandle:true,builder:(ctx)=>StatefulBuilder(builder:(ctx,set)=>Padding(
      padding:EdgeInsets.fromLTRB(18,10,18,MediaQuery.of(ctx).viewInsets.bottom+20),
      child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(row==null?'ثبت گردش تنخواه':'ویرایش گردش تنخواه',style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
        const SizedBox(height:12),
        SegmentedButton<String>(segments:const [ButtonSegment(value:'in',label:Text('افزایش تنخواه'),icon:Icon(Icons.add_circle_outline)),ButtonSegment(value:'out',label:Text('هزینه صندوق'),icon:Icon(Icons.remove_circle_outline))],selected:{type},onSelectionChanged:(v)=>set(()=>type=v.first)),
        if(type=='in')TextField(controller:source,decoration:const InputDecoration(labelText:'نام منبع دریافت')),
        if(type=='out')TextField(controller:title,decoration:const InputDecoration(labelText:'عنوان هزینه')),
        TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ (${widget.currency})')),
        DropdownButtonFormField<int>(value:accountId,decoration:const InputDecoration(labelText:'حساب صندوق'),items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'].toString()))).toList(),onChanged:(v)=>set(()=>accountId=v??accountId)),
        TextField(controller:note,decoration:const InputDecoration(labelText:'شرح / توضیحات')),
        TextField(controller:receipt,decoration:const InputDecoration(labelText:'شماره یا مشخصات رسید (اختیاری)')),
        OutlinedButton(onPressed:()async{final picked=await showDatePicker(context:ctx,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(picked!=null)set(()=>date=picked);},child:Text('تاریخ: ${jalali(date)}')),
        FilledButton(onPressed:(){final v=parse(amount.text);if(v==null||v<=0||(type=='in'&&source.text.trim().isEmpty)||(type=='out'&&title.text.trim().isEmpty)){ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content:Text('مبلغ و عنوان یا منبع را درست وارد کنید.')));return;}Navigator.pop(ctx,true);},child:const Text('ذخیره گردش')),
      ])),
    )));
    final value=parse(amount.text);
    if(ok==true&&value!=null&&value>0){
      if(row==null){final approved=await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:accountId,amount:value,incoming:type=='in',currency:widget.currency,title:type=='in'?'تأیید ورود وجه به تنخواه':'تأیید برداشت از حساب برای تنخواه');if(!approved)return;await AppDatabase.instance.addPettyCashTransaction(fundId:widget.fundId,type:type,amount:value,date:date,source:source.text,title:title.text,note:note.text,receiptRef:receipt.text,accountId:accountId);}
      else{await AppDatabase.instance.updatePettyCashTransaction(row['id'] as int,type:type,amount:value,date:date,source:source.text,title:title.text,note:note.text,receiptRef:receipt.text,accountId:accountId);}
      refresh();
    }
    amount.dispose();source.dispose();title.dispose();note.dispose();receipt.dispose();
  }
  Future<void> fundFromShares()async{
    var accounts=await AppDatabase.instance.accounts(widget.fundId);if(accounts.isEmpty){await AppDatabase.instance.defaultAccountId(widget.fundId);accounts=await AppDatabase.instance.accounts(widget.fundId);}
    var accountId=accounts.first['id'] as int;
    final balances=await AppDatabase.instance.memberShareBalances(widget.fundId);
    if(!mounted)return;
    if(balances.isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('عضو فعالی برای تأمین تنخواه وجود ندارد.')));return;}
    final amount=TextEditingController();
    var date=DateTime.now();
    final result=await showModalBottomSheet<bool>(context:context,isScrollControlled:true,showDragHandle:true,builder:(ctx)=>StatefulBuilder(builder:(ctx,set)=>Padding(
      padding:EdgeInsets.fromLTRB(18,12,18,MediaQuery.of(ctx).viewInsets.bottom+20),
      child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        const Text('تأمین تنخواه از سهم اعضا',style:TextStyle(fontSize:19,fontWeight:FontWeight.bold)),
        const SizedBox(height:8),
        const Text('مبلغ تعیین‌شده از سهم اعضایی کسر می‌شود که موجودی سهم کافی داشته باشند. برای سایر اعضا کسری انجام نمی‌شود.',style:TextStyle(color:Colors.grey)),
        TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ به‌ازای هر عضو (${widget.currency})'),onChanged:(_)=>set((){})),
        DropdownButtonFormField<int>(value:accountId,decoration:const InputDecoration(labelText:'حساب کسر سهم اعضا'),items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'].toString()))).toList(),onChanged:(v)=>set(()=>accountId=v??accountId)),
        Builder(builder:(_){
          final value=parse(amount.text)??0;
          final eligible=balances.where((r)=>(r['share_balance'] as num).toInt()>=value&&value>0).length;
          final skipped=balances.length-eligible;
          return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('اعضای دارای سهم کافی: $eligible نفر'),
            Text('اعضای دارای سهم ناکافی: $skipped نفر'),
            Text('مبلغ کل قابل انتقال: ${money(value*eligible,widget.currency)}',style:const TextStyle(fontWeight:FontWeight.bold)),
          ])));
        }),
        OutlinedButton(onPressed:()async{final picked=await showDatePicker(context:ctx,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(picked!=null)set(()=>date=picked);},child:Text('تاریخ ثبت: ${jalali(date)}')),
        FilledButton(onPressed:()=>((parse(amount.text)??0)>0&&balances.any((r)=>(r['share_balance'] as num).toInt()>=(parse(amount.text)??0)))?Navigator.pop(ctx,true):null,child:const Text('تأیید و انتقال به تنخواه')),
      ]),
    )));
    if(result==true){
      final value=parse(amount.text)??0;
      try{
        final eligible=balances.where((r)=>(r['share_balance'] as num).toInt()>=value).length;
        final total=value*eligible;
        final approved=await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:accountId,amount:total,incoming:false,currency:widget.currency,title:'تأیید انتقال سهم اعضا به تنخواه');if(!approved){amount.dispose();return;}
        final outcome=await AppDatabase.instance.fundPettyCashFromShares(widget.fundId,value,date,accountId:accountId);
        refresh();
        if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('مبلغ ${money(outcome['total']??0,widget.currency)} از سهم ${outcome['eligible']} عضو به تنخواه منتقل شد. ${outcome['skipped']} عضو به‌دلیل سهم ناکافی کسر نشدند.')));
      }catch(error){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('انتقال انجام نشد: $error')));}
    }
    amount.dispose();
  }
  Future<void> remove(int id)async{
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('حذف گردش'),content:const Text('این گردش تنخواه حذف شود؟'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حذف'))]));
    if(yes==true){await AppDatabase.instance.deletePettyCashTransaction(id);refresh();}
  }
}
