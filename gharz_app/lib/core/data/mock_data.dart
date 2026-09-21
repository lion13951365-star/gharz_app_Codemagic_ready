import '../models/fund.dart';
import '../models/loan.dart';
import '../models/member.dart';
import '../models/transaction.dart';

class MockData {
  static final fund = Fund(
    id: 'fund-001',
    name: 'صندوق همدلی',
    plan: SubscriptionPlan.growth,
    memberCount: 86,
    monthlyShare: 1000000,
  );

  static const member = Member(
    id: 'member-001',
    name: 'علی رضایی',
    phone: '۰۹۱۲۱۲۳۴۵۶۷',
    nationalId: '۰۰۱۲۳۴۵۶۷۸',
    joinDate: '۱۴۰۲/۰۴/۱۵',
    score: 7850,
    balance: 25800000,
    activeLoans: 2,
  );

  static final loans = <Loan>[
    Loan(
      id: 'loan-001',
      title: 'وام ضروری',
      amount: 50000000,
      installmentAmount: 2500000,
      totalInstallments: 20,
      paidInstallments: 12,
      dueDate: '۱۴۰۵/۰۷/۰۱',
      memberId: 'm1',
    ),
    Loan(
      id: 'loan-002',
      title: 'وام خرید',
      amount: 30000000,
      installmentAmount: 2500000,
      totalInstallments: 12,
      paidInstallments: 5,
      dueDate: '۱۴۰۵/۰۸/۰۱',
      overdueDays: 3,
      memberId: 'm1',
    ),
  ];

  static const transactions = <AccountTransaction>[
    AccountTransaction(id: 't1', title: 'واریز سهم ماهانه', date: '۱۴۰۵/۰۶/۰۱', amount: 1000000, type: TransactionType.share, inflow: true, memberId: 'm1'),
    AccountTransaction(id: 't2', title: 'پرداخت قسط وام', date: '۱۴۰۵/۰۵/۲۸', amount: 2500000, type: TransactionType.installment, inflow: false, memberId: 'm1'),
    AccountTransaction(id: 't3', title: 'افزایش پس‌انداز', date: '۱۴۰۵/۰۵/۱۵', amount: 3000000, type: TransactionType.savings, inflow: true, memberId: 'm1'),
    AccountTransaction(id: 't4', title: 'واریز بلاعوض', date: '۱۴۰۵/۰۵/۱۰', amount: 500000, type: TransactionType.donation, inflow: true, memberId: 'm1'),
  ];

  static const members = <Member>[
    Member(id: 'm1', name: 'علی رضایی', phone: '۰۹۱۲۱۲۳۴۵۶۷', nationalId: '۰۰۱۲۳۴۵۶۷۸', joinDate: '۱۴۰۲/۰۴/۱۵', score: 7850, balance: 25800000, activeLoans: 2),
    Member(id: 'm2', name: 'مریم احمدی', phone: '۰۹۱۳۲۲۲۲۲۲۲', nationalId: '۰۰۲۳۴۵۶۷۸۹', joinDate: '۱۴۰۲/۰۷/۱۰', score: 8120, balance: 32400000, activeLoans: 1),
    Member(id: 'm3', name: 'حسین کریمی', phone: '۰۹۱۴۳۳۳۳۳۳۳', nationalId: '۰۰۳۴۵۶۷۸۹۰', joinDate: '۱۴۰۳/۰۱/۲۰', score: 6410, balance: 14600000, activeLoans: 1),
    Member(id: 'm4', name: 'سارا محمدی', phone: '۰۹۱۵۴۴۴۴۴۴۴', nationalId: '۰۰۴۵۶۷۸۹۰۱', joinDate: '۱۴۰۳/۰۵/۰۸', score: 9030, balance: 41800000, activeLoans: 0),
  ];
}
