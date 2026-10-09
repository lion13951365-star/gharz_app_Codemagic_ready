import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/data/mock_data.dart';
import '../../../../core/models/member.dart';
import '../../../../core/models/app_notification.dart';
import '../../../../core/models/transaction.dart';
import '../../../../core/models/invite.dart';
import '../../../../core/state/app_state.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/section_title.dart';
import '../../../../core/widgets/soft_card.dart';
import 'member_detail_screen.dart';

class ManagerDashboardScreen extends StatefulWidget {
  const ManagerDashboardScreen({super.key});
  @override
  State<ManagerDashboardScreen> createState() => _ManagerDashboardScreenState();
}

class _ManagerDashboardScreenState extends State<ManagerDashboardScreen> {
  String query = '';

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: appState,
        builder: (_, __) {
          final filtered = appState.members.where((m) => m.name.contains(query) || m.phone.contains(query)).toList();
          return CustomScrollView(
            key: const ValueKey('manager'),
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    _Header(onRefresh: () => setState(() {}), onNotifications: () => _showNotifications(context)),
                    const SizedBox(height: 18),
                    const _FundSummary(),
                    const SizedBox(height: 10),
                    _SubscriptionCard(onTap: () => _showPlan(context)),
                    const SizedBox(height: 22),
                    const SectionTitle(title: 'دسترسی مدیریت'),
                    const SizedBox(height: 12),
                    _ManagerActions(onAddMember: () => _showAddMember(context), onAddManager: () => _showAddManager(context)),
                    const SizedBox(height: 24),
                    SectionTitle(title: 'اعضا', action: '${filtered.length} نفر'),
                    const SizedBox(height: 10),
                    TextField(
                      onChanged: (value) => setState(() => query = value),
                      decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'جستجوی نام یا شماره عضو'),
                    ),
                    const SizedBox(height: 10),
                    _MemberList(members: filtered, onTap: (member) => _showMember(context, member)),
                    const SizedBox(height: 24),
                    const SectionTitle(title: 'درخواست‌های وام', action: 'بررسی'),
                    const SizedBox(height: 10),
                    const _RequestList(),
                    const SizedBox(height: 24),
                    const SectionTitle(title: 'گزارش سریع'),
                    const SizedBox(height: 10),
                    _ReportCard(onTap: () => _showReports(context)),
                  ]),
                ),
              ),
            ],
          );
        },
      );

  Future<void> _showAddMember(BuildContext context) async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final nationalId = TextEditingController();
    final password = TextEditingController();
    var obscure = true;
    await showDialog<void>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('افزودن عضو جدید'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'نام و نام خانوادگی')),
              const SizedBox(height: 10),
              TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'شماره موبایل')),
              const SizedBox(height: 10),
              TextField(controller: nationalId, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'کد ملی')),
              if (appState.cloudEnabled) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: password,
                  obscureText: obscure,
                  decoration: InputDecoration(
                    labelText: 'رمز موقت عضو',
                    helperText: 'عضو در اولین ورود مجبور به تغییر این رمز است.',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    suffixIcon: IconButton(onPressed: () => setDialogState(() => obscure = !obscure), icon: Icon(obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined)),
                  ),
                ),
              ],
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
            FilledButton(
              onPressed: () async {
                if (name.text.trim().isEmpty || phone.text.trim().isEmpty) return;
                if (appState.cloudEnabled && password.text.length < 8) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('رمز موقت باید حداقل ۸ کاراکتر باشد.')));
                  return;
                }
                if (appState.cloudEnabled) {
                  final created = await appState.createMemberAccount(
                    name: name.text.trim(),
                    phoneNumber: phone.text.trim(),
                    temporaryPassword: password.text,
                    nationalId: nationalId.text.trim(),
                  );
                  if (!context.mounted) return;
                  if (created == null) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ساخت حساب عضو انجام نشد.')));
                    return;
                  }
                  Navigator.pop(dialogContext);
                  _showInvite(context, created, temporaryPassword: password.text);
                  return;
                }
                final created = appState.createInvite(name: name.text.trim(), phoneNumber: phone.text.trim(), nationalId: nationalId.text.trim());
                if (created == null) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ظرفیت پلن ' + appState.fund.planTitle + ' تکمیل شده است.')));
                  return;
                }
                Navigator.pop(dialogContext);
                _showInvite(context, created);
              },
              child: const Text('ساخت حساب عضو'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    phone.dispose();
    nationalId.dispose();
    password.dispose();
  }

  Future<void> _showAddManager(BuildContext context) async {
    final name = TextEditingController();
    final phone = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('افزودن مدیر'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'نام و نام خانوادگی')),
          const SizedBox(height: 10),
          TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'شماره موبایل مدیر جدید')),
          const SizedBox(height: 10),
          const Text('مدیر جدید باید با همین شماره ثبت‌نام کند و رمز خودش را انتخاب کند.', style: TextStyle(fontSize: 11, height: 1.6, color: AppColors.muted)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
          FilledButton(
            onPressed: () async {
              if (name.text.trim().isEmpty || phone.text.trim().isEmpty) return;
              final ok = await appState.createManagerAccount(
                name: name.text.trim(),
                phoneNumber: phone.text.trim(),
                temporaryPassword: 'invite-only-password',
              );
              if (!context.mounted) return;
              if (!ok) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('دعوت مدیر انجام نشد. اتصال و دسترسی مدیر را بررسی کنید.')));
                return;
              }
              Navigator.pop(dialogContext);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('دعوت مدیر ثبت شد. مدیر جدید باید با همین شماره ثبت‌نام کند.')));
            },
            child: const Text('ارسال دعوت مدیر'),
          ),
        ],
      ),
    );
    name.dispose();
    phone.dispose();
  }

  void _showInvite(BuildContext context, MemberInvite invite, {String? temporaryPassword}) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        backgroundColor: AppColors.surface,
        builder: (_) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('حساب عضو آماده شد', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text('برای ' + invite.memberName + ' حساب ' + invite.phone + ' ساخته شد.', style: const TextStyle(color: AppColors.muted)),
              if (temporaryPassword != null) ...[
                const SizedBox(height: 14),
                SoftCard(color: AppColors.peachSoft, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('رمز موقت', style: TextStyle(fontSize: 11, color: AppColors.muted)),
                  const SizedBox(height: 5),
                  SelectableText(temporaryPassword, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
                  const SizedBox(height: 5),
                  const Text('این رمز را فقط در اختیار خود عضو بگذارید؛ عضو در اولین ورود باید آن را تغییر دهد.', style: TextStyle(fontSize: 11, height: 1.6, color: AppColors.ink)),
                ])),
              ],
              const SizedBox(height: 12),
              if (temporaryPassword != null)
                SizedBox(width: double.infinity, child: OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: 'شماره: ' + invite.phone + '\nرمز موقت: ' + temporaryPassword));
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اطلاعات ورود کپی شد.')));
                  },
                  icon: const Icon(Icons.copy_rounded),
                  label: const Text('کپی اطلاعات ورود'),
                )),
              const SizedBox(height: 8),
              const Text('ورود عضو با شماره موبایل و رمز انجام می‌شود و نقش عضو از سرور تشخیص داده می‌شود.', style: TextStyle(fontSize: 11, height: 1.7, color: AppColors.muted)),
            ]),
          ),
        ),
      );

  void _showMember(BuildContext context, Member member) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => MemberDetailScreen(memberId: member.id)));

  void _showPlan(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        backgroundColor: AppColors.surface,
        builder: (_) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('اشتراک صندوق', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text('پلن فعلی: ${appState.fund.planTitle}', style: const TextStyle(color: AppColors.muted)),
              const SizedBox(height: 18),
              _ReportLine(title: 'اعضای استفاده‌شده', value: '${appState.members.length} نفر'),
              _ReportLine(title: 'ظرفیت پلن', value: '${appState.fund.memberLimit} نفر'),
              _ReportLine(title: 'ظرفیت باقی‌مانده', value: '${appState.fund.memberLimit - appState.members.length} نفر'),
              const SizedBox(height: 10),
              const SoftCard(color: AppColors.primarySoft, child: Text('در این نسخه انتخاب پلن و پرداخت اشتراک شبیه‌سازی نشده است. محدودیت تعداد اعضا از داخل برنامه اعمال می‌شود و پرداخت واقعی در اتصال Backend اضافه خواهد شد.', style: TextStyle(fontSize: 11, height: 1.7))),
            ]),
          ),
        ),
      );

  void _showReports(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        backgroundColor: AppColors.surface,
        builder: (_) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Align(alignment: Alignment.centerRight, child: Text('گزارش صندوق', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),
              const SizedBox(height: 18),
              _ReportLine(title: 'نقدینگی صندوق', value: '${_money(appState.fundCashBalance)} تومان'),
              _ReportLine(title: 'موجودی عضو فعال', value: '${_money(appState.balance)} تومان'),
              _ReportLine(title: 'تعداد اعضا', value: '${appState.members.length} نفر'),
              _ReportLine(title: 'موجودی نقد صندوق', value: '${_money(appState.fundCashBalance)} تومان'),
              _ReportLine(title: 'مانده وام‌ها', value: '${_money(appState.totalOutstandingLoans)} تومان'),
              _ReportLine(title: 'اقساط نیازمند پیگیری', value: '${appState.overdueLoanCount} مورد'),
            ]),
          ),
        ),
      );
}

class _Header extends StatelessWidget {
  const _Header({required this.onRefresh, required this.onNotifications});
  final VoidCallback onRefresh;
  final VoidCallback onNotifications;
  @override
  Widget build(BuildContext context) => Row(children: [
        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('مدیریت صندوق', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.ink)), SizedBox(height: 4), Text('کنترل اعضا، وام‌ها و گردش مالی', style: TextStyle(fontSize: 11, color: AppColors.muted))])),
        IconButton(onPressed: onNotifications, icon: Stack(clipBehavior: Clip.none, children: [const Icon(Icons.notifications_none_rounded), if (appState.unreadNotificationCount > 0) Positioned(right: -2, top: -3, child: Container(width: 9, height: 9, decoration: const BoxDecoration(color: AppColors.danger, shape: BoxShape.circle)))])),
        IconButton(onPressed: onRefresh, icon: const Icon(Icons.refresh_rounded)),
        Container(width: 44, height: 44, decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.account_balance_rounded, color: AppColors.primary)),
      ]);
}


  void _showNotifications(BuildContext context) {
    final items = List.of(appState.visibleNotifications);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(child: Text('اعلان‌های مدیر', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),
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

class _FundSummary extends StatelessWidget {
  const _FundSummary();
  @override
  Widget build(BuildContext context) => SoftCard(color: AppColors.primarySoft, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: Text(MockData.fund.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900))), Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)), child: Text(MockData.fund.planTitle, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.primary)))]),
        const SizedBox(height: 18),
        Row(children: [_Kpi(title: 'اعضا', value: '${appState.members.length}'), _Kpi(title: 'سهم ماهانه', value: _money(appState.fund.monthlyShare)), _Kpi(title: 'وام فعال', value: '${appState.loans.where((loan) => loan.remainingInstallments > 0).length}')]),
      ]));
}

class _SubscriptionCard extends StatelessWidget {
  const _SubscriptionCard({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: SoftCard(
        color: AppColors.primarySoft,
        child: Row(children: [
          const Icon(Icons.workspace_premium_rounded, color: AppColors.primary, size: 28),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('پلن ${appState.fund.planTitle}', style: const TextStyle(fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text('${appState.members.length} عضو از ${appState.fund.memberLimit} عضو مجاز', style: const TextStyle(fontSize: 10, color: AppColors.muted)),
          ])),
          Text('${appState.fund.memberLimit - appState.members.length}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        ]),
      ),
      );
}

class _Kpi extends StatelessWidget { const _Kpi({required this.title, required this.value}); final String title, value; @override Widget build(BuildContext context) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 9, color: AppColors.muted)), const SizedBox(height: 4), Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900))])); }

class _ManagerActions extends StatelessWidget {
  const _ManagerActions({required this.onAddMember, required this.onAddManager});
  final VoidCallback onAddMember;
  final VoidCallback onAddManager;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: _Action(icon: Icons.group_add_rounded, title: 'افزودن عضو', onTap: onAddMember)),
        const SizedBox(width: 8),
        Expanded(child: _Action(icon: Icons.admin_panel_settings_outlined, title: 'افزودن مدیر', onTap: onAddManager)),
        const SizedBox(width: 8),
        Expanded(child: _Action(icon: Icons.payments_outlined, title: 'ثبت دریافت', onTap: () => _showMemberPayment(context))),
        const SizedBox(width: 8),
        Expanded(child: _Action(icon: Icons.request_quote_rounded, title: 'درخواست‌ها', onTap: () => _scrollToRequests(context))),
        const SizedBox(width: 8),
        Expanded(child: _Action(icon: Icons.assessment_outlined, title: 'گزارش‌ها', onTap: () => _showQuick(context))),
      ]);
}

void _scrollToRequests(BuildContext context) => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('درخواست‌های وام پایین همین صفحه قرار دارد.')));

void _showQuick(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('گزارش وضعیت صندوق', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            const Text('تصویر لحظه‌ای از عملیات صندوق همدلی', style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 18),
            _ReportLine(title: 'موجودی نقد صندوق', value: '${_money(appState.fundCashBalance)} تومان'),
            _ReportLine(title: 'دریافت‌ها', value: '${_money(appState.totalInflows)} تومان'),
            _ReportLine(title: 'پرداخت‌ها', value: '${_money(appState.totalOutflows)} تومان'),
            _ReportLine(title: 'مانده وام اعضا', value: '${_money(appState.totalOutstandingLoans)} تومان'),
            _ReportLine(title: 'وام‌های دارای تأخیر', value: '${appState.overdueLoanCount} مورد'),
            _ReportLine(title: 'اعضای فعال', value: '${appState.members.length} نفر'),
          ]),
        ),
      ),
    );

Future<void> _showMemberPayment(BuildContext context, {Member? initialMember}) async {
  Member? selected = initialMember ?? (appState.members.isEmpty ? null : appState.members.first);
  TransactionType type = TransactionType.share;
  final amount = TextEditingController(text: '1000000');
  await showDialog<void>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('ثبت دریافت از عضو'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<Member>(
            value: selected,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'عضو'),
            items: [for (final member in appState.members) DropdownMenuItem(value: member, child: Text(member.name))],
            onChanged: (value) => setState(() => selected = value),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<TransactionType>(
            value: type,
            decoration: const InputDecoration(labelText: 'نوع دریافت'),
            items: const [
              DropdownMenuItem(value: TransactionType.share, child: Text('سهم ماهانه')),
              DropdownMenuItem(value: TransactionType.savings, child: Text('پس‌انداز')),
              DropdownMenuItem(value: TransactionType.donation, child: Text('بلاعوض')),
            ],
            onChanged: (value) => setState(() => type = value ?? TransactionType.share),
          ),
          const SizedBox(height: 10),
          TextField(controller: amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مبلغ (تومان)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
          FilledButton(
            onPressed: selected == null ? null : () async {
              final value = int.tryParse(amount.text.replaceAll(',', '').trim());
              if (value == null || value <= 0 || selected == null) return;
              final ok = await appState.recordMemberDeposit(member: selected!, type: type, amount: value);
              if (!context.mounted) return;
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'دریافت با موفقیت ثبت شد.' : 'ثبت دریافت انجام نشد.')));
            },
            child: const Text('ثبت دریافت'),
          ),
        ],
      ),
    ),
  );
  amount.dispose();
}

class _Action extends StatelessWidget { const _Action({required this.icon, required this.title, required this.onTap}); final IconData icon; final String title; final VoidCallback onTap; @override Widget build(BuildContext context) => InkWell(onTap: onTap, borderRadius: BorderRadius.circular(19), child: Container(padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4), decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(19), border: Border.all(color: AppColors.line)), child: Column(children: [Icon(icon, color: AppColors.primary), const SizedBox(height: 8), Text(title, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800))]))); }

class _MemberList extends StatelessWidget {
  const _MemberList({required this.members, required this.onTap});
  final List<Member> members;
  final ValueChanged<Member> onTap;
  @override
  Widget build(BuildContext context) => SoftCard(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5), child: members.isEmpty ? const Padding(padding: EdgeInsets.all(20), child: Center(child: Text('عضوی پیدا نشد'))) : Column(children: [for (final member in members) ListTile(onTap: () => onTap(member), contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), leading: CircleAvatar(backgroundColor: AppColors.primarySoft, child: Text(member.name.substring(0, 1), style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w900))), title: Text(member.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)), subtitle: Text('${member.activeLoans} وام فعال • امتیاز ${member.score}', style: const TextStyle(fontSize: 9, color: AppColors.muted)), trailing: Text(_money(member.balance), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900)))]));
}

class _RequestList extends StatelessWidget {
  const _RequestList();
  @override
  Widget build(BuildContext context) => Column(children: [for (final request in appState.loanRequests) Padding(padding: const EdgeInsets.only(bottom: 10), child: _RequestTile(request: request))]);
}

class _RequestTile extends StatelessWidget {
  const _RequestTile({required this.request});
  final LoanRequest request;
  @override
  Widget build(BuildContext context) {
    final pending = request.status == 'در انتظار';
    return SoftCard(padding: const EdgeInsets.all(15), child: Column(children: [
      Row(children: [const Icon(Icons.request_quote_rounded, color: AppColors.primary), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(request.memberName, style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 3), Text('${_money(request.amount)} تومان • ${request.term} قسط • ${request.date}', style: const TextStyle(fontSize: 10, color: AppColors.muted))])), Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5), decoration: BoxDecoration(color: pending ? AppColors.peachSoft : AppColors.primarySoft, borderRadius: BorderRadius.circular(12)), child: Text(request.status, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: pending ? AppColors.warning : AppColors.primary))) ]),
      if (pending) ...[
        const SizedBox(height: 12),
        Row(children: [Expanded(child: OutlinedButton(onPressed: () async { await appState.rejectRequest(request); }, child: const Text('رد درخواست'))), const SizedBox(width: 8), Expanded(child: FilledButton(onPressed: () async { final ok = await appState.approveRequest(request); if (!context.mounted) return; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'وام تأیید و پرداخت شد.' : 'نقدینگی صندوق برای این وام کافی نیست.'))); }, child: const Text('تأیید وام')))]),
      ],
    ]));
  }
}

class _ReportCard extends StatelessWidget { const _ReportCard({required this.onTap}); final VoidCallback onTap; @override Widget build(BuildContext context) => SoftCard(child: Row(children: [Container(width: 46, height: 46, decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.insights_rounded, color: AppColors.primary)), const SizedBox(width: 12), const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('خلاصه مالی صندوق', style: TextStyle(fontWeight: FontWeight.w800)), SizedBox(height: 4), Text('موجودی، دریافت‌ها، مانده وام و اقساط پیگیری', style: TextStyle(fontSize: 10, color: AppColors.muted))])), IconButton(onPressed: onTap, icon: const Icon(Icons.arrow_back_rounded))])); }

class _MemberMetric extends StatelessWidget { const _MemberMetric({required this.title, required this.value}); final String title, value; @override Widget build(BuildContext context) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 9, color: AppColors.muted)), const SizedBox(height: 4), Text(value, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900))])); }
class _ReportLine extends StatelessWidget { const _ReportLine({required this.title, required this.value}); final String title, value; @override Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [Expanded(child: Text(title, style: const TextStyle(fontSize: 11, color: AppColors.muted))), Text(value, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900))])); }
String _money(int value) => value.toString().replaceAllMapped(RegExp(r'(?<!^)(?=(\d{3})+$)'), (_) => ',');
