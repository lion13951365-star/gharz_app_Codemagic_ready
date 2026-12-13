import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../utils/formatters.dart';
import '../utils/jalali_date_picker.dart';

class FundSettingsScreen extends StatefulWidget {
  final int fundId;
  const FundSettingsScreen({super.key, required this.fundId});
  @override
  State<FundSettingsScreen> createState() => _FundSettingsScreenState();
}

class _FundSettingsScreenState extends State<FundSettingsScreen> {
  final share = TextEditingController();
  final target = TextEditingController();
  final cap = TextEditingController();
  final multiplier = TextEditingController();
  final entryFee = TextEditingController();
  bool entryFeeEnabled = false;
  DateTime shareEffectiveFrom = DateTime.now();
  int months = 12;
  String period = 'monthly';
  bool grantCounts = false, loading = true;

  @override
  void initState() { super.initState(); load(); }
  @override
  void dispose() { share.dispose(); target.dispose(); cap.dispose(); multiplier.dispose(); entryFee.dispose(); super.dispose(); }

  Future<void> load() async {
    final db = await AppDatabase.instance.database;
    final f = (await db.query('funds', where: 'id = ?', whereArgs: [widget.fundId])).first;
    share.text = groupedNumber((f['share_amount'] as num?)?.toInt()??0);
    shareEffectiveFrom = DateTime.tryParse((f['share_effective_from'] as String?) ?? '') ?? DateTime.now();
    target.text = groupedNumber((f['score_target'] as num?)?.toInt()??0);
    cap.text = groupedNumber((f['loan_cap'] as num?)?.toInt()??0);
    multiplier.text = '${f['loan_multiplier']}';
    months = f['score_lookback'] as int;
    period = f['share_period'] as String;
    grantCounts = (f['grant_counts_saving'] as int) == 1;
    entryFeeEnabled = (f['membership_entry_fee_enabled'] as num?)?.toInt() == 1;
    entryFee.text = groupedNumber((f['membership_entry_fee_amount'] as num?)?.toInt() ?? 5000);
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(title: const Text('تنظیمات صندوق')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: share, inputFormatters:[ThousandsSeparatorInputFormatter()], keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مبلغ سهم ماهانه اعضا')),
        ListTile(contentPadding: EdgeInsets.zero,title: const Text('تاریخ شروع اجرای مبلغ جدید'),subtitle: Text(jalali(shareEffectiveFrom)),trailing: const Icon(Icons.calendar_month),onTap: () async { final picked = await showJalaliDatePicker(context: context, initialDate: shareEffectiveFrom, firstDate: DateTime(2000), lastDate: DateTime(2100)); if (picked != null) setState(() => shareEffectiveFrom = picked); }),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: period,
          decoration: const InputDecoration(labelText: 'دوره پرداخت سهم'),
          items: const [DropdownMenuItem(value: 'monthly', child: Text('ماهانه'))],
          onChanged: (v) => setState(() => period = v ?? 'monthly'),
        ),
        const SizedBox(height: 22),
        const Text('روش محاسبه امتیاز وام', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text('۸۵٪ سرمایه مؤثر و مدت نگهداری'),
            Text('۷٫۵٪ نظم پرداخت سهم'),
            Text('۷٫۵٪ خوش‌حسابی بازپرداخت وام'),
            SizedBox(height: 8),
            Text('سهم و پس‌انداز به یک اندازه سرمایه عضو محسوب می‌شوند. مانده وام از مجموع آن‌ها کسر می‌شود؛ سپس میانگین سرمایه مؤثر بر اساس مدت نگهداری در دوره ارزیابی محاسبه می‌شود.', style: TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ))),
        const SizedBox(height: 10),
        DropdownButtonFormField<int>(
          value: months,
          decoration: const InputDecoration(labelText: 'مدت دوره ارزیابی سرمایه'),
          items: const [
            DropdownMenuItem(value: 3, child: Text('۳ ماه')),
            DropdownMenuItem(value: 6, child: Text('۶ ماه')),
            DropdownMenuItem(value: 12, child: Text('۱۲ ماه')),
            DropdownMenuItem(value: 18, child: Text('۱۸ ماه')),
            DropdownMenuItem(value: 24, child: Text('۲۴ ماه')),
          ],
          onChanged: (v) => setState(() => months = v ?? 12),
        ),
        TextField(controller: target, inputFormatters:[ThousandsSeparatorInputFormatter()], keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'هدف میانگین سرمایه مؤثر', helperText: 'رسیدن به این مبلغ در کل دوره، امتیاز بخش سرمایه را کامل می‌کند.')),
        TextField(controller: multiplier, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'ضریب تبدیل سرمایه مؤثر به وام', helperText: 'مثلاً ۳ یعنی مبنای وام تا ۳ برابر میانگین سرمایه مؤثر است.')),
        TextField(controller: cap, inputFormatters:[ThousandsSeparatorInputFormatter()], keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سقف نهایی وام (صفر = بدون سقف)')),
        SwitchListTile(value: grantCounts, onChanged: (v) => setState(() => grantCounts = v), title: const Text('احتساب مبالغ بلاعوض در سرمایه عضو'), contentPadding: EdgeInsets.zero),
        const SizedBox(height: 18),
        const Text('هزینه ورودی عضویت و تنخواه', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        SwitchListTile(value: entryFeeEnabled, onChanged: (v) => setState(() => entryFeeEnabled = v), title: const Text('فعال بودن هزینه ورودی اعضا'), subtitle: const Text('این تنظیم فقط برای همین صندوق اعمال می‌شود.'), contentPadding: EdgeInsets.zero),
        TextField(controller: entryFee, enabled: entryFeeEnabled, inputFormatters:[ThousandsSeparatorInputFormatter()], keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مبلغ هزینه ورودی (تومان)', helperText: 'فقط یک‌بار از اولین واریزی عضو کسر و به تنخواه منتقل می‌شود.')),
        const SizedBox(height: 12),
        FilledButton(onPressed: save, child: const Text('ذخیره تنظیمات')),
      ]),
    );
  }

  int _parseAmount(String value) {
    var raw=value.replaceAll(',','').replaceAll('٬','').replaceAll(' ','').trim();
    const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';
    for(var i=0;i<10;i++){raw=raw.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}
    return int.tryParse(raw)??0;
  }

  Future<void> save() async {
    final db = await AppDatabase.instance.database;
    await AppDatabase.instance.setFundShareRate(widget.fundId, _parseAmount(share.text), shareEffectiveFrom);
    await db.update('funds', {
      'share_period': period,
      'score_target': _parseAmount(target.text),
      'loan_cap': _parseAmount(cap.text),
      'loan_multiplier': double.tryParse(multiplier.text) ?? 1,
      'score_lookback': months,
      'grant_counts_saving': grantCounts ? 1 : 0,
      'membership_entry_fee_enabled': entryFeeEnabled ? 1 : 0,
      'membership_entry_fee_amount': _parseAmount(entryFee.text),
    }, where: 'id = ?', whereArgs: [widget.fundId]);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تنظیمات ذخیره شد.')));
      Navigator.pop(context, true);
    }
  }
}
