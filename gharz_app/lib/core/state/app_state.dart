import 'package:flutter/foundation.dart';
import '../data/mock_data.dart';
import '../models/installment.dart';
import '../models/loan.dart';
import '../models/member.dart';
import '../models/transaction.dart';

final appState = AppState();

class LoanRequest {
  LoanRequest({required this.id, required this.memberName, required this.amount, required this.term, required this.date, this.status = 'در انتظار'});
  final String id;
  final String memberName;
  final int amount;
  final int term;
  final String date;
  String status;
}

class AppState extends ChangeNotifier {
  bool managerMode = false;
  bool balanceVisible = true;
  final loans = MockData.loans;
  final transactions = List<AccountTransaction>.from(MockData.transactions);
  final members = List<Member>.from(MockData.members);
  final loanRequests = <LoanRequest>[
    LoanRequest(id: 'r1', memberName: 'مریم احمدی', amount: 40000000, term: 16, date: '۱۴۰۵/۰۶/۱۹'),
    LoanRequest(id: 'r2', memberName: 'حسین کریمی', amount: 25000000, term: 12, date: '۱۴۰۵/۰۶/۲۰'),
    LoanRequest(id: 'r3', memberName: 'سارا محمدی', amount: 60000000, term: 24, date: '۱۴۰۵/۰۶/۲۱'),
  ];
  int balance = MockData.member.balance;

  void toggleManagerMode() {
    managerMode = !managerMode;
    notifyListeners();
  }

  void toggleBalanceVisibility() {
    balanceVisible = !balanceVisible;
    notifyListeners();
  }

  void addMember({required String name, required String phone}) {
    members.insert(0, Member(
      id: 'm-${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      phone: phone,
      joinDate: '۱۴۰۵/۰۶/۲۱',
      score: 0,
      balance: 0,
      activeLoans: 0,
    ));
    notifyListeners();
  }

  void approveRequest(LoanRequest request) {
    request.status = 'تأیید شد';
    notifyListeners();
  }

  void rejectRequest(LoanRequest request) {
    request.status = 'رد شد';
    notifyListeners();
  }

  List<LoanInstallment> installmentsFor(Loan loan) {
    return List.generate(loan.totalInstallments, (index) {
      final number = index + 1;
      final paid = number <= loan.paidInstallments;
      final next = !paid && number == loan.paidInstallments + 1;
      final overdue = next && loan.overdueDays > 0;
      return LoanInstallment(
        number: number,
        amount: loan.installmentAmount,
        dueDate: _installmentDate(loan, number),
        status: paid
            ? InstallmentStatus.paid
            : overdue
                ? InstallmentStatus.overdue
                : next
                    ? InstallmentStatus.next
                    : InstallmentStatus.upcoming,
        lateFee: overdue ? loan.overdueDays * 50000 : 0,
      );
    });
  }

  void payInstallment(Loan loan) {
    if (loan.paidInstallments >= loan.totalInstallments) return;
    loan.paidInstallments++;
    loan.overdueDays = 0;
    balance -= loan.installmentAmount;
    transactions.insert(
      0,
      AccountTransaction(
        id: 'payment-${DateTime.now().millisecondsSinceEpoch}',
        title: 'پرداخت قسط ${loan.title}',
        date: '۱۴۰۵/۰۶/۲۱',
        amount: loan.installmentAmount,
        type: TransactionType.installment,
        inflow: false,
      ),
    );
    notifyListeners();
  }

  String _installmentDate(Loan loan, int number) {
    if (number == loan.paidInstallments + 1) return loan.dueDate;
    final month = ((number - 1) % 12) + 1;
    final day = loan.dueDate.length >= 2 ? loan.dueDate.substring(loan.dueDate.length - 2) : '۰۱';
    return '۱۴۰۵/${month.toString().padLeft(2, '0')}/$day';
  }
}
