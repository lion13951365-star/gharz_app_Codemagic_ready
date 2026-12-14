import 'package:flutter/material.dart';
import 'unclaimed_money_screen.dart';
import '../data/app_database.dart';import '../utils/formatters.dart';import 'members_screen.dart';import 'transactions_screen.dart';import 'loans_screen.dart';import 'tools_screen.dart';import 'accounts_screen.dart';import 'miscellaneous_funds_screen.dart';import 'miscellaneous_loans_screen.dart';import 'petty_cash_screen.dart';import 'legacy_loans_screen.dart';
class AppShell extends StatefulWidget{const AppShell({super.key});@override State<AppShell> createState()=>_AppShellState();}
class _AppShellState extends State<AppShell>{
 int tab=0,revision=0;int? fundId;String currency='تومان';String? loadError;
 Future<void> reload()async{
  try {
   final f=await AppDatabase.instance.funds();
   final db=await AppDatabase.instance.database;
   final saved=await db.query('app_settings',where:'key=?',whereArgs:['last_selected_fund_id'],limit:1);
   final savedId=saved.isEmpty?null:int.tryParse((saved.first['value']??'').toString());
   if(!mounted)return;
   setState(()=>loadError=null);
   setState((){
    if(f.isNotEmpty){
     final exists=f.any((x)=>x['id']==savedId);
     fundId=exists?savedId:(fundId??f.first['id'] as int);
     final selected=f.firstWhere((x)=>x['id']==fundId,orElse:()=>f.first);
     fundId=selected['id'] as int;
     currency=selected['currency'] as String;
    }
    revision++;
   });
  } catch(error, stack){
   debugPrint('AppShell loading failed: $error\\n$stack');
   if(mounted)setState(()=>loadError=error.toString());
  }
 }
 Future<void> selectFund(int value)async{
  final db=await AppDatabase.instance.database;
  final rows=await db.query('app_settings',where:'key=?',whereArgs:['last_selected_fund_id'],limit:1);
  if(rows.isEmpty){await db.insert('app_settings',{'key':'last_selected_fund_id','value':'$value'});}
  else{await db.update('app_settings',{'value':'$value'},where:'key=?',whereArgs:['last_selected_fund_id']);}
  if(!mounted)return;
  final fs=await AppDatabase.instance.funds();
  setState((){fundId=value;currency=fs.firstWhere((f)=>f['id']==value)['currency'] as String;revision++;});
 }
 @override void initState(){super.initState();reload();}
@override Widget build(BuildContext context){if(fundId==null)return Scaffold(body:Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.error_outline,color:Colors.red,size:42),const SizedBox(height:12),const Text('بارگذاری اطلاعات برنامه ناموفق بود.'),if(loadError!=null)Text(loadError!,textAlign:TextAlign.center,style:const TextStyle(fontSize:12,color:Colors.grey)),const SizedBox(height:16),FilledButton.icon(onPressed:reload,icon:const Icon(Icons.refresh),label:const Text('تلاش دوباره'))]))));final pages=[dashboard(),MembersScreen(fundId:fundId!,currency:currency,onChanged:reload),TransactionsScreen(fundId:fundId!,currency:currency,onChanged:reload),LoansScreen(fundId:fundId!,currency:currency,onChanged:reload),ToolsScreen(fundId:fundId!,currency:currency,onChanged:reload)];return Scaffold(appBar:AppBar(title:const Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('صندوق‌یار',style:TextStyle(fontWeight:FontWeight.w900,fontSize:21)),Text('مدیریت شفاف صندوق‌های شما',style:TextStyle(fontSize:11,color:Colors.grey))]),actions:[IconButton(onPressed:reload,icon:const Icon(Icons.refresh))]),body:IndexedStack(index:tab,children:pages),bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),destinations:const[NavigationDestination(icon:Icon(Icons.dashboard_outlined),label:'خانه'),NavigationDestination(icon:Icon(Icons.groups_outlined),label:'اعضا'),NavigationDestination(icon:Icon(Icons.receipt_long_outlined),label:'تراکنش'),NavigationDestination(icon:Icon(Icons.account_balance_outlined),label:'وام‌ها'),NavigationDestination(icon:Icon(Icons.settings_outlined),label:'ابزارها')]));}
Widget dashboard()=>FutureBuilder<Map<String,int>>(
  key:ValueKey(revision),
  future:AppDatabase.instance.fundReconciliation(fundId!),
  builder:(context,s){
    if(s.hasError){
      return Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[
        const Icon(Icons.error_outline,color:Colors.red,size:40),
        const SizedBox(height:12),
        const Text('محاسبات صفحه اول با خطا روبه‌رو شد؛ اطلاعات ذخیره‌شده حذف نشده‌اند.',textAlign:TextAlign.center,style:TextStyle(fontWeight:FontWeight.bold)),
        const SizedBox(height:8),
        Text(s.error.toString(),textAlign:TextAlign.center,style:const TextStyle(fontSize:11,color:Colors.grey)),
        const SizedBox(height:16),
        FilledButton.icon(onPressed:reload,icon:const Icon(Icons.refresh),label:const Text('تلاش دوباره')),
      ])));
    }
    if(s.connectionState==ConnectionState.waiting && !s.hasData){
      return const Center(child:CircularProgressIndicator());
    }
    final r=s.data??{};
    return ListView(
      padding:const EdgeInsets.all(16),
      children:[
        fundPicker(),
        Card(child:ExpansionTile(
          initiallyExpanded:true,
          leading:const Icon(Icons.account_balance_wallet_outlined,color:Colors.blue),
          title:const Text('موجودی حساب‌های واقعی صندوق',style:TextStyle(fontWeight:FontWeight.bold)),
          subtitle:Text('جمع حساب‌ها: ${money(r['bankBalance']??0,currency)}'),
          children:[
            FutureBuilder<List<Map<String,Object?>>>(future:AppDatabase.instance.accounts(fundId!),builder:(context,accountSnapshot){
              final accounts=accountSnapshot.data??const <Map<String,Object?>>[];
              if(accountSnapshot.connectionState==ConnectionState.waiting)return const Padding(padding:EdgeInsets.all(14),child:LinearProgressIndicator());
              if(accounts.isEmpty)return const ListTile(title:Text('حسابی تعریف نشده است.'));
              return Column(children:accounts.map((account)=>ListTile(
                dense:true,
                title:Text((account['name']??'حساب').toString(),style:const TextStyle(fontWeight:FontWeight.w600)),
                trailing:Text(money((account['balance'] as num?)?.toInt()??0,currency),style:const TextStyle(fontWeight:FontWeight.bold)),
                onTap:()async{await Navigator.push(context,MaterialPageRoute(builder:(_)=>AccountsScreen(fundId:fundId!,currency:currency,onChanged:reload)));await reload();},
              )).toList());
            }),
            ListTile(leading:const Icon(Icons.settings_outlined),title:const Text('مدیریت حساب‌ها و ثبت گردش واقعی'),trailing:const Icon(Icons.chevron_left),onTap:()async{await Navigator.push(context,MaterialPageRoute(builder:(_)=>AccountsScreen(fundId:fundId!,currency:currency,onChanged:reload)));await reload();}),
          ],
        )),
        Card(child:ListTile(leading:const Icon(Icons.payments_outlined,color:Colors.teal),title:const Text('مدیریت تنخواه',style:TextStyle(fontWeight:FontWeight.bold)),subtitle:const Text('ثبت دریافت‌ها و هزینه‌ها، مشاهده مانده و گردش تنخواه'),trailing:const Icon(Icons.chevron_left),onTap:()async{await Navigator.push(context,MaterialPageRoute(builder:(_)=>PettyCashScreen(fundId:fundId!,currency:currency,onChanged:reload)));})),
        const SizedBox(height:14),
        Container(
          padding:const EdgeInsets.all(22),
          decoration:BoxDecoration(
            gradient:const LinearGradient(colors:[Color(0xFF126F66),Color(0xFF2A9A89)]),
            borderRadius:BorderRadius.circular(24),
          ),
          child:Column(
            crossAxisAlignment:CrossAxisAlignment.start,
            children:[
              const Text('موجودی نقدی صندوق',style:TextStyle(color:Colors.white70)),
              const SizedBox(height:8),
              Text(money(r['cashBalance']??r['bankBalance']??0,currency),style:const TextStyle(color:Colors.white,fontSize:26,fontWeight:FontWeight.w900)),
              const Text('مجموع موجودی واقعی حساب‌ها و تنخواه؛ بدون تعدیلات تراز',style:TextStyle(color:Colors.white70,fontSize:12)),
            ],
          ),
        ),
        const SizedBox(height:12),
        Card(
          child:ListTile(
            leading:Icon((r['difference']??0)==0?Icons.verified_outlined:Icons.warning_amber_rounded,color:(r['difference']??0)==0?Colors.green:Colors.orange,size:30),
            title:const Text('تراز صندوق',style:TextStyle(fontWeight:FontWeight.bold)),
            subtitle:Text((r['difference']??0)==0
              ?'تراز متعادل است • صفر'
              :'اختلاف تراز: ${money((r['difference']??0) as int,currency)}\nموجودی واقعی − پول بی‌صاحب + کسری صندوق − مانده محاسباتی'),
            trailing:const Icon(Icons.chevron_left),
            onTap:()async{await Navigator.push(context,MaterialPageRoute(builder:(_)=>UnclaimedMoneyScreen(fundId:fundId!,currency:currency,onChanged:reload)));await reload();},
          ),
        ),
        Card(
          child:ExpansionTile(
            initiallyExpanded:false,
            leading:const Icon(Icons.account_balance_outlined,color:Colors.blue),
            title:const Text('صندوق‌های متفرقه'),
            subtitle:Text('مانده وام‌های متفرقه: ${money(r['auxiliaryLoanOutstanding']??0,currency)}'),
            children:[
              FutureBuilder<List<Map<String,Object?>>>(
                future:AppDatabase.instance.auxiliaryFunds(fundId!,includeInactive:true),
                builder:(context,fs){
                  final funds=fs.data??[];
                  if(fs.connectionState==ConnectionState.waiting)return const Padding(padding:EdgeInsets.all(16),child:LinearProgressIndicator());
                  if(funds.isEmpty)return const ListTile(title:Text('صندوق متفرقه‌ای تعریف نشده است.'));
                  return Column(children:funds.map((f)=>FutureBuilder<Map<String,int>>(
                    future:AppDatabase.instance.auxiliaryFundBalance(f['id'] as int),
                    builder:(context,bs){
                      final balance=bs.data??const <String,int>{};
                      final capital=balance['capital']??0;
                      final outstanding=balance['loanOutstanding']??0;
                      return ListTile(
                        leading:const Icon(Icons.account_balance_wallet_outlined),
                        title:Text(f['name'] as String,style:const TextStyle(fontWeight:FontWeight.bold)),
                        subtitle:bs.connectionState==ConnectionState.waiting
                          ?const Text('در حال محاسبه سرمایه و مانده وام‌ها...')
                          :Text('سرمایه کل: ${money(capital,currency)}\nمانده وام‌ها: ${money(outstanding,currency)}'),
                        isThreeLine:true,
                        trailing:const Icon(Icons.chevron_left),
                        onTap:()=>openMisc(initialTab:1,auxiliaryFundId:f['id'] as int),
                      );
                    },
                  )).toList());
                },
              ),
            ],
          ),
        ),
        Card(child:ListTile(
          leading:const Icon(Icons.receipt_long_outlined,color:Colors.blue),
          title:const Text('وام‌های غیرعضو صندوق اصلی'),
          subtitle:const Text('مدیریت وام‌های افراد غیرعضو؛ شامل سوابق قبلی و ثبت وام جدید'),
          trailing:const Icon(Icons.chevron_left),
          onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>LoansScreen(fundId:fundId!,currency:currency,onChanged:reload,onlyNonMember:true))),
        )),
        Card(child:ListTile(
          leading:const Icon(Icons.history_edu,color:Colors.deepPurple),
          title:const Text('ثبت وام‌های تسویه‌شده قبلی'),
          subtitle:const Text('ثبت مجموع یکجا یا افزودن وام‌های قدیمی به‌صورت تکی؛ بدون تغییر مانده مطالبات'),
          trailing:const Icon(Icons.chevron_left),
          onTap:()async{await Navigator.push(context,MaterialPageRoute(builder:(_)=>LegacyLoansScreen(fundId:fundId!,currency:currency)));await reload();},
        )),
        Card(child:ListTile(
          leading:const Icon(Icons.volunteer_activism,color:Colors.teal),
          title:const Text('بلاعوض‌های متفرقه'),
          subtitle:Text('شامل نذر حضرت مهدی (عج) • جمع: ${money(r['miscDonations']??0,currency)}'),
          trailing:const Icon(Icons.chevron_left),
          onTap:()=>openMisc(initialTab:0),
        )),
        Card(child:ListTile(
          leading:const Icon(Icons.handshake_outlined,color:Colors.deepPurple),
          title:const Text('قرض‌الحسنه متفرقه'),
          subtitle:Text('بدهی باقی‌مانده به قرض‌دهندگان: ${money(r['miscellaneousLoanOutstanding']??0,currency)}'),
          trailing:const Icon(Icons.chevron_left),
          onTap:()=>openMiscellaneousLoans(),
        )),
        const SizedBox(height:12),
        const Text('خلاصه مالی',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
        GridView.count(
          shrinkWrap:true,
          physics:const NeverScrollableScrollPhysics(),
          crossAxisCount:2,
          childAspectRatio:1.55,
          children:[
            stat('سهم اعضا',r['shareTotal']??((r['shareGrant']??0)-(r['grantTotal']??0)),Icons.calendar_month),
            stat('بلاعوض اعضا',r['grantTotal']??0,Icons.volunteer_activism,onTap:()=>showMemberBalances('grant')),
            stat('سرمایه اصلی صندوق',r['mainCapital']??0,Icons.account_balance, onTap:()=>{}),
            stat('وجوه بلاعوض و نذر متفرقه',r['miscDonations']??0,Icons.favorite_border,onTap:()=>openMisc(initialTab:0)),
            stat('سرمایه موقت (پس‌انداز اعضا)',r['temporaryCapital']??0,Icons.savings,onTap:()=>showMemberBalances('saving')),
            stat('قرض‌الحسنه متفرقه',r['miscellaneousLoanOutstanding']??0,Icons.handshake_outlined,onTap:()=>openMiscellaneousLoans()),
            stat('کل وام‌های پرداخت‌شده تا امروز',r['totalLoansIssued']??0,Icons.trending_up),
            stat('بدهی اعضا',r['memberDebt']??0,Icons.people_alt_outlined,onTap:showMemberDebtDetails),
            stat('مانده وام‌های متفرقه',r['ordinaryLoanDebt']??0,Icons.account_balance),
            FutureBuilder<List<Map<String,Object?>>>(
              future:AppDatabase.instance.auxiliaryFunds(fundId!,includeInactive:false),
              builder:(context,auxSnapshot){
                final auxiliary=auxSnapshot.data??const <Map<String,Object?>>[];
                if(auxSnapshot.connectionState==ConnectionState.waiting||auxiliary.isEmpty)return const SizedBox.shrink();
                return Card(child:Padding(padding:const EdgeInsets.all(8),child:Column(children:auxiliary.map((aux)=>FutureBuilder<Map<String,int>>(
                  future:AppDatabase.instance.auxiliaryFundBalance((aux['id'] as num).toInt()),
                  builder:(context,balanceSnapshot){
                    final balance=balanceSnapshot.data??const <String,int>{};
                    return Card(
                      margin:EdgeInsets.zero,
                      child:InkWell(
                        borderRadius:BorderRadius.circular(12),
                        onTap:()=>openMisc(initialTab:1,auxiliaryFundId:(aux['id'] as num).toInt()),
                        child:Padding(
                          padding:const EdgeInsets.symmetric(horizontal:10,vertical:9),
                          child:Column(
                            crossAxisAlignment:CrossAxisAlignment.start,
                            mainAxisAlignment:MainAxisAlignment.center,
                            children:[
                              const Text('مانده وام',style:TextStyle(fontSize:11,color:Colors.grey)),
                              const SizedBox(height:3),
                              Text((aux['name']??'صندوق متفرقه').toString(),maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w700,height:1.2)),
                              const SizedBox(height:5),
                              Text(money(balance['loanOutstanding']??0,currency),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:14,fontWeight:FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                )).toList())));
              },
            ),
          ],
        ),
      ],
    );
  },
);

Future<void> openMiscellaneousLoans()async{
  await Navigator.push(context,MaterialPageRoute(builder:(_)=>MiscellaneousLoansScreen(fundId:fundId!,currency:currency,onChanged:reload)));
  await reload();
}
Future<void> openMisc({int initialTab=0,int? auxiliaryFundId,bool showAllLoans=false})async{
  await Navigator.push(context,MaterialPageRoute(builder:(_)=>MiscellaneousFundsScreen(
    fundId:fundId!,currency:currency,onChanged:reload,
    initialTab:initialTab,initialAuxiliaryFundId:auxiliaryFundId,initialShowAllLoans:showAllLoans,
  )));
  await reload();
}
Widget stat(String label,int value,IconData icon,{VoidCallback? onTap})=>Card(child:InkWell(onTap:onTap,borderRadius:BorderRadius.circular(18),child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[Icon(icon,color:Theme.of(context).colorScheme.primary),Text(money(value,currency),style:const TextStyle(fontWeight:FontWeight.bold),maxLines:1,overflow:TextOverflow.ellipsis),Row(children:[Expanded(child:Text(label,style:const TextStyle(color:Colors.grey,fontSize:12))),if(onTap!=null)const Icon(Icons.chevron_left,size:17,color:Colors.grey)])]))));
Future<void> showMemberDebtDetails()async{
 final rows=await AppDatabase.instance.memberDebtBreakdown(fundId!);
 if(!mounted)return;
 await showDialog<void>(context:context,builder:(c)=>AlertDialog(
  title:const Text('جزئیات بدهی اعضا'),
  content:SizedBox(width:380,height:420,child:Column(children:[
   const Text('این عدد، مجموع مانده وام‌های تسویه‌نشده اعضاست؛ شامل وام‌های قبلی و وام‌های جاری. وام‌های تسویه‌شده در آن محاسبه نمی‌شوند.',style:TextStyle(fontSize:12,color:Colors.grey)),
   const SizedBox(height:10),
   Expanded(child:rows.isEmpty?const Center(child:Text('در حال حاضر بدهی ثبت‌شده‌ای برای اعضا وجود ندارد.')):ListView.separated(
    itemCount:rows.length,separatorBuilder:(_,__)=>const Divider(height:1),
    itemBuilder:(_,i){
     final row=rows[i];
     final previous=(row['previous'] as num).toInt();
     final active=(row['active'] as num).toInt();
     final total=(row['total'] as num).toInt();
     return ListTile(dense:true,contentPadding:EdgeInsets.zero,
      title:Text(row['name'] as String,style:const TextStyle(fontWeight:FontWeight.w600)),
      subtitle:Text('وام‌های قبلی: ${money(previous,currency)} • وام‌های جاری: ${money(active,currency)}',style:const TextStyle(fontSize:11)),
      trailing:Text(money(total,currency),style:const TextStyle(fontWeight:FontWeight.bold)),
     );
    },
   )),
  ])),
  actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('بستن'))],
 ));
}
Future<void> showMemberBalances(String type)async{
 final rows=await AppDatabase.instance.memberBalancesByType(fundId!,type);
 if(!mounted)return;
 final title=type=='grant'?'اعضای دارای بلاعوض':'اعضای دارای پس‌انداز خالص';
 await showDialog<void>(context:context,builder:(c)=>AlertDialog(
  title:Text(title),
  content:SizedBox(width:340,height:360,child:rows.isEmpty?const Center(child:Text('موردی برای نمایش وجود ندارد.')):ListView.separated(
   itemCount:rows.length,separatorBuilder:(_,__)=>const Divider(height:1),
   itemBuilder:(_,i)=>ListTile(dense:true,title:Text(rows[i]['name'] as String),trailing:Text(money((rows[i]['total'] as num).toInt(),currency),style:const TextStyle(fontWeight:FontWeight.bold))),
  )),
  actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('بستن'))],
 ));
}
Widget fundPicker()=>FutureBuilder<List<Map<String,Object?>>>(future:AppDatabase.instance.funds(),builder:(context,s){final fs=s.data??[];return DropdownButtonFormField<int>(value:fs.any((f)=>f['id']==fundId)?fundId:null,decoration:const InputDecoration(labelText:'صندوق فعال'),items:fs.map((f)=>DropdownMenuItem(value:f['id'] as int,child:Text(f['name'] as String))).toList(),onChanged:(v){if(v!=null)selectFund(v);});});}
