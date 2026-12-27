import 'dart:convert';
import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../widgets/global_app_controls.dart';
import '../services/credit_service.dart';
import '../utils/formatters.dart';
import '../utils/account_confirmation.dart';
import 'member_detail_screen.dart';
import 'member_loans_screen.dart';
import '../widgets/payment_history_editor.dart';
import '../utils/jalali_date_picker.dart';

class LoansScreen extends StatefulWidget{final int fundId;final String currency;final VoidCallback onChanged;final bool onlyNonMember;const LoansScreen({super.key,required this.fundId,required this.currency,required this.onChanged,this.onlyNonMember=false});@override State<LoansScreen> createState()=>_LoansScreenState();}
class _LoansScreenState extends State<LoansScreen>{
 int revision=0;final search=TextEditingController();String query='';late Future<List<Map<String,Object?>>> loansFuture;void _globalRefresh(){if(!mounted)return;setState((){revision++;loansFuture=load();});}@override void initState(){super.initState();loansFuture=load();GlobalAppControls.dataRevision.addListener(_globalRefresh);}void _refresh(){if(!mounted)return;setState((){revision++;loansFuture=load();});}
  int? _parseMoney(String value){
    var raw=value.replaceAll(',','').replaceAll('٬','').replaceAll(' ','').replaceAll('٫','.');
    const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';
    for(var i=0;i<10;i++){raw=raw.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}
    return int.tryParse(raw);
  }
  String _normalizeSearch(String value){var v=value.toLowerCase().replaceAll(' ','').replaceAll('‌','');const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';for(var i=0;i<10;i++){v=v.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}return v;}
  bool _matchesLoan(Map<String,Object?> loan){final q=_normalizeSearch(query);if(q.isEmpty)return true;final values=['member_name','borrower_name','loan_label','source_sheet','issued_at','issued_at_raw','note','guarantor_name','record_kind','id','principal','remaining'].map((k)=>(loan[k]??'').toString());return values.any((v)=>_normalizeSearch(v).contains(q));}
  @override void didUpdateWidget(covariant LoansScreen oldWidget){super.didUpdateWidget(oldWidget);if(oldWidget.fundId!=widget.fundId){loansFuture=load();}}
  @override void dispose(){GlobalAppControls.dataRevision.removeListener(_globalRefresh);search.dispose();super.dispose();}
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:widget.onlyNonMember?AppBar(title:const Text('وام‌های غیرعضو صندوق اصلی')):null,
    floatingActionButton:FloatingActionButton.extended(onPressed:widget.onlyNonMember?()=>managedDialog('miscellaneous'):addLoan,icon:const Icon(Icons.add),label:Text(widget.onlyNonMember?'ثبت وام غیرعضو':'وام جدید عضو')),
    floatingActionButtonLocation:FloatingActionButtonLocation.endFloat,
    body:FutureBuilder<List<Map<String,Object?>>>(
      future:loansFuture,
      builder:(context,s){
        if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
        if(s.hasError)return Center(child:Text('خطا: ${s.error}'));
        final all=s.data??[];
        final current=all.where((x)=>x['is_legacy']!=true).toList();
        final legacy=all.where((x)=>x['is_legacy']==true).toList();
        // وضعیت فعال/تسویه‌شده بر اساس وضعیت صریح رکورد است، نه صرفاً مانده صفر.
        // بنابراین وام صفرمانده هم تا زمان تأیید مدیر در فهرست فعال باقی می‌ماند.
        final active=<Map<String,Object?>>[...current.where((x)=>x['status']!='closed'),...legacy.where((x)=>x['member_id']!=null&&x['record_kind']!='legacy_settled')];
        final settledMemberLoans=<Map<String,Object?>>[...current.where((x)=>x['status']=='closed'),...legacy.where((x)=>x['member_id']!=null&&x['record_kind']=='legacy_settled')];
        active.sort((a,b){final x=_date(a['next_due']?.toString())??_date(a['issued_at']?.toString())??_date(a['issued_at_raw']?.toString());final y=_date(b['next_due']?.toString())??_date(b['issued_at']?.toString())??_date(b['issued_at_raw']?.toString());if(x==null)return y==null?0:1;if(y==null)return -1;return x.compareTo(y);});
        final late=<Map<String,Object?>>[];
        for(final loan in current){
          final installments=loan['installments'] as List<Map<String,Object?>>? ?? const [];
          for(final installment in installments){
            final due=DateTime.tryParse(installment['due_date'] as String? ?? '');
            final amount=(installment['amount'] as num?)?.toInt()??0;
            final paid=(installment['paid_amount'] as num?)?.toInt()??0;
            final unpaid=amount-paid;
            if(due==null||!due.isBefore(DateTime.now())||unpaid<=0)continue;
            late.add({
              'due_date':due.toIso8601String(),
              'member_name':loan['member_name'],
              'loan_id':loan['id'],
              'loan_key':'app:${loan['id']}',
              'loan_label':'وام شماره ${loan['id']}',
              'unpaid':unpaid,
            });
          }
        }
        for(final loan in legacy){
          for(final item in (loan['legacy_overdue'] as List<Map<String,Object?>>? ?? const [])){
            late.add({...item,'member_name':loan['member_name']??loan['borrower_name']??'وام‌گیرنده غیرعضو','loan_id':item['loan_id']??loan['id'],'loan_key':'legacy:${loan['id']}','loan_label':item['loan_label']??loan['loan_label']??'وام متفرقه'});
          }
        }
        late.sort((a,b)=>DateTime.parse(a['due_date'] as String).compareTo(DateTime.parse(b['due_date'] as String)));
        final lateByLoan=<String,List<Map<String,Object?>>>{};
        final lateLoanTitles=<String,String>{};
        for(final item in late){final key=(item['loan_key']??item['loan_id']??'${item['member_name']}|${item['loan_label']}').toString();final name=(item['member_name']??'وام‌گیرنده نامشخص').toString();final label=(item['loan_label']??'وام شماره ${item['loan_id']}').toString();lateLoanTitles[key]='$name • $label';lateByLoan.putIfAbsent(key,()=>[]).add(item);}
        final lateTotal=late.fold<int>(0,(n,x)=>n+(x['unpaid'] as int));
        final activeMemberCount=active.where((x)=>x['member_id']!=null).map((x)=>x['member_id']).toSet().length;
        final auxiliaryIsHusseinzadeh=(Map<String,Object?> x)=>((x['auxiliary_fund_name'] as String?)??'').contains('حسین');
        final misc=legacy.where((x)=>x['member_id']==null&&!auxiliaryIsHusseinzadeh(x)&&x['record_kind']!='auxiliary_settled'&&(((x['auxiliary_fund_id'] as num?)!=null)||((x['record_kind']!='husseinzadeh')&&(((x['record_kind']=='legacy')&&((x['source_sheet'] as String?)??'').startsWith('شماره'))||x['record_kind']=='miscellaneous')))).toList();
        final personal=legacy.where((x)=>x['member_id']==null&&(x['record_kind']=='husseinzadeh'||((x['auxiliary_fund_id'] as num?)!=null&&auxiliaryIsHusseinzadeh(x)))&&x['record_kind']!='auxiliary_settled').toList();
        final settledPersonalLoans=legacy.where((x)=>x['member_id']==null&&((x['record_kind']=='legacy_settled'&&(x['auxiliary_fund_id'] as num?)==null&&((x['source_sheet'] as String?)??'').contains('حسین'))||(x['record_kind']=='auxiliary_settled'&&auxiliaryIsHusseinzadeh(x)))).toList();
        final settledMiscLoans=legacy.where((x)=>x['member_id']==null&&((x['record_kind']=='legacy_settled'&&(x['auxiliary_fund_id'] as num?)==null&&!((x['source_sheet'] as String?)??'').contains('حسین'))||(x['record_kind']=='auxiliary_settled'&&!auxiliaryIsHusseinzadeh(x)))).toList();
        final searchMatches=all.where(_matchesLoan).toList();
        
        final groupedLoans=<String,List<Map<String,Object?>>>{};
        final groupLabels=<String,String>{};
        final memberNames=<String,String>{};
        for(final loan in active.where((x)=>x['member_id']!=null)){
          final groupKey=(loan['group_id']??-1).toString();
          final memberKey='${groupKey}|${loan['member_id']}';
          groupLabels[groupKey]=(loan['group_name'] as String?)??'بدون گروه';
          memberNames[memberKey]=(loan['member_name']??loan['borrower_name']??'عضو').toString();
          groupedLoans.putIfAbsent(memberKey,()=>[]).add(loan);
        }
        final groupedKeys=groupedLoans.keys.toList()..sort((a,b){final ga=a.split('|').first,gb=b.split('|').first;final c=(groupLabels[ga]??'').compareTo(groupLabels[gb]??'');return c!=0?c:(memberNames[a]??'').compareTo(memberNames[b]??'');});
        final groupedGroupIds=groupedKeys.map((key)=>key.split('|').first).toSet().toList()
          ..sort((a,b)=>(groupLabels[a]??'').compareTo(groupLabels[b]??''));
        int sum(List<Map<String,Object?>> a)=>a.fold<int>(0,(n,x)=>n+((x['remaining'] as num?)?.toInt()??0));
        int principalSum(List<Map<String,Object?>> a)=>a.fold<int>(0,(n,x)=>n+((x['principal'] as num?)?.toInt()??0));
        if(widget.onlyNonMember){
          final visibleMisc=misc.where(_matchesLoan).toList();
          final visibleSettled=settledMiscLoans.where(_matchesLoan).toList();
          return ListView(padding:const EdgeInsets.fromLTRB(12,12,12,90),children:[
            if(!widget.onlyNonMember)Padding(padding:const EdgeInsets.only(bottom:10),child:FilledButton.icon(onPressed:()=>openLoanPaymentEntry(active),icon:const Icon(Icons.payments_outlined),label:const Text('ثبت بازپرداخت / تراکنش وام'),style:FilledButton.styleFrom(minimumSize:const Size.fromHeight(46)))),
            TextField(controller:search,decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:'جستجوی نام، تاریخ، مبلغ یا مانده وام‌گیرنده',suffixIcon:query.isEmpty?null:IconButton(icon:const Icon(Icons.close),onPressed:(){search.clear();setState(()=>query='');}),border:const OutlineInputBorder()),onChanged:(v)=>setState(()=>query=v.trim())),
            const SizedBox(height:12),
            Text('وام‌های پرداخت‌شده از صندوق اصلی به افراد غیرعضو',style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.bold)),
            Text('تعداد: ${faDigits(misc.length.toString())} • جمع مانده: ${money(sum(misc),widget.currency)}',style:const TextStyle(color:Colors.grey)),
            if(visibleMisc.isEmpty)const ListTile(title:Text('وام غیرعضوی ثبت نشده است.')),
            ...visibleMisc.map((loan)=>managedCard(loan,false)),
            const Divider(height:28),
            ExpansionTile(
              title:Text('وام‌های تسویه‌شده قبلی صندوق (${faDigits(visibleSettled.length.toString())})'),
              subtitle:Text('جمع اصل: ${money(principalSum(visibleSettled),widget.currency)}'),
              children:visibleSettled.isEmpty?[const ListTile(title:Text('وام تسویه‌شده‌ای ثبت نشده است.'))]:visibleSettled.map((loan)=>managedCard(loan,false)).toList(),
            ),
          ]);
        }
        return ListView(padding:const EdgeInsets.fromLTRB(12,12,12,90),children:[
          Padding(padding:const EdgeInsets.only(bottom:10),child:FilledButton.icon(onPressed:()=>openLoanPaymentEntry(active),icon:const Icon(Icons.payments_outlined),label:const Text('ثبت بازپرداخت / تراکنش وام'),style:FilledButton.styleFrom(minimumSize:const Size.fromHeight(46)))),
          TextField(controller:search,decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:'جستجوی وام‌گیرنده، تاریخ، مبلغ، مانده یا عضو',suffixIcon:query.isEmpty?null:IconButton(icon:const Icon(Icons.close),onPressed:(){search.clear();setState(()=>query='');}),border:const OutlineInputBorder()),onChanged:(v)=>setState(()=>query=v.trim())),

          if(query.isNotEmpty)FutureBuilder<List<Map<String,Object?>>>(
            future:AppDatabase.instance.members(widget.fundId,includeInactive:true),
            builder:(context,ms){
              if(ms.connectionState==ConnectionState.waiting)return const Padding(padding:EdgeInsets.all(12),child:LinearProgressIndicator());
              final found=(ms.data??[]).where((m)=>(m['name'] as String).contains(query)||(m['phone'] as String).contains(query)).toList();
              return Card(child:ExpansionTile(initiallyExpanded:true,title:Text('نتایج جستجو: ${found.length} عضو'),children:found.isEmpty?[const ListTile(title:Text('عضوی پیدا نشد.'))]:found.map((m)=>ListTile(leading:const Icon(Icons.person_search),title:Text(m['name'] as String),subtitle:Text(m['active']==1?'فعال':'غیرفعال'),trailing:const Icon(Icons.chevron_left),onTap:()async{await Navigator.push(context,MaterialPageRoute(builder:(_)=>MemberDetailScreen(fundId:widget.fundId,memberId:m['id'] as int,currency:widget.currency)));if(mounted){_refresh();widget.onChanged();}})).toList()));
            },
          ),
          if(query.isNotEmpty)Card(child:ExpansionTile(
            initiallyExpanded:true,
            leading:const Icon(Icons.search),
            title:Text('نتایج جستجو در وام‌ها: ${faDigits(searchMatches.length.toString())}'),
            children:searchMatches.isEmpty?[const ListTile(title:Text('وامی با این مشخصات پیدا نشد.'))]:searchMatches.map((x){
              if(x['is_legacy']!=true)return currentLoanCard(x);
              if(x['member_id']!=null)return activeLegacyCard(x);
              return managedCard(x,x['record_kind']=='husseinzadeh');
            }).toList(),
          )),
          if(query.isEmpty)...[
          Card(child:ExpansionTile(leading:Icon(Icons.warning_amber_rounded,color:late.isEmpty?Colors.green:Colors.deepOrange),title:Text('وام‌های دارای تأخیر: ${faDigits(lateByLoan.length.toString())}'),subtitle:Text('مجموع معوق: ${money(lateTotal,widget.currency)}'),children:lateByLoan.isEmpty?[const ListTile(title:Text('قسط معوقی وجود ندارد.'))]:lateByLoan.entries.map((entry)=>ExpansionTile(title:Text(lateLoanTitles[entry.key]??entry.key,style:const TextStyle(fontWeight:FontWeight.bold)),subtitle:Text('${faDigits(entry.value.length.toString())} قسط معوق'),trailing:Text(money(entry.value.fold<int>(0,(n,x)=>n+(x['unpaid'] as int)),widget.currency)),children:entry.value.map((x)=>ListTile(dense:true,title:Text(x['loan_label']?.toString()??'وام شماره ${x['loan_id']}'),subtitle:Text('سررسید ${jalali(DateTime.parse(x['due_date'] as String))}'),trailing:Text(money(x['unpaid'] as int,widget.currency)))).toList())).toList())),
          Card(child:ListTile(leading:const Icon(Icons.account_balance_wallet_outlined),title:Text('تعداد وام‌های فعال: ${faDigits(active.length.toString())}'),subtitle:Text('متعلق به ${faDigits(activeMemberCount.toString())} عضو • مانده کل: ${money(sum(active),widget.currency)}'))),
          Card(child:ListTile(leading:const Icon(Icons.insights),title:const Text('ارزیابی امتیاز و برآورد وام عضو'),subtitle:const Text('۸۵٪ سرمایه مؤثر و مدت نگهداری، ۱۵٪ خوش‌حسابی'),trailing:const Icon(Icons.chevron_left),onTap:assessMember)),
          const Padding(padding:EdgeInsets.fromLTRB(8,16,8,6),child:Text('وام‌های فعال اعضا • به ترتیب نزدیک‌ترین سررسید',style:TextStyle(fontSize:17,fontWeight:FontWeight.bold))),
          if(active.isEmpty)const ListTile(title:Text('وام فعال اعضا وجود ندارد.')),
          ...groupedGroupIds.map((groupId){
            final membersInGroup=groupedKeys.where((key)=>key.split('|').first==groupId).toList();
            final groupLoans=membersInGroup.expand((key)=>groupedLoans[key]!).toList();
            return Card(child:ExpansionTile(
              initiallyExpanded:false,
              leading:const Icon(Icons.groups_2_outlined),
              title:Text(groupLabels[groupId]??'بدون گروه',style:const TextStyle(fontWeight:FontWeight.bold)),
              subtitle:Text('${faDigits(membersInGroup.length.toString())} عضو • ${faDigits(groupLoans.length.toString())} وام فعال'),
              children:membersInGroup.map((memberKey){
                final memberLoans=groupedLoans[memberKey]!;
                return ExpansionTile(
                  initiallyExpanded:false,
                  title:Text(memberNames[memberKey]??'عضو'),
                  subtitle:Text('${faDigits(memberLoans.length.toString())} وام • مانده: ${money(sum(memberLoans),widget.currency)}'),
                  children:memberLoans.map((loan)=>loan['is_legacy']==true?activeLegacyCard(loan):currentLoanCard(loan,showMember:false)).toList(),
                );
              }).toList(),
            ));
          }),
          Card(child:ExpansionTile(leading:const Icon(Icons.verified_outlined,color:Colors.green),title:Text('وام‌های تسویه‌شده اعضا: ${faDigits(settledMemberLoans.length.toString())}'),subtitle:Text('جمع اصل وام‌های تسویه‌شده: ${money(principalSum(settledMemberLoans),widget.currency)}'),children:settledMemberLoans.isEmpty?[const ListTile(title:Text('وام تسویه‌شده‌ای ثبت نشده است.'))]:settledMemberLoans.map((loan)=>ListTile(leading:const Icon(Icons.check_circle,color:Colors.green),title:Text('${loan['member_name']??'عضو'} • ${loan['loan_label']??'وام شماره ${loan['id']}'}'),subtitle:Text('اصل وام: ${money((loan['principal'] as num?)?.toInt()??0,widget.currency)} • تسویه‌شده'),trailing:const Icon(Icons.chevron_left),onTap:()=>loan['is_legacy']==true?openMemberLoans(loan):openMemberLoans(loan))).toList())),
          const Divider(height:28),
          Card(child:ExpansionTile(
            initiallyExpanded:false,
            leading:const Icon(Icons.more_horiz),
            title:Row(children:[const Expanded(child:Text('وام‌های متفرقه صندوق',style:TextStyle(fontWeight:FontWeight.bold))),TextButton.icon(onPressed:()=>managedDialog('miscellaneous'),icon:const Icon(Icons.add),label:const Text('افزودن'))]),
            subtitle:Text('وام‌های پرداخت‌شده از صندوق اصلی به افراد غیرعضو • ${faDigits(misc.length.toString())} مورد • مانده: ${money(sum(misc),widget.currency)}'),
            children:[
              if(misc.isEmpty)const ListTile(title:Text('وام فعالی ثبت نشده است.')) else ...misc.map((x)=>managedCard(x,false)),
              ExpansionTile(
                title:Text('وام‌های تسویه‌شده غیراعضا (${faDigits(settledMiscLoans.length.toString())})'),
                subtitle:Text('جمع اصل: ${money(principalSum(settledMiscLoans),widget.currency)}'),
                children:settledMiscLoans.isEmpty?[const ListTile(title:Text('وام تسویه‌شده‌ای ثبت نشده است.'))]:settledMiscLoans.map((x)=>managedCard(x,false)).toList(),
              ),
            ],
          )),
          const Divider(height:28),
          Card(child:ExpansionTile(
            initiallyExpanded:false,
            leading:const Icon(Icons.account_balance_wallet_outlined),
            title:Row(children:[const Expanded(child:Text('وام‌های صندوق شخصی آقای حسین‌زاده',style:TextStyle(fontWeight:FontWeight.bold))),TextButton.icon(onPressed:()=>managedDialog('husseinzadeh'),icon:const Icon(Icons.add),label:const Text('افزودن'))]),
            subtitle:Text('${faDigits(personal.length.toString())} وام • جمع مانده: ${money(sum(personal),widget.currency)}'),
            children:[
              if(personal.isEmpty)const ListTile(title:Text('وام فعالی ثبت نشده است.')) else ...personal.map((x)=>managedCard(x,true)),
              ExpansionTile(
                title:Text('وام‌های تسویه‌شده صندوق حسین‌زاده (${faDigits(settledPersonalLoans.length.toString())})'),
                subtitle:Text('جمع اصل: ${money(principalSum(settledPersonalLoans),widget.currency)}'),
                children:settledPersonalLoans.isEmpty?[const ListTile(title:Text('وام تسویه‌شده‌ای ثبت نشده است.'))]:settledPersonalLoans.map((x)=>managedCard(x,true)).toList(),
              ),
            ],
          )),

          ],
        ]);
      },
    ),
  );
  DateTime? _date(String? s)=>parseLegacyDate(s);
  DateTime? _dateValue(dynamic value){
    if(value is Map && value['date']!=null)return parseLegacyDate(value['date'].toString());
    return parseLegacyDate(value?.toString());
  }
  Map<String,Object?> _decorateLegacy(Map<String,Object?> loan){
    final issue=_dateValue(loan['issued_at_raw']);
    final principal=(loan['principal'] as num?)?.toInt()??0;
    final remaining=(loan['remaining'] as num?)?.toInt()??0;
    final lateRows=<Map<String,Object?>>[];
    DateTime? next;
    if(remaining<=0)return {...loan,'legacy_overdue':lateRows,'next_due':null,'is_legacy':true};
    final loanLabel=(loan['loan_label']??'').toString();
    final isMemberMainLoan=loan['member_id']!=null&&
        (loanLabel.startsWith('وام اصلی')||loanLabel.startsWith('اصلی'));
    if(isMemberMainLoan&&issue!=null&&principal>0){
      final overdueDates=legacyOverdueDueDates(
        issueDate:issue,principal:principal,remaining:remaining,asOf:DateTime.now(),
      );
      final installmentAmount=(principal/25).round();
      for(var i=0;i<overdueDates.length;i++){
        lateRows.add({
          'due_date':overdueDates[i].toIso8601String(),
          'unpaid':installmentAmount,
          'loan_id':loan['id'],
          'loan_label':loanLabel,
          'installment_number':(overdueDates[i].year-issue.year)*12+overdueDates[i].month-issue.month,
        });
      }
      final paidCount=((principal-remaining)~/installmentAmount).clamp(0,25);
      for(var i=paidCount+1;i<=25;i++){
        final month=DateTime(issue.year,issue.month+i,1);
        final last=DateTime(month.year,month.month+1,0).day;
        final due=DateTime(month.year,month.month,issue.day>last?last:issue.day);
        if(due.isAfter(DateTime.now())){next=due;break;}
      }
      return {...loan,'legacy_overdue':lateRows,'next_due':next?.toIso8601String(),'is_legacy':true};
    }
    var parsedScheduleDates=0;
    final rawSchedule=(loan['schedule_json'] as String?)??'[]';
    try{
      final decoded=jsonDecode(rawSchedule);
      if(decoded is List){
        for(var i=0;i<decoded.length;i++){
          final raw=decoded[i];
          if(raw is! Map)continue;
          final due=_dateValue(raw['due']);
          if(due==null)continue;
          parsedScheduleDates++;
          final paid=_dateValue(raw['paid']);
          final rawAmount=raw['amount'];
          final factor=raw['unit']=='toman'?1:1000;
          final amount=(rawAmount is num?rawAmount.toInt():_parseMoney(rawAmount?.toString()??'')??0)*factor;
          final paidAmount=(raw['paid_amount'] as num?)?.toInt()??(paid==null?0:amount);
          if(paidAmount<amount&&due.isBefore(DateTime.now())){
            lateRows.add({
              'due_date':due.toIso8601String(),'unpaid':amount,'loan_id':loan['id'],
              'loan_label':loan['loan_label']??'وام قبلی','installment_number':i+1,
            });
          }else if(paidAmount<amount&&!due.isBefore(DateTime.now())&&(next==null||due.isBefore(next))){
            next=due;
          }
        }
      }
    }catch(_){}
    if(parsedScheduleDates==0&&issue!=null&&principal>0&&remaining>0){
      if(loan['member_id']!=null){
        final month=DateTime(issue.year,issue.month+1,1);final last=DateTime(month.year,month.month+1,0).day;
        final due=DateTime(month.year,month.month,issue.day>last?last:issue.day);
        if(due.isBefore(DateTime.now()))lateRows.add({'due_date':due.toIso8601String(),'unpaid':remaining,'loan_id':loan['id'],'loan_label':loan['loan_label']??'وام قبلی','installment_number':1});
        else next=due;
      }else{
        final overdueDates=legacyOverdueDueDates(issueDate:issue,principal:principal,remaining:remaining,asOf:DateTime.now());
        final installment=(principal/25).round();
        lateRows.addAll(overdueDates.asMap().entries.map((entry)=><String,Object?>{'due_date':entry.value.toIso8601String(),'unpaid':installment,'loan_id':loan['id'],'loan_label':loan['loan_label']??'وام قبلی','installment_number':entry.key+1}));
        final base=(principal/25).round().clamp(1,1<<30);final paidCount=((principal-remaining)~/base).clamp(0,25);
        for(var i=paidCount+1;i<=25;i++){final month=DateTime(issue.year,issue.month+i,1);final last=DateTime(month.year,month.month+1,0).day;final due=DateTime(month.year,month.month,issue.day>last?last:issue.day);if(due.isAfter(DateTime.now())){next=due;break;}}
      }
    }
    return {...loan,'legacy_overdue':lateRows,'next_due':next?.toIso8601String(),'is_legacy':true};
  }

  Future<List<Map<String,Object?>>> load()async{
    final db=await AppDatabase.instance.database;
    final memberRows=await AppDatabase.instance.members(widget.fundId,includeInactive:true);
    final memberById=<int,Map<String,Object?>>{for(final m in memberRows)(m['id'] as num).toInt():m};
    final groups=await AppDatabase.instance.groups(widget.fundId);
    final groupNames=<int,String>{for(final g in groups)(g['id'] as num).toInt():g['name'] as String};
    final currentRows=await db.rawQuery('SELECT l.*,m.name member_name,m.group_id,g.name group_name,g.color group_color FROM loans l JOIN members m ON m.id=l.member_id LEFT JOIN member_groups g ON g.id=m.group_id WHERE l.fund_id=? ORDER BY l.issued_at DESC,l.id DESC',[widget.fundId]);
    final out=<Map<String,Object?>>[];
    for(final loan in currentRows){
      final installments=await db.query('installments',where:'loan_id=?',whereArgs:[loan['id']],orderBy:'due_date,id');
      final remaining=installments.fold<int>(0,(sum,row)=>sum+((row['amount'] as num).toInt()-(row['paid_amount'] as num).toInt()).clamp(0,1<<60).toInt());
      final unpaid=installments.where((row)=>(row['paid_amount'] as num)<(row['amount'] as num)).toList();
      out.add({...loan,'installments':installments,'remaining':remaining,'next_due':unpaid.isEmpty?null:unpaid.first['due_date'],'is_legacy':false});
    }

    final oldRows=await db.rawQuery("SELECT l.*,af.name auxiliary_fund_name,m.name member_name,m.group_id,g.name group_name,g.color group_color FROM legacy_loan_records l LEFT JOIN members m ON m.id=l.member_id LEFT JOIN member_groups g ON g.id=m.group_id LEFT JOIN auxiliary_funds af ON af.id=l.auxiliary_fund_id WHERE l.fund_id=? AND l.record_kind IN (?,?,?,?,?) ORDER BY l.id DESC",[widget.fundId,'legacy','husseinzadeh','miscellaneous','legacy_settled','auxiliary_settled']);
    final rawMemberRows=oldRows.where((row)=>row['member_id']!=null&&row['record_kind']=='legacy').toList();
    final settledMemberRows=oldRows.where((row)=>row['member_id']!=null&&row['record_kind']=='legacy_settled').toList();
    final memberRowsWithLoans=<int>{for(final row in rawMemberRows)(row['member_id'] as num).toInt()};
    for(final raw in oldRows.where((row)=>row['member_id']==null)){final prepared=await _ensureLegacySchedule(db,raw);out.add(_decorateLegacy(prepared));}
    for(final raw in rawMemberRows){
      final prepared=await _ensureLegacySchedule(db,raw);
      final memberId=(raw['member_id'] as num).toInt();final member=memberById[memberId];
      out.add({..._decorateLegacy(prepared),'member_name':member?['name']??raw['member_name']??raw['borrower_name'],'group_id':member?['group_id'],'group_name':member==null?'بدون گروه':groupNames[(member['group_id'] as num?)?.toInt()]??'بدون گروه','group_color':member?['group_color']});
    }
    for(final raw in settledMemberRows){
      final memberId=(raw['member_id'] as num).toInt();final member=memberById[memberId];
      out.add({..._decorateLegacy(raw),'member_name':member?['name']??raw['member_name']??raw['borrower_name'],'group_id':member?['group_id'],'group_name':member==null?'بدون گروه':groupNames[(member['group_id'] as num?)?.toInt()]??'بدون گروه','group_color':member?['group_color']});
    }
    final canonical=await AppDatabase.instance.memberOutstandingLegacyLoans(widget.fundId);
    for(final summary in canonical.where((row)=>row['is_summary']==true)){
      final id=(summary['member_id'] as num?)?.toInt();if(id==null||memberRowsWithLoans.contains(id))continue;
      final member=memberById[id];out.add({...summary,'loan_label':'وام قبلی','member_name':member?['name']??summary['member_name'],'group_id':member?['group_id'],'group_name':member==null?'بدون گروه':groupNames[(member['group_id'] as num?)?.toInt()]??'بدون گروه','is_legacy':true,'installments':<Map<String,Object?>>[],'legacy_overdue':<Map<String,Object?>>[]});
    }
    return out;
  }
  Future<void> openLoanPaymentEntry(List<Map<String,Object?>> activeLoans)async{
    final memberLoans=activeLoans.where((loan)=>loan['member_id']!=null).toList();
    if(memberLoans.isEmpty){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('وام فعالِ عضو برای ثبت بازپرداخت پیدا نشد. برای وام‌های غیرعضو، ردیف وام را باز کنید و بخش «سوابق و ثبت بازپرداخت» را انتخاب کنید.')));
      return;
    }
    var selected=memberLoans.first;
    final chosen=await showDialog<Map<String,Object?>>(context:context,builder:(c)=>StatefulBuilder(builder:(c,setS)=>AlertDialog(
      title:const Text('انتخاب وام برای ثبت بازپرداخت'),
      content:DropdownButtonFormField<Map<String,Object?>>(
        value:selected,
        isExpanded:true,
        decoration:const InputDecoration(labelText:'عضو و وام'),
        items:memberLoans.map((loan)=>DropdownMenuItem(value:loan,child:Text('${loan['member_name']??'عضو'} • ${loan['loan_label']??'وام شماره ${loan['id']}'}',overflow:TextOverflow.ellipsis))).toList(),
        onChanged:(v)=>setS(()=>selected=v??selected),
      ),
      actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,selected),child:const Text('ادامه برای ثبت پرداخت'))],
    )));
    if(chosen!=null)await openMemberLoans(chosen);
  }
  Future<void> openMemberLoans(Map<String,Object?> loan)async{
    final memberId=(loan['member_id'] as num?)?.toInt();
    if(memberId==null)return;
    final db=await AppDatabase.instance.database;
    final memberRows=await AppDatabase.instance.members(widget.fundId,includeInactive:true);
    final matches=memberRows.where((m)=>(m['id'] as num).toInt()==memberId).toList();
    final member=matches.isEmpty?null:matches.first;
    final name=(member?['name']??loan['member_name']??'عضو').toString();
    final currentRows=await db.query('loans',where:'fund_id=? AND member_id=?',whereArgs:[widget.fundId,memberId],orderBy:'issued_at DESC,id DESC');
    final all=<Map<String,Object?>>[];
    for(final current in currentRows){
      final installments=await db.query('installments',where:'loan_id=?',whereArgs:[current['id']],orderBy:'due_date,id');
      final remaining=installments.fold<int>(0,(sum,row)=>sum+((row['amount'] as num).toInt()-(row['paid_amount'] as num).toInt()).clamp(0,1<<60).toInt());
      all.add({...current,'installments':installments,'remaining':remaining,'history_type':'app'});
    }
    final legacyRows=await db.query('legacy_loan_records',where:"fund_id=? AND member_id=? AND record_kind IN ('legacy','legacy_settled')",whereArgs:[widget.fundId,memberId],orderBy:'source_sheet,source_row');
    all.addAll(legacyRows.map((row)=>{..._decorateLegacy(row),'history_type':'legacy'}));
    if(!mounted)return;
    await Navigator.push(context,MaterialPageRoute(builder:(_)=>MemberLoansScreen(
      fundId:widget.fundId,memberId:memberId,memberName:name,currency:widget.currency,loans:all,
    )));
    if(mounted){_refresh();widget.onChanged();}
  }

  Widget currentLoanCard(Map<String,Object?> l,{bool showMember=true}){
    final installments=l['installments'] as List<Map<String,Object?>>;
    final principal=(l['principal'] as num?)?.toInt()??0;
    final remaining=(l['remaining'] as num?)?.toInt()??0;
    final overdue=installments.where((i){
      final due=DateTime.tryParse(i['due_date'] as String? ?? '');
      return due!=null&&due.isBefore(DateTime.now())&&(i['paid_amount'] as num)<(i['amount'] as num);
    }).length;
    final next=_date(l['next_due']?.toString());
    return Card(child:ListTile(
      leading:const Icon(Icons.account_balance_wallet,color:Colors.green),
      title:Text(showMember?' ${l['member_name']} • وام شماره ${l['id']}':'وام شماره ${l['id']}',style:const TextStyle(fontWeight:FontWeight.bold)),
      subtitle:Text('اصل: ${money(principal,widget.currency)} • مانده: ${money(remaining,widget.currency)}\\nمعوق: ${faDigits(overdue.toString())} قسط • سررسید بعدی: ${next==null?'—':jalali(next)}'),
      trailing:remaining==0?PopupMenuButton<String>(onSelected:(v){if(v=='settle')settleCurrentLoan(l);},itemBuilder:(_)=>const [PopupMenuItem(value:'settle',child:Text('انتقال به وام‌های تسویه‌شده'))]):null,
      onTap:()=>openMemberLoans(l),
    ));
  }
  Future<Map<String,Object?>> _ensureLegacySchedule(dynamic db,Map<String,Object?> source)async{
    final row=Map<String,Object?>.from(source);
    final raw=(row['schedule_json'] as String?)??'[]';
    final label=(row['loan_label']??'').toString();
    final ordinal=mainLoanOrdinal(label);
    final needsSyntheticMain= row['member_id']!=null&&(ordinal==2||ordinal==3);
    if(raw.trim().isNotEmpty&&raw.trim()!='[]'&&!needsSyntheticMain)return row;
    if(needsSyntheticMain){
      var decoded=<dynamic>[];
      try{final value=jsonDecode(raw);if(value is List)decoded=value;}catch(_){}
      if(decoded.length==25&&decoded.every((item)=>item is Map&&item['synthetic_25']==true))return row;
    }
    final principal=(row['principal'] as num?)?.toInt()??0;
    final remaining=(row['remaining'] as num?)?.toInt()??principal;
    final issue=_dateValue(row['issued_at_raw']);
    if(principal<=0||issue==null)return row;
    if(needsSyntheticMain){
      final schedule=buildLegacy25InstallmentSchedule(issueDate:issue,principal:principal,remaining:remaining);
      final encoded=jsonEncode(schedule);
      await db.update('legacy_loan_records',{'schedule_json':encoded},where:'id=?',whereArgs:[row['id']]);
      row['schedule_json']=encoded;
      return row;
    }
    final count=row['member_id']!=null?1:(row['auxiliary_fund_id']!=null?10:(row['record_kind']=='miscellaneous'?15:(row['record_kind']=='husseinzadeh'?1:25)));
    final base=principal~/count,rem=principal%count;
    var priorPaid=(principal-remaining).clamp(0,principal);
    final schedule=<Map<String,Object?>>[];
    for(var i=0;i<count;i++){
      final month=DateTime(issue.year,issue.month+i+1,1);
      final last=DateTime(month.year,month.month+1,0).day;
      final due=DateTime(month.year,month.month,issue.day>last?last:issue.day);
      final amount=base+(i==count-1?rem:0);
      final paid=priorPaid>=amount?amount:priorPaid;
      priorPaid-=paid;
      schedule.add({'label':'قسط ${i+1}','amount':amount,'due':due.toIso8601String(),'paid':'','paid_amount':paid,'unit':'toman'});
    }
    final encoded=jsonEncode(schedule);
    await db.update('legacy_loan_records',{'schedule_json':encoded},where:'id=?',whereArgs:[row['id']]);
    row['schedule_json']=encoded;
    return row;
  }

  List<Map<String,Object?>> _managedSchedule(Map<String,Object?> loan){
    final rows=<Map<String,Object?>>[];
    try{
      final decoded=jsonDecode((loan['schedule_json'] as String?)??'[]');
      if(decoded is List){
        for(var i=0;i<decoded.length;i++){
          final raw=decoded[i];if(raw is! Map)continue;
          final due=_dateValue(raw['due']);if(due==null)continue;
          final rawAmount=raw['amount'];final factor=raw['unit']=='toman'?1:1000;
          final amount=(rawAmount is num?rawAmount.toInt():_parseMoney(rawAmount?.toString()??'')??0)*factor;
          final paidDate=_dateValue(raw['paid']);
          final paid=(raw['paid_amount'] as num?)?.toInt()??(paidDate==null?0:amount);
          if(amount<=0)continue;
          rows.add({'legacy_index':i,'due_date':due.toIso8601String(),'amount':amount,'paid_amount':paid.clamp(0,amount)});
        }
      }
    }catch(_){}
    if(rows.isEmpty){
      final issue=_dateValue(loan['issued_at_raw']);
      final principal=(loan['principal'] as num?)?.toInt()??0;
      final remaining=(loan['remaining'] as num?)?.toInt()??0;
      if(issue==null||principal<=0)return rows;
      final count=(loan['auxiliary_fund_id']!=null||loan['record_kind']=='husseinzadeh')?10:15;
      final base=principal~/count,extra=principal%count;
      var paidTotal=(principal-remaining).clamp(0,principal);
      for(var i=0;i<count;i++){
        final amount=base+(i==count-1?extra:0);
        final paid=paidTotal>=amount?amount:paidTotal;paidTotal-=paid;
        final month=DateTime(issue.year,issue.month+i+1,1);
        final last=DateTime(month.year,month.month+1,0).day;
        final due=DateTime(month.year,month.month,issue.day>last?last:issue.day);
        rows.add({'legacy_index':i,'due_date':due.toIso8601String(),'amount':amount,'paid_amount':paid});
      }
    }
    return rows;
  }
  Widget activeLegacyCard(Map<String,Object?> l){
    final principal=(l['principal'] as num?)?.toInt()??0;
    final remaining=(l['remaining'] as num?)?.toInt()??0;
    final overdue=(l['legacy_overdue'] as List<Map<String,Object?>>? ?? const []).length;
    final date=_dateValue(l['issued_at_raw']);
    final memberLoan=l['member_id']!=null;
    if(memberLoan){
      return Card(child:ListTile(
        leading:const Icon(Icons.history,color:Colors.teal),
        title:Text('${l['member_name']??l['borrower_name']??'عضو'} • ${l['loan_label']??'وام قبلی'}',style:const TextStyle(fontWeight:FontWeight.bold)),
        subtitle:Text('اصل: ${money(principal,widget.currency)} • مانده: ${money(remaining,widget.currency)}\\n${date==null?'تاریخ ثبت نشده':jalali(date)} • معوق: ${faDigits(overdue.toString())} قسط'),
        trailing:PopupMenuButton<String>(onSelected:(v){if(v=='settle')settleLegacy(l);if(v=='open')openMemberLoans(l);},itemBuilder:(_)=>[const PopupMenuItem(value:'open',child:Text('مشاهده جزئیات')),if(remaining==0)const PopupMenuItem(value:'settle',child:Text('انتقال به وام‌های تسویه‌شده'))]),
        onTap:()=>openMemberLoans(l),
      ));
    }
    return managedCard(l,l['record_kind']=='husseinzadeh');
  }
  Widget managedCard(Map<String,Object?> l,bool personal){
    final principal=(l['principal'] as num?)?.toInt()??0;
    final remaining=(l['remaining'] as num?)?.toInt()??0;
    final schedule=_managedSchedule(l);
    final overdue=schedule.where((r){final due=DateTime.tryParse(r['due_date'] as String? ?? '');return due!=null&&due.isBefore(DateTime.now())&&(r['paid_amount'] as int)<(r['amount'] as int);}).length;
    return Card(child:ExpansionTile(
      leading:Icon(personal?Icons.account_balance_wallet:Icons.receipt_long),
      title:Text((l['borrower_name']??'وام‌گیرنده').toString(),style:const TextStyle(fontWeight:FontWeight.bold)),
      subtitle:Text('اصل: ${money(principal,widget.currency)} • مانده: ${money(remaining,widget.currency)} • ${l['issued_at_raw']??''} • معوق: ${faDigits(overdue.toString())}'),
      trailing:PopupMenuButton<String>(
        onSelected:(v){if(v=='settle')settleLegacy(l);if(v=='edit')managedDialog(personal?'husseinzadeh':'miscellaneous',loan:l);if(v=='delete')deleteManaged(l);},
        itemBuilder:(_)=>[
          if(l['record_kind']!='legacy_settled')const PopupMenuItem(value:'settle',child:Text('انتقال به وام‌های تسویه‌شده غیراعضا')),
          const PopupMenuItem(value:'edit',child:Text('ویرایش')),
          const PopupMenuItem(value:'delete',child:Text('حذف')),
        ],
      ),
      children:[
        ListTile(title:const Text('اصل وام'),trailing:Text(money(principal,widget.currency))),
        ListTile(title:const Text('مانده بدهی'),trailing:Text(money(remaining,widget.currency))),
        FutureBuilder<List<Map<String,Object?>>>(
          future:AppDatabase.instance.database.then((db)=>l['auxiliary_fund_id']!=null
            ?db.query('auxiliary_fund_transactions',columns:['id','date','amount','account_id'],where:'legacy_loan_id=? AND type=?',whereArgs:[l['id'],'legacy_loan_payment'],orderBy:'date,id')
            :db.rawQuery("SELECT id,date,amount,period,account_id FROM transactions WHERE type='loan_payment' AND period LIKE ? ORDER BY date,id",['managed-legacy-loan:${l['id']}:%'])),
          builder:(context,snapshot){
            if(snapshot.connectionState==ConnectionState.waiting)return const Padding(padding:EdgeInsets.all(12),child:LinearProgressIndicator());
            final firstOpen=schedule.where((r)=>(r['paid_amount'] as int)<(r['amount'] as int)).toList();
            final suggested=firstOpen.isEmpty?remaining:(firstOpen.first['amount'] as int)-(firstOpen.first['paid_amount'] as int);
            return PaymentHistoryEditor(
              key:ValueKey('loan-payment-history-${l['id']}-$revision'),
              title:'سوابق و ثبت بازپرداخت',
              currency:widget.currency,
              fundId:widget.fundId,
              reloadHistory:()=>AppDatabase.instance.database.then((db)=>l['auxiliary_fund_id']!=null?db.query('auxiliary_fund_transactions',columns:['id','date','amount','account_id'],where:'legacy_loan_id=? AND type=?',whereArgs:[l['id'],'legacy_loan_payment'],orderBy:'date,id'):db.rawQuery("SELECT id,date,amount,period,account_id FROM transactions WHERE type='loan_payment' AND period LIKE ? ORDER BY date,id",['managed-legacy-loan:${l['id']}:%'])),
              suggestedAmount:suggested,
              history:snapshot.data??const [],
              onDelete:(row,affectAccountBalance)async{final transactionId=(row['id'] as num).toInt();if(l['auxiliary_fund_id']!=null){await AppDatabase.instance.deleteAuxiliaryLegacyLoanPayment(transactionId:transactionId,affectAccountBalance:affectAccountBalance);}else{await AppDatabase.instance.deleteTransaction(transactionId,affectAccountBalance:affectAccountBalance);}if(mounted)_refresh();widget.onChanged();},
              onEdit:(row,amount,date,accountId,affectAccountBalance)async{final transactionId=(row['id'] as num).toInt();if(l['auxiliary_fund_id']!=null){await AppDatabase.instance.updateAuxiliaryLegacyLoanPayment(transactionId:transactionId,amount:amount,date:date,accountId:accountId,affectAccountBalance:affectAccountBalance);}else{await AppDatabase.instance.editLoanPaymentTransaction(transactionId:transactionId,amount:amount,date:date,accountId:accountId,affectAccountBalance:affectAccountBalance);}if(mounted)_refresh();widget.onChanged();},

              onSave:(amount,date,accountId,affect)async{
                if(l['auxiliary_fund_id']!=null){
                  await AppDatabase.instance.payLoanRecord(source:'auxiliary_legacy',id:l['id'] as int,amount:amount,date:date,accountId:accountId,affectAccountBalance:affect);
                }else{
                  await AppDatabase.instance.payLoanRecord(source:'managed_legacy',id:l['id'] as int,amount:amount,date:date,accountId:accountId);
                }
                if(mounted)_refresh();widget.onChanged();
              },
            );
          },
        ),
        if(schedule.isEmpty)const ListTile(title:Text('جدول اقساط ثبت نشده است.'))
        else ...schedule.map((row){
          final amount=row['amount'] as int,paid=row['paid_amount'] as int,open=(amount-paid).clamp(0,1<<60);
          final due=DateTime.parse(row['due_date'] as String);
          final late=due.isBefore(DateTime.now())&&open>0;
          return ListTile(dense:true,title:Text('قسط ${faDigits(((row['legacy_index'] as int)+1).toString())} • ${jalali(due)}'),
            subtitle:Text('مبلغ قسط: ${money(amount,widget.currency)}\\nپرداخت‌شده: ${money(paid,widget.currency)} • باقی‌مانده: ${money(open,widget.currency)} • ${open==0?'تسویه‌شده':late?'معوق':'در انتظار پرداخت'}'),
            isThreeLine:true,
            trailing:Text(open==0?'تسویه':money(open,widget.currency),style:TextStyle(color:open==0?Colors.green:Colors.blueGrey,fontWeight:FontWeight.w600)));
        }),
      ],
    ));
  }
  Future<void> managedDialog(String kind,{Map<String,Object?>? loan})async{
    var accountRows=await AppDatabase.instance.accounts(widget.fundId);if(accountRows.isEmpty){await AppDatabase.instance.defaultAccountId(widget.fundId);accountRows=await AppDatabase.instance.accounts(widget.fundId);}
    var selectedAccountId=(loan?['account_id'] as num?)?.toInt()??(accountRows.first['id'] as int);
    final List<dynamic> existingSchedule=(){try{return jsonDecode((loan?['schedule_json'] as String?)??'[]') as List<dynamic>;}catch(_){return <dynamic>[];}}();
    final initialPrincipal=(loan?['principal'] as num?)?.toInt();
    final n=TextEditingController(text:(loan?['borrower_name'] as String?)??(loan?['member_name'] as String?)??'');
    final p=TextEditingController(text:initialPrincipal?.toString()??'');
    final r=TextEditingController(text:loan==null?'':(loan['remaining'] as num?)?.toInt().toString()??'');
    final d=TextEditingController(text:(loan?['issued_at_raw'] as String?)??jalali(DateTime.now()));
    final note=TextEditingController(text:(loan?['guarantor_name'] as String?)??'');
    final count=TextEditingController(text:existingSchedule.isNotEmpty?'${existingSchedule.length}':(kind=='husseinzadeh'?'10':'15'));
    var issueDate=parseLegacyDate(d.text)??DateTime.now();
    var remainingManuallyEdited=loan!=null;
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,setDialogState)=>AlertDialog(
      title:Text(loan==null?'افزودن ردیف وام':'ویرایش ردیف وام'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:n,decoration:const InputDecoration(labelText:'نام / شرح وام')),
        TextField(controller:p,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'اصل وام (${widget.currency})'),onChanged:(v){if(!remainingManuallyEdited)r.text=v;}),
        TextField(controller:r,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'مانده بدهی (${widget.currency})'),onChanged:(_)=>remainingManuallyEdited=true),
        TextField(controller:d,readOnly:true,decoration:const InputDecoration(labelText:'تاریخ وام (شمسی)',suffixIcon:Icon(Icons.calendar_month)),onTap:()async{final picked=await showJalaliDatePicker(context:c,initialDate:issueDate,firstDate:DateTime(1921,3,21),lastDate:DateTime(2100,12,31));if(picked!=null)setDialogState((){issueDate=picked;d.text=jalali(picked);});}),
        TextField(controller:count,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'تعداد اقساط (پیش‌فرض ${kind=='husseinzadeh'?'۱۰':'۱۵'})')),
        TextField(controller:note,decoration:const InputDecoration(labelText:'توضیحات')),
        if(loan==null)DropdownButtonFormField<int>(value:selectedAccountId,decoration:const InputDecoration(labelText:'حساب پرداخت وام'),items:accountRows.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'].toString()))).toList(),onChanged:(v)=>setDialogState(()=>selectedAccountId=v??selectedAccountId)),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ذخیره'))],
    )));
    int? parseAmount(String value){var v=value.trim().replaceAll(',','').replaceAll('٬','').replaceAll(' ','');const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';for(var i=0;i<10;i++){v=v.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}return int.tryParse(v);}
    if(ok==true){
      final a=parseAmount(p.text),b=parseAmount(r.text.isEmpty?p.text:r.text),installmentCount=parseAmount(count.text);
      if(n.text.trim().isEmpty||a==null||b==null||installmentCount==null||installmentCount<1||a<=0||b<0||b>a){
        if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('نام و مبالغ را بررسی کنید؛ مانده باید بین صفر و اصل وام باشد و تعداد اقساط حداقل یک باشد.')));
      }else if(loan==null){
        final issue=parseLegacyDate(d.text);
        if(issue==null){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تاریخ شمسی وام را انتخاب کنید.')));}
        else{
          final schedule=<Map<String,Object?>>[];
          final base=a~/installmentCount,extra=a%installmentCount;
          var priorPaid=(a-b).clamp(0,a);
          for(var i=0;i<installmentCount;i++){
            final month=DateTime(issue.year,issue.month+i+1,1);
            final last=DateTime(month.year,month.month+1,0).day;
            final due=DateTime(month.year,month.month,issue.day>last?last:issue.day);
            final amount=base+(i==installmentCount-1?extra:0);
            final paid=priorPaid>=amount?amount:priorPaid;priorPaid-=paid;
            schedule.add({'label':'قسط ${i+1}','amount':amount,'due':due.toIso8601String(),'paid':'','paid_amount':paid,'unit':'toman'});
          }
          await AppDatabase.instance.addManagedLegacyLoan(fundId:widget.fundId,borrowerName:n.text,principal:a,remaining:b,issuedAt:d.text,note:note.text,kind:kind,scheduleJson:jsonEncode(schedule),accountId:selectedAccountId);
          if(mounted)_refresh();widget.onChanged();
        }
      }else{
        final issue=parseLegacyDate(d.text)??issueDate;
        final schedule=<Map<String,Object?>>[];
        final base=a~/installmentCount,extra=a%installmentCount;
        var priorPaid=(a-b).clamp(0,a);
        for(var i=0;i<installmentCount;i++){
          final month=DateTime(issue.year,issue.month+i+1,1);
          final last=DateTime(month.year,month.month+1,0).day;
          final due=DateTime(month.year,month.month,issue.day>last?last:issue.day);
          final amount=base+(i==installmentCount-1?extra:0);
          final paid=priorPaid>=amount?amount:priorPaid;priorPaid-=paid;
          schedule.add({'label':'قسط ${i+1}','amount':amount,'due':due.toIso8601String(),'paid':'','paid_amount':paid,'unit':'toman'});
        }
        await AppDatabase.instance.updateLoanRecord(source:loan['auxiliary_fund_id']!=null?'auxiliary_legacy':(loan['member_id']!=null?'member_legacy':'managed_legacy'),id:loan['id'] as int,borrowerName:n.text,principal:a,remaining:b,issuedAt:issue,note:note.text,scheduleJson:jsonEncode(schedule));
        if(mounted)_refresh();widget.onChanged();
      }
    }
    n.dispose();p.dispose();r.dispose();d.dispose();note.dispose();count.dispose();
  }
  Future<void> openMember(Map<String,Object?> loan)async{
    await Navigator.push(context,MaterialPageRoute(builder:(_)=>MemberDetailScreen(fundId:widget.fundId,memberId:loan['member_id'] as int,currency:widget.currency)));
    if(mounted){_refresh();widget.onChanged();}
  }
  Future<void> editCurrentLoan(Map<String,Object?> loan)async{
    final principal=TextEditingController(text:((loan['principal'] as num?)?.toInt()??0).toString());
    final note=TextEditingController(text:(loan['note'] as String?)??'');
    var date=parseLegacyDate(loan['issued_at'] as String?)??DateTime.now();
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,setS)=>AlertDialog(
      title:Text('ویرایش وام شماره ${loan['id']}'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:principal,keyboardType:TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()],decoration:InputDecoration(labelText:'اصل وام (${widget.currency})')),TextField(controller:note,decoration:const InputDecoration(labelText:'توضیحات')),TextButton(onPressed:()async{final picked=await showDatePicker(context:c,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(picked!=null)setS(()=>date=picked);},child:Text('تاریخ وام: ${jalali(date)}'))]),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ذخیره'))],
    )));
    var raw=principal.text.trim();const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';for(var i=0;i<10;i++){raw=raw.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}
    final amount=int.tryParse(raw.replaceAll(',','').replaceAll('٬','').replaceAll(' ',''));
    principal.dispose();
    if(ok==true&&amount!=null&&amount>0){try{await AppDatabase.instance.updateLoanRecord(source:'standard',id:loan['id'] as int,principal:amount,remaining:(loan['remaining'] as num?)?.toInt()??0,issuedAt:date,note:note.text);if(mounted)_refresh();widget.onChanged();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
    note.dispose();
  }
  Future<void> deleteCurrentLoan(Map<String,Object?> loan)async{
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('حذف کامل وام'),content:Text('وام شماره ${loan['id']} و تمام اقساط و تراکنش‌های وابسته حذف شود؟'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حذف و اصلاح حساب'))]));
    if(ok==true){try{await AppDatabase.instance.deleteLoanRecord(source:'standard',id:loan['id'] as int);if(mounted)_refresh();widget.onChanged();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
  }
  Future<int?> _chooseAccountId()async{
    var rows=await AppDatabase.instance.accounts(widget.fundId);
    if(rows.isEmpty){await AppDatabase.instance.defaultAccountId(widget.fundId);rows=await AppDatabase.instance.accounts(widget.fundId);}
    if(!mounted||rows.isEmpty)return null;
    var selected=rows.first['id'] as int;
    return showDialog<int>(context:context,builder:(c)=>StatefulBuilder(builder:(c,setS)=>AlertDialog(
      title:const Text('انتخاب حساب صندوق'),
      content:DropdownButtonFormField<int>(value:selected,decoration:const InputDecoration(labelText:'حساب مورد استفاده'),items:rows.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'].toString()))).toList(),onChanged:(v)=>setS(()=>selected=v??selected)),
      actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,selected),child:const Text('تأیید'))],
    )));
  }
  Future<void> settleCurrentLoan(Map<String,Object?> loan)async{
    final remaining=(loan['remaining'] as num?)?.toInt()??0;
    final accountId=remaining>0?await _chooseAccountId():null;if(remaining>0&&accountId==null)return;
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('تسویه کامل وام'),
      content:Text(remaining>0
        ?'با تأیید، مبلغ مانده ${money(remaining,widget.currency)} به‌عنوان بازپرداخت ثبت و وام تسویه می‌شود.'
        :'مانده این وام صفر است. فقط وضعیت آن به «تسویه‌شده» تغییر می‌کند و هیچ تراکنش بانکی ثبت نمی‌شود. ادامه می‌دهید؟'),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('تأیید تسویه'))],
    ));
    if(ok==true){try{
      if(remaining>0&&accountId!=null){final approved=await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:accountId,amount:remaining,incoming:true,currency:widget.currency,title:'تأیید دریافت مانده وام');if(!approved)return;}
      await AppDatabase.instance.settleLoanRecord(source:'standard',id:loan['id'] as int,date:DateTime.now(),accountId:accountId);
      if(mounted)_refresh();widget.onChanged();
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تسویه انجام نشد: $e')));}}
  }
  Future<void> settleLegacy(Map<String,Object?> loan)async{
    final remaining=(loan['remaining'] as num?)?.toInt()??0;
    final accountId=remaining>0?await _chooseAccountId():null;if(remaining>0&&accountId==null)return;
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('تسویه کامل وام'),
      content:Text(remaining>0
        ?'مانده ${money(remaining,widget.currency)} به‌عنوان بازپرداخت کامل ثبت شود؟'
        :'مانده این وام صفر است. فقط به فهرست وام‌های تسویه‌شده منتقل می‌شود و هیچ تراکنش بانکی ثبت نمی‌شود. ادامه می‌دهید؟'),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('تأیید تسویه'))],
    ));
    if(ok==true){try{
      if(remaining>0&&accountId!=null){final approved=await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:accountId,amount:remaining,incoming:true,currency:widget.currency,title:'تأیید دریافت مانده وام');if(!approved)return;}
      await AppDatabase.instance.settleLoanRecord(source:loan['auxiliary_fund_id']!=null?'auxiliary_legacy':(loan['member_id']!=null?'member_legacy':'managed_legacy'),id:loan['id'] as int,date:DateTime.now(),accountId:accountId);
      if(mounted)_refresh();widget.onChanged();
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تسویه انجام نشد: $e')));}}
  }
  Future<void> deleteManaged(Map<String,Object?> l)async{final source=l['auxiliary_fund_id']!=null?'auxiliary_legacy':(l['member_id']!=null?'member_legacy':'managed_legacy');final remaining=(l['remaining'] as num?)?.toInt()??0;final accountId=remaining>0&&source!='member_legacy'?await _chooseAccountId():null;if(remaining>0&&source!='member_legacy'&&accountId==null)return;final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('حذف وام'),content:Text('«${l['borrower_name']}» حذف شود؟'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حذف'))]));if(ok==true){await AppDatabase.instance.deleteLoanRecord(source:source,id:l['id'] as int,accountId:accountId);if(mounted)_refresh();widget.onChanged();}}

  Future<void> assessMember() async {
    final members = await AppDatabase.instance.members(widget.fundId);
    if (members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ابتدا عضو اضافه کنید.')));
      return;
    }
    var selected = members.first['id'] as int;
    final memberId = await showDialog<int>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('انتخاب عضو'),
          content: DropdownButtonFormField<int>(
            initialValue: selected,
            items: members.map((member) => DropdownMenuItem(value: member['id'] as int, child: Text(member['name'] as String))).toList(),
            onChanged: (value) => setDialogState(() => selected = value ?? selected),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, selected), child: const Text('محاسبه')),
          ],
        ),
      ),
    );
    if (memberId == null) return;
    try {
      final assessment = await CreditService().assess(widget.fundId, memberId);
      if (!mounted) return;
      final member = members.firstWhere((item) => item['id'] == memberId);
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('ارزیابی ${member['name']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('امتیاز نهایی: ${assessment.score.total.toStringAsFixed(1)} از ۱۰۰'),
              Text('امتیاز سرمایه و مدت نگهداری: ${assessment.score.saving.toStringAsFixed(1)}'),
              Text('امتیاز نظم پرداخت سهم: ${assessment.score.shares.toStringAsFixed(1)}'),
              Text(assessment.score.hasLoanHistory ? 'امتیاز بازپرداخت وام: ${assessment.score.repayment.toStringAsFixed(1)}' : 'سابقه وام ندارد؛ بابت آن امتیازی کسر نشد.'),
              Text('میانگین سرمایه مؤثر: ${money(assessment.averageEffectiveCapital, widget.currency)}'),
              Text('وام پیشنهادی: ${money(assessment.suggestedAmount, widget.currency)}'),
              const SizedBox(height: 6),
              const Text('سرمایه مؤثر برابر مجموع سهم و پس‌انداز، پس از کسر مانده وام است. این مبلغ در طول دوره ارزیابی و بر اساس مدت باقی‌ماندن نزد صندوق محاسبه می‌شود.', style: TextStyle(fontSize: 11, color: Colors.grey)),
              const SizedBox(height: 6),
              const Text('این مبلغ پیشنهاد محاسباتی است؛ تأیید نهایی با مدیر صندوق است.', style: TextStyle(fontSize: 11, color: Colors.grey)),
            ],
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('بستن'))],
        ),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('محاسبه ناموفق: $error')));
    }
  }

  Future<void> pay(Map<String, Object?> installment) async {
    final accountRows=await AppDatabase.instance.accounts(widget.fundId);
    var selectedAccountId=accountRows.isEmpty?await AppDatabase.instance.defaultAccountId(widget.fundId):accountRows.first['id'] as int;
    final controller = TextEditingController();
    final remaining = (installment['amount'] as int) - (installment['paid_amount'] as int);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('پرداخت قسط'),
        content: Column(mainAxisSize:MainAxisSize.min,children:[DropdownButtonFormField<int>(initialValue:selectedAccountId,decoration:const InputDecoration(labelText:'حساب دریافت قسط'),items:accountRows.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'] as String))).toList(),onChanged:(v){if(v!=null)selectedAccountId=v;}),TextField(controller: controller, keyboardType: TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()], decoration: InputDecoration(labelText: 'مبلغ تا سقف ${money(remaining, widget.currency)}'))]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('ثبت')),
        ],
      ),
    );
    final amount = _parseMoney(controller.text.trim());
    controller.dispose();
    if (confirmed == true && amount != null) {
      final approved=await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:selectedAccountId,amount:amount,incoming:true,currency:widget.currency,title:'تأیید دریافت قسط');if(!approved)return;
      try {
        await AppDatabase.instance.payLoanRecord(source:'standard',id:installment['loan_id'] as int,installmentId:installment['id'] as int,amount:amount,date:DateTime.now(),accountId:selectedAccountId);
        if (mounted) _refresh();
        widget.onChanged();
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Future<void> addLoan() async {
    final members = await AppDatabase.instance.members(widget.fundId);
    final accountRows=await AppDatabase.instance.accounts(widget.fundId);
    var selectedAccountId=accountRows.isEmpty?await AppDatabase.instance.defaultAccountId(widget.fundId):accountRows.first['id'] as int;
    if (!mounted) return;
    if (members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ابتدا عضو اضافه کنید.')));
      return;
    }
    final amountController = TextEditingController();
    final countController = TextEditingController(text: '25');
    final intervalController = TextEditingController(text: '1');
    final amountsController = TextEditingController();
    var memberId = members.first['id'] as int;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('ثبت وام جدید'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: memberId,
                  items: members.map((member) => DropdownMenuItem(value: member['id'] as int, child: Text(member['name'] as String))).toList(),
                  onChanged: (value) => setDialogState(() => memberId = value ?? memberId),
                ),
                DropdownButtonFormField<int>(initialValue:selectedAccountId,decoration:const InputDecoration(labelText:'حساب پرداخت وام'),items:accountRows.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text(a['name'] as String))).toList(),onChanged:(v)=>setDialogState(()=>selectedAccountId=v??selectedAccountId)),
                TextField(controller: amountController, keyboardType: TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()], decoration: const InputDecoration(labelText: 'مبلغ وام')),
                TextField(controller: countController, readOnly:true, decoration: const InputDecoration(labelText: 'تعداد اقساط ثابت: ۲۵')),
                TextField(controller: intervalController, keyboardType: TextInputType.number,inputFormatters:[ThousandsSeparatorInputFormatter()], decoration: const InputDecoration(labelText: 'فاصله اقساط به ماه')),
                TextField(controller: amountsController, decoration: const InputDecoration(labelText: 'مبالغ متغیر اقساط (اختیاری؛ با کاما جدا کنید)')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('ثبت وام')),
          ],
        ),
      ),
    );
    final amount = _parseMoney(amountController.text);
    final count = _parseMoney(countController.text);
    final interval = _parseMoney(intervalController.text);
    amountController.dispose();
    countController.dispose();
    intervalController.dispose();
    List<int>? customAmounts;
    if (amountsController.text.trim().isNotEmpty) {
      final parsed = amountsController.text.split(',').map((value) => int.tryParse(value.trim())).toList();
      if (parsed.any((value) => value == null)) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('مبالغ اقساط را با کاما و به‌صورت عددی وارد کنید.')));
        amountsController.dispose();
        return;
      }
      customAmounts = parsed.cast<int>();
    }
    amountsController.dispose();
    if (confirmed == true && amount != null && count != null && interval != null && amount > 0 && count > 0 && interval > 0) {
      final approved=await confirmAccountMovement(context:context,fundId:widget.fundId,accountId:selectedAccountId,amount:amount,incoming:false,currency:widget.currency,title:'تأیید پرداخت وام');if(!approved)return;
      try {
        await AppDatabase.instance.addLoan(widget.fundId, memberId, amount, DateTime.now(), count, interval, '', installmentAmounts: customAmounts,accountId:selectedAccountId);
        if (mounted) _refresh();
        widget.onChanged();
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }
}