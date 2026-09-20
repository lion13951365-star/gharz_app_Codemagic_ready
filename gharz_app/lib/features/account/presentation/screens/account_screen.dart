import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/section_title.dart';
import '../../../../core/widgets/soft_card.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(key: const ValueKey('account'), physics: const BouncingScrollPhysics(), slivers: [
      SliverPadding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 30), sliver: SliverList(delegate: SliverChildListDelegate([
        const Text('حساب من', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.ink)),
        const SizedBox(height: 18),
        const SoftCard(color: AppColors.primarySoft, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('موجودی قابل مشاهده', style: TextStyle(color: AppColors.muted)), SizedBox(height: 10), Text('۲۵,۸۰۰,۰۰۰ تومان', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900)), SizedBox(height: 16), Row(children: [Expanded(child: _Stat(title: 'سهم ماهانه', value: '۸,۰۰۰,۰۰۰')), Expanded(child: _Stat(title: 'پس‌انداز', value: '۱۸,۵۰۰,۰۰۰')), Expanded(child: _Stat(title: 'بلاعوض', value: '۲,۳۰۰,۰۰۰'))])])),
        const SizedBox(height: 24),
        const SectionTitle(title: 'گردش حساب', action: 'فیلتر'),
        const SizedBox(height: 10),
        const SoftCard(padding: EdgeInsets.symmetric(horizontal: 18, vertical: 4), child: Column(children: [
          _Row(title: 'واریز سهم ماهانه', date: '۱۴۰۵/۰۶/۰۱', value: '+۱,۰۰۰,۰۰۰', positive: true),
          Divider(color: AppColors.line, height: 1),
          _Row(title: 'افزایش پس‌انداز', date: '۱۴۰۵/۰۵/۱۵', value: '+۳,۰۰۰,۰۰۰', positive: true),
          Divider(color: AppColors.line, height: 1),
          _Row(title: 'پرداخت قسط', date: '۱۴۰۵/۰۵/۲۸', value: '-۲,۵۰۰,۰۰۰', positive: false),
          Divider(color: AppColors.line, height: 1),
          _Row(title: 'واریز بلاعوض', date: '۱۴۰۵/۰۵/۱۰', value: '+۵۰۰,۰۰۰', positive: true),
        ])),
      ]))),
    ]);
  }
}

class _Stat extends StatelessWidget { const _Stat({required this.title, required this.value}); final String title, value; @override Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 9, color: AppColors.muted)), const SizedBox(height: 3), Text(value, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800))]); }
class _Row extends StatelessWidget { const _Row({required this.title, required this.date, required this.value, required this.positive}); final String title, date, value; final bool positive; @override Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 15), child: Row(children: [Container(width: 38, height: 38, decoration: BoxDecoration(color: positive ? AppColors.primarySoft : AppColors.peachSoft, borderRadius: BorderRadius.circular(13)), child: Icon(positive ? Icons.south_west_rounded : Icons.north_east_rounded, size: 18, color: positive ? AppColors.primary : AppColors.warning)), const SizedBox(width: 11), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)), const SizedBox(height: 3), Text(date, style: const TextStyle(fontSize: 9, color: AppColors.muted))])), Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: positive ? AppColors.success : AppColors.danger))])); }
