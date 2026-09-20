import 'package:flutter/material.dart';
import '../../../../core/models/loan.dart';
import '../../../../core/state/app_state.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/soft_card.dart';

class LoansScreen extends StatefulWidget {
  const LoansScreen({super.key});
  @override State<LoansScreen> createState() => _LoansScreenState();
}

class _LoansScreenState extends State<LoansScreen> {
  int tab = 0;
  @override Widget build(BuildContext context) => AnimatedBuilder(animation: appState, builder: (_, __) => CustomScrollView(
    key: const ValueKey('loans'), physics: const BouncingScrollPhysics(), slivers: [
      SliverPadding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 24), sliver: SliverList(delegate: SliverChildListDelegate([
        Row(children: [const Expanded(child: Text('وام‌ها و اقساط', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.ink))), IconButton(onPressed: () {}, icon: const Icon(Icons.notifications_none_rounded))]),
        const SizedBox(height: 14),
        Container(padding: const EdgeInsets.all(5), decoration: BoxDecoration(color: const Color(0xFFEDEDE8), borderRadius: BorderRadius.circular(17)), child: Row(children: [
          Expanded(child: _TabPill(text: 'وام‌های من', active: tab == 0, onTap: () => setState(() => tab = 0))),
          Expanded(child: _TabPill(text: 'اقساط', active: tab == 1, onTap: () => setState(() => tab = 1))),
        ])),
        const SizedBox(height: 18),
        if (tab == 0)
          for (final loan in appState.loans) Padding(padding: const EdgeInsets.only(bottom: 14), child: _LoanCard(loan: loan))
        else
          const _InstallmentsView(),
      ]))),
    ],
  ));
}

class _TabPill extends StatelessWidget {
  const _TabPill({required this.text, required this.active, required this.onTap});
  final String text; final bool active; final VoidCallback onTap;
  @override Widget build(BuildContext context) => InkWell(borderRadius: BorderRadius.circular(14), onTap: onTap, child: Container(padding: const EdgeInsets.symmetric(vertical: 12), decoration: BoxDecoration(color: active ? AppColors.primary : Colors.transparent, borderRadius: BorderRadius.circular(14)), alignment: Alignment.center, child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: active ? Colors.white : AppColors.muted))));
}

class _LoanCard extends StatelessWidget {
  const _LoanCard({required this.loan});
  final Loan loan;
  @override Widget build(BuildContext context) => SoftCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [Container(width: 44, height: 44, decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.account_balance_wallet_rounded, color: AppColors.primary)), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(loan.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)), const SizedBox(height: 3), Text(loan.overdueDays > 0 ? '${loan.overdueDays} روز تأخیر' : 'در حال بازپرداخت', style: TextStyle(color: loan.overdueDays > 0 ? AppColors.danger : AppColors.muted, fontSize: 11))])), Text(_money(loan.amount), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))]),
    const SizedBox(height: 18), ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: loan.progress, minHeight: 8, backgroundColor: AppColors.primarySoft, color: AppColors.primary)),
    const SizedBox(height: 9), Row(children: [Text('${loan.paidInstallments} قسط پرداخت شده', style: const TextStyle(fontSize: 11, color: AppColors.muted)), const Spacer(), Text('${loan.remainingInstallments} قسط باقی مانده', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.ink))]),
    const SizedBox(height: 14), Row(children: [Expanded(child: OutlinedButton(onPressed: () => _loanDetails(context, loan), child: const Text('جزئیات'))), const SizedBox(width: 10), Expanded(child: FilledButton(onPressed: loan.remainingInstallments == 0 ? null : () { appState.payInstallment(loan); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('قسط به‌صورت آزمایشی ثبت شد.'))); }, child: const Text('ثبت پرداخت')))]),
  ]));
}

class _InstallmentsView extends StatelessWidget {
  const _InstallmentsView();
  @override Widget build(BuildContext context) => Column(children: [
    for (final loan in appState.loans)
      for (var i = 0; i < loan.remainingInstallments.clamp(0, 3); i++)
        Padding(padding: const EdgeInsets.only(bottom: 10), child: SoftCard(padding: const EdgeInsets.all(15), child: Row(children: [Container(width: 44, height: 44, decoration: BoxDecoration(color: AppColors.peachSoft, borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.event_rounded, color: AppColors.warning)), const SizedBox(width: 11), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${loan.title} • قسط ${loan.paidInstallments + i + 1}', style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 3), Text(i == 0 ? 'سررسید بعدی: ${loan.dueDate}' : 'قسط بعدی', style: const TextStyle(fontSize: 10, color: AppColors.muted))])), Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(_money(loan.installmentAmount), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)), const Text('تومان', style: TextStyle(fontSize: 9, color: AppColors.muted))])]))),
  ]);
}

void _loanDetails(BuildContext context, Loan loan) => showModalBottomSheet(context: context, showDragHandle: true, backgroundColor: AppColors.surface, builder: (_) => SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 28), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [Text(loan.title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)), const SizedBox(height: 18), _DetailRow('مبلغ وام', '${_money(loan.amount)} تومان'), _DetailRow('قسط ماهانه', '${_money(loan.installmentAmount)} تومان'), _DetailRow('پرداخت شده', '${loan.paidInstallments} از ${loan.totalInstallments}'), _DetailRow('مانده', '${_money(loan.remainingAmount)} تومان'), _DetailRow('سررسید بعدی', loan.dueDate)]))));
class _DetailRow extends StatelessWidget { const _DetailRow(this.title, this.value); final String title, value; @override Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Row(children: [Text(title, style: const TextStyle(color: AppColors.muted)), const Spacer(), Text(value, style: const TextStyle(fontWeight: FontWeight.w800))])); }
String _money(int value) => value.toString().replaceAllMapped(RegExp(r'(?<!^)(?=(\d{3})+$)'), (_) => ',');
