import 'package:flutter/material.dart';
import '../utils/formatters.dart';
import '../utils/jalali_date_picker.dart';
import '../data/app_database.dart';
import '../utils/account_confirmation.dart';

class PaymentHistoryEditor extends StatefulWidget {
  final String title;
  final String currency;
  final int fundId;
  final int suggestedAmount;
  final List<Map<String,Object?>> history;
  final Future<void> Function(int amount, DateTime date, int accountId) onSave;
  final Future<void> Function(Map<String,Object?> row)? onDelete;
  final Future<void> Function(Map<String,Object?> row,int amount,DateTime date,int accountId)? onEdit;
  const PaymentHistoryEditor({super.key,required this.title,required this.currency,required this.fundId,required this.suggestedAmount,required this.history,required this.onSave,this.onDelete,this.onEdit});
  @override
  State<PaymentHistoryEditor> createState()=>_PaymentHistoryEditorState();
}
class _PaymentDraft {
  final TextEditingController amount;
  DateTime date;
  bool saving=false;
  _PaymentDraft(int value):amount=TextEditingController(text:value>0?groupedNumber(value):''),date=DateTime.now();
  void dispose()=>amount.dispose();
}
class _PaymentHistoryEditorState extends State<PaymentHistoryEditor> {
  late final List<_PaymentDraft> drafts;
  late List<Map<String,Object?>> history;
  List<Map<String,Object?>> accounts=[];
  int? accountId;
  @override
  void initState(){super.initState();drafts=[_PaymentDraft(widget.suggestedAmount)];history=List<Map<String,Object?>>.from(widget.history);_loadAccounts();}
  Future<void> _loadAccounts()async{var rows=await AppDatabase.instance.accounts(widget.fundId);if(rows.isEmpty){await AppDatabase.instance.defaultAccountId(widget.fundId);rows=await AppDatabase.instance.accounts(widget.fundId);}if(!mounted)return;setState((){accounts=rows;accountId=rows.first['id'] as int;});}
  @override
  void didUpdateWidget(covariant PaymentHistoryEditor oldWidget){super.didUpdateWidget(oldWidget);if(oldWidget.history!=widget.history)history=List<Map<String,Object?>>.from(widget.history);}
  @override
  void dispose(){for(final d in drafts){d.dispose();}super.dispose();}
  int _amount(String value){var v=value.replaceAll(',','').replaceAll('٬','').replaceAll(' ','').trim();const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';for(var i=0;i<10;i++){v=v.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}return int.tryParse(v)??0;}
  Future<void> _save(_PaymentDraft draft)async{
    final value=_amount(draft.amount.text);
    if(value<=0){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مبلغ واریزی را وارد کنید.')));return;}
    final selected=accountId;if(selected==null)throw StateError('حساب صندوق انتخاب نشده است.');
    final approved=await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:selected,amount:value,incoming:true,currency:widget.currency,title:'تأیید دریافت قسط / بازپرداخت');if(!approved)return;
    setState(()=>draft.saving=true);
    try{await widget.onSave(value,draft.date,selected);if(!mounted)return;setState((){history.add({'date':draft.date.toIso8601String(),'amount':value});history.sort((a,b)=>((b['date']??'').toString()).compareTo((a['date']??'').toString()));draft.amount.text=widget.suggestedAmount>0?groupedNumber(widget.suggestedAmount):'';draft.date=DateTime.now();draft.saving=false;});}
    catch(error){if(mounted){setState(()=>draft.saving=false);ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('ثبت واریزی انجام نشد: $error')));}}
  }
  Future<void> _editHistory(Map<String,Object?> row)async{
    final amount=TextEditingController(text:groupedNumber((row['amount'] as num?)?.toInt()??0));
    var date=DateTime.tryParse((row['date']??'').toString())??DateTime.now();
    var selected=accountId??(accounts.isEmpty?null:(accounts.first['id'] as int));
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialog){
      return AlertDialog(title:const Text('ویرایش پرداخت قسط'),content:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ (${widget.currency})')),
        DropdownButtonFormField<int>(initialValue:selected,decoration:const InputDecoration(labelText:'حساب دریافت وجه'),items:accounts.map((a)=>DropdownMenuItem<int>(value:a['id'] as int,child:Text(a['name'].toString()))).toList(),onChanged:(v)=>setDialog(()=>selected=v)),
        OutlinedButton(onPressed:()async{final picked=await showJalaliDatePicker(context:ctx,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(picked!=null)setDialog(()=>date=picked);},child:Text('تاریخ: ${jalali(date)}'))
      ]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('ذخیره'))]);
    }));
    final value=_amount(amount.text);amount.dispose();if(ok!=true||value<=0||selected==null)return;
    try{await widget.onEdit!(row,value,date,selected);if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('پرداخت و مانده‌ها اصلاح شد.')));}catch(error){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('ویرایش پرداخت انجام نشد: $error')));}
  }
    final amount=TextEditingController(text:groupedNumber((row['amount'] as num?)?.toInt()??0));
    var date=DateTime.tryParse((row['date']??'').toString())??DateTime.now();
    var selected=accountId??(accounts.isEmpty?null:(accounts.first['id'] as int));
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialog)=>AlertDialog(title:const Text('ویرایش پرداخت قسط'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مبلغ (${widget.currency})')),DropdownButtonFormField<int>(initialValue:selected,decoration:const InputDecoration(labelText:'حساب دریافت وجه'),items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'].toString()))).toList(),onChanged:(v)=>setDialog(()=>selected=v)),OutlinedButton(onPressed:()async{final picked=await showJalaliDatePicker(context:ctx,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(picked!=null)setDialog(()=>date=picked);},child:Text('تاریخ: ${jalali(date)}'))]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('ذخیره'))]));
    final value=_amount(amount.text);amount.dispose();if(ok!=true||value<=0||selected==null)return;
    try{await widget.onEdit!(row,value,date,selected);if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('پرداخت و مانده‌ها اصلاح شد.')));}catch(error){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('ویرایش پرداخت انجام نشد: $error')));}
  }
  @override
  Widget build(BuildContext context)=>Card(margin:const EdgeInsets.symmetric(vertical:8),child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    Text(widget.title,style:const TextStyle(fontWeight:FontWeight.bold,fontSize:15)),
    const Text('ثبت واریزی جدید',style:TextStyle(fontWeight:FontWeight.w600)),
    if(accounts.isNotEmpty)DropdownButtonFormField<int>(value:accountId,decoration:const InputDecoration(labelText:'حساب دریافت وجه'),items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'].toString()))).toList(),onChanged:(v)=>setState(()=>accountId=v)),
    ...drafts.asMap().entries.map((entry){final index=entry.key,draft=entry.value;return Padding(padding:const EdgeInsets.symmetric(vertical:5),child:Row(children:[
      Expanded(flex:2,child:OutlinedButton(style:OutlinedButton.styleFrom(shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)),padding:const EdgeInsets.symmetric(horizontal:8,vertical:14)),onPressed:draft.saving?null:()async{final picked=await showJalaliDatePicker(context:context,initialDate:draft.date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(picked!=null&&mounted)setState(()=>draft.date=picked);},child:Text(jalali(draft.date),maxLines:1,softWrap:false))),
      const SizedBox(width:6),Expanded(flex:3,child:TextField(controller:draft.amount,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(isDense:true,labelText:'مبلغ (${widget.currency})',border:OutlineInputBorder(borderRadius:BorderRadius.circular(12)),enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:BorderSide(color:Colors.blueGrey.shade200)),contentPadding:const EdgeInsets.symmetric(horizontal:12,vertical:13)))),
      IconButton(tooltip:'ثبت این واریزی',onPressed:draft.saving||accountId==null?null:()=>_save(draft),icon:draft.saving?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.check_circle_outline)),
      if(drafts.length>1)IconButton(tooltip:'حذف ردیف',onPressed:()=>setState(()=>drafts.removeAt(index).dispose()),icon:const Icon(Icons.remove_circle_outline)),
    ]));}),
    Align(alignment:AlignmentDirectional.centerEnd,child:TextButton.icon(onPressed:()=>setState(()=>drafts.add(_PaymentDraft(widget.suggestedAmount))),icon:const Icon(Icons.add),label:const Text('افزودن ردیف واریزی'))),
    if(history.isNotEmpty)...[
      const Divider(),const Text('سوابق پرداخت‌شده',style:TextStyle(fontWeight:FontWeight.w600,color:Colors.blueGrey)),
      ...history.map((row){final date=DateTime.tryParse((row['date']??'').toString());final amount=(row['amount'] as num?)?.toInt()??0;return ListTile(dense:true,contentPadding:EdgeInsets.zero,title:Text(date==null?'تاریخ نامشخص':jalali(date)),trailing:Row(mainAxisSize:MainAxisSize.min,children:[Text(money(amount,widget.currency),style:const TextStyle(fontWeight:FontWeight.w600)),if(widget.onEdit!=null)IconButton(tooltip:'ویرایش این پرداخت',visualDensity:VisualDensity.compact,onPressed:()=>_editHistory(row),icon:const Icon(Icons.edit_outlined,size:20)),if(widget.onDelete!=null)IconButton(tooltip:'حذف این پرداخت',visualDensity:VisualDensity.compact,onPressed:()async{final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('حذف سابقه پرداخت'),content:const Text('این ردیف پرداخت حذف شود؟ مانده حساب و بدهی نیز اصلاح می‌شود.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حذف'))]));if(confirmed!=true)return;try{await widget.onDelete!(row);if(mounted)setState(()=>history.removeWhere((item)=>item['id']==row['id']));}catch(error){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('حذف انجام نشد: $error')));}},icon:const Icon(Icons.delete_outline,color:Colors.redAccent,size:20))]));}),
    ],
  ])));
}
