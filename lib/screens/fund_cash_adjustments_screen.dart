import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../utils/formatters.dart';

class FundCashAdjustmentsScreen extends StatefulWidget {
  final int fundId;
  final String currency;
  final VoidCallback onChanged;
  const FundCashAdjustmentsScreen({super.key, required this.fundId, required this.currency, required this.onChanged});

  @override
  State<FundCashAdjustmentsScreen> createState() => _FundCashAdjustmentsScreenState();
}

class _FundCashAdjustmentsScreenState extends State<FundCashAdjustmentsScreen> {
  int revision = 0;

  int parseAmount(String value) {
    var raw = value.replaceAll(',', '').replaceAll('٬', '').replaceAll(' ', '').trim();
    const fa = '۰۱۲۳۴۵۶۷۸۹', ar = '٠١٢٣٤٥٦٧٨٩', en = '0123456789';
    for (var i = 0; i < 10; i++) {
      raw = raw.replaceAll(fa[i], en[i]).replaceAll(ar[i], en[i]);
    }
    return int.tryParse(raw) ?? 0;
  }

  Future<void> refresh() async {
    if (mounted) setState(() => revision++);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('پول بی‌صاحب و کسری صندوق')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: chooseType,
      icon: const Icon(Icons.add),
      label: const Text('ثبت مورد جدید'),
    ),
    body: FutureBuilder<Map<String, int>>(
      key: ValueKey(revision),
      future: AppDatabase.instance.fundCashAdjustmentTotals(widget.fundId),
      builder: (context, snapshot) {
        final totals = snapshot.data ?? const {'unclaimed': 0, 'shortage': 0};
        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
          children: [
            Card(child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.add_circle_outline, color: Colors.green)),
              title: const Text('پول بی‌صاحب', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('به موجودی نقدی محاسباتی صندوق اضافه می‌شود؛ موجودی حساب بانکی را مستقیماً تغییر نمی‌دهد.'),
              trailing: Text(money(totals['unclaimed'] ?? 0, widget.currency), style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
            )),
            section('unclaimed', 'جزئیات پول‌های بی‌صاحب', Colors.green),
            const SizedBox(height: 12),
            Card(child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.remove_circle_outline, color: Colors.red)),
              title: const Text('کسری صندوق', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('از موجودی نقدی محاسباتی صندوق کسر می‌شود؛ موجودی حساب بانکی را مستقیماً تغییر نمی‌دهد.'),
              trailing: Text(money(totals['shortage'] ?? 0, widget.currency), style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
            )),
            section('shortage', 'جزئیات کسری‌های صندوق', Colors.red),
          ],
        );
      },
    ),
  );

  Widget section(String type, String title, Color color) => FutureBuilder<List<Map<String, Object?>>>(
    future: AppDatabase.instance.fundCashAdjustments(widget.fundId, type: type),
    builder: (context, snapshot) {
      final rows = snapshot.data ?? const <Map<String, Object?>>[];
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Padding(padding: EdgeInsets.all(14), child: LinearProgressIndicator());
      }
      return Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontWeight: FontWeight.bold, color: color)),
              const Divider(),
              if (rows.isEmpty)
                const Padding(padding: EdgeInsets.all(12), child: Text('هنوز موردی ثبت نشده است.', style: TextStyle(color: Colors.grey)))
              else
                ...rows.map((row) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text((row['title'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${jalali(DateTime.tryParse((row['date'] ?? '').toString()) ?? DateTime.now())}${(row['note'] ?? '').toString().trim().isEmpty ? '' : '\n${row['note']}'}'),
                  isThreeLine: (row['note'] ?? '').toString().trim().isNotEmpty,
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(money((row['amount'] as num).toInt(), widget.currency), style: TextStyle(fontWeight: FontWeight.bold, color: color)),
                    PopupMenuButton<String>(
                      onSelected: (action) async {
                        if (action == 'edit') {
                          await edit(type, row: row);
                        } else if (action == 'delete') {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: const Text('حذف مورد'),
                              content: Text('«${row['title']}» حذف شود؟'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('انصراف')),
                                FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حذف')),
                              ],
                            ),
                          );
                          if (confirmed == true) {
                            await AppDatabase.instance.deleteFundCashAdjustment((row['id'] as num).toInt());
                            await refresh();
                          }
                        }
                      },
                      itemBuilder: (c) => const [
                        PopupMenuItem(value: 'edit', child: Text('ویرایش')),
                        PopupMenuItem(value: 'delete', child: Text('حذف')),
                      ],
                    ),
                  ]),
                  onTap: () => edit(type, row: row),
                )),
            ],
          ),
        ),
      );
    },
  );

  Future<void> chooseType() async {
    final type = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(child: Wrap(children: [
        ListTile(leading: const Icon(Icons.add_circle_outline, color: Colors.green), title: const Text('ثبت پول بی‌صاحب'), onTap: () => Navigator.pop(c, 'unclaimed')),
        ListTile(leading: const Icon(Icons.remove_circle_outline, color: Colors.red), title: const Text('ثبت کسری صندوق'), onTap: () => Navigator.pop(c, 'shortage')),
      ])),
    );
    if (type != null) await edit(type);
  }

  Future<void> edit(String type, {Map<String, Object?>? row}) async {
    final title = TextEditingController(text: (row?['title'] ?? '').toString());
    final amount = TextEditingController(text: groupedNumber((row?['amount'] as num?)?.toInt() ?? 0));
    final note = TextEditingController(text: (row?['note'] ?? '').toString());
    var date = DateTime.tryParse((row?['date'] ?? '').toString()) ?? DateTime.now();
    final isUnclaimed = type == 'unclaimed';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(row == null ? (isUnclaimed ? 'ثبت پول بی‌صاحب' : 'ثبت کسری صندوق') : 'ویرایش مورد'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, decoration: const InputDecoration(labelText: 'عنوان / شرح مورد')),
            TextField(controller: amount, keyboardType: TextInputType.number, inputFormatters: [ThousandsSeparatorInputFormatter()], decoration: InputDecoration(labelText: 'مبلغ (${widget.currency})')),
            TextField(controller: note, minLines: 2, maxLines: 3, decoration: const InputDecoration(labelText: 'توضیحات تکمیلی')),
            TextButton.icon(
              onPressed: () async {
                final picked = await showDatePicker(context: dialogContext, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100));
                if (picked != null) setDialogState(() => date = picked);
              },
              icon: const Icon(Icons.calendar_month),
              label: Text('تاریخ: ${jalali(date)}'),
            ),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('ذخیره')),
          ],
        ),
      ),
    );
    final value = parseAmount(amount.text);
    if (ok == true) {
      if (title.text.trim().isEmpty || value <= 0) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('عنوان و مبلغ معتبر وارد کنید.')));
      } else {
        if (row == null) {
          await AppDatabase.instance.addFundCashAdjustment(fundId: widget.fundId, type: type, amount: value, date: date, title: title.text, note: note.text);
        } else {
          await AppDatabase.instance.updateFundCashAdjustment((row['id'] as num).toInt(), type: type, amount: value, date: date, title: title.text, note: note.text);
        }
        await refresh();
      }
    }
    title.dispose();
    amount.dispose();
    note.dispose();
  }
}
