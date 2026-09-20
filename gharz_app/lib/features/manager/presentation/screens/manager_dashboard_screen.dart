import 'package:flutter/material.dart';
import '../../../../core/data/mock_data.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/section_title.dart';
import '../../../../core/widgets/soft_card.dart';

class ManagerDashboardScreen extends StatelessWidget {
  const ManagerDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) => CustomScrollView(
        key: const ValueKey('manager'),
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Row(children: [
                  const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('مدیریت صندوق', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.ink)),
                    SizedBox(height: 4),
                    Text('نمای کلی عملکرد صندوق', style: TextStyle(fontSize: 11, color: AppColors.muted)),
                  ])),
                  Container(width: 46, height: 46, decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.account_balance_rounded, color: AppColors.primary)),
                ]),
                const SizedBox(height: 18),
                const _FundSummary(),
                const SizedBox(height: 22),
                const SectionTitle(title: 'دسترسی مدیریت'),
                const SizedBox(height: 12),
                const _ManagerActions(),
                const SizedBox(height: 24),
                const SectionTitle(title: 'اعضا', action: 'مشاهده همه'),
                const SizedBox(height: 10),
                const _MemberList(),
                const SizedBox(height: 24),
                const SectionTitle(title: 'وضعیت وام‌ها'),
                const SizedBox(height: 10),
                const _LoanSummary(),
              ]),
            ),
          ),
        ],
      );
}

class _FundSummary extends StatelessWidget {
  const _FundSummary();
  @override
  Widget build(BuildContext context) => SoftCard(
        color: AppColors.primarySoft,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(MockData.fund.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900))),
            Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)), child: Text(MockData.fund.planTitle, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.primary))),
          ]),
          const SizedBox(height: 18),
          const Row(children: [
            _Kpi(title: 'اعضا', value: '۸۶'),
            _Kpi(title: 'سهم ماهانه', value: '۱,۰۰۰,۰۰۰'),
            _Kpi(title: 'وام فعال', value: '۲۳'),
          ]),
        ]),
      );
}

class _Kpi extends StatelessWidget {
  const _Kpi({required this.title, required this.value});
  final String title, value;
  @override Widget build(BuildContext context) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 9, color: AppColors.muted)), const SizedBox(height: 4), Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900))]));
}

class _ManagerActions extends StatelessWidget {
  const _ManagerActions();
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: _Action(icon: Icons.group_add_rounded, title: 'افزودن عضو', onTap: () => _info(context, 'افزودن عضو'))),
        const SizedBox(width: 10),
        Expanded(child: _Action(icon: Icons.request_quote_rounded, title: 'درخواست‌ها', onTap: () => _info(context, 'درخواست‌های وام'))),
        const SizedBox(width: 10),
        Expanded(child: _Action(icon: Icons.assessment_outlined, title: 'گزارش‌ها', onTap: () => _info(context, 'گزارش‌های صندوق'))),
      ]);
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.title, required this.onTap});
  final IconData icon; final String title; final VoidCallback onTap;
  @override Widget build(BuildContext context) => InkWell(
        onTap: onTap, borderRadius: BorderRadius.circular(19),
        child: Container(padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4), decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(19), border: Border.all(color: AppColors.line)), child: Column(children: [Icon(icon, color: AppColors.primary), const SizedBox(height: 8), Text(title, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800))])),
      );
}

class _MemberList extends StatelessWidget {
  const _MemberList();
  @override
  Widget build(BuildContext context) => SoftCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        child: Column(children: [
          for (final member in MockData.members)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(vertical: 2),
              leading: CircleAvatar(backgroundColor: AppColors.primarySoft, child: Text(member.name.substring(0, 1), style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w900))),
              title: Text(member.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              subtitle: Text('${member.activeLoans} وام فعال • امتیاز ${member.score}', style: const TextStyle(fontSize: 9, color: AppColors.muted)),
              trailing: Text(_money(member.balance), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
            ),
        ]),
      );
}

class _LoanSummary extends StatelessWidget {
  const _LoanSummary();
  @override
  Widget build(BuildContext context) => SoftCard(
        child: Column(children: [
          const _ProgressRow(title: 'در حال بازپرداخت', value: 23, total: 31),
          const SizedBox(height: 16),
          const _ProgressRow(title: 'تسویه شده', value: 8, total: 31),
          const SizedBox(height: 16),
          Row(children: [
            const Icon(Icons.warning_amber_rounded, color: AppColors.warning),
            const SizedBox(width: 8),
            const Expanded(child: Text('۳ قسط نیاز به پیگیری دارند', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
            TextButton(onPressed: () => _info(context, 'پیگیری اقساط'), child: const Text('مشاهده')),
          ]),
        ]),
      );
}

class _ProgressRow extends StatelessWidget {
  const _ProgressRow({required this.title, required this.value, required this.total});
  final String title; final int value, total;
  @override
  Widget build(BuildContext context) => Column(children: [
        Row(children: [Text(title, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)), const Spacer(), Text('$value از $total', style: const TextStyle(fontSize: 10, color: AppColors.muted))]),
        const SizedBox(height: 7),
        ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: value / total, minHeight: 7, backgroundColor: AppColors.primarySoft, color: AppColors.primary)),
      ]);
}

void _info(BuildContext context, String title) => showDialog(context: context, builder: (_) => AlertDialog(title: Text(title), content: const Text('این بخش در مرحله بعد به عملیات واقعی صندوق، سطح دسترسی و API متصل می‌شود.'), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('باشه'))]));
String _money(int value) => value.toString().replaceAllMapped(RegExp(r'(?<!^)(?=(\d{3})+$)'), (_) => ',');
