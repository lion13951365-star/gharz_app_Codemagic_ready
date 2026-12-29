import 'dart:async';
import 'package:flutter/material.dart';
import '../data/app_database.dart';

class GlobalAppControls {
  static final ValueNotifier<bool> visible = ValueNotifier<bool>(false);
  static final ValueNotifier<int> selectedTab = ValueNotifier<int>(0);
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  static Future<void> Function()? refresh;
  static Future<void> Function()? refreshCurrent;
  static final ValueNotifier<int> dataRevision = ValueNotifier<int>(0);
  static final ValueNotifier<bool> hasUnsavedChanges = ValueNotifier<bool>(false);
}

class GlobalUndoBar extends StatefulWidget {
  const GlobalUndoBar({super.key});

  @override
  State<GlobalUndoBar> createState() => _GlobalUndoBarState();
}

class _GlobalUndoBarState extends State<GlobalUndoBar> {
  bool _busy = false;
  Timer? _dirtyCheckTimer;

  @override
  void initState() {
    super.initState();
    _syncDirtyState();
    // SQLite history is written by triggers from many different screens;
    // poll it while the toolbar stays mounted so the save color updates
    // without waiting for navigation/reload callbacks.
    _dirtyCheckTimer = Timer.periodic(const Duration(milliseconds: 350), (_) => _syncDirtyState());
  }

  Future<void> _syncDirtyState() async {
    try {
      final db = await AppDatabase.instance.database;
      final rows = await db.query('operation_history', columns: ['id'], where: 'is_saved=0', limit: 1);
      final dirty = rows.isNotEmpty;
      if (GlobalAppControls.hasUnsavedChanges.value != dirty) {
        GlobalAppControls.hasUnsavedChanges.value = dirty;
      }
    } catch (_) {
      // Keep the last known state if the database is temporarily unavailable.
    }
  }

  @override
  void dispose() {
    _dirtyCheckTimer?.cancel();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await AppDatabase.instance.saveDraftChanges();
      GlobalAppControls.hasUnsavedChanges.value = false;
      await GlobalAppControls.refresh?.call();
      if (!mounted) return;
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text('ذخیره انجام نشد: $error')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _discard() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('لغو تغییرات ذخیره‌نشده؟'),
        content: const Text('تمام تغییرات از آخرین ذخیره حذف می‌شود و اطلاعات ذخیره‌شده قبلی باقی می‌ماند.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ادامه کار')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('لغو تغییرات')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await AppDatabase.instance.discardDraftChanges();
      GlobalAppControls.hasUnsavedChanges.value = false;
      // Discard replaces the working database file; notify every open screen so
      // loan/member/transaction widgets cannot keep stale in-memory rows.
      GlobalAppControls.dataRevision.value++;
      await GlobalAppControls.refresh?.call();
      if (!mounted) return;
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text('لغو تغییرات انجام نشد: $error')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _undo() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final db = await AppDatabase.instance.database;
      final rows = await db.query(
        'app_settings',
        where: 'key=?',
        whereArgs: ['last_selected_fund_id'],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('صندوق انتخاب‌شده مشخص نیست.');
      final fundId = int.tryParse((rows.first['value'] ?? '').toString());
      if (fundId == null) throw StateError('شناسهٔ صندوق معتبر نیست.');

      await AppDatabase.instance.undoGlobalOperation(fundId);
      if (!mounted) return;
      // Successful Undo is intentionally silent; errors are still reported.
      GlobalAppControls.dataRevision.value++;
      await GlobalAppControls.refreshCurrent?.call();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('بازگشت انجام نشد: $error')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _redo() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final db = await AppDatabase.instance.database;
      final rows = await db.query('app_settings', where: 'key=?', whereArgs: ['last_selected_fund_id'], limit: 1);
      if (rows.isEmpty) throw StateError('صندوق انتخاب‌شده مشخص نیست.');
      final fundId = int.tryParse((rows.first['value'] ?? '').toString());
      if (fundId == null) throw StateError('شناسهٔ صندوق معتبر نیست.');
      final message = await AppDatabase.instance.redoGlobalOperation(fundId);
      if (!mounted) return;
      GlobalAppControls.dataRevision.value++;
      // Always show the database result: previously a no-op (empty redo stack)
      // looked exactly like a broken button because the success path was silent.
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
      try {
        // Screen-level listeners refresh the open view. Do not reload AppShell,
        // because its keyed page tree would destroy nested detail/navigation state.
      } catch (refreshError) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('عملیات انجام مجدد شد، اما تازه‌سازی صفحه خطا داشت: $refreshError')));
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text('انجام مجدد نشد: $error')));
    } finally {
      if (mounted) setState(() => _busy = false);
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
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: Theme.of(context).dividerColor.withOpacity(.35)),
          ),
        ),
        child: SizedBox(
          height: 38,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const SizedBox(width: 2),
              IconButton(
                tooltip: 'ذخیره همه تغییرات',
                onPressed: _busy ? null : _save,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                padding: EdgeInsets.zero,
                icon: ValueListenableBuilder<bool>(valueListenable: GlobalAppControls.hasUnsavedChanges, builder: (context, dirty, _) => Icon(Icons.save_outlined, size: 25, color: dirty ? Colors.red : Colors.green)),
              ),
              IconButton(
                tooltip: 'لغو تغییرات ذخیره‌نشده',
                onPressed: _busy ? null : _discard,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.delete_sweep_outlined, size: 25),
              ),
              FilledButton.tonal(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _busy ? null : _undo,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  _busy
                      ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.8))
                      : const Icon(Icons.undo, size: 14),
                  const SizedBox(width: 3),
                  const Text('بازگشت', style: TextStyle(fontSize: 11)),
                ]),
              ),
              FilledButton.tonal(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _busy ? null : _redo,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.redo, size: 14),
                  const SizedBox(width: 3),
                  const Text('انجام مجدد', style: TextStyle(fontSize: 11)),
                ]),
              ),
            ],
          ),
        )      ),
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
