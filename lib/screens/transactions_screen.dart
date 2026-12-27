import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../widgets/global_app_controls.dart';
import '../utils/formatters.dart';
import '../utils/account_confirmation.dart';

class TransactionsScreen extends StatefulWidget {
  final int fundId;
  final String currency;
  final VoidCallback onChanged;
  const TransactionsScreen({super.key, required this.fundId, required this.currency, required this.onChanged});
  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  int revision = 0;
  void _globalRefresh(){if(mounted)setState(()=>revision++);}
  @override void initState(){super.initState();GlobalAppControls.dataRevision.addListener(_globalRefresh);}
  @override void dispose(){GlobalAppControls.dataRevision.removeListener(_globalRefresh);super.dispose();}

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: add,
        icon: const Icon(Icons.add),
        label: const Text('ثبت تراکنش'),
      ),
      body: FutureBuilder<List<Map<String, Object?>>>(
        key: ValueKey('${widget.fundId}-$revision'),
        future: AppDatabase.instance.transactions(widget.fundId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          final rows = snapshot.data ?? [];
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            itemCount: rows.length + 1,
            itemBuilder: (context, index) {
              if(index==0)return Padding(padding:const EdgeInsets.only(bottom:10),child:FilledButton.icon(onPressed:add,icon:const Icon(Icons.add),label:const Text('ثبت تراکنش جدید'),style:FilledButton.styleFrom(minimumSize:const Size.fromHeight(48))));
              if(rows.isEmpty)return const Card(child:ListTile(leading:Icon(Icons.receipt_long_outlined),title:Text('گردش مالی خالی است.'),subtitle:Text('برای شروع، تراکنش جدید ثبت کنید.')));
              final row = rows[index-1];
              final type = row['type'] as String;
              final outgoing = {'saving_out', 'share_out', 'grant_out', 'misc_donation_out', 'loan_given', 'adjustment_out', 'bank_withdrawal'}.contains(type);
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: outgoing ? Colors.red.shade50 : Colors.teal.shade50,
                    child: Icon(outgoing ? Icons.south_west : Icons.north_east, color: outgoing ? Colors.red : Colors.teal),
                  ),
                  title: Text(labels[type] ?? (type=='shortage_repayment'?'جبران کسری قدیمی':type=='unclaimed_in'?'واریز پول بی‌صاحب':type=='bank_deposit'?'واریز واقعی بانکی':type=='bank_withdrawal'?'برداشت واقعی بانکی':type), style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${row['member_name'] ?? 'بدون عضو'} • ${row['account_name'] ?? 'حساب قدیمی'} • ${jalali(DateTime.parse(row['date'] as String))}'),
                  trailing: Row(mainAxisSize:MainAxisSize.min,children:[Text(money(row['amount'] as int, widget.currency), style: const TextStyle(fontWeight: FontWeight.bold)),if(!{'loan_given','loan_payment','unclaimed_in','shortage_repayment'}.contains(type))IconButton(tooltip:'ویرایش تراکنش',visualDensity:VisualDensity.compact,icon:const Icon(Icons.edit_outlined,size:20),onPressed:()=>editTransaction(row)),if(!{'loan_given','loan_payment','unclaimed_in','shortage_repayment'}.contains(type))IconButton(tooltip:'حذف تراکنش',visualDensity:VisualDensity.compact,icon:const Icon(Icons.delete_outline,color:Colors.redAccent,size:20),onPressed:()=>deleteTransaction(row['id'] as int))]),
                  onTap: {'loan_given','loan_payment','unclaimed_in','shortage_repayment'}.contains(type) ? null : () => editTransaction(row),
                  onLongPress: () => {'loan_given','loan_payment','unclaimed_in','shortage_repayment'}.contains(type) ? ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('این تراکنش از بخش مربوط به خودش مدیریت می‌شود.'))) : deleteTransaction(row['id'] as int),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> editTransaction(Map<String,Object?> row) async {
    var accountRows=await AppDatabase.instance.accounts(widget.fundId);
    if(accountRows.isEmpty){await AppDatabase.instance.defaultAccountId(widget.fundId);accountRows=await AppDatabase.instance.accounts(widget.fundId);}
    var selectedAccountId=(row['account_id'] as num?)?.toInt()??(accountRows.first['id'] as int);
    var skipBalanceUpdate=false;
    final amountController=TextEditingController(text:(row['amount'] as int).toString());
    final noteController=TextEditingController(text:row['note'] as String);
    final confirmed=await showDialog<bool>(context:context,builder:(dialogContext)=>StatefulBuilder(
      builder:(dialogContext,setStateDialog)=>AlertDialog(
        title:const Text('ویرایش تراکنش'),
        content:Column(mainAxisSize:MainAxisSize.min,children:[
          TextField(controller:amountController,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:const InputDecoration(labelText:'مبلغ')),
          if(!skipBalanceUpdate)DropdownButtonFormField<int>(value:selectedAccountId,decoration:const InputDecoration(labelText:'حساب صندوق'),items:accountRows.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'].toString()))).toList(),onChanged:(v)=>selectedAccountId=v??selectedAccountId),
          CheckboxListTile(value:skipBalanceUpdate,contentPadding:EdgeInsets.zero,title:const Text('اصلاح دفتر بدون تغییر موجودی حساب'),subtitle:const Text('موجودی حساب بانکی دست‌نخورده می‌ماند.'),onChanged:(v)=>setStateDialog(()=>skipBalanceUpdate=v??false)),
          TextField(controller:noteController,decoration:const InputDecoration(labelText:'توضیحات')),
        ]),
        actions:[TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:const Text('ذخیره'))],
      ),
    ));
    final amount=int.tryParse(amountController.text.replaceAll(',','').trim());
    if(confirmed==true&&amount!=null&&amount>0){
      if(!skipBalanceUpdate){
        final oldAmount=(row['amount'] as num).toInt();
        final sameAccount=selectedAccountId==((row['account_id'] as num?)?.toInt()??selectedAccountId);
        final delta=amount-oldAmount;
        final type=(row['type']??'').toString();
        final inflow={'share','saving_in','grant','loan_payment','bank_deposit','unclaimed_in','shortage_repayment','adjustment_in'}.contains(type);
        final affects={'share','saving_in','grant','loan_payment','bank_deposit','unclaimed_in','shortage_repayment','adjustment_in','share_out','saving_out','grant_out','loan_given','bank_withdrawal','adjustment_out'}.contains(type);
        final confirmText=!affects?'این اصلاح موجودی حساب را تغییر نمی‌دهد.':!sameAccount?'با تغییر حساب، اثر تراکنش از حساب قبلی برداشته و به حساب انتخاب‌شده اعمال می‌شود.':delta==0?'مبلغ تراکنش عوض نشده؛ موجودی حساب تغییر نخواهد کرد.':'فقط اختلاف مبلغ قبلی و جدید، یعنی '+money(delta.abs(),widget.currency)+'، در موجودی حساب اعمال می‌شود ('+(delta>0?(inflow?'افزایش':'کاهش'):(inflow?'کاهش':'افزایش'))+').';
        final approveBalance=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('تأیید اثر اصلاح بر حساب'),content:Text(confirmText),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('بازگشت')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('تأیید اصلاح'))]));
        if(approveBalance!=true){amountController.dispose();noteController.dispose();return;}
      }
      if(!skipBalanceUpdate&&row['type']=='bank_withdrawal'){
        final oldAccountId=(row['account_id'] as num?)?.toInt();
        final target=accountRows.firstWhere((a)=>(a['id'] as num).toInt()==selectedAccountId,orElse:()=>accountRows.first);
        final available=(target['balance'] as num).toInt()+((oldAccountId==selectedAccountId)?(row['amount'] as num).toInt():0);
        if(amount>available){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مبلغ برداشت جدید از موجودی قابل برداشت این حساب بیشتر است.')));amountController.dispose();noteController.dispose();return;}
      }
      await AppDatabase.instance.updateTransaction(row['id'] as int,{'amount':amount,'note':noteController.text.trim(),'account_id':selectedAccountId,'skip_account_balance_update':skipBalanceUpdate});
      if(mounted)setState(()=>revision++);widget.onChanged();
    }
    amountController.dispose();noteController.dispose();
  }

  Future<void> deleteTransaction(int id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف تراکنش'),
        content: const Text('این تراکنش حذف شود؟ عملیات در گزارش ممیزی ثبت می‌شود.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('حذف')),
        ],
      ),
    );
    if (confirmed == true) {
      await AppDatabase.instance.deleteTransaction(id);
      if (mounted) setState(() => revision++);
      widget.onChanged();
    }
  }

  Future<void> add() async {
    final members = await AppDatabase.instance.members(widget.fundId);
    var accountRows = await AppDatabase.instance.accounts(widget.fundId);
    if(accountRows.isEmpty){await AppDatabase.instance.defaultAccountId(widget.fundId);accountRows=await AppDatabase.instance.accounts(widget.fundId);}
    int? selectedAccountId = accountRows.first['id'] as int;
    final db=await AppDatabase.instance.database;
    final loanRows=await db.rawQuery('SELECT i.*,l.id loan_id,m.name member_name FROM installments i JOIN loans l ON l.id=i.loan_id JOIN members m ON m.id=l.member_id WHERE l.fund_id=? AND i.paid_amount<i.amount ORDER BY i.due_date',[widget.fundId]);
    final paymentOptions=loanRows.map((x)=>({...x,'remaining':(x['amount'] as int)-(x['paid_amount'] as int)})).toList();
    if (!mounted) return;
    final amountController = TextEditingController();
    final periodController = TextEditingController();
    final noteController = TextEditingController();
    const types = {
      'share': 'سهم ماهانه',
      'share_out': 'اصلاح کاهشی سهم',
      'saving_in': 'واریز پس‌انداز',
      'saving_out': 'برداشت پس‌انداز',
      'grant': 'بلاعوض',
      'grant_out': 'اصلاح کاهشی بلاعوض',
      'loan_payment': 'پرداخت قسط وام',
      'adjustment_in': 'اصلاحیه دفتری افزایشی',
      'adjustment_out': 'اصلاحیه دفتری کاهشی',
      'bank_deposit': 'واریز واقعی به حساب بانکی',
      'bank_withdrawal': 'برداشت واقعی از حساب بانکی',
    };
    var type = 'share';
    var method = 'نقدی';
    int? memberId;
    int? selectedInstallmentId;
    var affectAccountBalance=true;
    var date = DateTime.now();
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(18, 10, 18, MediaQuery.of(sheetContext).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('ثبت تراکنش', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                if(affectAccountBalance)DropdownButtonFormField<int>(initialValue:selectedAccountId,decoration:const InputDecoration(labelText:'حساب صندوق'),items:accountRows.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text('${a['name']} • ${money((a['balance'] as num).toInt(),widget.currency)}'))).toList(),onChanged:(v)=>setSheetState(()=>selectedAccountId=v)),
                DropdownButtonFormField<String>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'نوع تراکنش'),
                  items: types.entries.map((entry) => DropdownMenuItem(value: entry.key, child: Text(entry.value))).toList(),
                  onChanged: (value) => setSheetState(() {
                    type = value ?? type;
                    if({'bank_deposit','bank_withdrawal'}.contains(type))memberId=null;
                  }),
                ),
                if(type=='loan_payment')
                  DropdownButtonFormField<int?>(
                    initialValue:selectedInstallmentId,
                    decoration:const InputDecoration(labelText:'قسط / عضو'),
                    items:paymentOptions.map((x)=>DropdownMenuItem<int?>(value:x['id'] as int,child:Text('${x['member_name']} • وام ${x['loan_id']} • ${money(x['remaining'] as int,widget.currency)}'))).toList(),
                    onChanged:(value)=>setSheetState(()=>selectedInstallmentId=value),
                  ),
                if(type!='loan_payment' && !{'bank_deposit','bank_withdrawal'}.contains(type))
                DropdownButtonFormField<int?>(
                  initialValue: memberId,
                  decoration: const InputDecoration(labelText: 'عضو'),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('بدون عضو')),
                    ...members.map((m) => DropdownMenuItem<int?>(value: m['id'] as int, child: Text(m['name'] as String))),
                  ],
                  onChanged: (value) => setSheetState(() => memberId = value),
                ),
                TextField(controller: amountController, keyboardType: TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()], decoration: InputDecoration(labelText: 'مبلغ به ${widget.currency}')),
                TextField(controller: periodController, decoration: const InputDecoration(labelText: 'دوره مرتبط (مثلاً ۱۴۰۵/۰۹)')),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration: const InputDecoration(labelText: 'روش پرداخت'),
                  items: const [
                    DropdownMenuItem(value: 'نقدی', child: Text('نقدی')),
                    DropdownMenuItem(value: 'کارت‌به‌کارت', child: Text('کارت‌به‌کارت')),
                    DropdownMenuItem(value: 'انتقال بانکی', child: Text('انتقال بانکی')),
                  ],
                  onChanged: (value) => setSheetState(() => method = value ?? method),
                ),
                CheckboxListTile(value:affectAccountBalance,contentPadding:EdgeInsets.zero,title:const Text('تغییر موجودی حساب بانکی'),subtitle:const Text('خاموش باشد، فقط دفتر ثبت می‌شود و موجودی حساب تغییر نمی‌کند.'),onChanged:(v)=>setSheetState(()=>affectAccountBalance=v??false)),
                TextField(controller: noteController, decoration: const InputDecoration(labelText: 'توضیحات / شماره رسید')),
                OutlinedButton(
                  onPressed: () async {
                    final picked = await showDatePicker(context: sheetContext, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100));
                    if (picked != null) setSheetState(() => date = picked);
                  },
                  child: Text('تاریخ: ${jalali(date)}'),
                ),
                FilledButton(
                  onPressed: () {
                    final amount = int.tryParse(amountController.text.replaceAll(',', '').replaceAll('٬', '').replaceAll('۰','0').replaceAll('۱','1').replaceAll('۲','2').replaceAll('۳','3').replaceAll('۴','4').replaceAll('۵','5').replaceAll('۶','6').replaceAll('۷','7').replaceAll('۸','8').replaceAll('۹','9').trim());
                    final matches=paymentOptions.where((x)=>x['id']==selectedInstallmentId).toList();
                    final selected=matches.isEmpty?null:matches.first;
                    if (amount == null || amount <= 0 || (type=='loan_payment'&&(selected==null||amount>(selected['remaining'] as int))) || (type.startsWith('adjustment') && noteController.text.trim().isEmpty)) {
                      ScaffoldMessenger.of(sheetContext).showSnackBar(const SnackBar(content: Text('مبلغ معتبر وارد کنید؛ قسط وام را انتخاب کنید و مبلغ از مانده قسط بیشتر نباشد.')));
                      return;
                    }
                    Navigator.pop(sheetContext, true);
                  },
                  child: const Text('ثبت تراکنش'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final amount = int.tryParse(amountController.text.replaceAll(',', '').replaceAll('٬', '').replaceAll('۰','0').replaceAll('۱','1').replaceAll('۲','2').replaceAll('۳','3').replaceAll('۴','4').replaceAll('۵','5').replaceAll('۶','6').replaceAll('۷','7').replaceAll('۸','8').replaceAll('۹','9').trim());
    if (confirmed == true && amount != null && amount > 0) {
      final selectedAccount=accountRows.firstWhere((a)=>a['id']==selectedAccountId,orElse:()=>accountRows.first);
      final currentBalance=(selectedAccount['balance'] as num).toInt();
      final isBankMovement={'bank_deposit','bank_withdrawal'}.contains(type);
      final bankOutgoing=type=='bank_withdrawal';
      final ledgerOutgoing={'share_out','saving_out','grant_out','adjustment_out'}.contains(type);
      if(isBankMovement && bankOutgoing && amount>currentBalance){
        if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('موجودی حساب بانکی برای این برداشت کافی نیست.')));
        amountController.dispose();periodController.dispose();noteController.dispose();return;
      }
      var effectiveAmount=amount;
      if(!ledgerOutgoing && !isBankMovement && memberId!=null&&{'share','saving_in','grant'}.contains(type)){
        final d=await AppDatabase.instance.database;
        final memberRows=await d.query('members',columns:['entry_fee_collected'],where:'id=? AND fund_id=?',whereArgs:[memberId,widget.fundId],limit:1);
        final fundRows=await d.query('funds',columns:['membership_entry_fee_enabled','membership_entry_fee_amount'],where:'id=?',whereArgs:[widget.fundId],limit:1);
        final alreadyPaid=memberRows.isNotEmpty&&(memberRows.first['entry_fee_collected'] as num?)?.toInt()==1;
        final feeEnabled=fundRows.isNotEmpty&&(fundRows.first['membership_entry_fee_enabled'] as num?)?.toInt()==1;
        final fee=fundRows.isEmpty?0:(fundRows.first['membership_entry_fee_amount'] as num?)?.toInt()??0;
        if(!alreadyPaid&&feeEnabled&&fee>0)effectiveAmount=amount-(amount<fee?amount:fee);
      }
      const accountInTypes={'share','saving_in','grant','loan_payment','bank_deposit','unclaimed_in','shortage_repayment','adjustment_in'};const accountOutTypes={'share_out','saving_out','grant_out','loan_given','bank_withdrawal','adjustment_out'};final accountDelta=!affectAccountBalance?0:accountInTypes.contains(type)?effectiveAmount:accountOutTypes.contains(type)?-effectiveAmount:0;final affectsAccount=accountDelta!=0;
      final approve=affectsAccount?await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:selectedAccountId!,amount:accountDelta.abs(),incoming:accountDelta>0,currency:widget.currency,title:'تأیید تراکنش و تغییر موجودی حساب'):await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('تأیید ثبت دفتری'),content:Column(mainAxisSize:MainAxisSize.min,children:[Text('حساب انتخاب‌شده: '+selectedAccount['name'].toString()),Text('موجودی فعلی: '+money(currentBalance,widget.currency)),Text('مبلغ ثبت: '+money(amount,widget.currency)),const Divider(),const Text('این نوع ثبت در دفتر صندوق ثبت می‌شود و موجودی حساب بانکی را تغییر نمی‌دهد.')]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('بازگشت')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('تأیید و ثبت'))]));
      if(approve!=true){amountController.dispose();periodController.dispose();noteController.dispose();return;}
      if(type=='loan_payment'){
        if(selectedInstallmentId!=null){final selectedRows=paymentOptions.where((x)=>x['id']==selectedInstallmentId).toList();if(selectedRows.isNotEmpty)await AppDatabase.instance.payLoanRecord(source:'standard',id:selectedRows.first['loan_id'] as int,installmentId:selectedInstallmentId!,amount:amount,date:date,accountId:selectedAccountId,affectAccountBalance:affectAccountBalance);}
      }else{
        await AppDatabase.instance.addTransaction(
          fundId: widget.fundId,
          memberId: memberId,
          accountId: selectedAccountId,
          type: type,
          amount: amount,
          date: date,
          period: periodController.text,
          method: method,
          note: noteController.text,
          affectAccountBalance: affectAccountBalance,
        );
      }
      if (mounted) setState(() => revision++);
      widget.onChanged();
    }
    amountController.dispose();
    periodController.dispose();
    noteController.dispose();
  }
}
