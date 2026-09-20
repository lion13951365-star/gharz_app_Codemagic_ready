import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/soft_card.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 30), children: [
      const Text('پروفایل من', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.ink)),
      const SizedBox(height: 20),
      const SoftCard(child: Row(children: [CircleAvatar(radius: 30, backgroundColor: AppColors.primarySoft, child: Icon(Icons.person_rounded, color: AppColors.primary, size: 32)), SizedBox(width: 14), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('علی رضایی', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)), SizedBox(height: 4), Text('عضو صندوق همدلی', style: TextStyle(fontSize: 11, color: AppColors.muted))])), Icon(Icons.edit_outlined, color: AppColors.muted)])),
      const SizedBox(height: 22),
      const _ScoreCard(),
      const SizedBox(height: 22),
      ...const [
        _Menu(icon: Icons.person_outline_rounded, title: 'اطلاعات شخصی'),
        _Menu(icon: Icons.notifications_none_rounded, title: 'اعلان‌ها'),
        _Menu(icon: Icons.lock_outline_rounded, title: 'امنیت و رمز عبور'),
        _Menu(icon: Icons.help_outline_rounded, title: 'راهنما و پشتیبانی'),
      ],
    ]);
  }
}

class _ScoreCard extends StatelessWidget { const _ScoreCard(); @override Widget build(BuildContext context) => SoftCard(color: AppColors.peachSoft, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Row(children: [Icon(Icons.star_rounded, color: AppColors.warning), SizedBox(width: 8), Text('امتیاز وام شما', style: TextStyle(fontWeight: FontWeight.w800))]), const SizedBox(height: 14), const Row(crossAxisAlignment: CrossAxisAlignment.end, children: [Text('۷,۸۵۰', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900)), SizedBox(width: 8), Padding(padding: EdgeInsets.only(bottom: 4), child: Text('امتیاز', style: TextStyle(color: AppColors.muted, fontSize: 11)))]), const SizedBox(height: 13), ClipRRect(borderRadius: BorderRadius.all(Radius.circular(20)), child: LinearProgressIndicator(value: .78, minHeight: 8, backgroundColor: Color(0x33D49A58), color: AppColors.warning)), const SizedBox(height: 9), const Text('۱,۱۵۰ امتیاز تا مرحله بعد', style: TextStyle(fontSize: 10, color: AppColors.muted))])); }
class _Menu extends StatelessWidget { const _Menu({required this.icon, required this.title}); final IconData icon; final String title; @override Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 10), child: SoftCard(padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 15), child: Row(children: [Icon(icon, color: AppColors.primary), const SizedBox(width: 12), Expanded(child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))), const Icon(Icons.chevron_left_rounded, color: AppColors.muted)]))); }
