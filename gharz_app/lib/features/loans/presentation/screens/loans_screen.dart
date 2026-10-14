import 'package:flutter/material.dart';
import '../../../../core/models/installment.dart';
import '../../../../core/models/loan.dart';
import '../../../../core/models/payment_receipt.dart';
import '../../../../core/state/app_state.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/soft_card.dart';

class LoansScreen extends StatefulWidget {
  const LoansScreen({super.key});
  @override
  State<LoansScreen> createState() => _LoansScreenState();
}

class _LoansScreenState extends State<LoansScreen> {
  int tab = 0;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: appState,
        builder: (_, __) => CustomScrollView(
          key: const ValueKey('loans'),
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  Row(children: [
                    const Expanded(child: Text('وام‌ها و اقساط', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.ink))),
                    IconButton(onPressed: () => _showLoanInfo(context), icon: const Icon(Icons.info_outline_rounded)),
                  ]),
                  const SizedBox(height: 10),
                  SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: () => _showRequestLoan(context), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('درخواست وام جدید'))),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(color: const Color(0xFFEDEDE8), borderRadius: BorderRadius.circular(17)),
                    child: Row(children: [
                      Expanded(child: _TabPill(text: 'وام‌های من', active: tab == 0, onTap: () => setState(() => tab = 0))),
                      Expanded(child: _TabPill(text: 'اقساط', active: tab == 1, onTap: () => setState(() => tab = 1))),
                    ]),
                  ),
                  const SizedBox(height: 18),
                  if (tab == 0)
                    for (final loan in appState.visibleLoans) Padding(padding: const EdgeInsets.only(bottom: 14), child: _LoanCard(loan: loan))
                  else
                    const _InstallmentsView(),
                ]),
              ),
            ),
          ],
        ),
      );

  Future<void> _showRequestLoan(BuildContext context) async {
    final amount = TextEditingController(text: '30000000');
    final term = TextEditingController(text: '12');
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('درخواست وام جدید'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مبلغ وام (تومان)')),
          const SizedBox(height: 10),
          TextField(controller: term, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'تعداد اقساط')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
          FilledButton(
            onPressed: () async {
              final value = int.tryParse(amount.text.replaceAll(',', '').trim());
              final months = int.tryParse(term.text.trim());
              if (value == null || value <= 0 || months == null || months <= 0) return;
              final created = await appState.createLoanRequest(amount: value, term: months);
              if (context.mounted) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(created
                      ? 'درخواست وام برای بررسی مدیر ثبت شد.'
                      : 'ثبت درخواست وام انجام نشد؛ اتصال و عضویت شما در صندوق را بررسی کنید.'),
                ));
              }
            },
            child: const Text('ثبت درخواست'),
          ),
        ],
      ),
    );
    amount.dispose();
    term.dispose();
  }

  void _showLoanInfo(BuildContext context) => showModalBottomSheet(
        context: context,
        showDragHandle: true,
        backgroundColor: AppColors.surface,
        builder: (_) => const Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 30),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('مدیریت وام‌ها', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            SizedBox(height: 10),
            Text('در این بخش می‌توانی وضعیت وام، اقساط پرداخت‌شده، سررسید بعدی و جزئیات تأخیر را ببینی.'),
          ]),
        ),
      );
}

class _PaymentLine extends StatelessWidget {
  const _PaymentLine({required this.title, required this.value, this.strong = false});
  final String title;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(children: [
      Expanded(child: Text(title, style: TextStyle(fontSize: 11, color: strong ? AppColors.ink : AppColors.muted, fontWeight: strong ? FontWeight.w800 : FontWeight.w500))),
      Text(value, style: TextStyle(fontSize: 11, fontWeight: strong ? FontWeight.w900 : FontWeight.w700)),
    ]),
  );
}

class _TabPill extends StatelessWidget {
  const _TabPill({required this.text, required this.active, required this.onTap});
  final String text;
  final bool active;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(color: active ? AppColors.primary : Colors.transparent, borderRadius: BorderRadius.circular(14)),
          alignment: Alignment.center,
          child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: active ? Colors.white : AppColors.muted)),
        ),
      );
}

class _LoanCard extends StatelessWidget {
  const _LoanCard({required this.loan});
  final Loan loan;
  @override
  Widget build(BuildContext context) => SoftCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 44, height: 44, decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.account_balance_wallet_rounded, color: AppColors.primary)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(loan.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 3),
              Text(loan.overdueDays > 0 ? '${loan.overdueDays} روز تأخیر' : 'در حال بازپرداخت', style: TextStyle(color: loan.overdueDays > 0 ? AppColors.danger : AppColors.muted, fontSize: 11)),
            ])),
            Text(_money(loan.amount), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          ]),
          const SizedBox(height: 18),
          ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: loan.progress, minHeight: 8, backgroundColor: AppColors.primarySoft, color: AppColors.primary)),
          const SizedBox(height: 9),
          Row(children: [
            Text('${loan.paidInstallments} قسط پرداخت شده', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            const Spacer(),
            Text('${loan.remainingInstallments} قسط باقی مانده', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.ink)),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => _openDetails(context, loan), child: const Text('جزئیات کامل'))),
            const SizedBox(width: 10),
            Expanded(child: FilledButton(onPressed: loan.remainingInstallments == 0 || !appState.canPayInstallment(loan) ? null : () => _pay(context, loan), child: const Text('پرداخت قسط'))),
          ]),
        ]),
      );

  Future<void> _pay(BuildContext context, Loan loan) async {
    final installment = appState.nextInstallmentFor(loan);
    if (installment == null) return;
    final amount = installment.totalPayable;
    if (amount > appState.balance) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('موجودی حساب برای پرداخت این قسط کافی نیست.')));
      }
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('تأیید پرداخت قسط'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(loan.title, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          _PaymentLine(title: 'قسط', value: '${installment.number}'),
          _PaymentLine(title: 'مبلغ قسط', value: '${_money(installment.amount)} تومان'),
          if (installment.lateFee > 0) _PaymentLine(title: 'جریمه تأخیر', value: '${_money(installment.lateFee)} تومان'),
          const Divider(height: 18),
          _PaymentLine(title: 'مبلغ قابل پرداخت', value: '${_money(amount)} تومان', strong: true),
          const SizedBox(height: 8),
          Text('پس از تأیید، مبلغ از موجودی شما کسر و تراکنش مالی ثبت می‌شود.', style: TextStyle(fontSize: 11, color: AppColors.muted)),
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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('پرداخت انجام نشد؛ موجودی یا وضعیت قسط را بررسی کنید.')));
      return;
    }
    await _showReceipt(context, receipt);
  }

  Future<void> _showReceipt(BuildContext context, PaymentReceipt receipt) async {
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Row(children: [Icon(Icons.verified_rounded, color: AppColors.success), SizedBox(width: 8), Text('رسید پرداخت')]),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('پرداخت با موفقیت ثبت شد.', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          _PaymentLine(title: 'وام', value: receipt.loanTitle),
          _PaymentLine(title: 'شماره قسط', value: '${receipt.installmentNumber}'),
          _PaymentLine(title: 'اصل قسط', value: '${_money(receipt.principalAmount)} تومان'),
          if (receipt.lateFee > 0) _PaymentLine(title: 'جریمه', value: '${_money(receipt.lateFee)} تومان'),
          _PaymentLine(title: 'مبلغ نهایی', value: '${_money(receipt.totalAmount)} تومان', strong: true),
          _PaymentLine(title: 'تاریخ', value: receipt.paidAt),
          const Divider(height: 18),
          Text('شماره تراکنش: ${receipt.id}', style: const TextStyle(fontSize: 9, color: AppColors.muted)),
          const SizedBox(height: 4),
          Text('موجودی جدید: ${_money(receipt.remainingBalance)} تومان', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
        ]),
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('بستن'))],
      ),
    );
  }

  void _openDetails(BuildContext context, Loan loan) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => LoanDetailsScreen(loan: loan)));
}

class _InstallmentsView extends StatelessWidget {
  const _InstallmentsView();
  @override
  Widget build(BuildContext context) {
    final nextItems = appState.visibleLoans.expand(appState.installmentsFor).where((e) => e.status != InstallmentStatus.paid).take(8).toList();
    if (nextItems.isEmpty) return const _EmptyLoansState();
    return Column(children: [
      SoftCard(
        color: AppColors.primarySoft,
        child: Row(children: [
          const Icon(Icons.event_available_rounded, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(child: Text('${nextItems.length} قسط در انتظار پرداخت', style: const TextStyle(fontWeight: FontWeight.w800))),
        ]),
      ),
      const SizedBox(height: 12),
      for (final installment in nextItems) Padding(padding: const EdgeInsets.only(bottom: 10), child: _InstallmentTile(installment: installment)),
    ]);
  }
}

class _InstallmentTile extends StatelessWidget {
  const _InstallmentTile({required this.installment});
  final LoanInstallment installment;
  @override
  Widget build(BuildContext context) {
    final overdue = installment.status == InstallmentStatus.overdue;
    return SoftCard(
      padding: const EdgeInsets.all(15),
      child: Row(children: [
        Container(width: 44, height: 44, decoration: BoxDecoration(color: overdue ? AppColors.peachSoft : AppColors.primarySoft, borderRadius: BorderRadius.circular(14)), child: Icon(overdue ? Icons.warning_amber_rounded : Icons.event_rounded, color: overdue ? AppColors.danger : AppColors.primary)),
        const SizedBox(width: 11),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('قسط ${installment.number}', style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 3),
          Text(overdue ? 'سررسید گذشته • ${installment.dueDate}' : 'سررسید: ${installment.dueDate}', style: TextStyle(fontSize: 10, color: overdue ? AppColors.danger : AppColors.muted)),
        ])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(_money(installment.totalPayable), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
          const Text('تومان', style: TextStyle(fontSize: 9, color: AppColors.muted)),
        ]),
      ]),
    );
  }
}

class LoanDetailsScreen extends StatelessWidget {
  const LoanDetailsScreen({super.key, required this.loan});
  final Loan loan;

  @override
  Widget build(BuildContext context) {
    final installments = appState.installmentsFor(loan);
    return Scaffold(
      appBar: AppBar(title: const Text('جزئیات وام')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 30), children: [
        SoftCard(
          color: AppColors.primarySoft,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(loan.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _Summary(title: 'مبلغ وام', value: _money(loan.amount))),
              Expanded(child: _Summary(title: 'مانده', value: _money(loan.remainingAmount))),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _Summary(title: 'قسط ماهانه', value: _money(loan.installmentAmount))),
              Expanded(child: _Summary(title: 'پرداخت شده', value: '${loan.paidInstallments} از ${loan.totalInstallments}')),
            ]),
          ]),
        ),
        const SizedBox(height: 22),
        const Text('برنامه اقساط', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        for (final item in installments) Padding(padding: const EdgeInsets.only(bottom: 9), child: _ScheduleTile(installment: item)),
      ]),
    );
  }
}

class _ScheduleTile extends StatelessWidget {
  const _ScheduleTile({required this.installment});
  final LoanInstallment installment;
  @override
  Widget build(BuildContext context) {
    final status = installment.status;
    final Color iconColor = status == InstallmentStatus.paid ? AppColors.success : status == InstallmentStatus.overdue ? AppColors.danger : AppColors.primary;
    final IconData icon = status == InstallmentStatus.paid ? Icons.check_circle_rounded : status == InstallmentStatus.overdue ? Icons.warning_amber_rounded : Icons.schedule_rounded;
    final String label = status == InstallmentStatus.paid ? 'پرداخت شده' : status == InstallmentStatus.overdue ? 'معوق' : status == InstallmentStatus.next ? 'قسط بعدی' : 'آتی';
    return SoftCard(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      child: Row(children: [
        Icon(icon, color: iconColor, size: 24),
        const SizedBox(width: 11),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('قسط ${installment.number}', style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 3), Text('${installment.dueDate} • $label', style: TextStyle(fontSize: 10, color: status == InstallmentStatus.overdue ? AppColors.danger : AppColors.muted))])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(_money(installment.amount), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)), if (installment.lateFee > 0) Text('+ ${_money(installment.lateFee)} جریمه', style: const TextStyle(fontSize: 9, color: AppColors.danger))]),
      ]),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.title, required this.value});
  final String title;
  final String value;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 10, color: AppColors.muted)), const SizedBox(height: 4), Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900))]);
}

class _EmptyLoansState extends StatelessWidget {
  const _EmptyLoansState();
  @override
  Widget build(BuildContext context) => SoftCard(child: Column(children: [const Icon(Icons.task_alt_rounded, color: AppColors.primary, size: 42), const SizedBox(height: 10), const Text('قسط معوقی وجود ندارد', style: TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 5), Text('همه پرداخت‌ها مرتب هستند.', style: TextStyle(color: AppColors.muted, fontSize: 11))]));
}

String _money(int value) => value.toString().replaceAllMapped(RegExp(r'(?<!^)(?=(\d{3})+$)'), (_) => ',');
