import 'dart:convert';
import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../widgets/global_app_controls.dart';
import '../utils/formatters.dart';
import '../utils/account_confirmation.dart';
import '../utils/jalali_date_picker.dart';
import '../widgets/payment_history_editor.dart';

class MiscellaneousFundsScreen extends StatefulWidget {
  final int fundId;
  final String currency;
  final VoidCallback onChanged;
  final int initialTab;
  final int? initialAuxiliaryFundId;
  final bool initialShowAllLoans;
  const MiscellaneousFundsScreen({super.key,required this.fundId,required this.currency,required this.onChanged,this.initialTab=0,this.initialAuxiliaryFundId,this.initialShowAllLoans=false});
  @override State<MiscellaneousFundsScreen> createState()=>_MiscellaneousFundsScreenState();
}

class _MiscellaneousFundsScreenState extends State<MiscellaneousFundsScreen> with SingleTickerProviderStateMixin {
  late final TabController tabs;
  int revision=0;
  late String currency=widget.currency;
  final TextEditingController auxiliarySearch=TextEditingController();
  String auxiliaryQuery='';
  void _globalRefresh(){if(mounted)setState(()=>revision++);}
  @override void initState(){super.initState();GlobalAppControls.dataRevision.addListener(_globalRefresh);tabs=TabController(length:2,vsync:this,initialIndex:widget.initialTab.clamp(0,1).toInt());loadCurrency();if(widget.initialAuxiliaryFundId!=null){WidgetsBinding.instance.addPostFrameCallback((_)async{final funds=await AppDatabase.instance.auxiliaryFunds(widget.fundId,includeInactive:true);final found=funds.where((f)=>f['id']==widget.initialAuxiliaryFundId).toList();if(mounted&&found.isNotEmpty)showAuxiliaryDetails(found.first);});}}
  Future<void> loadCurrency()async{final db=await AppDatabase.instance.database;final rows=await db.query('funds',columns:['currency'],where:'id=?',whereArgs:[widget.fundId],limit:1);if(mounted&&rows.isNotEmpty)setState(()=>currency=rows.first['currency'] as String);}
  @override void dispose(){GlobalAppControls.dataRevision.removeListener(_globalRefresh);tabs.dispose();auxiliarySearch.dispose();super.dispose();}
  void refresh(){if(mounted)setState(()=>revision++);widget.onChanged();}
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('بلاعوض‌ها و وام‌های متفرقه'),bottom:TabBar(controller:tabs,tabs:const [Tab(text:'بلاعوض متفرقه',icon:Icon(Icons.volunteer_activism)),Tab(text:'وام‌های متفرقه',icon:Icon(Icons.account_balance_wallet))])),
    body:TabBarView(controller:tabs,children:[donationsTab(),auxiliaryTab()]),
  );
  bool _isNazr(Map<String,Object?> row){
    final period=(row['period'] as String?)??'';
    final note=(row['note'] as String?)??'';
    return period.startsWith('nazr')||note.contains('نذر حضرت مهدی');
  }
  List<Map<String,Object?>> monthlySchedule(int principal,String dateText,int count,{int? remaining}){
    final issue=parseLegacyDate(dateText);if(issue==null||count<1)return [];
    final base=principal~/count,rem=principal%count;final rows=<Map<String,Object?>>[];
    var paidTotal=(principal-(remaining??principal)).clamp(0,principal);
    for(var i=0;i<count;i++){
      final m=DateTime(issue.year,issue.month+i+1,1);final last=DateTime(m.year,m.month+1,0).day;final due=DateTime(m.year,m.month,issue.day>last?last:issue.day);
      final amount=base+(i==count-1?rem:0);final paid=paidTotal>=amount?amount:paidTotal;paidTotal-=paid;
      rows.add({'label':'قسط ${i+1}','amount':amount,'due':due.toIso8601String(),'paid':'','paid_amount':paid,'unit':'toman'});
    }
    return rows;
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
          SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:()=>addDonation(),icon:const Icon(Icons.add),label:const Text('ثبت دریافت یا هزینه جدید'))),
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
              trailing:Row(mainAxisSize:MainAxisSize.min,children:[
                Text('${outgoing?'-':''}${money(r['amount'] as int,currency)}'),
                PopupMenuButton<String>(
                  onSelected:(v){if(v=='edit')addDonation(transaction:r);if(v=='delete')deleteDonation(r);},
                  itemBuilder:(_)=>const [PopupMenuItem(value:'edit',child:Text('ویرایش')),PopupMenuItem(value:'delete',child:Text('حذف'))],
                ),
              ]),
              onTap:()=>addDonation(transaction:r),
            ));
          },
        )),
      ]);
    },
  );
  Widget auxiliaryTab()=>widget.initialShowAllLoans?allAuxiliaryLoansTab():FutureBuilder<List<Map<String,Object?>>>(
    key:ValueKey('aux-$revision'),future:AppDatabase.instance.auxiliaryFunds(widget.fundId,includeInactive:true),
    builder:(context,s){if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());final funds=s.data??[];return Column(children:[
      Padding(padding:const EdgeInsets.all(12),child:FilledButton.icon(onPressed:addAuxiliary,icon:const Icon(Icons.add),label:const Text('تعریف گروه وام متفرقه'))),
      Expanded(child:funds.isEmpty?const Center(child:Text('صندوق متفرقه‌ای تعریف نشده است.')):ListView.builder(itemCount:funds.length,itemBuilder:(c,i){final f=funds[i];return FutureBuilder<Map<String,int>>(future:AppDatabase.instance.auxiliaryFundBalance(f['id'] as int),builder:(c,b){final balance=b.data??{};return Card(child:ListTile(
        leading:CircleAvatar(child:Icon((f['active'] as int)==1?Icons.account_balance:Icons.archive_outlined)),
        title:Text(f['name'] as String),
        subtitle:Text((f['active'] as int)==1?'اصل سرمایه: ${money(balance['capital']??balance['opening']??0,currency)} • مانده وام‌ها: ${money(balance['loanOutstanding']??0,currency)}':'بایگانی‌شده'),
        trailing:PopupMenuButton<String>(onSelected:(v){if(v=='edit')editAuxiliary(f);if(v=='archive')archiveAuxiliary(f);},itemBuilder:(c)=>const [PopupMenuItem(value:'edit',child:Text('ویرایش نام گروه')),PopupMenuItem(value:'archive',child:Text('بایگانی'))]),
        onTap:()=>showAuxiliaryDetails(f),
      ));});})),
    ]);},
  );
  Widget auxiliaryLoanTile(Map<String,Object?> r,{required bool settled}){
    final amount=(r['amount'] as num?)?.toInt()??0;
    final principal=(r['principal'] as num?)?.toInt()??0;
    final name=(r['borrower_name']??r['note']??'وام‌گیرنده').toString();
    final rawDate=(r['issued_at_raw']??r['date']??'').toString();
    final parsed=parseLegacyDate(rawDate);
    return ListTile(
      dense:true,
      leading:Icon(settled?Icons.verified_outlined:Icons.person_outline,color:settled?Colors.green:null),
      title:Text('$name • مانده: ${money(amount,currency)}'),
      subtitle:Text('اصل: ${money(principal,currency)} • ${parsed==null?rawDate:jalali(parsed)}'),
      trailing:PopupMenuButton<String>(
        onSelected:(v){
          if(v=='pay')payAuxiliaryLoan(r);
          if(v=='settle')settleAuxiliaryLoan(r);
          if(v=='edit')editAuxiliaryLoan(r);
          if(v=='delete')deleteAuxiliaryLoan(r);
          if(v=='activate')moveAuxiliaryLoan(r,settled:false);
        },
        itemBuilder:(_)=>[
          if(!settled&&amount>0)const PopupMenuItem(value:'pay',child:Text('ثبت بازپرداخت')),
          if(!settled&&amount>0)const PopupMenuItem(value:'settle',child:Text('تسویه کامل و انتقال به تسویه‌شده')),
          if(!settled)const PopupMenuItem(value:'edit',child:Text('ویرایش وام')),
          if(settled)const PopupMenuItem(value:'activate',child:Text('بازگرداندن به وام‌های فعال')),
          const PopupMenuItem(value:'delete',child:Text('حذف کامل وام')),
        ],
      ),
      onTap:()=>showAuxiliaryLoanSchedule(r),
    );
  }
  Future<void> showAuxiliaryLoanSchedule(Map<String,Object?> loan)async{
    List<dynamic> schedule=[];
    try{schedule=jsonDecode((loan['schedule_json'] as String?)??'[]') as List<dynamic>;}catch(_){}
    int number(dynamic value){
      if(value is num)return value.toInt();
      var raw=(value??'').toString();
      const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';
      for(var i=0;i<10;i++){raw=raw.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}
      return int.tryParse(raw.replaceAll(',','').replaceAll('٬','').replaceAll(' ',''))??0;
    }
    final remaining=(loan['remaining'] as num?)?.toInt()??(loan['amount'] as num?)?.toInt()??0;
    final settled=(loan['record_kind']=='auxiliary_settled')||remaining==0;
    final principal=(loan['principal'] as num?)?.toInt()??0;
    final issueDate=(loan['issued_at_raw']??loan['date']??'').toString();
    final installmentCount=schedule.isNotEmpty?schedule.length:10;
    final generated=monthlySchedule(principal,issueDate,installmentCount,remaining:remaining);
    if(generated.isNotEmpty){
      schedule=generated;
      final db=await AppDatabase.instance.database;
      await db.update('legacy_loan_records',{'schedule_json':jsonEncode(generated)},where:'id=? AND auxiliary_fund_id=?',whereArgs:[loan['id'],loan['auxiliary_fund_id']]);
    }
    await showModalBottomSheet<void>(
      context:context,isScrollControlled:true,showDragHandle:true,
      builder:(c)=>SizedBox(
        height:MediaQuery.of(c).size.height*.78,
        child:Padding(
          padding:EdgeInsets.fromLTRB(16,8,16,MediaQuery.of(c).viewInsets.bottom+16),
          child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text('اقساط وام ${loan['borrower_name']??''}',style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
            Text('اصل وام: ${money((loan['principal'] as num?)?.toInt()??0,currency)}  •  مانده: ${money(remaining,currency)}'),
            const Divider(),
            if(schedule.isEmpty)const Expanded(child:Center(child:Text('برای این وام برنامه اقساط ثبت نشده است.')))
            else Expanded(child:ListView.separated(
              itemCount:schedule.length,
              separatorBuilder:(_,__)=>const Divider(height:1),
              itemBuilder:(context,index){
                final item=schedule[index] is Map?Map<String,dynamic>.from(schedule[index] as Map):<String,dynamic>{};
                final factor=item['unit']=='toman'?1:1000;
                final full=number(item['amount'])*factor;
                final paid=(item['paid_amount'] as num?)?.toInt()??(item['paid']==null?0:full);
                final open=(full-paid).clamp(0,full).toInt();
                final due=DateTime.tryParse((item['due']??'').toString());
                final status=open==0?'پرداخت‌شده':paid>0?'پرداخت بخشی':'پرداخت‌نشده';
                return Column(
                  children:[
                    ListTile(
                      dense:true,
                      leading:CircleAvatar(radius:16,child:Text('${index+1}')),
                      title:Text('قسط ${index+1} • ${due==null?'تاریخ نامشخص':jalali(due)}'),
                      subtitle:Text('مبلغ قسط: ${money(full,currency)} • پرداخت واقعی: ${money(paid,currency)}'),
                      trailing:Column(mainAxisAlignment:MainAxisAlignment.center,crossAxisAlignment:CrossAxisAlignment.end,children:[
                        Text(money(open,currency),style:TextStyle(fontWeight:FontWeight.bold,color:open==0?Colors.green:null)),
                        Text(status,style:TextStyle(fontSize:11,color:open==0?Colors.green:Theme.of(context).colorScheme.onSurfaceVariant)),
                      ]),
                    ),
                    Align(
                      alignment:Alignment.centerRight,
                      child:TextButton.icon(
                        icon:const Icon(Icons.edit_note_outlined,size:18),
                        label:Text('ویرایش یا حذف پرداخت‌های ثبت‌شده'),
                        onPressed:()=>payAuxiliaryLoan(loan),
                      ),
                    ),
                  ],
                );
              },
            )),
            if(!settled&&remaining>0)FilledButton.icon(
              onPressed:(){Navigator.pop(c);payAuxiliaryLoan(loan);},
              icon:const Icon(Icons.payments_outlined),label:const Text('ثبت بازپرداخت قسط'),
            ),
            Align(alignment:Alignment.centerRight,child:TextButton(onPressed:()=>Navigator.pop(c),child:const Text('بستن'))),
          ]),
        ),
      ),
    );
  }
  Widget auxiliaryTransactionTile(Map<String,Object?> r,int auxiliaryFundId){
    final type=(r['type'] as String?)??'';
    final note=(r['note'] as String?)??'';
    final rawDate=(r['date'] as String?)??'';
    final parsed=DateTime.tryParse(rawDate);
    final amount=(r['amount'] as num?)?.toInt()??0;
    final isLoanEntry=type=='loan_given'||type=='loan_payment';
    final isCapital=type=='capital_in'||type=='capital_out';
    final label={
      'loan_given':'پرداخت وام','loan_payment':'بازپرداخت وام',
      'legacy_loan_payment':'بازپرداخت وام قدیمی','capital_in':'افزایش سرمایه',
      'capital_out':'برداشت سرمایه','income':'دریافت','expense':'هزینه',
    }[type]??type;
    return ListTile(
      dense:true,
      leading:Icon(type=='loan_payment'?Icons.payments_outlined:type=='capital_in'?Icons.add_circle_outline:type=='capital_out'?Icons.remove_circle_outline:Icons.receipt_long),
      title:Text(label),
      subtitle:Text('${parsed==null?rawDate:jalali(parsed)} • ${note.isEmpty?'بدون توضیح':note}'),
      trailing:isLoanEntry?PopupMenuButton<String>(
        onSelected:(v){if(v=='delete')deleteAuxiliaryEntry(r,auxiliaryFundId);},
        itemBuilder:(_)=>const [PopupMenuItem(value:'delete',child:Text('حذف این ثبت وام'))],
      ):isCapital?PopupMenuButton<String>(
        onSelected:(v){if(v=='delete')deleteAuxiliaryCapitalEntry(r,auxiliaryFundId);},
        itemBuilder:(_)=>const [PopupMenuItem(value:'delete',child:Text('حذف ثبت سرمایه'))],
      ):Text('${{'expense','loan_given'}.contains(type)?'-':''}${money(amount,currency)}'),
    );
  }
  Future<void> moveAuxiliaryLoan(Map<String,Object?> loan,{required bool settled})async{
    final remaining=(loan['remaining'] as num?)?.toInt()??(loan['amount'] as num?)?.toInt()??0;
    if(settled&&remaining!=0){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('برای انتقال، ابتدا مانده وام را به صفر برسانید.')));
      return;
    }
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:Text(settled?'انتقال به وام‌های تسویه‌شده':'بازگرداندن به وام‌های فعال'),
      content:Text(settled?'وام «${loan['borrower_name']??''}» به فهرست وام‌های تسویه‌شده غیراعضا منتقل شود؟':'این وام دوباره در فهرست وام‌های فعال نمایش داده شود؟'),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('تأیید'))],
    ));
    if(ok==true){
      try{await AppDatabase.instance.setAuxiliaryLoanSettled((loan['id'] as num).toInt(),settled:settled);refresh();}
      catch(error){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('انتقال انجام نشد: $error')));}
    }
  }
  Future<void> deleteAuxiliaryEntry(Map<String,Object?> row,int auxiliaryFundId)async{
    final amount=(row['amount'] as num?)?.toInt()??0;
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('حذف ثبت وام'),
      content:Text('ثبت «${row['type']=='loan_given'?'پرداخت وام':'بازپرداخت وام'}» به مبلغ ${money(amount,currency)} حذف شود؟ گردش متناظر حساب اصلی نیز اصلاح می‌شود.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حذف'))],
    ));
    if(ok==true){
      try{await AppDatabase.instance.deleteAuxiliaryFundTransaction(fundId:widget.fundId,auxiliaryFundId:auxiliaryFundId,transactionId:(row['id'] as num).toInt());refresh();}
      catch(error){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('حذف انجام نشد: $error')));}
    }
  }
  Widget allAuxiliaryLoansTab()=>FutureBuilder<List<Map<String,Object?>>>(
    key:ValueKey('all-aux-loans-$revision'),
    future:AppDatabase.instance.auxiliaryFunds(widget.fundId,includeInactive:true),
    builder:(context,s){
      if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
      if(s.hasError)return Center(child:Text('خطا در دریافت وام‌های متفرقه: ${s.error}'));
      final funds=s.data??[];
      return Column(children:[
        Padding(padding:const EdgeInsets.fromLTRB(12,12,12,4),child:TextField(
          controller:auxiliarySearch,
          decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:'جستجوی نام وام‌گیرنده، تاریخ یا مبلغ',suffixIcon:auxiliaryQuery.isEmpty?null:IconButton(onPressed:(){auxiliarySearch.clear();setState(()=>auxiliaryQuery='');},icon:const Icon(Icons.close))),
          onChanged:(v)=>setState(()=>auxiliaryQuery=v.trim()),
        )),
        Expanded(child:ListView(children:funds.map((f)=>FutureBuilder<List<Map<String,Object?>>>(
          future:AppDatabase.instance.auxiliaryFundLedger(f['id'] as int),
          builder:(context,ledger){
            if(ledger.connectionState==ConnectionState.waiting)return const LinearProgressIndicator();
            final all=ledger.data??[];
            final rows=all.where((row){
              if(auxiliaryQuery.isEmpty)return true;
              final q=auxiliaryQuery.replaceAll(' ','').replaceAll('‌','');
              final values=['note','borrower_name','date','principal','amount','type'].map((k)=>(row[k]??'').toString().replaceAll(' ','').replaceAll('‌',''));
              return values.any((v)=>v.contains(q));
            }).toList();
            if(rows.isEmpty&&auxiliaryQuery.isNotEmpty)return const SizedBox.shrink();
            final loanRows=rows.where((x)=>x['type']=='legacy_loan').toList();
            final activeLoans=loanRows.where((x)=>x['record_kind']!='auxiliary_settled').toList();
            final settledLoans=loanRows.where((x)=>x['record_kind']=='auxiliary_settled').toList();
            final transactions=rows.where((x)=>x['type']!='legacy_loan').toList();
            return Card(child:ExpansionTile(
              initiallyExpanded:auxiliaryQuery.isNotEmpty,
              leading:const Icon(Icons.account_balance_wallet_outlined),
              title:Text(f['name'] as String),
              subtitle:Text('${activeLoans.length} وام فعال • ${settledLoans.length} وام تسویه‌شده'),
              children:[
                ListTile(
                  leading:const Icon(Icons.add_circle_outline),
                  title:const Text('ثبت وام جدید یا سابقه وام ثبت‌نشده'),
                  onTap:()=>addAuxiliaryLoan(f),
                ),
                ExpansionTile(
                  title:Text('وام‌های فعال (${activeLoans.length})'),
                  children:activeLoans.isEmpty?[const ListTile(title:Text('وام فعالی وجود ندارد.'))]:activeLoans.map((r)=>auxiliaryLoanTile(r,settled:false)).toList(),
                ),
                ExpansionTile(
                  title:Text('وام‌های تسویه‌شده (${settledLoans.length})'),
                  children:settledLoans.isEmpty?[const ListTile(title:Text('وام تسویه‌شده‌ای منتقل نشده است.'))]:settledLoans.map((r)=>auxiliaryLoanTile(r,settled:true)).toList(),
                ),
                if(transactions.isNotEmpty)ExpansionTile(
                  title:Text('گردش‌های وام و بازپرداخت (${transactions.length})'),
                  children:transactions.map((r)=>auxiliaryTransactionTile(r,(f['id'] as num).toInt())).toList(),
                ),
                ListTile(
                  leading:const Icon(Icons.open_in_new),
                  title:const Text('جزئیات و گردش مالی این صندوق'),
                  onTap:()=>showAuxiliaryDetails(f),
                ),
              ],
            ));
          },
        )).toList())),
      ]);
    },
  );
  
  Future<void> addDonation({Map<String,Object?>? transaction})async{
    var accounts=await AppDatabase.instance.accounts(widget.fundId);if(accounts.isEmpty){await AppDatabase.instance.defaultAccountId(widget.fundId);accounts=await AppDatabase.instance.accounts(widget.fundId);}
    var accountId=(transaction?['account_id'] as num?)?.toInt()??(accounts.first['id'] as int);
    final oldNote=(transaction?['note'] as String?)??'';
    final noteParts=oldNote.split(' | ');
    final amount=TextEditingController(text:(transaction?['amount'] as num?)?.toInt().toString()??'');
    final donor=TextEditingController(text:noteParts.length>1?noteParts.skip(1).join(' | ').replaceFirst('طرف حساب: ',''):'');
    final title=TextEditingController(text:transaction==null?'کمک بلاعوض متفرقه':noteParts.first);
    String type=(transaction?['type'] as String?)??'misc_donation';
    String category=transaction==null?'general':(_isNazr(transaction)?'nazr':'general');
    DateTime date=DateTime.tryParse((transaction?['date'] as String?)??'')??DateTime.now();
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,setS)=>AlertDialog(
      title:Text(transaction==null?'ثبت در دفتر وجوه بلاعوض':'ویرایش گردش بلاعوض'),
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
        TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ (${currency})')),
        DropdownButtonFormField<int>(value:accountId,decoration:const InputDecoration(labelText:'حساب دریافت یا پرداخت وجه'),items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'].toString()))).toList(),onChanged:(v)=>setS(()=>accountId=v??accountId)),
        TextButton(onPressed:()async{final d=await showJalaliDatePicker(context:c,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(d!=null)setS(()=>date=d);},child:Text('تاریخ: ${jalali(date)}')),
      ]),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('لغو')),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ثبت')),
      ],
    )));
    final value=parseGroupedNumber(amount.text);
    if(ok==true&&value!=null&&value>0){
      if(type=='misc_donation_out'){
        final existing=await AppDatabase.instance.transactions(widget.fundId);
        final scoped=existing.where((r){
          if(!{'misc_donation','misc_donation_out'}.contains(r['type']))return false;
          if(transaction!=null&&r['id']==transaction['id'])return false;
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
      if(transaction==null){
        await AppDatabase.instance.addTransaction(fundId:widget.fundId,accountId:accountId,type:type,amount:value,date:date,period:period,note:note,method:'نقدی');
      }else{
        await AppDatabase.instance.updateTransaction(transaction['id'] as int,{'type':type,'amount':value,'date':date.toIso8601String(),'period':period,'note':note,'account_id':accountId});
      }
      refresh();
    }
    amount.dispose();donor.dispose();title.dispose();
  }
  Future<void> deleteDonation(Map<String,Object?> row)async{
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('حذف گردش بلاعوض'),
      content:const Text('این دریافت یا هزینه از دفتر بلاعوض حذف شود؟'),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حذف'))],
    ));
    if(ok==true){await AppDatabase.instance.deleteTransaction(row['id'] as int);refresh();}
  }
  Future<void> addAuxiliary()async{final name=TextEditingController();final opening=TextEditingController(text:'0');final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('گروه وام متفرقه جدید'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:name,decoration:const InputDecoration(labelText:'نام گروه وام')),const SizedBox.shrink()]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ایجاد گروه'))]));final amount=int.tryParse(opening.text.replaceAll(',','').replaceAll('٬',''))??0;if(ok==true&&name.text.trim().isNotEmpty){await AppDatabase.instance.addAuxiliaryFund(widget.fundId,name.text,openingBalance:amount);refresh();}name.dispose();opening.dispose();}
  Future<void> editAuxiliary(Map<String,Object?> f)async{final name=TextEditingController(text:f['name'] as String);final opening=TextEditingController(text:'${f['opening_balance']}');final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('ویرایش گروه وام متفرقه'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:name,decoration:const InputDecoration(labelText:'نام صندوق')),const SizedBox.shrink()]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ذخیره'))]));final amount=int.tryParse(opening.text.replaceAll(',','').replaceAll('٬',''))??0;if(ok==true&&name.text.trim().isNotEmpty){await AppDatabase.instance.updateAuxiliaryFund(f['id'] as int,name:name.text,openingBalance:amount);refresh();}name.dispose();opening.dispose();}
  Future<void> archiveAuxiliary(Map<String,Object?> f)async{final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('بایگانی گروه وام'),content:Text('گروه وام «${f['name']}» از فهرست فعال خارج شود؟ سوابق مالی آن حفظ می‌شود.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('بایگانی'))]));if(ok==true){await AppDatabase.instance.archiveAuxiliaryFund(f['id'] as int);refresh();}}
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
            return ExpansionTile(
              tilePadding:EdgeInsets.zero,
              initiallyExpanded:false,
              title:const Text('خلاصه مالی صندوق'),
              subtitle:Text('مانده حسابداری: ${money(b['balance']??b['capitalAvailable']??0,currency)}'),
              children:[
                Card(color:Theme.of(c).colorScheme.surfaceContainerHighest,child:Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Column(children:[
                  ListTile(dense:true,title:const Text('اصل سرمایه صندوق'),trailing:Text(money(b['capital']??b['opening']??0,currency),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:17))),
                  ListTile(dense:true,title:const Text('افزایش سرمایه ثبت‌شده'),trailing:Text(money(b['capitalIn']??0,currency))),
                  ListTile(dense:true,title:const Text('برداشت سرمایه ثبت‌شده'),trailing:Text(money(b['capitalOut']??0,currency))),
                ]))),
                ListTile(dense:true,title:const Text('موجودی حسابداری صندوق (ممکن است منفی شود)'),trailing:Text(money(b['balance']??b['capitalAvailable']??0,currency),style:TextStyle(fontWeight:FontWeight.bold,color:(b['balance']??b['capitalAvailable']??0)<0?Colors.red:Colors.teal))),
                ListTile(dense:true,title:const Text('اصل وام‌های پرداخت‌شده'),trailing:Text(money(b['loanIssued']??0,currency))),
                ListTile(dense:true,title:const Text('بازپرداخت دریافت‌شده'),trailing:Text(money(b['loanRepaid']??0,currency))),
                ListTile(dense:true,title:const Text('مانده وام‌ها'),trailing:Text(money(b['loanOutstanding']??0,currency))),
              ],
            );
          }),
          Wrap(spacing:8,runSpacing:8,children:[
            OutlinedButton(onPressed:()=>Navigator.pop(c),child:const Text('بستن')),
            FilledButton.icon(onPressed:()async{Navigator.pop(c);await addAuxiliaryLoan(f);},icon:const Icon(Icons.add),label:const Text('ثبت وام جدید')),
            OutlinedButton.icon(onPressed:()async{Navigator.pop(c);await addAuxiliaryEntry(f);},icon:const Icon(Icons.payments_outlined),label:const Text('ثبت بازپرداخت / گردش')),
            OutlinedButton.icon(onPressed:()async{Navigator.pop(c);await adjustAuxiliaryCapital(f,'capital_in');},icon:const Icon(Icons.add_circle_outline),label:const Text('افزایش سرمایه')),
            OutlinedButton.icon(onPressed:()async{Navigator.pop(c);await adjustAuxiliaryCapital(f,'capital_out');},icon:const Icon(Icons.remove_circle_outline),label:const Text('برداشت سرمایه')),
          ]),
          const Divider(),
          const Align(alignment:Alignment.centerRight,child:Text('سوابق وام‌های این گروه',style:TextStyle(fontWeight:FontWeight.bold))),
          Expanded(child:FutureBuilder<List<Map<String,Object?>>>(future:AppDatabase.instance.auxiliaryFundLedger(id),builder:(c,s){
            if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
            final rows=s.data??[];
            if(rows.isEmpty)return const Center(child:Text('هنوز گردش مالی ثبت نشده است.'));
            final loanRows=rows.where((r)=>r['type']=='legacy_loan').toList();
            final activeLoans=loanRows.where((r)=>r['record_kind']!='auxiliary_settled').toList();
            final settledLoans=loanRows.where((r)=>r['record_kind']=='auxiliary_settled').toList();
            final transactions=rows.where((r)=>r['type']!='legacy_loan').toList();
            return ListView(children:[
              ExpansionTile(
                initiallyExpanded:true,
                title:Text('وام‌های فعال (${activeLoans.length})'),
                children:activeLoans.isEmpty?[const ListTile(title:Text('وام فعالی ثبت نشده است.'))]:activeLoans.map((r)=>auxiliaryLoanTile(r,settled:false)).toList(),
              ),
              ExpansionTile(
                title:Text('وام‌های تسویه‌شده غیراعضا (${settledLoans.length})'),
                children:settledLoans.isEmpty?[const ListTile(title:Text('وام تسویه‌شده‌ای منتقل نشده است.'))]:settledLoans.map((r)=>auxiliaryLoanTile(r,settled:true)).toList(),
              ),
              if(transactions.isNotEmpty)ExpansionTile(
                title:Text('گردش‌های وام و بازپرداخت (${transactions.length})'),
                children:transactions.map((r)=>auxiliaryTransactionTile(r,id)).toList(),
              ),
            ]);
          })),
        ]),
      ),
    ));
    refresh();
  }
  Future<void> addAuxiliaryLoan(Map<String,Object?> f)async{
    var accounts=await AppDatabase.instance.accounts(widget.fundId);if(accounts.isEmpty){await AppDatabase.instance.defaultAccountId(widget.fundId);accounts=await AppDatabase.instance.accounts(widget.fundId);}
    var accountId=accounts.first['id'] as int;
    final name=TextEditingController(),principal=TextEditingController(),remaining=TextEditingController(),date=TextEditingController(text:jalali(DateTime.now())),note=TextEditingController(),count=TextEditingController(text:'10');
    var loanDate=parseLegacyDate(date.text)??DateTime.now();
    bool remainingManuallyEdited=false;
    bool historical=true;
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,setDialogState)=>AlertDialog(
      title:Text('ثبت وام در ${f['name']}'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:name,decoration:const InputDecoration(labelText:'نام وام‌گیرنده')),
        TextField(controller:principal,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'اصل وام ($currency)'),onChanged:(v){if(!remainingManuallyEdited)remaining.text=v;}),
        TextField(controller:remaining,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مانده فعلی ($currency)'),onChanged:(_)=>remainingManuallyEdited=true),
        TextField(controller:date,readOnly:true,decoration:const InputDecoration(labelText:'تاریخ دریافت وام (شمسی)',suffixIcon:Icon(Icons.calendar_month)),onTap:()async{final picked=await showJalaliDatePicker(context:c,initialDate:loanDate,firstDate:DateTime(1921,3,21),lastDate:DateTime(2100,12,31));if(picked!=null){loanDate=picked;date.text=jalali(picked);}}),
        TextField(controller:count,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:const InputDecoration(labelText:'تعداد اقساط')),
        TextField(controller:note,decoration:const InputDecoration(labelText:'توضیحات / ضمانت')),
        if(!historical)DropdownButtonFormField<int>(value:accountId,decoration:const InputDecoration(labelText:'حساب پرداخت وام'),items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'].toString()))).toList(),onChanged:(v)=>setDialogState(()=>accountId=v??accountId)),
        const SizedBox(height:8),
        SwitchListTile(
          contentPadding:EdgeInsets.zero,
          value:historical,
          onChanged:(v)=>setDialogState(()=>historical=v),
          title:const Text('ثبت سابقه وام قبلی'),
          subtitle:const Text('بدون ثبت دوباره پرداخت در گردش حساب اصلی'),
        ),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ثبت وام'))],
    )));
    int? parse(String s){var v=s.trim().replaceAll(',','').replaceAll('٬','').replaceAll(' ','');const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';for(var i=0;i<10;i++){v=v.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}return int.tryParse(v);}
    final p=parse(principal.text),rem=parse(remaining.text.isEmpty?principal.text:remaining.text),installmentCount=parse(count.text);
    if(ok==true){
      if(name.text.trim().isEmpty||p==null||rem==null||installmentCount==null||installmentCount<1||p<=0||rem<0||rem>p){
        if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('نام و مبالغ وام را بررسی کنید؛ مانده باید بین صفر و اصل وام باشد.')));
      }else if(!historical&&rem!=p){
        if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('برای وام جدید، مانده باید برابر اصل وام باشد؛ وام‌های قبلی را به‌صورت سابقه ثبت کنید.')));
      }else{
        if(!historical){final approved=await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:accountId,amount:p,incoming:false,currency:currency,title:'تأیید پرداخت وام از صندوق متفرقه');if(!approved)return;}
        final db=await AppDatabase.instance.database;
        await db.transaction((tx)async{
          final id=await tx.insert('legacy_loan_records',{
            'fund_id':widget.fundId,'member_id':null,'borrower_name':name.text.trim(),'guarantor_name':note.text.trim(),
            'loan_label':'وام ${f['name']}','principal':p,'remaining':rem,'issued_at_raw':date.text.trim(),
            'source_sheet':'${historical?'سابقه صندوق متفرقه: ':'صندوق متفرقه: '}${f['name']}','source_row':DateTime.now().microsecondsSinceEpoch,
            'record_kind':rem==0?'auxiliary_settled':'miscellaneous','schedule_json':jsonEncode(monthlySchedule(p,date.text,installmentCount,remaining:rem)),'auxiliary_fund_id':f['id'],
          });
          if(!historical&&rem>0){
            await tx.insert('transactions',{'fund_id':widget.fundId,'member_id':null,'type':'loan_given','amount':p,'date':(parseLegacyDate(date.text)??DateTime.now()).toIso8601String(),'period':'managed-legacy-loan:$id:disbursement','method':'نقدی','note':'پرداخت وام متفرقه: ${name.text.trim()}','account_id':accountId,'created_at':DateTime.now().toIso8601String()});
          }
        });
        refresh();
      }
    }
    name.dispose();principal.dispose();remaining.dispose();date.dispose();note.dispose();count.dispose();
  }
  Future<void> editAuxiliaryLoan(Map<String,Object?> loan)async{
    final name=TextEditingController(text:(loan['borrower_name'] as String?)??'');
    final principal=TextEditingController(text:((loan['principal'] as num?)?.toInt()??0).toString());
    final remaining=TextEditingController(text:((loan['remaining'] as num?)?.toInt()??0).toString());
    final date=TextEditingController(text:(loan['issued_at_raw'] as String?)??'');
    var loanDate=parseLegacyDate(date.text)??DateTime.now();
    final note=TextEditingController(text:(loan['guarantor_name'] as String?)??'');
    List<dynamic> existingSchedule=[];try{existingSchedule=jsonDecode((loan['schedule_json'] as String?)??'[]') as List;}catch(_){}
    final count=TextEditingController(text:existingSchedule.isEmpty?'10':existingSchedule.length.toString());
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('ویرایش وام متفرقه'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:name,decoration:const InputDecoration(labelText:'نام وام‌گیرنده')),
        TextField(controller:principal,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'اصل وام ($currency)')),
        TextField(controller:remaining,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مانده فعلی ($currency)')),
        TextField(controller:date,readOnly:true,decoration:const InputDecoration(labelText:'تاریخ دریافت وام (شمسی)',suffixIcon:Icon(Icons.calendar_month)),onTap:()async{final picked=await showJalaliDatePicker(context:c,initialDate:loanDate,firstDate:DateTime(1921,3,21),lastDate:DateTime(2100,12,31));if(picked!=null){loanDate=picked;date.text=jalali(picked);}}),
        TextField(controller:count,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:const InputDecoration(labelText:'تعداد اقساط')),
        TextField(controller:note,decoration:const InputDecoration(labelText:'توضیحات / ضمانت')),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ذخیره'))],
    ));
    int? parse(String s){var v=s.trim().replaceAll(',','').replaceAll('٬','').replaceAll(' ','');const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';for(var i=0;i<10;i++){v=v.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}return int.tryParse(v);}
    final p=parse(principal.text),rem=parse(remaining.text),installmentCount=parse(count.text);
    if(ok==true){
      if(name.text.trim().isEmpty||p==null||rem==null||installmentCount==null||installmentCount<1||p<0||rem<0||rem>p){
        if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('نام و مبالغ وام را بررسی کنید.')));
      }else{
        final scheduleJson=jsonEncode(monthlySchedule(p,date.text,installmentCount,remaining:rem));
        await AppDatabase.instance.updateLoanRecord(source:'auxiliary_legacy',id:loan['id'] as int,borrowerName:name.text,principal:p,remaining:rem,issuedAt:parseLegacyDate(date.text)??DateTime.now(),note:note.text,scheduleJson:scheduleJson);
        refresh();
      }
    }
    name.dispose();principal.dispose();remaining.dispose();date.dispose();note.dispose();count.dispose();
  }
  Future<void> payAuxiliaryLoan(Map<String,Object?> loan)async{
    final id=(loan['id'] as num).toInt();
    final db=await AppDatabase.instance.database;
    final history=await db.query('auxiliary_fund_transactions',columns:['id','date','amount','account_id'],where:'legacy_loan_id=? AND type=?',whereArgs:[id,'legacy_loan_payment'],orderBy:'date,id');
    final remaining=(loan['remaining'] as num?)?.toInt()??0;
    List<dynamic> schedule=[];try{schedule=jsonDecode((loan['schedule_json'] as String?)??'[]') as List<dynamic>;}catch(_){}
    var suggested=remaining;
    for(final item in schedule){if(item is Map){final raw=item['amount'];final full=(raw is num?raw.toInt():int.tryParse(raw?.toString()??'')??0)*(item['unit']=='toman'?1:1000);final paid=(item['paid_amount'] as num?)?.toInt()??(item['paid']==null?0:full);if(full>paid){suggested=full-paid;break;}}}
    if(!mounted)return;
    await showDialog<void>(context:context,builder:(c)=>AlertDialog(
      title:Text('بازپرداخت وام ${loan['borrower_name']??''}'),
      content:SingleChildScrollView(child:PaymentHistoryEditor(
        title:'سوابق و ثبت بازپرداخت',
        currency:currency,
        fundId:widget.fundId,
        reloadHistory:()=>AppDatabase.instance.database.then((db)=>db.query('auxiliary_fund_transactions',columns:['id','date','amount','account_id'],where:'legacy_loan_id=? AND type=?',whereArgs:[id,'legacy_loan_payment'],orderBy:'date,id')),
        suggestedAmount:suggested,
        history:history,
        onSave:(amount,date,accountId,affect)async{await AppDatabase.instance.payLoanRecord(source:'auxiliary_legacy',id:id,amount:amount,date:date,accountId:accountId,affectAccountBalance:affect);refresh();widget.onChanged();},
        onEdit:(row,amount,date,accountId,affectAccountBalance)async{await AppDatabase.instance.updateAuxiliaryLegacyLoanPayment(transactionId:(row['id'] as num).toInt(),amount:amount,date:date,accountId:accountId,affectAccountBalance:affectAccountBalance);refresh();widget.onChanged();if(c.mounted)Navigator.of(c).pop();},
        onDelete:(row,affectAccountBalance)async{await AppDatabase.instance.deleteAuxiliaryLegacyLoanPayment(transactionId:(row['id'] as num).toInt(),affectAccountBalance:affectAccountBalance);refresh();widget.onChanged();if(c.mounted)Navigator.of(c).pop();},
      )),
      actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('بستن'))],
    ));
    refresh();
  }
  Future<void> settleAuxiliaryLoan(Map<String,Object?> loan)async{
    final id=(loan['id'] as num).toInt();
    final remaining=(loan['remaining'] as num?)?.toInt()??(loan['amount'] as num?)?.toInt()??0;
    if(remaining<=0){
      await AppDatabase.instance.setAuxiliaryLoanSettled(id,settled:true);
    }else{
      var accounts=await AppDatabase.instance.accounts(widget.fundId);
      if(accounts.isEmpty){await AppDatabase.instance.defaultAccountId(widget.fundId);accounts=await AppDatabase.instance.accounts(widget.fundId);}
      if(accounts.isEmpty||!mounted)return;
      var accountId=accounts.first['id'] as int;
      final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,setS)=>AlertDialog(
        title:const Text('تسویه کامل وام'),
        content:Column(mainAxisSize:MainAxisSize.min,children:[
          Text('مانده ${money(remaining,currency)} به‌عنوان بازپرداخت نهایی ثبت و وام به فهرست تسویه‌شده منتقل شود؟'),
          DropdownButtonFormField<int>(initialValue:accountId,decoration:const InputDecoration(labelText:'حساب دریافت بازپرداخت'),items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'].toString()))).toList(),onChanged:(v)=>setS(()=>accountId=v??accountId)),
        ]),
        actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ادامه'))],
      )));
      if(ok!=true)return;
      final approved=await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:accountId,amount:remaining,incoming:true,currency:currency,title:'تأیید دریافت مانده وام');
      if(!approved)return;
      await AppDatabase.instance.settleLoanRecord(source:'auxiliary_legacy',id:id,accountId:accountId);
    }
    refresh();
  }
  Future<void> deleteAuxiliaryLoan(Map<String,Object?> loan)async{
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('حذف وام متفرقه'),
      content:Text('وام «${loan['borrower_name']}» حذف شود؟ سوابق دیگر صندوق حفظ می‌شود.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حذف'))],
    ));
    if(ok==true){
      try{await AppDatabase.instance.deleteLoanRecord(source:'auxiliary_legacy',id:(loan['id'] as num).toInt());refresh();}
      catch(error){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('حذف وام انجام نشد: $error')));}
    }
  }
  Future<void> deleteAuxiliaryCapitalEntry(Map<String,Object?> entry,int auxiliaryFundId)async{
 final amount=(entry['amount'] as num?)?.toInt()??0;
 final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
  title:const Text('حذف ثبت سرمایه'),
  content:Text('ثبت سرمایه به مبلغ ${money(amount,currency)} حذف شود؟ گردش متناظر آن از حساب اصلی هم حذف خواهد شد.'),
  actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حذف'))],
 ));
 if(ok==true){
  try{await AppDatabase.instance.deleteAuxiliaryCapitalEntry(fundId:widget.fundId,auxiliaryFundId:auxiliaryFundId,transactionId:(entry['id'] as num).toInt());refresh();}
  catch(error){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('حذف ثبت سرمایه انجام نشد: $error')));}
 }
}
Future<void> adjustAuxiliaryCapital(Map<String,Object?> f,String type)async{
    var accounts=await AppDatabase.instance.accounts(widget.fundId);if(accounts.isEmpty){await AppDatabase.instance.defaultAccountId(widget.fundId);accounts=await AppDatabase.instance.accounts(widget.fundId);}
    var accountId=accounts.first['id'] as int;
    final amount=TextEditingController();
    final note=TextEditingController();
    var date=DateTime.now();
    final isIncrease=type=='capital_in';
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,setS)=>AlertDialog(
      title:Text(isIncrease?'افزایش اصل سرمایه صندوق':'برداشت از اصل سرمایه صندوق'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ ($currency)')),
        TextField(controller:note,decoration:const InputDecoration(labelText:'شرح / توضیح (اختیاری)')),
        DropdownButtonFormField<int>(value:accountId,decoration:const InputDecoration(labelText:'حساب صندوق'),items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'].toString()))).toList(),onChanged:(v)=>setS(()=>accountId=v??accountId)),
        TextButton(onPressed:()async{final picked=await showJalaliDatePicker(context:c,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(picked!=null)setS(()=>date=picked);},child:Text('تاریخ: ${jalali(date)}')),
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ثبت'))],
    )));
    final value=parseGroupedNumber(amount.text);
    if(ok==true&&value!=null&&value>0){
      final approved=await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:accountId,amount:value,incoming:isIncrease,currency:currency,title:isIncrease?'تأیید واریز سرمایه صندوق':'تأیید برداشت از سرمایه صندوق');if(!approved){amount.dispose();note.dispose();return;}
      try{
        await AppDatabase.instance.adjustAuxiliaryCapital(fundId:widget.fundId,auxiliaryFundId:f['id'] as int,type:type,amount:value,date:date,note:note.text,accountId:accountId);
        refresh();
      }catch(error){
        if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('ثبت تغییر سرمایه انجام نشد: $error')));
      }
    }
    amount.dispose();note.dispose();
  }
  Future<void> addAuxiliaryEntry(Map<String,Object?> f)async{var accounts=await AppDatabase.instance.accounts(widget.fundId);if(accounts.isEmpty){await AppDatabase.instance.defaultAccountId(widget.fundId);accounts=await AppDatabase.instance.accounts(widget.fundId);}var accountId=accounts.first['id'] as int;final amount=TextEditingController();final note=TextEditingController();String type='loan_given';DateTime date=DateTime.now();final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,setS)=>AlertDialog(title:Text('ثبت وام در گروه ${f['name']}'),content:Column(mainAxisSize:MainAxisSize.min,children:[DropdownButtonFormField<String>(value:type,decoration:const InputDecoration(labelText:'نوع گردش'),items:const [DropdownMenuItem(value:'loan_given',child:Text('پرداخت وام')),DropdownMenuItem(value:'loan_payment',child:Text('بازپرداخت وام'))],onChanged:(v)=>setS(()=>type=v??type)),DropdownButtonFormField<int>(value:accountId,decoration:const InputDecoration(labelText:'حساب پرداخت یا دریافت'),items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'].toString()))).toList(),onChanged:(v)=>setS(()=>accountId=v??accountId)),TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ (${currency})')),TextField(controller:note,decoration:const InputDecoration(labelText:'شرح / طرف حساب')),TextButton(onPressed:()async{final d=await showJalaliDatePicker(context:c,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(d!=null)setS(()=>date=d);},child:Text('تاریخ: ${jalali(date)}'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ثبت'))])));final value=int.tryParse(amount.text.replaceAll(',','').replaceAll('٬',''));if(ok==true&&value!=null&&value>0){final balance=await AppDatabase.instance.auxiliaryFundBalance(f['id'] as int);if(type=='loan_payment'&&value>(balance['loanOutstanding']??0)){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مبلغ بازپرداخت از مانده وام‌های صندوق بیشتر است.')));}else{final approved=await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:accountId,amount:value,incoming:type=='loan_payment',currency:currency,title:type=='loan_given'?'تأیید پرداخت وام':'تأیید دریافت بازپرداخت');if(approved){await AppDatabase.instance.addAuxiliaryFundTransaction(fundId:widget.fundId,auxiliaryFundId:f['id'] as int,type:type,amount:value,date:date,note:note.text,accountId:accountId);refresh();}}}amount.dispose();note.dispose();}
}
