import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../utils/formatters.dart';

class MiscellaneousFundsScreen extends StatefulWidget {
  final int fundId;
  final String currency;
  final VoidCallback onChanged;
  const MiscellaneousFundsScreen({super.key,required this.fundId,required this.currency,required this.onChanged});
  @override State<MiscellaneousFundsScreen> createState()=>_MiscellaneousFundsScreenState();
}

class _MiscellaneousFundsScreenState extends State<MiscellaneousFundsScreen> with SingleTickerProviderStateMixin {
  late final TabController tabs=TabController(length:2,vsync:this);
  int revision=0;
  late String currency=widget.currency;
  @override void initState(){super.initState();loadCurrency();}
  Future<void> loadCurrency()async{final db=await AppDatabase.instance.database;final rows=await db.query('funds',columns:['currency'],where:'id=?',whereArgs:[widget.fundId],limit:1);if(mounted&&rows.isNotEmpty)setState(()=>currency=rows.first['currency'] as String);}
  @override void dispose(){tabs.dispose();super.dispose();}
  void refresh(){if(mounted)setState(()=>revision++);widget.onChanged();}
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('بلاعوض‌ها و صندوق‌های متفرقه'),bottom:TabBar(controller:tabs,tabs:const [Tab(text:'بلاعوض متفرقه',icon:Icon(Icons.volunteer_activism)),Tab(text:'صندوق‌های متفرقه',icon:Icon(Icons.account_balance))])),
    body:TabBarView(controller:tabs,children:[donationsTab(),auxiliaryTab()]),
  );
  bool _isNazr(Map<String,Object?> row){
    final period=(row['period'] as String?)??'';
    final note=(row['note'] as String?)??'';
    return period.startsWith('nazr')||note.contains('نذر حضرت مهدی');
  }
  Widget donationsTab()=>FutureBuilder<List<Map<String,Object?>>>(
    key:ValueKey('donations-$revision'),
    future:AppDatabase.instance.transactions(widget.fundId),
    builder:(context,s){
      if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
      if(s.hasError)return Center(child:Text('خطا در دریافت دفتر بلاعوض: ${s.error}'));
      final rows=(s.data??[]).where((r)=>{'misc_donation','misc_donation_out'}.contains(r['type'])).toList();
      final nazrRows=rows.where(_isNazr).toList();
      final generalRows=rows.where((r)=>!_isNazr(r)).toList();
      int balanceOf(List<Map<String,Object?>> list)=>list.fold<int>(0,(sum,r)=>sum+((r['type']=='misc_donation')?1:-1)*(r['amount'] as int));
      final nazrBalance=balanceOf(nazrRows);
      final generalBalance=balanceOf(generalRows);
      final total=nazrBalance+generalBalance;
      return Column(children:[
        Card(margin:const EdgeInsets.all(12),child:Padding(padding:const EdgeInsets.all(12),child:Column(children:[
          ListTile(dense:true,leading:const Icon(Icons.volunteer_activism,color:Colors.teal),title:const Text('نذر حضرت مهدی (عج)'),trailing:Text(money(nazrBalance,currency),style:const TextStyle(fontWeight:FontWeight.bold))),
          const Divider(height:1),
          ListTile(dense:true,leading:const Icon(Icons.favorite_border),title:const Text('سایر وجوه بلاعوض متفرقه'),trailing:Text(money(generalBalance,currency),style:const TextStyle(fontWeight:FontWeight.bold))),
          const Divider(height:1),
          ListTile(dense:true,title:const Text('جمع کل دفتر بلاعوض'),trailing:Text(money(total,currency),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:16,color:Colors.teal))),
          SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:addDonation,icon:const Icon(Icons.add),label:const Text('ثبت دریافت یا هزینه جدید'))),
        ]))),
        Expanded(child:rows.isEmpty?const Center(child:Text('هنوز گردش بلاعوضی ثبت نشده است.')):ListView.builder(
          itemCount:rows.length,
          itemBuilder:(c,i){
            final r=rows[i];
            final nazr=_isNazr(r);
            final note=(r['note'] as String?)??'';
            final title=nazr?'نذر حضرت مهدی (عج)':(note.split(' | ').first.isEmpty?'کمک بلاعوض متفرقه':note.split(' | ').first);
            final date=DateTime.parse(r['date'] as String);
            final outgoing=r['type']=='misc_donation_out';
            return Card(child:ListTile(
              leading:CircleAvatar(child:Icon(nazr?Icons.volunteer_activism:Icons.favorite_border)),
              title:Text(title),
              subtitle:Text('${nazr?'دفتر نذر':'بلاعوض متفرقه'} • ${jalali(date)}${note.isEmpty?'':' • $note'}'),
              trailing:Text('${outgoing?'-':''}${money(r['amount'] as int,currency)}'),
            ));
          },
        )),
      ]);
    },
  );
  Widget auxiliaryTab()=>FutureBuilder<List<Map<String,Object?>>>(
    key:ValueKey('aux-$revision'),future:AppDatabase.instance.auxiliaryFunds(widget.fundId,includeInactive:true),
    builder:(context,s){if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());final funds=s.data??[];return Column(children:[
      Padding(padding:const EdgeInsets.all(12),child:FilledButton.icon(onPressed:addAuxiliary,icon:const Icon(Icons.add),label:const Text('تعریف صندوق متفرقه جدید'))),
      Expanded(child:funds.isEmpty?const Center(child:Text('صندوق متفرقه‌ای تعریف نشده است.')):ListView.builder(itemCount:funds.length,itemBuilder:(c,i){final f=funds[i];return FutureBuilder<Map<String,int>>(future:AppDatabase.instance.auxiliaryFundBalance(f['id'] as int),builder:(c,b){final balance=b.data??{};return Card(child:ListTile(
        leading:CircleAvatar(child:Icon((f['active'] as int)==1?Icons.account_balance:Icons.archive_outlined)),
        title:Text(f['name'] as String),
        subtitle:Text((f['active'] as int)==1?'موجودی قابل استفاده: ${money(balance['balance']??0,currency)}':'بایگانی‌شده'),
        trailing:PopupMenuButton<String>(onSelected:(v){if(v=='edit')editAuxiliary(f);if(v=='archive')archiveAuxiliary(f);},itemBuilder:(c)=>const [PopupMenuItem(value:'edit',child:Text('ویرایش نام و سرمایه اولیه')),PopupMenuItem(value:'archive',child:Text('بایگانی'))]),
        onTap:()=>showAuxiliaryDetails(f),
      ));});})),
    ]);},
  );
  Future<void> addDonation()async{
    final amount=TextEditingController();
    final donor=TextEditingController();
    final title=TextEditingController(text:'کمک بلاعوض متفرقه');
    String type='misc_donation';
    String category='general';
    DateTime date=DateTime.now();
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,setS)=>AlertDialog(
      title:const Text('ثبت در دفتر وجوه بلاعوض'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButtonFormField<String>(
          value:category,decoration:const InputDecoration(labelText:'دفتر مربوط'),
          items:const [
            DropdownMenuItem(value:'general',child:Text('سایر وجوه بلاعوض متفرقه')),
            DropdownMenuItem(value:'nazr',child:Text('نذر حضرت مهدی (عج)')),
          ],
          onChanged:(v)=>setS(()=>category=v??category),
        ),
        DropdownButtonFormField<String>(
          value:type,decoration:const InputDecoration(labelText:'نوع ثبت'),
          items:const [
            DropdownMenuItem(value:'misc_donation',child:Text('دریافت وجه')),
            DropdownMenuItem(value:'misc_donation_out',child:Text('هزینه از محل وجوه')),
          ],
          onChanged:(v)=>setS(()=>type=v??type),
        ),
        TextField(controller:title,decoration:const InputDecoration(labelText:'شرح دریافت یا هزینه')),
        TextField(controller:donor,decoration:const InputDecoration(labelText:'نام پرداخت‌کننده / دریافت‌کننده (اختیاری)')),
        TextField(controller:amount,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:'مبلغ (${currency})')),
        TextButton(onPressed:()async{final d=await showDatePicker(context:c,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(d!=null)setS(()=>date=d);},child:Text('تاریخ: ${jalali(date)}')),
      ]),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('لغو')),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ثبت')),
      ],
    )));
    final value=int.tryParse(amount.text.replaceAll(',','').replaceAll('٬',''));
    if(ok==true&&value!=null&&value>0){
      if(type=='misc_donation_out'){
        final existing=await AppDatabase.instance.transactions(widget.fundId);
        final scoped=existing.where((r){
          if(!{'misc_donation','misc_donation_out'}.contains(r['type']))return false;
          final p=(r['period'] as String?)??'';
          final note=(r['note'] as String?)??'';
          final isNazr=p.startsWith('nazr')||note.contains('نذر حضرت مهدی');
          return category=='nazr'?isNazr:!isNazr;
        }).toList();
        final available=scoped.fold<int>(0,(sum,r)=>sum+((r['type']=='misc_donation')?1:-1)*(r['amount'] as int));
        if(value>available){
          if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('موجودی دفتر انتخاب‌شده برای این هزینه کافی نیست.')));
          amount.dispose();donor.dispose();title.dispose();return;
        }
      }
      final note='${title.text.trim()} | طرف حساب: ${donor.text.trim().isEmpty?'ثبت نشده':donor.text.trim()}';
      final period=type=='misc_donation_out'?'$category-out':category;
      await AppDatabase.instance.addTransaction(fundId:widget.fundId,type:type,amount:value,date:date,period:period,note:note,method:'نقدی');
      refresh();
    }
    amount.dispose();donor.dispose();title.dispose();
  }
  Future<void> addAuxiliary()async{final name=TextEditingController();final opening=TextEditingController(text:'0');final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('صندوق متفرقه جدید'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:name,decoration:const InputDecoration(labelText:'نام صندوق')),TextField(controller:opening,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:'سرمایه / موجودی اولیه (${currency})'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ایجاد صندوق'))]));final amount=int.tryParse(opening.text.replaceAll(',','').replaceAll('٬',''))??0;if(ok==true&&name.text.trim().isNotEmpty){await AppDatabase.instance.addAuxiliaryFund(widget.fundId,name.text,openingBalance:amount);refresh();}name.dispose();opening.dispose();}
  Future<void> editAuxiliary(Map<String,Object?> f)async{final name=TextEditingController(text:f['name'] as String);final opening=TextEditingController(text:'${f['opening_balance']}');final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('ویرایش صندوق متفرقه'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:name,decoration:const InputDecoration(labelText:'نام صندوق')),TextField(controller:opening,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:'سرمایه اولیه (${currency})'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ذخیره'))]));final amount=int.tryParse(opening.text.replaceAll(',','').replaceAll('٬',''))??0;if(ok==true&&name.text.trim().isNotEmpty){await AppDatabase.instance.updateAuxiliaryFund(f['id'] as int,name:name.text,openingBalance:amount);refresh();}name.dispose();opening.dispose();}
  Future<void> archiveAuxiliary(Map<String,Object?> f)async{final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('بایگانی صندوق'),content:Text('صندوق «${f['name']}» از فهرست فعال خارج شود؟ سوابق مالی آن حفظ می‌شود.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('بایگانی'))]));if(ok==true){await AppDatabase.instance.archiveAuxiliaryFund(f['id'] as int);refresh();}}
  Future<void> showAuxiliaryDetails(Map<String,Object?> f)async{
    final id=f['id'] as int;
    await showModalBottomSheet(context:context,isScrollControlled:true,showDragHandle:true,builder:(c)=>SizedBox(
      height:MediaQuery.of(c).size.height*.78,
      child:Padding(
        padding:EdgeInsets.fromLTRB(18,8,18,MediaQuery.of(c).viewInsets.bottom+16),
        child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text(f['name'] as String,style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
          FutureBuilder<Map<String,int>>(future:AppDatabase.instance.auxiliaryFundBalance(id),builder:(c,s){
            if(!s.hasData)return const LinearProgressIndicator();
            final b=s.data!;
            return Column(children:[
              ListTile(dense:true,title:const Text('سرمایه اولیه'),trailing:Text(money(b['opening']??0,currency))),
              ListTile(dense:true,title:const Text('اصل وام‌های پرداخت‌شده'),trailing:Text(money(b['loanIssued']??0,currency))),
              ListTile(dense:true,title:const Text('بازپرداخت دریافت‌شده'),trailing:Text(money(b['loanRepaid']??0,currency))),
              ListTile(dense:true,title:const Text('مانده وام‌ها'),trailing:Text(money(b['loanOutstanding']??0,currency))),
              ListTile(dense:true,title:const Text('موجودی قابل استفاده'),trailing:Text(money(b['balance']??0,currency),style:const TextStyle(fontWeight:FontWeight.bold))),
            ]);
          }),
          Row(children:[
            Expanded(child:OutlinedButton(onPressed:()=>Navigator.pop(c),child:const Text('بستن'))),
            const SizedBox(width:8),
            Expanded(child:FilledButton.icon(onPressed:()async{Navigator.pop(c);await addAuxiliaryEntry(f);},icon:const Icon(Icons.add),label:const Text('ثبت گردش جدید'))),
          ]),
          const Divider(),
          const Align(alignment:Alignment.centerRight,child:Text('گردش‌های مالی صندوق',style:TextStyle(fontWeight:FontWeight.bold))),
          Expanded(child:FutureBuilder<List<Map<String,Object?>>>(future:AppDatabase.instance.auxiliaryFundLedger(id),builder:(c,s){
            if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
            final rows=s.data??[];
            if(rows.isEmpty)return const Center(child:Text('هنوز گردش مالی ثبت نشده است.'));
            return ListView.builder(itemCount:rows.length,itemBuilder:(c,i){
              final r=rows[i];final type=r['type'] as String;
              final label={'income':'دریافت','expense':'هزینه','loan_given':'پرداخت وام','loan_payment':'بازپرداخت وام','legacy_loan':'وام قدیمی'}[type]??type;
              final rawDate=(r['date'] as String?)??'';
              final parsed=DateTime.tryParse(rawDate);
              final note=(r['note'] as String?)??'';
              final negative={'expense','loan_given'}.contains(type);
              return ListTile(dense:true,title:Text('$label${note.isEmpty?'':' • $note'}'),subtitle:Text(parsed==null?rawDate:jalali(parsed)),trailing:Text('${negative?'-':''}${money((r['amount'] as num?)?.toInt()??0,currency)}'));
            });
          })),
        ]),
      ),
    ));
    refresh();
  }
  Future<void> addAuxiliaryEntry(Map<String,Object?> f)async{final amount=TextEditingController();final note=TextEditingController();String type='income';DateTime date=DateTime.now();final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,setS)=>AlertDialog(title:Text('ثبت در ${f['name']}'),content:Column(mainAxisSize:MainAxisSize.min,children:[DropdownButtonFormField<String>(value:type,decoration:const InputDecoration(labelText:'نوع گردش'),items:const [DropdownMenuItem(value:'income',child:Text('دریافت / کمک')),DropdownMenuItem(value:'expense',child:Text('هزینه')),DropdownMenuItem(value:'loan_given',child:Text('پرداخت وام')),DropdownMenuItem(value:'loan_payment',child:Text('بازپرداخت وام'))],onChanged:(v)=>setS(()=>type=v??type)),TextField(controller:amount,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:'مبلغ (${currency})')),TextField(controller:note,decoration:const InputDecoration(labelText:'شرح / طرف حساب')),TextButton(onPressed:()async{final d=await showDatePicker(context:c,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(d!=null)setS(()=>date=d);},child:Text('تاریخ: ${jalali(date)}'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ثبت'))])));final value=int.tryParse(amount.text.replaceAll(',','').replaceAll('٬',''));if(ok==true&&value!=null&&value>0){final balance=await AppDatabase.instance.auxiliaryFundBalance(f['id'] as int);if((type=='expense'||type=='loan_given')&&value>(balance['balance']??0)){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('موجودی صندوق برای این پرداخت کافی نیست.')));}else if(type=='loan_payment'&&value>(balance['loanOutstanding']??0)){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مبلغ بازپرداخت از مانده وام‌های صندوق بیشتر است.')));}else{await AppDatabase.instance.addAuxiliaryFundTransaction(fundId:widget.fundId,auxiliaryFundId:f['id'] as int,type:type,amount:value,date:date,note:note.text);refresh();}}amount.dispose();note.dispose();}
}
