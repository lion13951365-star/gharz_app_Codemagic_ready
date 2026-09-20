import 'package:flutter_test/flutter_test.dart';
import 'package:gharz_app/core/finance/financial_engine.dart';
import 'package:gharz_app/core/models/installment.dart';

void main() {
  test('late fee and payable are calculated with integer تومان values', () {
    const engine = FinancialEngine();
    const installment = LoanInstallment(
      number: 1,
      amount: 2500000,
      dueDate: '۱۴۰۵/۰۷/۰۱',
      status: InstallmentStatus.overdue,
      lateFee: 150000,
    );

    expect(engine.lateFee(3), 150000);
    expect(engine.payable(installment), 2650000);
  });
}
