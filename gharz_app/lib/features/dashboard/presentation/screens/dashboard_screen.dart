import 'package:flutter/material.dart';
import '../../../../core/models/app_notification.dart';
import '../../../../core/models/payment_receipt.dart';
import '../../../../core/models/installment.dart';
import '../../../../core/models/transaction.dart';
import '../../../../core/state/app_state.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/section_title.dart';
import '../../../../core/widgets/soft_card.dart';
import '../../../account/presentation/screens/account_screen.dart';
import '../../../loans/presentation/screens/loans_screen.dart';
import '../../../manager/presentation/screens/manager_dashboard_screen.dart';
import '../../../profile/presentation/screens/profile_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int index = 0;
  final app = appState;

  @override
  void initState() { super.initState(); app.addListener(_refresh); }
  @override
  void dispose() { app.removeListener(_refresh); super.dispose(); }
  void _refresh() => mounted ? setState(() {}) : null;

  List<Widget> get pages => app.managerMode
      ? const [ManagerDashboardScreen(), LoansScreen(), AccountScreen(), ProfileScreen()]
      : const [_HomeTab(), LoansScreen(), AccountScreen(), ProfileScreen()];

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: SafeArea(child: AnimatedSwitcher(duration: const Duration(milliseconds: 220), child: pages[index])),
          bottomNavigationBar: NavigationBar(
            selectedIndex: index,
            onDestinationSelected: (value) => setState(() => index = value),
            destinations: [
              NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home_rounded), label: app.managerMode ? 'مدیریت' : 'خانه'),
              const NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet_rounded), label: 'وام‌ها'),
              const NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long_rounded), label: 'حساب'),
              const NavigationDestination(icon: Icon(Icons.person_outline_rounded), selectedIcon: Icon(Icons.person_rounded), label: 'من'),
            ],
          ),
        ),
      );
}

class _HomeTab extends StatelessWidget {
  const _HomeTab();

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: appState,
        builder: (context, _) => CustomScrollView(
          key: const ValueKey('home'),
          physics: const BouncingScrollPhysics(),
          slivers: [
    SliverPadding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 28), sliver: SliverList(delegate: SliverChildListDelegate([
      const _Header(), const SizedBox(height: 18), const _BalanceCard(), const SizedBox(height: 22),
      SectionTitle(title: 'قسط بعدی', action: 'مشاهده وام‌ها', onAction: () {}), const SizedBox(height: 10), const _NextInstallmentCard(),
      const SizedBox(height: 22), const SectionTitle(title: 'دسترسی سریع'), const SizedBox(height: 12), const _QuickActions(),
      const SizedBox(height: 24), SectionTitle(title: 'آخرین فعالیت‌ها', action: 'همه', onAction: () {}), const SizedBox(height: 10), const _ActivityList(),
    ]))),
          ],
        ),
      );
}

class _Header extends StatelessWidget { const _Header(); @override Widget build(BuildContext context) => Row(children: [
  Container(width: 48, height: 48, decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(17)), child: const Icon(Icons.eco_rounded, color: AppColors.primary, size: 26)),
  const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('سلام، ${appState.currentMemberName} 👋', style: const TextStyle(fontSize: 15, color: AppColors.muted)), const SizedBox(height: 3), const Text('صندوق همدلی', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: AppColors.ink))])),
  Stack(children: [IconButton(onPressed: () => _showNotifications(context), icon: const Icon(Icons.notifications_none_rounded, size: 28)), if (appState.unreadNotificationCount > 0) Positioned(right: 11, top: 10, child: Container(width: 7, height: 7, decoration: const BoxDecoration(color: AppColors.danger, shape: BoxShape.circle)))])
]); }

void _showNotifications(BuildContext context) {
  final items = List.of(appState.visibleNotifications);
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Expanded(child: Text('اعلان‌ها', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),
              if (items.isNotEmpty)
                TextButton(onPressed: () async { await appState.markAllNotificationsRead(); if (context.mounted) Navigator.pop(context); }, child: const Text('خوانده شد')),
            ]),
            const SizedBox(height: 8),
            if (items.isEmpty)
              const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: Text('اعلان جدیدی ندارید.')))
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, index) {
                    final item = items[index];
                    final icon = item.type == NotificationType.payment
                        ? Icons.payments_outlined
                        : item.type == NotificationType.loan
                            ? Icons.request_quote_outlined
                            : item.type == NotificationType.reminder
                                ? Icons.event_available_outlined
                                : Icons.info_outline_rounded;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: item.read ? AppColors.surface : AppColors.primarySoft,
                        child: Icon(icon, color: AppColors.primary),
                      ),
                      title: Text(item.title, style: TextStyle(fontSize: 12, fontWeight: item.read ? FontWeight.w600 : FontWeight.w900)),
                      subtitle: Text(item.message, style: const TextStyle(fontSize: 10, height: 1.6, color: AppColors.muted)),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    ),
  );
}


class _BalanceCard extends StatelessWidget {
  const _BalanceCard();

  @override
  Widget build(BuildContext context) {
    final state = appState;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFFF0F8F0), Color(0xFFDDEFE4)],
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFD8EBDD)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x143B6B57),
            blurRadius: 28,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.account_balance_rounded, color: AppColors.primary, size: 20),
              const SizedBox(width: 8),
              const Text('موجودی حساب من', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600)),
              const Spacer(),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: state.toggleBalanceVisibility,
                icon: Icon(
                  state.balanceVisible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  size: 20,
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            state.balanceVisible ? _money(state.balance) : '••••••••',
            style: const TextStyle(fontSize: 31, fontWeight: FontWeight.w900, letterSpacing: -.5, color: AppColors.ink),
          ),
          const SizedBox(height: 2),
          const Text('تومان', style: TextStyle(fontSize: 13, color: AppColors.muted)),
          const SizedBox(height: 18),
          Row(
            children: [
              _MiniStat(title: 'پس‌انداز', value: _money(state.totalSavings)),
              Container(width: 1, height: 35, color: Color(0x225F8F7A)),
              _MiniStat(title: 'بلاعوض', value: _money(state.totalDonations)),
            ],
          ),
        ],
      ),
    );
  }
}
class _MiniStat extends StatelessWidget { const _MiniStat({required this.title, required this.value}); final String title, value; @override Widget build(BuildContext context) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 11, color: AppColors.muted)), const SizedBox(height: 3), Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ink))])); }

class _NextInstallmentCard extends StatelessWidget {
  const _NextInstallmentCard();

  @override
  Widget build(BuildContext context) {
    final loans = appState.visibleLoans.where((loan) => loan.remainingInstallments > 0).toList();
    if (loans.isEmpty) {
      return const SoftCard(child: Center(child: Padding(padding: EdgeInsets.all(20), child: Text('در حال حاضر قسط بازی وجود ندارد.'))));
    }
    final loan = loans.first;
    final installment = appState.nextInstallmentFor(loan);
    if (installment == null) return const SizedBox.shrink();
    final overdue = installment.status == InstallmentStatus.overdue;
    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: Column(children: [
        Row(children: [
          Container(width: 45, height: 45, decoration: BoxDecoration(color: overdue ? AppColors.peachSoft : AppColors.primarySoft, borderRadius: BorderRadius.circular(15)), child: Icon(overdue ? Icons.warning_amber_rounded : Icons.calendar_month_rounded, color: overdue ? AppColors.danger : AppColors.warning)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('قسط ${installment.number} • ${loan.title}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
            const SizedBox(height: 3),
            Text(overdue ? '${loan.overdueDays} روز تأخیر' : 'سررسید: ${installment.dueDate}', style: TextStyle(color: overdue ? AppColors.danger : AppColors.muted, fontSize: 11)),
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(_money(installment.totalPayable), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            const Text('تومان', style: TextStyle(color: AppColors.muted, fontSize: 11)),
          ]),
        ]),
        if (installment.lateFee > 0) ...[
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerRight, child: Text('جریمه تأخیر: ${_money(installment.lateFee)} تومان', style: const TextStyle(color: AppColors.danger, fontSize: 10, fontWeight: FontWeight.w700))),
        ],
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: appState.canPayInstallment(loan) ? () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('تأیید پرداخت قسط'),
                  content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(loan.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    Text('قسط ${installment.number}: ${_money(installment.amount)} تومان'),
                    if (installment.lateFee > 0) ...[
                      const SizedBox(height: 5),
                      Text('جریمه تأخیر: ${_money(installment.lateFee)} تومان', style: const TextStyle(color: AppColors.danger, fontSize: 11)),
                    ],
                    const SizedBox(height: 8),
                    Text('مبلغ نهایی: ${_money(installment.totalPayable)} تومان', style: const TextStyle(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 8),
                    const Text('با تأیید، مبلغ از موجودی کسر و تراکنش مالی ثبت می‌شود.', style: TextStyle(fontSize: 10, color: AppColors.muted)),
                  ]),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
                    FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تأیید و پرداخت')),
                  ],
                ),
              );
              if (confirmed != true) return;
              final receipt = await appState.payInstallment(loan);
              if (!context.mounted) return;
              if (receipt == null) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('پرداخت انجام نشد.')));
                return;
              }
              await _showPaymentReceipt(context, receipt);
            } : null,
            icon: const Icon(Icons.check_circle_outline_rounded, size: 19),
            label: const Text('پرداخت قسط'),
          ),
        ),
      ]),
    );
  }
}

Future<void> _showPaymentReceipt(BuildContext context, PaymentReceipt receipt) async {
  await showDialog<void>(
    context: context,
    builder: (_) => AlertDialog(
      title: const Row(children: [Icon(Icons.verified_rounded, color: AppColors.success), SizedBox(width: 8), Text('رسید پرداخت')]),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('پرداخت با موفقیت ثبت شد.', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        Text('قسط ${receipt.installmentNumber} • ${_money(receipt.totalAmount)} تومان'),
        const SizedBox(height: 5),
        Text(receipt.loanTitle, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
        const SizedBox(height: 5),
        Text('تاریخ: ${receipt.paidAt}', style: const TextStyle(fontSize: 10, color: AppColors.muted)),
        const SizedBox(height: 10),
        Text('شماره تراکنش: ${receipt.id}', style: const TextStyle(fontSize: 9, color: AppColors.muted)),
      ]),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('بستن'))],
    ),
  );
}

class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: _QuickAction(icon: Icons.add_card_rounded, title: 'ثبت واریز', color: AppColors.primarySoft, onTap: () => _showDeposit(context))),
        const SizedBox(width: 10),
        Expanded(child: _QuickAction(icon: Icons.request_quote_outlined, title: 'درخواست وام', color: AppColors.peachSoft, onTap: () => _showLoanRequest(context))),
        const SizedBox(width: 10),
        Expanded(child: _QuickAction(icon: Icons.history_rounded, title: 'گردش حساب', color: const Color(0xFFEDECE8), onTap: () => _showAccountHint(context))),
      ]);
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.icon, required this.title, required this.color, required this.onTap});
  final IconData icon;
  final String title;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(19),
        onTap: onTap,
        child: Container(padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 6), decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(19)), child: Column(children: [Icon(icon, color: AppColors.ink, size: 23), const SizedBox(height: 8), Text(title, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700))])),
      );
}

Future<void> _showDeposit(BuildContext context) async {
  final amount = TextEditingController(text: '1000000');
  TransactionType type = TransactionType.share;
  await showDialog<void>(
    context: context,
    builder: (_) => StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
      title: const Text('ثبت واریز'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<TransactionType>(
          value: type,
          decoration: const InputDecoration(labelText: 'نوع واریز'),
          items: const [
            DropdownMenuItem(value: TransactionType.share, child: Text('سهم ماهانه')),
            DropdownMenuItem(value: TransactionType.savings, child: Text('پس‌انداز')),
            DropdownMenuItem(value: TransactionType.donation, child: Text('بلاعوض')),
          ],
          onChanged: (value) => setDialogState(() => type = value ?? TransactionType.share),
        ),
        const SizedBox(height: 12),
        TextField(controller: amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مبلغ (تومان)')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
        FilledButton(onPressed: () async {
          final value = int.tryParse(amount.text.replaceAll(',', '').trim());
          if (value == null || value <= 0) return;
          await appState.recordDeposit(type: type, amount: value);
          if (!context.mounted) return;
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('واریز با موفقیت ثبت شد.')));
        }, child: const Text('ثبت واریز')),
      ],
    )),
  );
  amount.dispose();
}

Future<void> _showLoanRequest(BuildContext context) async {
  final amount = TextEditingController(text: '30000000');
  final term = TextEditingController(text: '12');
  await showDialog<void>(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text('درخواست وام'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مبلغ وام (تومان)')),
        const SizedBox(height: 10),
        TextField(controller: term, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'تعداد اقساط')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
        FilledButton(onPressed: () async {
          final value = int.tryParse(amount.text.replaceAll(',', '').trim());
          final months = int.tryParse(term.text.trim());
          if (value == null || value <= 0 || months == null || months <= 0) return;
          final created = await appState.createLoanRequest(amount: value, term: months);
          if (!context.mounted) return;
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(created ? 'درخواست وام ثبت شد.' : 'ثبت درخواست وام انجام نشد؛ اتصال و عضویت شما در صندوق را بررسی کنید.'),
          ));
        }, child: const Text('ثبت درخواست')),
      ],
    ),
  );
  amount.dispose();
  term.dispose();
}

void _showAccountHint(BuildContext context) => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('گردش کامل تراکنش‌ها در بخش «حساب» قابل مشاهده است.')));

class _ActivityList extends StatelessWidget {
  const _ActivityList();

  @override
  Widget build(BuildContext context) {
    final items = appState.transactions.take(4).toList();
    if (items.isEmpty) return const SoftCard(child: Center(child: Padding(padding: EdgeInsets.all(20), child: Text('هنوز تراکنشی ثبت نشده است.'))));
    return SoftCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
      child: Column(children: [
        for (var i = 0; i < items.length; i++) ...[
          _TransactionActivity(transaction: items[i]),
          if (i != items.length - 1) const Divider(height: 1, color: AppColors.line),
        ],
      ]),
    );
  }
}

class _TransactionActivity extends StatelessWidget {
  const _TransactionActivity({required this.transaction});
  final AccountTransaction transaction;

  @override
  Widget build(BuildContext context) {
    final positive = transaction.inflow;
    final icon = switch (transaction.type) {
      TransactionType.share => Icons.payments_outlined,
      TransactionType.savings => Icons.savings_outlined,
      TransactionType.donation => Icons.volunteer_activism_outlined,
      TransactionType.installment => Icons.arrow_upward_rounded,
      TransactionType.loanDisbursement => Icons.account_balance_wallet_outlined,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(children: [
        Container(width: 40, height: 40, decoration: BoxDecoration(color: positive ? AppColors.primarySoft : AppColors.peachSoft, borderRadius: BorderRadius.circular(14)), child: Icon(icon, color: positive ? AppColors.primary : AppColors.warning, size: 20)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(transaction.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)), const SizedBox(height: 4), Text(transaction.date, style: const TextStyle(fontSize: 10, color: AppColors.muted))])),
        Text('${positive ? '+' : '-'}${_money(transaction.amount)}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: positive ? AppColors.success : AppColors.danger)),
      ]),
    );
  }
}

String _money(int value) => value.toString().replaceAllMapped(RegExp(r'(?<!^)(?=(\d{3})+$)'), (_) => ',');
