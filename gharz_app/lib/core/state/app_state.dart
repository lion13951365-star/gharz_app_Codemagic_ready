import 'package:flutter/foundation.dart';
import '../data/mock_data.dart';
import '../models/installment.dart';
import '../models/loan.dart';
import '../models/transaction.dart';

final appState = AppState();

class AppState extends ChangeNotifier {
  bool managerMode = false;
  bool balanceVisible = true;
  final loans = MockData.loans;
  final transactions = List<AccountTransaction>.from(MockData.transactions);
  int balance = MockData.member.balance;

  void toggleManagerMode() {
    managerMode = !managerMode;
    notifyListeners();
  }

  void toggleBalanceVisibility() {
    balanceVisible = !balanceVisible;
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
