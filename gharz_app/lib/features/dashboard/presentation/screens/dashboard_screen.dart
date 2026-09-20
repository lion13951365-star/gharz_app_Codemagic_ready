import 'package:flutter/material.dart';
import '../../../../core/data/mock_data.dart';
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
  @override Widget build(BuildContext context) => CustomScrollView(key: const ValueKey('home'), physics: const BouncingScrollPhysics(), slivers: [
    SliverPadding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 28), sliver: SliverList(delegate: SliverChildListDelegate([
      const _Header(), const SizedBox(height: 18), const _BalanceCard(), const SizedBox(height: 22),
      SectionTitle(title: 'قسط بعدی', action: 'مشاهده وام‌ها', onAction: () {}), const SizedBox(height: 10), const _NextInstallmentCard(),
      const SizedBox(height: 22), const SectionTitle(title: 'دسترسی سریع'), const SizedBox(height: 12), const _QuickActions(),
      const SizedBox(height: 24), SectionTitle(title: 'آخرین فعالیت‌ها', action: 'همه', onAction: () {}), const SizedBox(height: 10), const _ActivityList(),
    ]))),
  ]);
}

class _Header extends StatelessWidget { const _Header(); @override Widget build(BuildContext context) => Row(children: [
  Container(width: 48, height: 48, decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(17)), child: const Icon(Icons.eco_rounded, color: AppColors.primary, size: 26)),
  const SizedBox(width: 12), const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('سلام، علی 👋', style: TextStyle(fontSize: 15, color: AppColors.muted)), SizedBox(height: 3), Text('صندوق همدلی', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: AppColors.ink))])),
  Stack(children: [IconButton(onPressed: () => _showNotifications(context), icon: const Icon(Icons.notifications_none_rounded, size: 28)), Positioned(right: 11, top: 10, child: Container(width: 7, height: 7, decoration: const BoxDecoration(color: AppColors.danger, shape: BoxShape.circle)))])
]); }

void _showNotifications(BuildContext context) => showModalBottomSheet(context: context, showDragHandle: true, backgroundColor: AppColors.surface, builder: (_) => const SafeArea(child: Padding(padding: EdgeInsets.fromLTRB(20, 8, 20, 28), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [Text('اعلان‌ها', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)), SizedBox(height: 18), ListTile(leading: CircleAvatar(backgroundColor: AppColors.primarySoft, child: Icon(Icons.event_available_rounded, color: AppColors.primary)), title: Text('قسط مهر نزدیک است'), subtitle: Text('۱۰ روز تا سررسید باقی مانده است.')), ListTile(leading: CircleAvatar(backgroundColor: AppColors.peachSoft, child: Icon(Icons.stars_rounded, color: AppColors.warning)), title: Text('امتیاز وام شما به‌روزرسانی شد'), subtitle: Text('امتیاز فعلی: ۷,۸۵۰'))]))));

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
            state.balanceVisible ? '۲۵,۸۰۰,۰۰۰' : '••••••••',
            style: const TextStyle(fontSize: 31, fontWeight: FontWeight.w900, letterSpacing: -.5, color: AppColors.ink),
          ),
          const SizedBox(height: 2),
          const Text('تومان', style: TextStyle(fontSize: 13, color: AppColors.muted)),
          const SizedBox(height: 18),
          Row(
            children: [
              const _MiniStat(title: 'پس‌انداز', value: '۱۸,۵۰۰,۰۰۰'),
              Container(width: 1, height: 35, color: Color(0x225F8F7A)),
              const _MiniStat(title: 'بلاعوض', value: '۲,۳۰۰,۰۰۰'),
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
  Widget build(BuildContext context) => SoftCard(
        padding: const EdgeInsets.all(18),
        child: Column(children: [
          Row(children: [
            Container(width: 45, height: 45, decoration: BoxDecoration(color: AppColors.peachSoft, borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.calendar_month_rounded, color: AppColors.warning)),
            const SizedBox(width: 12),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('قسط مهر', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)), SizedBox(height: 3), Text('۱۰ روز تا سررسید', style: TextStyle(color: AppColors.muted, fontSize: 12))])),
            const Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text('۲,۵۰۰,۰۰۰', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)), Text('تومان', style: TextStyle(color: AppColors.muted, fontSize: 11))]),
          ]),
          const SizedBox(height: 14),
          SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: () => _showPaymentInfo(context), icon: const Icon(Icons.arrow_back_rounded, size: 19), label: const Text('پرداخت قسط'))),
        ]),
      );
}
void _showPaymentInfo(BuildContext context) => showDialog(context: context, builder: (_) => AlertDialog(title: const Text('پرداخت قسط'), content: const Text('در این نسخه پرداخت واقعی هنوز به درگاه متصل نیست. اطلاعات قسط آماده اتصال به درگاه در مرحله پرداخت آنلاین است.'), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('متوجه شدم'))]));

class _QuickActions extends StatelessWidget { const _QuickActions(); @override Widget build(BuildContext context) => Row(children: [Expanded(child: _QuickAction(icon: Icons.add_card_rounded, title: 'ثبت واریز', color: AppColors.primarySoft, onTap: () => _showInfo(context, 'ثبت واریز', 'در نسخه عملیاتی، این بخش به پرداخت آنلاین یا ثبت رسید متصل می‌شود.'))), const SizedBox(width: 10), Expanded(child: _QuickAction(icon: Icons.request_quote_outlined, title: 'درخواست وام', color: AppColors.peachSoft, onTap: () => _showInfo(context, 'درخواست وام', 'در مرحله بعد فرم درخواست وام و گردش تأیید مدیر اضافه می‌شود.'))), const SizedBox(width: 10), Expanded(child: _QuickAction(icon: Icons.history_rounded, title: 'گردش حساب', color: const Color(0xFFEDECE8), onTap: () => _showInfo(context, 'گردش حساب', 'برای مشاهده کامل، از بخش «حساب» استفاده کنید.')))]); }
class _QuickAction extends StatelessWidget { const _QuickAction({required this.icon, required this.title, required this.color, required this.onTap}); final IconData icon; final String title; final Color color; final VoidCallback onTap; @override Widget build(BuildContext context) => InkWell(borderRadius: BorderRadius.circular(19), onTap: onTap, child: Container(padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 6), decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(19)), child: Column(children: [Icon(icon, color: AppColors.ink, size: 23), const SizedBox(height: 8), Text(title, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700))]))); }
void _showInfo(BuildContext context, String title, String text) => showDialog(context: context, builder: (_) => AlertDialog(title: Text(title), content: Text(text), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('باشه'))]));

class _ActivityList extends StatelessWidget { const _ActivityList(); @override Widget build(BuildContext context) => const SoftCard(padding: EdgeInsets.symmetric(horizontal: 18, vertical: 5), child: Column(children: [_Activity(icon: Icons.arrow_downward_rounded, title: 'واریز سهم ماهانه', date: '۱۴۰۵/۰۶/۰۱', amount: '+۱,۰۰۰,۰۰۰', positive: true), Divider(height: 1, color: AppColors.line), _Activity(icon: Icons.arrow_upward_rounded, title: 'پرداخت قسط وام', date: '۱۴۰۵/۰۵/۲۸', amount: '-۲,۵۰۰,۰۰۰', positive: false), Divider(height: 1, color: AppColors.line), _Activity(icon: Icons.savings_outlined, title: 'افزایش پس‌انداز', date: '۱۴۰۵/۰۵/۱۵', amount: '+۳,۰۰۰,۰۰۰', positive: true)])); }
class _Activity extends StatelessWidget { const _Activity({required this.icon, required this.title, required this.date, required this.amount, required this.positive}); final IconData icon; final String title, date, amount; final bool positive; @override Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Row(children: [Container(width: 40, height: 40, decoration: BoxDecoration(color: positive ? AppColors.primarySoft : AppColors.peachSoft, borderRadius: BorderRadius.circular(14)), child: Icon(icon, color: positive ? AppColors.primary : AppColors.warning, size: 20)), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)), const SizedBox(height: 4), Text(date, style: const TextStyle(fontSize: 10, color: AppColors.muted))])), Text(amount, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: positive ? AppColors.success : AppColors.danger))])); }
