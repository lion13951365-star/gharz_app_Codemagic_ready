import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../domain/fund_formula_catalog.dart';
import '../utils/formatters.dart';

/// First phase of formula transparency: show each existing ledger-derived
/// component, its sign and the current value without modifying source records.
class FundFormulaScreen extends StatelessWidget {
  final int fundId;
  final String currency;
  const FundFormulaScreen({super.key, required this.fundId, required this.currency});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('اجزای فرمول محاسبات صندوق')),
    body: FutureBuilder<Map<String,int>>(
      future: AppDatabase.instance.fundReconciliation(fundId),
      builder: (context, snapshot) {
        if (snapshot.hasError) return Center(child: Text('خطا در خواندن محاسبات: ${snapshot.error}'));
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final r = snapshot.data!;
        final values = <String,int>{
          'memberShares': r['shareTotal'] ?? 0,
          'memberGrants': r['grantTotal'] ?? 0,
          'miscDonations': r['miscDonations'] ?? 0,
          'memberSavings': r['memberSaving'] ?? 0,
          'auxiliaryCapital': r['personalCapital'] ?? 0,
          'miscLoans': r['miscellaneousLoanOutstanding'] ?? 0,
          'memberDebt': r['memberDebt'] ?? 0,
          'ordinaryLoanDebt': r['ordinaryLoanDebt'] ?? 0,
          'husseinzadehBalance': r['personalAvailable'] ?? 0,
          'pettyCash': r['pettyCashBalance'] ?? 0,
          'acceptedShortage': r['acceptedShortage'] ?? 0,
          'previousAcceptedShortage': 0,
          'unclaimedMoney': r['unclaimedAdjustment'] ?? 0,
        };
        return ListView(padding: const EdgeInsets.all(16), children: [
          const Card(child: Padding(padding: EdgeInsets.all(14), child: Text(
            'این صفحه اجزای فعلی محاسبه را از دفترهای ثبت‌شده نمایش می‌دهد. اعداد اینجا مستقیماً از داده‌های حسابداری خوانده می‌شوند؛ تغییر فرمول نباید موجودی واقعی بانک یا تراکنش‌ها را بازنویسی کند.',
            style: TextStyle(height: 1.6)))),
          const SizedBox(height: 8),
          ...FundFormulaCatalog.cashBalance.map((component) {
            final amount = values[component.key] ?? 0;
            final subtract = component.subtractByDefault;
            return Card(child: ListTile(
              title: Text(component.label, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(component.description + '\nنقش پیش‌فرض: ${subtract ? 'کسر از جمع' : 'افزودن به جمع'}'),
              isThreeLine: true,
              trailing: SizedBox(width: 125, child: Text(
                (subtract && amount > 0 ? '− ' : '') + money(amount.abs(), currency),
                textAlign: TextAlign.end,
                style: TextStyle(fontWeight: FontWeight.w700, color: subtract ? Colors.red : Colors.teal),
              )),
            ));
          }),
          Card(child: ListTile(
            title: const Text('موجودی حساب‌های بانکی (مرجع واقعی)', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('این رقم از حساب‌های صندوق خوانده می‌شود و با تنظیم فرمول تغییر نمی‌کند.'),
            trailing: Text(money(r['bankBalance'] ?? 0, currency), style: const TextStyle(fontWeight: FontWeight.w900)),
          )),
          Card(child: ListTile(
            title: const Text('اختلاف نهایی فعلی', style: TextStyle(fontWeight: FontWeight.bold)),
            trailing: Text(money(r['difference'] ?? 0, currency), style: TextStyle(fontWeight: FontWeight.w900, color: (r['difference'] ?? 0) == 0 ? Colors.green : Colors.red)),
          )),
        ]);
      },
    ),
  );
}
