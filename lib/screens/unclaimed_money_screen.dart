import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../utils/formatters.dart';

class UnclaimedMoneyScreen extends StatefulWidget {
  final int fundId;
  final String currency;
  final VoidCallback onChanged;
  const UnclaimedMoneyScreen({super.key, required this.fundId, required this.currency, required this.onChanged});

  @override
  State<UnclaimedMoneyScreen> createState() => _UnclaimedMoneyScreenState();
}

class _UnclaimedMoneyScreenState extends State<UnclaimedMoneyScreen> {
  final amountController = TextEditingController();
  bool loading = true;
  bool saving = false;
  int currentAmount = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    amountController.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final settings = await AppDatabase.instance.fundControlSettings(widget.fundId);
    if (!mounted) return;
    currentAmount = settings['unclaimed_adjustment'] ?? 0;
    amountController.text = currentAmount.toString();
    setState(() => loading = false);
  }

  int? parseAmount(String input) {
    var value = input.trim().replaceAll(',', '').replaceAll('٬', '').replaceAll(' ', '');
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    const english = '0123456789';
    for (var i = 0; i < 10; i++) {
      value = value.replaceAll(persian[i], english[i]).replaceAll(arabic[i], english[i]);
    }
    return int.tryParse(value);
  }

  Future<void> save() async {
    final amount = parseAmount(amountController.text);
    if (amount == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('مبلغ واردشده معتبر نیست.')));
      return;
    }
    setState(() => saving = true);
    try {
      await AppDatabase.instance.saveUnclaimedAdjustment(widget.fundId, amount);
      if (!mounted) return;
      setState(() {
        currentAmount = amount;
        saving = false;
      });
      widget.onChanged();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('مبلغ پول‌های بی‌صاحب ذخیره شد.')));
    } catch (error) {
      if (!mounted) return;
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ذخیره مبلغ انجام نشد: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('پول‌های بی‌صاحب')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('مبلغ فعلی ثبت‌شده', style: TextStyle(color: Colors.grey)),
                        const SizedBox(height: 8),
                        Text(money(currentAmount, widget.currency), style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w900)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: amountController,
                  keyboardType: const TextInputType.numberWithOptions(signed: true),
                  inputFormatters: [ThousandsSeparatorInputFormatter()],
                  decoration: InputDecoration(
                    labelText: 'مبلغ پول‌های بی‌صاحب (${widget.currency})',
                    helperText: 'برای مبلغ منفی، علامت منفی را هم وارد کن.',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(14),
                    child: Text(
                      'این مبلغ فقط در محاسبات و تراز مالی صندوق به‌عنوان «پول‌های بی‌صاحب» لحاظ می‌شود. تغییر آن، موجودی افتتاحیه حساب‌ها یا تراکنش‌ها و مبالغ اعضا را ویرایش نمی‌کند.',
                      style: TextStyle(color: Colors.grey, height: 1.6),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: saving ? null : save,
                  icon: saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
                  label: const Text('ذخیره تغییرات'),
                ),
              ],
            ),
    );
  }
}
