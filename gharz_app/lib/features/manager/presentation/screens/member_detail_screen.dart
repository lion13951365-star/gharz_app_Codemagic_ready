import 'package:flutter/material.dart';
import '../../../../core/models/member.dart';
import '../../../../core/models/transaction.dart';
import '../../../../core/state/app_state.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/soft_card.dart';

class MemberDetailScreen extends StatelessWidget {
  const MemberDetailScreen({super.key, required this.memberId});
  final String memberId;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: appState,
        builder: (_, __) {
          final member = appState.members.firstWhere(
            (item) => item.id == memberId,
            orElse: () => const Member(id: '', name: 'عضو پیدا نشد', phone: '', nationalId: '', joinDate: '', score: 0, balance: 0, activeLoans: 0),
          );
          if (member.id.isEmpty) {
            return const Scaffold(body: Center(child: Text('عضو پیدا نشد')));
          }

          final memberLoans = appState.loans.where((loan) => loan.memberId == member.id).toList();
          final memberTransactions = appState.transactions.where((item) => item.memberId == member.id).toList();
          final incoming = memberTransactions.where((item) => item.inflow).fold(0, (sum, item) => sum + item.amount);
          final outgoing = memberTransactions.where((item) => !item.inflow).fold(0, (sum, item) => sum + item.amount);
          final outstanding = memberLoans.fold(0, (sum, loan) => sum + appState.financialEngine.remainingPrincipal(loan));

          return Scaffold(
            appBar: AppBar(title: const Text('پرونده عضو')),
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
                children: [
                  SoftCard(
                    color: AppColors.primarySoft,
                    child: Row(children: [
                      Container(width: 56, height: 56, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)), child: const Icon(Icons.person_rounded, color: AppColors.primary, size: 30)),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(member.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 4),
                        Text(member.phone, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                        const SizedBox(height: 4),
                        Text('کد ملی: ${member.nationalId.isEmpty ? 'ثبت نشده' : member.nationalId}', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                        const SizedBox(height: 4),
                        Text('تاریخ عضویت: ${member.joinDate}', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                      ])),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  _ActionGrid(member: member),
                  const SizedBox(height: 18),
                  Row(children: [
                    Expanded(child: _Metric(title: 'موجودی', value: _money(member.balance))),
                    const SizedBox(width: 8),
                    Expanded(child: _Metric(title: 'امتیاز', value: '${member.score}')),
                    const SizedBox(width: 8),
                    Expanded(child: _Metric(title: 'وام فعال', value: '${member.activeLoans}')),
                  ]),
                  const SizedBox(height: 18),
                  const Text('خلاصه مالی', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 10),
                  SoftCard(child: Column(children: [
                    _Line(title: 'مجموع دریافت‌ها', value: '${_money(incoming)} تومان'),
                    _Line(title: 'مجموع پرداخت‌ها', value: '${_money(outgoing)} تومان'),
                    _Line(title: 'مانده وام‌ها', value: '${_money(outstanding)} تومان'),
                  ])),
                  const SizedBox(height: 18),
                  const Text('وام‌های عضو', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 10),
                  if (memberLoans.isEmpty)
                    const SoftCard(child: Text('این عضو هنوز وامی ندارد.', style: TextStyle(color: AppColors.muted)))
                  else
                    for (final loan in memberLoans)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SoftCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(loan.title, style: const TextStyle(fontWeight: FontWeight.w900)),
                          const SizedBox(height: 8),
                          Text('مبلغ: ${_money(loan.amount)} تومان • مانده: ${_money(loan.remainingAmount)} تومان', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(value: loan.progress, minHeight: 7, borderRadius: BorderRadius.circular(10), backgroundColor: AppColors.primarySoft),
                          const SizedBox(height: 6),
                          Text('${loan.paidInstallments} از ${loan.totalInstallments} قسط پرداخت شده', style: const TextStyle(fontSize: 10)),
                        ])),
                      ),
                  const SizedBox(height: 8),
                  const Text('گردش حساب عضو', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 10),
                  if (memberTransactions.isEmpty)
                    const SoftCard(child: Text('تراکنشی برای این عضو ثبت نشده است.', style: TextStyle(color: AppColors.muted)))
                  else
                    for (final transaction in memberTransactions.take(20))
                      Padding(padding: const EdgeInsets.only(bottom: 8), child: _TransactionTile(transaction: transaction)),
                ],
              ),
            ),
          );
        },
      );
}

class _ActionGrid extends StatelessWidget {
  const _ActionGrid({required this.member});
  final Member member;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('عملیات عضو', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _ActionButton(icon: Icons.payments_outlined, title: 'ثبت دریافت', onTap: () => _showDeposit(context))),
          const SizedBox(width: 8),
          Expanded(child: _ActionButton(icon: Icons.request_page_outlined, title: 'ثبت درخواست وام', onTap: () => _showLoanRequest(context))),
          const SizedBox(width: 8),
          Expanded(child: _ActionButton(icon: Icons.sms_outlined, title: 'پیام به عضو', onTap: () => _showSms(context))),
        ]),
      ]);

  Future<void> _showDeposit(BuildContext context) async {
    final amount = TextEditingController();
    var type = TransactionType.share;
    await showDialog<void>(
      context: context,
      builder: (_) => StatefulBuilder(builder: (context, setState) => AlertDialog(
        title: const Text('ثبت دریافت از عضو'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<TransactionType>(
            value: type,
            decoration: const InputDecoration(labelText: 'نوع دریافت'),
            items: const [
              DropdownMenuItem(value: TransactionType.share, child: Text('سهم ماهانه')),
              DropdownMenuItem(value: TransactionType.savings, child: Text('پس‌انداز')),
              DropdownMenuItem(value: TransactionType.donation, child: Text('وجه بلاعوض')),
            ],
            onChanged: (value) => setState(() => type = value ?? TransactionType.share),
          ),
          const SizedBox(height: 12),
          TextField(controller: amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مبلغ به تومان')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
          FilledButton(
            onPressed: () async {
              final value = int.tryParse(amount.text.replaceAll(',', '').trim()) ?? 0;
              final ok = await appState.recordMemberDeposit(member: member, type: type, amount: value);
              if (!context.mounted) return;
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'دریافت ثبت شد.' : 'مبلغ واردشده معتبر نیست.')));
            },
            child: const Text('ثبت'),
          ),
        ],
      )),
    );
    amount.dispose();
  }

  Future<void> _showLoanRequest(BuildContext context) async {
    final amount = TextEditingController(text: '30000000');
    final term = TextEditingController(text: '12');
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('ثبت درخواست وام'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مبلغ وام')),
          const SizedBox(height: 12),
          TextField(controller: term, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'تعداد اقساط')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
          FilledButton(
            onPressed: () async {
              final value = int.tryParse(amount.text.replaceAll(',', '').trim()) ?? 0;
              final months = int.tryParse(term.text.trim()) ?? 0;
              final ok = await appState.createLoanRequestForMember(member: member, amount: value, term: months);
              if (!context.mounted) return;
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'درخواست وام ثبت شد و در صف بررسی قرار گرفت.' : 'اطلاعات درخواست معتبر نیست.')));
            },
            child: const Text('ثبت درخواست'),
          ),
        ],
      ),
    );
    amount.dispose();
    term.dispose();
  }

  Future<void> _showSms(BuildContext context) async {
    final message = TextEditingController(text: 'سلام ${member.name}، یک اطلاعیه از طرف صندوق همدلی برای شما ثبت شده است.');
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('ارسال پیام به عضو'),
        content: TextField(controller: message, maxLines: 4, decoration: const InputDecoration(labelText: 'متن پیام')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
          FilledButton(
            onPressed: () async {
              final ok = await appState.sendMemberSmsPreview(member: member, message: message.text.trim());
              if (!context.mounted) return;
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'پیامک در حالت آزمایشی ثبت شد.' : 'شماره عضو معتبر نیست.')));
            },
            child: const Text('ارسال'),
          ),
        ],
      ),
    );
    message.dispose();
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.icon, required this.title, required this.onTap});
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: SoftCard(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13), child: Column(children: [
          Icon(icon, color: AppColors.primary, size: 22),
          const SizedBox(height: 7),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800)),
        ])),
      );
}

class _Metric extends StatelessWidget {
  const _Metric({required this.title, required this.value});
  final String title, value;
  @override
  Widget build(BuildContext context) => SoftCard(padding: const EdgeInsets.all(13), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 9, color: AppColors.muted)), const SizedBox(height: 5), Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900))]));
}

class _Line extends StatelessWidget {
  const _Line({required this.title, required this.value});
  final String title, value;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Row(children: [Expanded(child: Text(title, style: const TextStyle(fontSize: 11, color: AppColors.muted))), Text(value, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800))]));
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({required this.transaction});
  final AccountTransaction transaction;
  @override
  Widget build(BuildContext context) => SoftCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), child: Row(children: [
    Icon(transaction.inflow ? Icons.south_west_rounded : Icons.north_east_rounded, color: transaction.inflow ? AppColors.success : AppColors.danger, size: 21),
    const SizedBox(width: 10),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(transaction.title, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)), const SizedBox(height: 3), Text(transaction.date, style: const TextStyle(fontSize: 9, color: AppColors.muted))])),
    Text('${transaction.inflow ? '+' : '-'}${_money(transaction.amount)}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: transaction.inflow ? AppColors.success : AppColors.danger)),
  ]));
}

String _money(int value) => value.toString().replaceAllMapped(RegExp(r'(?<!^)(?=(\d{3})+$)'), (_) => ',');
