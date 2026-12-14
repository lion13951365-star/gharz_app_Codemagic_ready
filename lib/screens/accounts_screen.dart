import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../utils/formatters.dart';

class AccountsScreen extends StatefulWidget {
  final int fundId;
  final String currency;
  final VoidCallback onChanged;
  const AccountsScreen({super.key,required this.fundId,required this.currency,required this.onChanged});
  @override State<AccountsScreen> createState()=>_AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  int revision=0;
  int? parse(String s) {
    var v=s.trim().replaceAll(',','').replaceAll('٬','').replaceAll(' ','');
    const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';
    for(var i=0;i<10;i++){v=v.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}
    return int.tryParse(v);
  }
  void refresh(){if(mounted)setState(()=>revision++);widget.onChanged();}

  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('مدیریت حساب‌های صندوق'),actions:[IconButton(onPressed:transfer,icon:const Icon(Icons.swap_horiz),tooltip:'انتقال بین حساب‌ها')]),
    floatingActionButton:FloatingActionButton.extended(onPressed:()=>edit(),icon:const Icon(Icons.add),label:const Text('حساب جدید')),
    body:FutureBuilder<List<Map<String,Object?>>>(key:ValueKey(revision),future:AppDatabase.instance.accounts(widget.fundId),builder:(context,s){
      if(!s.hasData)return const Center(child:CircularProgressIndicator());
      final rows=s.data!;
      final total=rows.fold<int>(0,(a,r)=>a+(r['balance'] as num).toInt());
      return ListView(padding:const EdgeInsets.fromLTRB(14,12,14,90),children:[
        Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('موجودی واقعی حساب‌ها',style:TextStyle(color:Colors.grey)),
          const SizedBox(height:8),
          Text(money(total,widget.currency),style:const TextStyle(fontSize:25,fontWeight:FontWeight.w900)),
          const SizedBox(height:6),
          const Text('فقط مانده افتتاحیه، واریزها، برداشت‌ها و انتقال‌های واقعی در این عدد اثر دارند؛ ثبت سهم و وام اعضا آن را تغییر نمی‌دهد.',style:TextStyle(color:Colors.grey,height:1.5)),
        ]))),
        const SizedBox(height:8),
        ...rows.map((r)=>Card(child:ListTile(
          leading:CircleAvatar(child:Icon((r['is_default'] as int)==1?Icons.star:Icons.account_balance_wallet_outlined)),
          title:Text(r['name'] as String,style:const TextStyle(fontWeight:FontWeight.bold)),
          subtitle:Text((r['is_default'] as int)==1?'حساب پیش‌فرض':'مانده شروع دفتر مستقل: '+money(r['opening_balance'] as int,widget.currency)),
          trailing:Text(money((r['balance'] as num).toInt(),widget.currency),style:const TextStyle(fontWeight:FontWeight.bold)),
          onTap:()=>actions(r),
        ))),
        FutureBuilder<List<Map<String,Object?>>>(future:AppDatabase.instance.accountTransfers(widget.fundId),builder:(context,ts){
          final transfers=ts.data??[];
          return Card(child:ExpansionTile(title:const Text('سوابق انتقال بین حساب‌ها'),subtitle:Text('${transfers.length} انتقال ثبت‌شده'),children:transfers.isEmpty?[const ListTile(title:Text('هنوز انتقالی ثبت نشده است.'))]:transfers.map((x)=>ListTile(dense:true,title:Text('از ${x['from_name']} به ${x['to_name']}'),subtitle:Text('${jalali(DateTime.parse(x['date'] as String))} • ${x['note']??''}'),trailing:Text(money(x['amount'] as int,widget.currency),style:const TextStyle(fontWeight:FontWeight.bold)))).toList()));
        }),
        FutureBuilder<List<Map<String,Object?>>>(future:AppDatabase.instance.accountMovements(widget.fundId),builder:(context,ms){
          final movements=ms.data??[];
          return Card(child:ExpansionTile(title:const Text('گردش واقعی حساب‌ها'),subtitle:Text('${movements.length} واریز، برداشت یا اصلاح ثبت‌شده'),children:movements.isEmpty?[const ListTile(title:Text('هنوز گردش واقعی ثبت نشده است.'))]:movements.map((x){
            final incoming=x['type']=='in';
            final kind=(x['kind']??'deposit').toString();
            final label=kind=='correction'?'اصلاح موجودی':(incoming?'واریز واقعی':'برداشت واقعی');
            return ListTile(dense:true,leading:Icon(incoming?Icons.arrow_downward:Icons.arrow_upward,color:incoming?Colors.green:Colors.red),title:Text('${x['account_name']} • $label'),subtitle:Text('${jalali(DateTime.parse(x['date'] as String))} • ${x['note']??''}'),trailing:Text('${incoming?'+':'−'}${money(x['amount'] as int,widget.currency)}',style:TextStyle(fontWeight:FontWeight.bold,color:incoming?Colors.green:Colors.red)));
          }).toList()));
        }),
      ]);
    }),
  );

  Future<void> edit({Map<String,Object?>? row})async{
    final name=TextEditingController(text:row==null?'':(row['name'] as String));
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(row==null?'تعریف حساب جدید':'ویرایش نام حساب'),content:TextField(controller:name,decoration:const InputDecoration(labelText:'نام حساب')),actions:[
      TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),
      FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ذخیره')),
    ]));
    if(ok==true&&name.text.trim().isNotEmpty){if(row==null){await AppDatabase.instance.addAccount(widget.fundId,name.text);}else{await AppDatabase.instance.updateAccount(row['id'] as int,name:name.text);}refresh();}
    name.dispose();
  }

  Future<void> actions(Map<String,Object?> row)async{
    final action=await showModalBottomSheet<String>(context:context,builder:(c)=>SafeArea(child:Wrap(children:[
      ListTile(leading:const Icon(Icons.add_circle_outline,color:Colors.green),title:const Text('ثبت واریز واقعی'),onTap:()=>Navigator.pop(c,'deposit')),
      ListTile(leading:const Icon(Icons.remove_circle_outline,color:Colors.red),title:const Text('ثبت برداشت واقعی'),onTap:()=>Navigator.pop(c,'withdraw')),
      ListTile(leading:const Icon(Icons.tune),title:const Text('اصلاح موجودی (افزایش)'),onTap:()=>Navigator.pop(c,'correct_in')),
      ListTile(leading:const Icon(Icons.tune),title:const Text('اصلاح موجودی (کاهش)'),onTap:()=>Navigator.pop(c,'correct_out')),
      const Divider(),
      ListTile(leading:const Icon(Icons.edit),title:const Text('ویرایش نام حساب'),onTap:()=>Navigator.pop(c,'edit')),
      if((row['is_default'] as int)==0)ListTile(leading:const Icon(Icons.star),title:const Text('انتخاب به‌عنوان حساب پیش‌فرض'),onTap:()=>Navigator.pop(c,'default')),
      if((row['is_default'] as int)==0)ListTile(leading:const Icon(Icons.delete_outline,color:Colors.red),title:const Text('حذف حساب خالی'),subtitle:const Text('فقط حسابی که هیچ سابقه مالی یا انتقالی ندارد'),onTap:()=>Navigator.pop(c,'delete')),
      if((row['is_default'] as int)==0)ListTile(leading:const Icon(Icons.archive_outlined),title:const Text('غیرفعال‌سازی حساب'),onTap:()=>Navigator.pop(c,'archive')),
    ])));
    try{
      if(action=='deposit')await movement(row,type:'in',kind:'deposit',title:'ثبت واریز واقعی');
      if(action=='withdraw')await movement(row,type:'out',kind:'withdrawal',title:'ثبت برداشت واقعی');
      if(action=='correct_in')await movement(row,type:'in',kind:'correction',title:'اصلاح موجودی (افزایش)');
      if(action=='correct_out')await movement(row,type:'out',kind:'correction',title:'اصلاح موجودی (کاهش)');
      if(action=='edit')await edit(row:row);
      if(action=='default'){await AppDatabase.instance.setDefaultAccount(widget.fundId,row['id'] as int);refresh();}
      if(action=='delete'){
        final confirmed=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('حذف حساب'),content:Text('حساب «${row['name']}» حذف شود؟ حساب دارای سابقه مالی یا انتقال قابل حذف نیست.'),actions:[
          TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),
          FilledButton(onPressed:()=>Navigator.pop(c,true),style:FilledButton.styleFrom(backgroundColor:Colors.red),child:const Text('حذف حساب')),
        ]));
        if(confirmed==true){await AppDatabase.instance.deleteEmptyAccount(row['id'] as int);refresh();}
      }
      if(action=='archive'){await AppDatabase.instance.archiveAccount(row['id'] as int);refresh();}
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString().replaceFirst('Bad state: ',''))));}
  }

  Future<void> movement(Map<String,Object?> row,{required String type,required String kind,required String title})async{
    final amount=TextEditingController();
    final note=TextEditingController();
    var date=DateTime.now();
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,set)=>AlertDialog(
      title:Text(title),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        Align(alignment:Alignment.centerRight,child:Text('حساب: ${row['name']}',style:const TextStyle(fontWeight:FontWeight.bold))),
        TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ (${widget.currency})')),
        TextField(controller:note,decoration:InputDecoration(labelText:kind=='correction'?'علت اصلاح (الزامی)':'توضیحات')),
        TextButton(onPressed:()async{final p=await showDatePicker(context:c,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(p!=null)set(()=>date=p);},child:Text('تاریخ: ${jalali(date)}')),
      ])),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ثبت')),
      ],
    ))));
    final value=parse(amount.text);
    if(ok==true&&value!=null&&value>0&&(kind!='correction'||note.text.trim().isNotEmpty)){
      try{
        await AppDatabase.instance.addAccountMovement(fundId:widget.fundId,accountId:row['id'] as int,type:type,kind:kind,amount:value,date:date,note:note.text.trim());
        refresh();
      }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString().replaceFirst('Bad state: ',''))));}
    }else if(ok==true&&mounted){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مبلغ معتبر و برای اصلاح موجودی، علت اصلاح را وارد کنید.')));}
    amount.dispose();note.dispose();
  }

  Future<void> transfer()async{
    final rows=await AppDatabase.instance.accounts(widget.fundId);
    if(rows.length<2){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('برای انتقال، ابتدا حداقل دو حساب تعریف کنید.')));return;}
    int from=rows.first['id'] as int,to=rows[1]['id'] as int;
    final amount=TextEditingController(),note=TextEditingController();var date=DateTime.now();
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,set)=>AlertDialog(title:const Text('انتقال بین حساب‌ها'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      DropdownButtonFormField<int>(value:from,decoration:const InputDecoration(labelText:'از حساب'),items:rows.map((r)=>DropdownMenuItem(value:r['id'] as int,child:Text(r['name'] as String))).toList(),onChanged:(v)=>set(()=>from=v??from)),
      DropdownButtonFormField<int>(value:to,decoration:const InputDecoration(labelText:'به حساب'),items:rows.map((r)=>DropdownMenuItem(value:r['id'] as int,child:Text(r['name'] as String))).toList(),onChanged:(v)=>set(()=>to=v??to)),
      TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ (${widget.currency})')),
      TextField(controller:note,decoration:const InputDecoration(labelText:'توضیحات')),
      TextButton(onPressed:()async{final p=await showDatePicker(context:c,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(p!=null)set(()=>date=p);},child:Text('تاریخ: ${jalali(date)}')),
    ])),actions:[
      TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),
      FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ثبت انتقال')),
    ])));
    final value=parse(amount.text);
    if(ok==true&&value!=null&&value>0){try{await AppDatabase.instance.transferBetweenAccounts(fundId:widget.fundId,fromAccountId:from,toAccountId:to,amount:value,date:date,note:note.text);refresh();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString().replaceFirst('Bad state: ',''))));}}
    amount.dispose();note.dispose();
  }
}
