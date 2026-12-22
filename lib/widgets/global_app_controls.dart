import 'package:flutter/material.dart';
import '../data/app_database.dart';

class GlobalAppControls {
  static final ValueNotifier<bool> visible = ValueNotifier<bool>(false);
  static final ValueNotifier<int> selectedTab = ValueNotifier<int>(0);
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  static Future<void> Function()? refresh;
}

class GlobalUndoBar extends StatelessWidget {
  const GlobalUndoBar({super.key});

  Future<void> _undo(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('بازگشت آخرین ثبت'),
        content: const Text('آخرین ثبت صندوق برگردانده شود؟ اثر آن روی دفتر، حساب و در صورت ارتباط، مانده وام و اقساط نیز اصلاح می‌شود.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')),
          FilledButton.icon(onPressed: () => Navigator.pop(dialogContext, true), icon: const Icon(Icons.undo), label: const Text('بازگشت ثبت')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      final db = await AppDatabase.instance.database;
      final rows = await db.query('app_settings', where: 'key=?', whereArgs: ['last_selected_fund_id'], limit: 1);
      if (rows.isEmpty) throw StateError('صندوق انتخاب‌شده مشخص نیست.');
      final fundId = int.tryParse((rows.first['value'] ?? '').toString());
      if (fundId == null) throw StateError('شناسهٔ صندوق معتبر نیست.');
      final message = await AppDatabase.instance.undoLatestEntry(fundId);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      await GlobalAppControls.refresh?.call();
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('بازگشت انجام نشد: $error')));
    }
  }

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    child: SafeArea(
      bottom: false,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor.withOpacity(.35)))),
        child: Row(
          children: [
            const Icon(Icons.history, size: 18),
            const SizedBox(width: 8),
            const Expanded(child: Text('بازگشت آخرین ثبت', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
            TextButton.icon(onPressed: () => _undo(context), icon: const Icon(Icons.undo, size: 18), label: const Text('بازگشت')),
          ],
        ),
      ),
    ),
  );
}

class GlobalNavigationBar extends StatelessWidget {
  const GlobalNavigationBar({super.key});

  void _select(int value) {
    GlobalAppControls.selectedTab.value = value;
    GlobalAppControls.navigatorKey.currentState?.popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: GlobalAppControls.selectedTab,
    builder: (context, tab, _) => NavigationBar(
      selectedIndex: tab,
      onDestinationSelected: _select,
      destinations: const [
        NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'خانه'),
        NavigationDestination(icon: Icon(Icons.groups_outlined), label: 'اعضا'),
        NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'تراکنش'),
        NavigationDestination(icon: Icon(Icons.account_balance_outlined), label: 'وام‌ها'),
        NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'ابزارها'),
      ],
    ),
  );
}
