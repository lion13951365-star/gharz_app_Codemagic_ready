import 'package:flutter/material.dart';
import '../../../../core/models/app_notification.dart';
import '../../../../core/state/app_state.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/soft_card.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: appState,
        builder: (_, __) {
          final member = appState.currentMember;
          final name = appState.managerMode ? 'مدیر صندوق' : (member?.name ?? 'عضو صندوق');
          final phone = appState.phone.isEmpty ? (member?.phone ?? '') : appState.phone;
          final score = appState.managerMode ? null : (member?.score ?? appState.memberScore);
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
            children: [
              const Text('پروفایل من', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.ink)),
              const SizedBox(height: 20),
              SoftCard(
                child: Row(children: [
                  const CircleAvatar(radius: 30, backgroundColor: AppColors.primarySoft, child: Icon(Icons.person_rounded, color: AppColors.primary, size: 32)),
                  const SizedBox(width: 14),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    Text(phone, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                  ])),
                  IconButton(onPressed: () => _showPersonalInfo(context), icon: const Icon(Icons.edit_outlined, color: AppColors.muted)),
                ]),
              ),
              const SizedBox(height: 22),
              if (!appState.managerMode) ...[
                _ScoreCard(score: score ?? 0),
                const SizedBox(height: 22),
              ],
              SoftCard(
                color: appState.managerMode ? AppColors.primarySoft : AppColors.surface,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(appState.managerMode ? Icons.admin_panel_settings_rounded : Icons.person_rounded, color: AppColors.primary),
                  title: Text(appState.managerMode ? 'مدیر صندوق' : 'عضو صندوق', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(appState.managerMode ? 'دسترسی مدیریتی این حساب فعال است.' : 'دسترسی عضو این صندوق فعال است.', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                ),
              ),
              const SizedBox(height: 14),
              _Menu(icon: Icons.person_outline_rounded, title: 'اطلاعات شخصی', onTap: () => _showPersonalInfo(context)),
              _Menu(icon: Icons.notifications_none_rounded, title: 'اعلان‌ها', onTap: () => _showNotifications(context)),
              _Menu(icon: Icons.lock_outline_rounded, title: 'امنیت و ورود', onTap: () => _showSecurity(context)),
              _Menu(icon: Icons.help_outline_rounded, title: 'راهنما و پشتیبانی', onTap: () => _showHelp(context)),
              const SizedBox(height: 8),
              SoftCard(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.logout_rounded, color: AppColors.danger),
                  title: const Text('خروج از حساب', style: TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: const Text('برای ورود دوباره باید شماره موبایل را تأیید کنید.', style: TextStyle(fontSize: 10, color: AppColors.muted)),
                  onTap: () => _confirmLogout(context),
                ),
              ),
            ],
          );
        },
      );
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.score});
  final int score;

  @override
  Widget build(BuildContext context) {
    final progress = (score / 10000).clamp(0.0, 1.0);
    final remaining = (10000 - score).clamp(0, 10000);
    return SoftCard(
      color: AppColors.peachSoft,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [Icon(Icons.star_rounded, color: AppColors.warning), SizedBox(width: 8), Text('امتیاز وام شما', style: TextStyle(fontWeight: FontWeight.w800))]),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(_digits(score), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
          const SizedBox(width: 8),
          const Padding(padding: EdgeInsets.only(bottom: 4), child: Text('امتیاز', style: TextStyle(color: AppColors.muted, fontSize: 11))),
        ]),
        const SizedBox(height: 13),
        ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: progress, minHeight: 8, backgroundColor: const Color(0x33D49A58), color: AppColors.warning)),
        const SizedBox(height: 9),
        Text(remaining == 0 ? 'به بالاترین سطح امتیاز رسیده‌اید.' : '${_digits(remaining)} امتیاز تا مرحله بعد', style: const TextStyle(fontSize: 10, color: AppColors.muted)),
      ]),
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({required this.icon, required this.title, required this.onTap});
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: SoftCard(
          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 15),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(18),
            child: Row(children: [
              Icon(icon, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
              const Icon(Icons.chevron_left_rounded, color: AppColors.muted),
            ]),
          ),
        ),
      );
}

void _showPersonalInfo(BuildContext context) {
  final member = appState.currentMember;
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('اطلاعات شخصی', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 18),
          _InfoRow(title: 'نام', value: appState.managerMode ? 'مدیر صندوق' : (member?.name ?? 'ثبت نشده')),
          _InfoRow(title: 'شماره موبایل', value: appState.phone.isEmpty ? (member?.phone ?? 'ثبت نشده') : appState.phone),
          _InfoRow(title: 'کد ملی', value: member?.nationalId.isNotEmpty == true ? member!.nationalId : 'ثبت نشده'),
          _InfoRow(title: 'تاریخ عضویت', value: member?.joinDate ?? '—'),
          const SizedBox(height: 12),
          const SoftCard(color: AppColors.primarySoft, child: Text('تغییر اطلاعات هویتی در نسخه فعلی از سمت مدیر صندوق و پس از اتصال Backend انجام می‌شود.', style: TextStyle(fontSize: 11, height: 1.7))),
        ]),
      ),
    ),
  );
}

void _showSecurity(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('امنیت و ورود', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 14),
            const _SecurityRow(icon: Icons.phone_android_rounded, title: 'ورود با شماره موبایل', subtitle: 'ورود بدون رمز عبور ثابت انجام می‌شود.'),
            const _SecurityRow(icon: Icons.verified_user_outlined, title: 'تأیید شماره', subtitle: 'در نسخه فعلی کد OTP برای تست شبیه‌سازی شده است.'),
            const _SecurityRow(icon: Icons.shield_outlined, title: 'دسترسی حساب', subtitle: 'نقش مدیر یا عضو از حساب تأییدشده تعیین می‌شود.'),
          ]),
        ),
      ),
    );

void _showHelp(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('راهنما و پشتیبانی', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 14),
            const SoftCard(color: AppColors.primarySoft, child: Text('برای شروع، از صفحه خانه موجودی و قسط بعدی را ببینید، از بخش وام‌ها وضعیت وام‌ها را پیگیری کنید و از حساب، گردش مالی را بررسی کنید.', style: TextStyle(fontSize: 12, height: 1.8))),
            const SizedBox(height: 10),
            const SoftCard(child: Row(children: [Icon(Icons.support_agent_rounded, color: AppColors.primary), SizedBox(width: 10), Expanded(child: Text('پشتیبانی آنلاین در نسخه بعدی به حساب صندوق متصل می‌شود.', style: TextStyle(fontSize: 11, height: 1.7, color: AppColors.muted)))])),
          ]),
        ),
      ),
    );

Future<void> _confirmLogout(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text('خروج از حساب'),
      content: const Text('برای ورود دوباره باید شماره موبایل و کد تأیید را وارد کنید.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('خروج')),
      ],
    ),
  );
  if (ok == true) await appState.logout();
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.title, required this.value});
  final String title;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [Expanded(child: Text(title, style: const TextStyle(fontSize: 11, color: AppColors.muted))), Text(value, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800))]),
      );
}

class _SecurityRow extends StatelessWidget {
  const _SecurityRow({required this.icon, required this.title, required this.subtitle});
  final IconData icon;
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 3), Text(subtitle, style: const TextStyle(fontSize: 10, color: AppColors.muted, height: 1.6))])),
        ]),
      );
}

String _digits(int value) => value.toString().replaceAllMapped(RegExp(r'(?<!^)(?=(\d{3})+$)'), (_) => ',');

void _showNotifications(BuildContext context) {
  final items = List.of(appState.visibleNotifications);
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(child: Text('اعلان‌های من', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),
            if (items.isNotEmpty) TextButton(onPressed: () async { await appState.markAllNotificationsRead(); if (context.mounted) Navigator.pop(context); }, child: const Text('همه خوانده شد')),
          ]),
          const SizedBox(height: 8),
          if (items.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(vertical: 30), child: Center(child: Text('اعلان جدیدی ندارید.')))
          else
            Flexible(child: ListView.separated(
              shrinkWrap: true,
              itemCount: items.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, index) {
                final item = items[index];
                final icon = item.type == NotificationType.payment ? Icons.payments_outlined : item.type == NotificationType.loan ? Icons.request_quote_outlined : item.type == NotificationType.reminder ? Icons.event_available_outlined : Icons.info_outline_rounded;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(backgroundColor: item.read ? AppColors.surface : AppColors.primarySoft, child: Icon(icon, color: AppColors.primary)),
                  title: Text(item.title, style: TextStyle(fontSize: 12, fontWeight: item.read ? FontWeight.w600 : FontWeight.w900)),
                  subtitle: Text(item.message, style: const TextStyle(fontSize: 10, height: 1.6, color: AppColors.muted)),
                );
              },
            )),
        ]),
      ),
    ),
  );
}
