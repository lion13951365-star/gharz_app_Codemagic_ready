import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../utils/formatters.dart';

class UnclaimedMoneyScreen extends StatefulWidget {
  final int fundId;
  final String currency;
  final VoidCallback onChanged;
  const UnclaimedMoneyScreen({super.key, required this.fundId, required this.currency, required this.onChanged});
  @override State<UnclaimedMoneyScreen> createState() => _UnclaimedMoneyScreenState();
}

class _UnclaimedMoneyScreenState extends State<UnclaimedMoneyScreen> {
  final unclaimedController = TextEditingController();
  final deficitController = TextEditingController();
  bool loading = true;
  bool saving = false;
  int currentUnclaimed = 0;
  int currentDeficit = 0;
  @override void initState() { super.initState(); load(); }
  @override void dispose() { unclaimedController.dispose(); deficitController.dispose(); super.dispose(); }

  Future<void> load() async {
    final settings = await AppDatabase.instance.fundControlSettings(widget.fundId);
    if (!mounted) return;
    currentUnclaimed = settings['unclaimed_adjustment'] ?? 0;
    currentDeficit = settings['fund_deficit'] ?? 0;
    unclaimedController.text = currentUnclaimed.toString();
    deficitController.text = currentDeficit.toString();
    setState(() => loading = false);
  }

  int? parseAmount(String input) {
    var value = input.trim().replaceAll(',', '').replaceAll('٬', '').replaceAll(' ', '');
    const persian = '۰۱۲۳۴۵۶۷۸۹', arabic = '٠١٢٣٤٥٦٧٨٩', english = '0123456789';
    for (var i = 0; i < 10; i++) { value = value.replaceAll(persian[i], english[i]).replaceAll(arabic[i], english[i]); }
    return int.tryParse(value);
  }

  Future<void> save() async {
    final unclaimed = parseAmount(unclaimedController.text);
    final deficit = parseAmount(deficitController.text);
    if (unclaimed == null || deficit == null || unclaimed < 0 || deficit < 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('هر دو مبلغ باید عدد صحیح و غیرمنفی باشند. کسری و پول بی‌صاحب در دو قسمت جدا ثبت می‌شوند.')));
      return;
    }
    setState(() => saving = true);
    try {
      await AppDatabase.instance.saveUnclaimedAdjustment(widget.fundId, unclaimed);
      await AppDatabase.instance.saveFundDeficit(widget.fundId, deficit);
      if (!mounted) return;
      setState(() { currentUnclaimed = unclaimed; currentDeficit = deficit; saving = false; });
      widget.onChanged();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعدیلات تراز صندوق ذخیره شد.')));
    } catch (error) {
      if (!mounted) return;
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ذخیره تغییرات انجام نشد: $error')));
    }
  }

  Widget amountCard(String title, int amount, IconData icon) => Card(
    child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [
      Icon(icon, size: 30, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(color: Colors.grey)), const SizedBox(height: 5),
        Text(money(amount, widget.currency), style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
      ])),
    ])),
  );

  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('کسری و پول‌های بی‌صاحب')),
    body: loading ? const Center(child: CircularProgressIndicator()) : ListView(padding: const EdgeInsets.all(16), children: [
      amountCard('پول‌های بی‌صاحب فعلی', currentUnclaimed, Icons.help_outline),
      amountCard('کسری فعلی صندوق', currentDeficit, Icons.money_off_csred_outlined),
      const SizedBox(height: 10),
      TextField(controller: unclaimedController, keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: 'مبلغ پول‌های بی‌صاحب (${widget.currency})', helperText: 'فقط وجه مثبتِ موجود که هنوز صاحبش مشخص نشده است.', border: const OutlineInputBorder())),
      const SizedBox(height: 14),
      TextField(controller: deficitController, keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: 'مبلغ کسری صندوق (${widget.currency})', helperText: 'مبلغی که طبق محاسبات باید در صندوق باشد، اما در موجودی واقعی وجود ندارد.', border: const OutlineInputBorder())),
      const SizedBox(height: 12),
      const Card(child: Padding(padding: EdgeInsets.all(14), child: Text(
        'این دو مبلغ مستقل از هم هستند و فقط برای تطبیق تراز صندوق استفاده می‌شوند. پول بی‌صاحب از موجودی واقعی کسر می‌شود و کسری صندوق به آن اضافه می‌شود تا با مانده محاسباتی مقایسه شود. هیچ‌کدام موجودی حساب‌های بانکی یا گردش واقعی آن‌ها را تغییر نمی‌دهند. واریز یا برداشت واقعی باید جداگانه در مدیریت حساب‌ها ثبت شود.',
        style: TextStyle(color: Colors.grey, height: 1.7)))),
      const SizedBox(height: 18),
      FilledButton.icon(onPressed: saving ? null : save,
        icon: saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
        label: const Text('ذخیره تغییرات')),
    ]),
  );
}
