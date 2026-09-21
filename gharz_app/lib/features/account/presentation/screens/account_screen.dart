import 'package:flutter/material.dart';
import '../../../../core/models/transaction.dart';
import '../../../../core/state/app_state.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/section_title.dart';
import '../../../../core/widgets/soft_card.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  TransactionType? filter;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appState,
      builder: (context, _) {
        final allItems = appState.visibleTransactions;
        final items = filter == null
            ? allItems
            : allItems.where((e) => e.type == filter).toList();

        return CustomScrollView(
          key: const ValueKey('account'),
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  const Text('حساب من', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.ink)),
                  const SizedBox(height: 18),
                  SoftCard(
                    color: AppColors.primarySoft,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('موجودی قابل مشاهده', style: TextStyle(color: AppColors.muted)),
                      const SizedBox(height: 10),
                      Text('${_money(appState.balance)} تومان', style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 16),
                      Row(children: [
                        _Stat(title: 'مانده وام', value: _money(appState.visibleLoans.fold(0, (sum, loan) => sum + appState.financialEngine.remainingPrincipal(loan)))),
                        _Stat(title: 'امتیاز', value: '${appState.memberScore}'),
                        _Stat(title: 'معوق', value: '${appState.visibleLoans.where((loan) => loan.overdueDays > 0).length}'),
                      ]),
                    ]),
                  ),
                  const SizedBox(height: 24),
                  SectionTitle(title: 'گردش حساب', action: filter == null ? 'فیلتر' : 'حذف فیلتر', onAction: () => _showFilter(context)),
                  const SizedBox(height: 10),
                  SoftCard(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                    child: Column(children: [
                      for (var i = 0; i < items.length; i++) ...[
                        _TransactionRow(transaction: items[i]),
                        if (i != items.length - 1) const Divider(color: AppColors.line, height: 1),
                      ],
                    ]),
                  ),
                ]),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showFilter(BuildContext context) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('فیلتر گردش حساب', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 14),
          for (final type in <TransactionType?>[null, TransactionType.share, TransactionType.savings, TransactionType.donation, TransactionType.installment, TransactionType.loanDisbursement])
            ListTile(
              title: Text(_label(type)),
              trailing: filter == type ? const Icon(Icons.check_rounded, color: AppColors.primary) : null,
              onTap: () { setState(() => filter = type); Navigator.pop(context); },
            ),
        ]),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.title, required this.value});
  final String title, value;
  @override Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 9, color: AppColors.muted)), const SizedBox(height: 3), Text(value, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800))]);
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({required this.transaction});
  final AccountTransaction transaction;
  @override Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 15),
    child: Row(children: [
      Container(width: 38, height: 38, decoration: BoxDecoration(color: transaction.inflow ? AppColors.primarySoft : AppColors.peachSoft, borderRadius: BorderRadius.circular(13)), child: Icon(transaction.inflow ? Icons.south_west_rounded : Icons.north_east_rounded, size: 18, color: transaction.inflow ? AppColors.primary : AppColors.warning)),
      const SizedBox(width: 11),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(transaction.title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)), const SizedBox(height: 3), Text(transaction.date, style: const TextStyle(fontSize: 9, color: AppColors.muted))])),
      Text('${transaction.inflow ? '+' : '-'}${_money(transaction.amount)}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: transaction.inflow ? AppColors.success : AppColors.danger)),
    ]),
  );
}

String _label(TransactionType? type) => switch (type) {
  null => 'همه تراکنش‌ها',
  TransactionType.share => 'سهم ماهانه',
  TransactionType.savings => 'پس‌انداز',
  TransactionType.donation => 'بلاعوض',
  TransactionType.installment => 'اقساط',
  TransactionType.loanDisbursement => 'دریافت وام',
};

String _money(int value) => value.toString().replaceAllMapped(RegExp(r'(?<!^)(?=(\d{3})+$)'), (_) => ',');
