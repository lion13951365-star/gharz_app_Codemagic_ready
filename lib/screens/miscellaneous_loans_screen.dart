import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../widgets/global_app_controls.dart';
import '../utils/formatters.dart';
import '../utils/account_confirmation.dart';

class MiscellaneousLoansScreen extends StatefulWidget {
 final int fundId; final String currency; final VoidCallback onChanged;
 const MiscellaneousLoansScreen({super.key,required this.fundId,required this.currency,required this.onChanged});
 @override State<MiscellaneousLoansScreen> createState()=>_MiscellaneousLoansScreenState();
}
class _MiscellaneousLoansScreenState extends State<MiscellaneousLoansScreen>{
 int revision=0;
 void _globalRefresh(){if(mounted)setState(()=>revision++);}
 @override void initState(){super.initState();GlobalAppControls.dataRevision.addListener(_globalRefresh);}
 @override void dispose(){GlobalAppControls.dataRevision.removeListener(_globalRefresh);super.dispose();}
 void refresh(){if(mounted)setState(()=>revision++);widget.onChanged();}
 @override Widget build(BuildContext context)=>Scaffold(
  appBar:AppBar(title:const Text('قرض‌الحسنه متفرقه')),
  floatingActionButton:FloatingActionButton.extended(onPressed:()=>editLoan(),icon:const Icon(Icons.add),label:const Text('ثبت قرض جدید')),
  body:FutureBuilder<List<Map<String,Object?>>>(
   key:ValueKey(revision),future:AppDatabase.instance.miscellaneousLoans(widget.fundId),
   builder:(context,s){
    if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
    if(s.hasError)return Center(child:Text('خطا در دریافت اطلاعات: '+s.error.toString()));
    final loans=s.data??[];
    final received=loans.fold<int>(0,(v,r)=>v+(r['principal'] as num).toInt());
    final repaid=loans.fold<int>(0,(v,r)=>v+(r['repaid'] as num).toInt());
    final outstanding=loans.fold<int>(0,(v,r)=>v+(r['remaining'] as num).toInt());
    return Column(children:[
     Card(margin:const EdgeInsets.all(12),child:Padding(padding:const EdgeInsets.all(12),child:Column(children:[
      _summary('مجموع قرض‌های دریافت‌شده',received),_summary('مجموع بازپرداخت‌ها',repaid),const Divider(),
      _summary('بدهی باقی‌مانده صندوق',outstanding,bold:true),
      const Align(alignment:Alignment.centerRight,child:Text('مانده این بخش در مجموع پس‌اندازهای صندوق منظور می‌شود.',style:TextStyle(fontSize:11,color:Colors.grey))),
     ]))),
     Expanded(child:loans.isEmpty?const Center(child:Text('هنوز قرض‌الحسنه متفرقه‌ای ثبت نشده است.')):ListView.builder(
      padding:const EdgeInsets.fromLTRB(12,4,12,80),itemCount:loans.length,
      itemBuilder:(context,i){
       final loan=loans[i];final principal=(loan['principal'] as num).toInt();final paid=(loan['repaid'] as num).toInt();final remaining=(loan['remaining'] as num).toInt();
       final date=DateTime.tryParse((loan['received_date']??'').toString());
       return Card(child:ExpansionTile(
        leading:CircleAvatar(child:Icon(remaining==0?Icons.check:Icons.handshake_outlined)),
        title:Text(loan['lender_name'].toString(),style:const TextStyle(fontWeight:FontWeight.bold)),
        subtitle:Text('دریافت: '+(date==null?'-':jalali(date))+' • مانده بدهی: '+money(remaining,widget.currency)),
        children:[
         _detail('مبلغ اولیه',principal),_detail('مجموع بازپرداخت',paid),_detail('مانده بدهی صندوق',remaining),
         if((loan['note']??'').toString().trim().isNotEmpty)ListTile(dense:true,title:const Text('توضیحات'),subtitle:Text(loan['note'].toString())),
         Wrap(alignment:WrapAlignment.center,spacing:8,children:[
          if(remaining>0)FilledButton.icon(onPressed:()=>addPayment(loan),icon:const Icon(Icons.payments_outlined),label:const Text('ثبت بازپرداخت')),
          OutlinedButton.icon(onPressed:()=>showHistory(loan),icon:const Icon(Icons.history),label:const Text('سوابق')),
          PopupMenuButton<String>(onSelected:(v){if(v=='edit')editLoan(loan);if(v=='delete')deleteLoan(loan);},itemBuilder:(_)=>const[PopupMenuItem(value:'edit',child:Text('ویرایش قرض')),PopupMenuItem(value:'delete',child:Text('حذف قرض'))]),
         ]),
        ],
       ));
      },
     )),
    ]);
   },
  ),
 );
 Widget _summary(String label,int value,{bool bold=false})=>Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Row(children:[Expanded(child:Text(label,style:TextStyle(fontWeight:bold?FontWeight.bold:FontWeight.normal))),Text(money(value,widget.currency),style:TextStyle(fontWeight:bold?FontWeight.w900:FontWeight.w600,fontSize:bold?16:14))]));
 Widget _detail(String label,int value)=>ListTile(dense:true,title:Text(label),trailing:Text(money(value,widget.currency),style:const TextStyle(fontWeight:FontWeight.w600)));
 Future<void> editLoan([Map<String,Object?>? loan])async{
  var accounts=await AppDatabase.instance.accounts(widget.fundId);if(accounts.isEmpty){await AppDatabase.instance.defaultAccountId(widget.fundId);accounts=await AppDatabase.instance.accounts(widget.fundId);}
  var accountId=(loan?['account_id'] as num?)?.toInt()??(accounts.first['id'] as int);
  final name=TextEditingController(text:(loan?['lender_name']??'').toString());
  final amount=TextEditingController(text:loan==null?'':loan['principal'].toString());
  final note=TextEditingController(text:(loan?['note']??'').toString());
  DateTime date=DateTime.tryParse((loan?['received_date']??'').toString())??DateTime.now();
  final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,setS)=>AlertDialog(
   title:Text(loan==null?'ثبت قرض‌الحسنه جدید':'ویرایش قرض‌الحسنه'),
   content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
    TextField(controller:name,decoration:const InputDecoration(labelText:'نام قرض‌دهنده')),
    TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ قرض ('+widget.currency+')')),
    DropdownButtonFormField<int>(value:accountId,decoration:const InputDecoration(labelText:'حساب دریافت قرض'),items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'].toString()))).toList(),onChanged:(v)=>setS(()=>accountId=v??accountId)),
    TextButton(onPressed:()async{final d=await showDatePicker(context:c,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(d!=null)setS(()=>date=d);},child:Text('تاریخ دریافت: '+jalali(date))),
    TextField(controller:note,maxLines:2,decoration:const InputDecoration(labelText:'توضیحات (اختیاری)')),
   ])),
   actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(loan==null?'ثبت':'ذخیره'))],
  )));
  final value=parseGroupedNumber(amount.text);
  if(ok==true){
   if(name.text.trim().isEmpty||value==null||value<=0){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('نام قرض‌دهنده و مبلغ معتبر را وارد کنید.')));}
   else{try{if(loan==null){final approved=await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:accountId,amount:value,incoming:true,currency:widget.currency,title:'تأیید دریافت قرض به حساب صندوق');if(!approved)return;await AppDatabase.instance.addMiscellaneousLoan(fundId:widget.fundId,lenderName:name.text,principal:value,receivedDate:date,note:note.text,accountId:accountId);}else{await AppDatabase.instance.updateMiscellaneousLoan(id:loan['id'] as int,lenderName:name.text,principal:value,receivedDate:date,note:note.text,accountId:accountId);}refresh();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString().replaceFirst('Bad state: ',''))));}}
  }
  name.dispose();amount.dispose();note.dispose();
 }
 Future<void> addPayment(Map<String,Object?> loan,[Map<String,Object?>? payment])async{
  var accounts=await AppDatabase.instance.accounts(widget.fundId);if(accounts.isEmpty){await AppDatabase.instance.defaultAccountId(widget.fundId);accounts=await AppDatabase.instance.accounts(widget.fundId);}
  var accountId=(payment?['account_id'] as num?)?.toInt()??(loan['account_id'] as num?)?.toInt()??(accounts.first['id'] as int);
  final amount=TextEditingController(text:payment==null?loan['remaining'].toString():payment['amount'].toString());
  final note=TextEditingController(text:(payment?['note']??'').toString());
  DateTime date=DateTime.tryParse((payment?['date']??'').toString())??DateTime.now();
  final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,setS)=>AlertDialog(
   title:Text(payment==null?'ثبت بازپرداخت به '+loan['lender_name'].toString():'ویرایش بازپرداخت'),
   content:Column(mainAxisSize:MainAxisSize.min,children:[
    TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ بازپرداخت ('+widget.currency+')')),
    DropdownButtonFormField<int>(value:accountId,decoration:const InputDecoration(labelText:'حساب دریافت بازپرداخت'),items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'].toString()))).toList(),onChanged:(v)=>setS(()=>accountId=v??accountId)),
    TextButton(onPressed:()async{final d=await showDatePicker(context:c,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(d!=null)setS(()=>date=d);},child:Text('تاریخ پرداخت: '+jalali(date))),
    TextField(controller:note,decoration:const InputDecoration(labelText:'توضیحات (اختیاری)')),
   ]),
   actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ثبت'))],
  )));
  final value=parseGroupedNumber(amount.text);
  if(ok==true){if(value==null||value<=0){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مبلغ بازپرداخت معتبر نیست.')));}else{try{if(payment==null){final approved=await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:accountId,amount:value,incoming:false,currency:widget.currency,title:'تأیید پرداخت بازپرداخت قرض');if(!approved)return;await AppDatabase.instance.addMiscellaneousLoanPayment(loanId:loan['id'] as int,amount:value,date:date,note:note.text,accountId:accountId);}else{await AppDatabase.instance.updateMiscellaneousLoanPayment(id:payment['id'] as int,amount:value,date:date,note:note.text,accountId:accountId);}refresh();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString().replaceFirst('Bad state: ',''))));}}}
  amount.dispose();note.dispose();
 }
 Future<void> showHistory(Map<String,Object?> loan)async{
  final id=loan['id'] as int;final db=await AppDatabase.instance.database;
  final payments=await AppDatabase.instance.miscellaneousLoanPayments(id);
  final audit=await db.query('audit_log',where:'entity=? AND entity_id=?',whereArgs:['misc_loan',id],orderBy:'created_at DESC');
  if(!mounted)return;
  await showDialog<void>(context:context,builder:(c)=>AlertDialog(
   title:Text('سوابق قرض '+loan['lender_name'].toString()),
   content:SizedBox(width:360,height:420,child:ListView(children:[
    ListTile(title:const Text('دریافت اولیه'),subtitle:Text(jalali(DateTime.tryParse(loan['received_date'].toString())??DateTime.now())+' • '+money((loan['principal'] as num).toInt(),widget.currency))),
    const Divider(),
    if(payments.isEmpty)const ListTile(title:Text('هنوز بازپرداختی ثبت نشده است.')),
    ...payments.map((p)=>ListTile(
     title:Text('بازپرداخت '+money((p['amount'] as num).toInt(),widget.currency)),
     subtitle:Text(jalali(DateTime.tryParse(p['date'].toString())??DateTime.now())+((p['note']??'').toString().isEmpty?'':' • '+p['note'].toString())),
     trailing:PopupMenuButton<String>(onSelected:(v){if(v=='edit')addPayment(loan,p);if(v=='delete')deletePayment(p);},itemBuilder:(_)=>const[PopupMenuItem(value:'edit',child:Text('ویرایش')),PopupMenuItem(value:'delete',child:Text('حذف'))]),
    )),
    const Divider(),const ListTile(title:Text('سوابق تغییر اطلاعات')),
    ...audit.map((a)=>ListTile(dense:true,title:Text(a['action'].toString()),subtitle:Text(a['created_at'].toString()+' • '+a['details'].toString()))),
   ])),
   actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('بستن'))],
  ));
 }
 Future<void> deletePayment(Map<String,Object?> payment)async{
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('حذف بازپرداخت'),content:const Text('این بازپرداخت حذف شود؟ مانده بدهی و موجودی حساب به‌روزرسانی می‌شود.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حذف'))]));
  if(ok==true){await AppDatabase.instance.deleteMiscellaneousLoanPayment(payment['id'] as int);refresh();}
 }
 Future<void> deleteLoan(Map<String,Object?> loan)async{
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('حذف قرض'),content:Text('قرض «'+loan['lender_name'].toString()+'» و تمام سوابق بازپرداخت آن حذف شود؟'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حذف'))]));
  if(ok==true){await AppDatabase.instance.deleteMiscellaneousLoan(loan['id'] as int);refresh();}
 }
}

// Rebuild trigger for miscellaneous charitable loan tracking.
