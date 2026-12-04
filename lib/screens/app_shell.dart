import 'package:flutter/material.dart';
import '../data/app_database.dart';import '../utils/formatters.dart';import 'members_screen.dart';import 'transactions_screen.dart';import 'loans_screen.dart';import 'tools_screen.dart';import 'accounts_screen.dart';import 'miscellaneous_funds_screen.dart';
class AppShell extends StatefulWidget{const AppShell({super.key});@override State<AppShell> createState()=>_AppShellState();}
class _AppShellState extends State<AppShell>{int tab=0,revision=0;int? fundId;String currency='تومان';Future<void> reload()async{final f=await AppDatabase.instance.funds();if(!mounted)return;setState((){if(f.isNotEmpty){fundId??=f.first['id'] as int;final selected=f.firstWhere((x)=>x['id']==fundId,orElse:()=>f.first);currency=selected['currency'] as String;}revision++;});}@override void initState(){super.initState();reload();}
@override Widget build(BuildContext context){if(fundId==null)return const Scaffold(body:Center(child:CircularProgressIndicator()));final pages=[dashboard(),MembersScreen(fundId:fundId!,currency:currency,onChanged:reload),TransactionsScreen(fundId:fundId!,currency:currency,onChanged:reload),LoansScreen(fundId:fundId!,currency:currency,onChanged:reload),ToolsScreen(fundId:fundId!,onChanged:reload)];return Scaffold(appBar:AppBar(title:const Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('صندوق‌یار',style:TextStyle(fontWeight:FontWeight.w900,fontSize:21)),Text('مدیریت شفاف صندوق‌های شما',style:TextStyle(fontSize:11,color:Colors.grey))]),actions:[IconButton(onPressed:reload,icon:const Icon(Icons.refresh))]),body:IndexedStack(index:tab,children:pages),bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),destinations:const[NavigationDestination(icon:Icon(Icons.dashboard_outlined),label:'خانه'),NavigationDestination(icon:Icon(Icons.groups_outlined),label:'اعضا'),NavigationDestination(icon:Icon(Icons.receipt_long_outlined),label:'تراکنش'),NavigationDestination(icon:Icon(Icons.account_balance_outlined),label:'وام‌ها'),NavigationDestination(icon:Icon(Icons.settings_outlined),label:'ابزارها')]));}
Widget dashboard()=>FutureBuilder<Map<String,int>>(
  key:ValueKey(revision),
  future:AppDatabase.instance.fundReconciliation(fundId!),
  builder:(context,s){
    final r=s.data??{};
    final difference=r['difference']??0;
    final balanced=difference==0;
    return ListView(
      padding:const EdgeInsets.all(16),
      children:[
        fundPicker(),
        Card(child:ListTile(leading:const Icon(Icons.account_balance_wallet_outlined),title:const Text('مدیریت حساب‌های صندوق',style:TextStyle(fontWeight:FontWeight.bold)),subtitle:const Text('تعریف حساب، مشاهده موجودی و انتقال وجه'),trailing:const Icon(Icons.chevron_left),onTap:()async{await Navigator.push(context,MaterialPageRoute(builder:(_)=>AccountsScreen(fundId:fundId!,currency:currency,onChanged:reload)));})),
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
              Text(money(r['bankBalance']??0,currency),style:const TextStyle(color:Colors.white,fontSize:26,fontWeight:FontWeight.w900)),
              const Text('جمع موجودی حساب‌های فعال صندوق اصلی',style:TextStyle(color:Colors.white70,fontSize:12)),
            ],
          ),
        ),
        const SizedBox(height:14),
        Card(
          child:Padding(
            padding:const EdgeInsets.all(14),
            child:Column(
              children:[
                Row(
                  children:[
                    const Expanded(child:Text('کنترل تطبیق حساب صندوق',style:TextStyle(fontWeight:FontWeight.bold,fontSize:16))),
                    IconButton(onPressed:_editFundControl,icon:const Icon(Icons.edit_outlined),tooltip:'ویرایش موجودی کل حساب‌ها و تعدیلات'),
                  ],
                ),
                ListTile(
                  dense:true,
                  contentPadding:EdgeInsets.zero,
                  title:const Text('موجودی حساب‌های صندوق'),
                  trailing:Text(money(r['bankBalance']??0,currency),style:const TextStyle(fontWeight:FontWeight.bold)),
                ),
                ListTile(
                  dense:true,
                  contentPadding:EdgeInsets.zero,
                  title:const Text('موجودی محاسبه‌شده صندوق'),
                  trailing:Text(money(r['calculatedBalance']??0,currency),style:const TextStyle(fontWeight:FontWeight.bold)),
                ),
                const Divider(),
                ListTile(
                  contentPadding:EdgeInsets.zero,
                  leading:Icon(balanced?Icons.verified_outlined:Icons.warning_amber_rounded,color:balanced?Colors.green:Colors.deepOrange),
                  title:Text(balanced?'حساب‌ها با هم تطبیق دارند':'مغایرت حساب صندوق'),
                  subtitle:Text(balanced?'اختلاف موجودی محاسباتی و بانکی صفر است.':'اختلاف موجودی محاسباتی و بانکی'),
                  trailing:Text(money(difference.abs(),currency),style:TextStyle(fontWeight:FontWeight.w900,color:balanced?Colors.green:Colors.deepOrange)),
                ),
              ],
            ),
          ),
        ),
        Card(
          child:ExpansionTile(
            initiallyExpanded:true,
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
                  return Column(children:funds.map((f)=>ListTile(
                    leading:const Icon(Icons.account_balance_wallet_outlined),
                    title:Text(f['name'] as String),
                    subtitle:Text((f['active'] as int)==1?'برای مشاهده و مدیریت جزئیات صندوق انتخاب کنید':'بایگانی‌شده'),
                    trailing:const Icon(Icons.chevron_left),
                    onTap:()=>openMisc(initialTab:1,auxiliaryFundId:f['id'] as int),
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
          leading:const Icon(Icons.volunteer_activism,color:Colors.teal),
          title:const Text('بلاعوض‌های متفرقه'),
          subtitle:Text('شامل نذر حضرت مهدی (عج) • جمع: ${money(r['miscDonations']??0,currency)}'),
          trailing:const Icon(Icons.chevron_left),
          onTap:()=>openMisc(initialTab:0),
        )),
        Card(
          child:ExpansionTile(
            title:const Text('جزئیات فرمول محاسبه موجودی'),
            subtitle:const Text('برای بررسی دقیق اجزای حساب صندوق'),
            children:[
              ListTile(title:const Text('سهم، بلاعوض و نذر'),trailing:Text(money(r['shareGrant']??0,currency))),
              ListTile(title:const Text('پس‌انداز خالص'),trailing:Text(money(r['saving']??0,currency))),
              ListTile(title:const Text('بدهی اعضا و وام‌های جدید'),trailing:Text(money(r['memberDebt']??0,currency))),
              ListTile(title:const Text('مانده وام‌های صندوق اصلی'),trailing:Text(money(r['ordinaryLoanDebt']??0,currency))),
              ListTile(title:const Text('پول‌های بی‌صاحب / تعدیلات'),trailing:Text(money(r['unclaimedAdjustment']??0,currency))),
              const Padding(padding:EdgeInsets.fromLTRB(16,4,16,12),child:Text('فرمول: سهم و بلاعوض اعضا + وجوه بلاعوض و نذر متفرقه + پس‌انداز − بدهی اعضا − مانده وام‌های صندوق اصلی + تعدیلات.',style:TextStyle(fontSize:12,color:Colors.grey))),
            ],
          ),
        ),
        const SizedBox(height:12),
        const Text('خلاصه مالی',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
        GridView.count(
          shrinkWrap:true,
          physics:const NeverScrollableScrollPhysics(),
          crossAxisCount:2,
          childAspectRatio:1.55,
          children:[
            stat('سهم اعضا',(r['shareGrant']??0)-(r['grantTotal']??0),Icons.calendar_month),
            stat('بلاعوض اعضا',r['grantTotal']??0,Icons.volunteer_activism,onTap:()=>showMemberBalances('grant')),
            stat('وجوه بلاعوض و نذر متفرقه',r['miscDonations']??0,Icons.favorite_border,onTap:()=>openMisc(initialTab:0)),
            stat('پس‌انداز خالص',r['saving']??0,Icons.savings,onTap:()=>showMemberBalances('saving')),
            stat('کل وام‌های پرداخت‌شده تا امروز',r['totalLoansIssued']??0,Icons.trending_up),
            stat('بدهی اعضا',r['memberDebt']??0,Icons.people_alt_outlined),
            stat('مانده وام صندوق اصلی',r['ordinaryLoanDebt']??0,Icons.account_balance),
            stat('مانده وام‌های صندوق حسین‌زاده',r['auxiliaryLoanOutstanding']??0,Icons.account_balance_wallet,onTap:()=>openMisc(initialTab:1)),
          ],
        ),
      ],
    );
  },
);

Future<void> _editFundControl()async{
  final current=await AppDatabase.instance.fundControlSettings(fundId!);
  final bank=TextEditingController(text:(current['bank_balance']??0).toString());
  final unclaimed=TextEditingController(text:(current['unclaimed_adjustment']??0).toString());
  final ok=await showDialog<bool>(
    context:context,
    builder:(x)=>AlertDialog(
      title:const Text('تنظیم موجودی حساب‌ها و مبالغ کنترلی'),
      content:SingleChildScrollView(
        child:Column(
          mainAxisSize:MainAxisSize.min,
          children:[
            TextField(controller:bank,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:'موجودی حساب‌های صندوق اصلی ($currency)')),
            TextField(controller:unclaimed,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:'پول‌های بی‌صاحب / تعدیلات ($currency)')),
          ],
        ),
      ),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(x,false),child:const Text('انصراف')),
        FilledButton(onPressed:()=>Navigator.pop(x,true),child:const Text('ذخیره')),
      ],
    ),
  );
  int? parse(String value){
    var normalized=value.trim().replaceAll(',','').replaceAll('٬','').replaceAll(' ','');
    const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';
    for(var i=0;i<10;i++){normalized=normalized.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}
    return int.tryParse(normalized);
  }
  if(ok==true){
    final b=parse(bank.text),u=parse(unclaimed.text);
    if(b!=null&&u!=null&&b>=0){
      await AppDatabase.instance.saveFundControl(fundId!,bankBalance:b,unclaimedAdjustment:u,personalCapital:0);
      await reload();
    }else if(mounted){
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مقادیر واردشده معتبر نیستند.')));
    }
  }
  bank.dispose();unclaimed.dispose();
}
Future<void> openMisc({int initialTab=0,int? auxiliaryFundId,bool showAllLoans=false})async{
  await Navigator.push(context,MaterialPageRoute(builder:(_)=>MiscellaneousFundsScreen(
    fundId:fundId!,currency:currency,onChanged:reload,
    initialTab:initialTab,initialAuxiliaryFundId:auxiliaryFundId,initialShowAllLoans:showAllLoans,
  )));
  await reload();
}
Widget stat(String label,int value,IconData icon,{VoidCallback? onTap})=>Card(child:InkWell(onTap:onTap,borderRadius:BorderRadius.circular(18),child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[Icon(icon,color:Theme.of(context).colorScheme.primary),Text(money(value,currency),style:const TextStyle(fontWeight:FontWeight.bold),maxLines:1,overflow:TextOverflow.ellipsis),Row(children:[Expanded(child:Text(label,style:const TextStyle(color:Colors.grey,fontSize:12))),if(onTap!=null)const Icon(Icons.chevron_left,size:17,color:Colors.grey)])]))));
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
Widget fundPicker()=>FutureBuilder<List<Map<String,Object?>>>(future:AppDatabase.instance.funds(),builder:(context,s){final fs=s.data??[];return DropdownButtonFormField<int>(value:fundId,decoration:const InputDecoration(labelText:'صندوق فعال'),items:fs.map((f)=>DropdownMenuItem(value:f['id'] as int,child:Text(f['name'] as String))).toList(),onChanged:(v){if(v!=null)setState((){fundId=v;currency=fs.firstWhere((f)=>f['id']==v)['currency'] as String;revision++;});});});}
