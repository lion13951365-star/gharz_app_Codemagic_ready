import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/soft_card.dart';

class LoansScreen extends StatelessWidget {
  const LoansScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      key: const ValueKey('loans'),
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          sliver: SliverList(delegate: SliverChildListDelegate([
            Row(children: [const Expanded(child: Text('وام‌ها و اقساط', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.ink))), IconButton(onPressed: () {}, icon: const Icon(Icons.notifications_none_rounded))]),
            const SizedBox(height: 14),
            Container(padding: const EdgeInsets.all(5), decoration: BoxDecoration(color: const Color(0xFFEDEDE8), borderRadius: BorderRadius.circular(17)), child: const Row(children: [Expanded(child: _TabPill(text: 'وام‌های من', active: true)), Expanded(child: _TabPill(text: 'اقساط'))])),
            const SizedBox(height: 18),
            const _LoanCard(title: 'وام ضروری', amount: '۵۰,۰۰۰,۰۰۰', remaining: '۱۸', paid: '۱۲', progress: .67, status: 'در حال بازپرداخت'),
            const SizedBox(height: 14),
            const _LoanCard(title: 'وام خرید', amount: '۳۰,۰۰۰,۰۰۰', remaining: '۷', paid: '۵', progress: .42, status: 'در حال بازپرداخت'),
            const SizedBox(height: 22),
            const Text('قسط‌های نزدیک', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            const _DueCard(title: 'قسط مهر', due: '۱۴۰۵/۰۷/۰۱', amount: '۲,۵۰۰,۰۰۰', days: '۱۰ روز مانده'),
            const SizedBox(height: 10),
            const _DueCard(title: 'قسط آبان', due: '۱۴۰۵/۰۸/۰۱', amount: '۲,۵۰۰,۰۰۰', days: '۴۰ روز مانده'),
          ])),
        ),
      ],
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({required this.text, this.active = false});
  final String text; final bool active;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(vertical: 12), decoration: BoxDecoration(color: active ? AppColors.primary : Colors.transparent, borderRadius: BorderRadius.circular(14)), alignment: Alignment.center, child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: active ? Colors.white : AppColors.muted)));
}

class _LoanCard extends StatelessWidget {
  const _LoanCard({required this.title, required this.amount, required this.remaining, required this.paid, required this.progress, required this.status});
  final String title, amount, remaining, paid, status; final double progress;
  @override
  Widget build(BuildContext context) => SoftCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [Container(width: 44, height: 44, decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.account_balance_wallet_rounded, color: AppColors.primary)), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)), const SizedBox(height: 3), Text(status, style: const TextStyle(color: AppColors.muted, fontSize: 11))])), Text(amount, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))]),
    const SizedBox(height: 18),
    ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: progress, minHeight: 8, backgroundColor: AppColors.primarySoft, color: AppColors.primary)),
    const SizedBox(height: 9),
    Row(children: [Text('$paid قسط پرداخت شده', style: const TextStyle(fontSize: 11, color: AppColors.muted)), const Spacer(), Text('$remaining قسط باقی مانده', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.ink))]),
  ]));
}

class _DueCard extends StatelessWidget {
  const _DueCard({required this.title, required this.due, required this.amount, required this.days});
  final String title, due, amount, days;
  @override
  Widget build(BuildContext context) => SoftCard(padding: const EdgeInsets.all(15), child: Row(children: [Container(width: 44, height: 44, decoration: BoxDecoration(color: AppColors.peachSoft, borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.event_rounded, color: AppColors.warning)), const SizedBox(width: 11), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 3), Text('$due • $days', style: const TextStyle(fontSize: 10, color: AppColors.muted))])), Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(amount, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)), const SizedBox(height: 3), const Text('تومان', style: TextStyle(fontSize: 9, color: AppColors.muted))])])) ;
}
