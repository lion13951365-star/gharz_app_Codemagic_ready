import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../data/app_database.dart';

class FundsManagementScreen extends StatefulWidget {
  const FundsManagementScreen({super.key});
  @override
  State<FundsManagementScreen> createState() => _FundsManagementScreenState();
}

class _FundsManagementScreenState extends State<FundsManagementScreen> {
  int revision = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مدیریت صندوق‌ها')),
      body: FutureBuilder<List<Map<String, Object?>>>(
        key: ValueKey(revision),
        future: AppDatabase.instance.funds(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          final funds = snapshot.data ?? [];
          if (funds.isEmpty) return const Center(child: Text('صندوق فعالی وجود ندارد.'));
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: funds.length,
            itemBuilder: (context, index) {
              final fund = funds[index];
              return Card(
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.account_balance_wallet)),
                  title: Text(fund['name'] as String),
                  subtitle: Text('${fund['currency']} • ${fund['description']}'),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') edit(fund);
                      if (value == 'archive') archive(fund);
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'edit', child: Text('ویرایش')),
                      PopupMenuItem(value: 'archive', child: Text('بایگانی')),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> edit(Map<String, Object?> fund) async {
    final name = TextEditingController(text: fund['name'] as String);
    final description = TextEditingController(text: fund['description'] as String);
    var currency = fund['currency'] as String;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('ویرایش صندوق'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'نام صندوق')),
              TextField(controller: description, decoration: const InputDecoration(labelText: 'توضیحات')),
              DropdownButtonFormField<String>(
                initialValue: currency,
                items: const [
                  DropdownMenuItem(value: 'تومان', child: Text('تومان')),
                  DropdownMenuItem(value: 'ریال', child: Text('ریال')),
                ],
                onChanged: (value) => setDialogState(() => currency = value ?? currency),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('ذخیره')),
          ],
        ),
      ),
    );
    if (confirmed == true && name.text.trim().isNotEmpty) {
      await AppDatabase.instance.updateFund(fund['id'] as int, {
        'name': name.text.trim(),
        'description': description.text.trim(),
        'currency': currency,
      });
      if (mounted) setState(() => revision++);
    }
    name.dispose();
    description.dispose();
  }

  Future<void> archive(Map<String, Object?> fund) async {
    final db = await AppDatabase.instance.database;
    final id = fund['id'] as int;
    final memberCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM members WHERE fund_id=?', [id])) ?? 0;
    final transactionCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM transactions WHERE fund_id=?', [id])) ?? 0;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('بایگانی صندوق'),
        content: Text('صندوق «${fund['name']}» بایگانی شود؟\nاعضا: $memberCount • تراکنش‌ها: $transactionCount\nاطلاعات حذف نمی‌شوند و فقط صندوق از فهرست فعال خارج می‌شود.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('بایگانی')),
        ],
      ),
    );
    if (confirmed == true) {
      await AppDatabase.instance.archiveFund(id);
      if (mounted) setState(() => revision++);
    }
  }
}
