import '../models/installment.dart';
import '../models/loan.dart';

class FinancialRules {
  const FinancialRules({
    this.lateFeePerDay = 50000,
    this.onTimeScore = 120,
    this.lateScorePenaltyPerDay = 5,
    this.scoreCap = 10000,
  });

  final int lateFeePerDay;
  final int onTimeScore;
  final int lateScorePenaltyPerDay;
  final int scoreCap;
}

class FinancialEngine {
  const FinancialEngine({this.rules = const FinancialRules()});
  final FinancialRules rules;

  int lateFee(int overdueDays) => overdueDays <= 0 ? 0 : overdueDays * rules.lateFeePerDay;
  int payable(LoanInstallment installment) => installment.amount + installment.lateFee;
  int remainingPrincipal(Loan loan) => loan.remainingInstallments * loan.installmentAmount;
  double progress(Loan loan) => loan.totalInstallments == 0 ? 0 : loan.paidInstallments / loan.totalInstallments;

  int calculateScore({required int baseScore, required Iterable<Loan> loans}) {
    var score = baseScore;
    for (final loan in loans) {
      score += loan.paidInstallments * rules.onTimeScore;
      score -= loan.overdueDays * rules.lateScorePenaltyPerDay;
    }
    return score.clamp(0, rules.scoreCap).toInt();
  }

  LoanInstallment nextInstallment(Loan loan) {
    final number = loan.paidInstallments + 1;
    final overdue = loan.overdueDays > 0;
    return LoanInstallment(
      number: number,
      amount: loan.installmentAmount,
      dueDate: loan.dueDate,
      status: overdue ? InstallmentStatus.overdue : InstallmentStatus.next,
      lateFee: lateFee(loan.overdueDays),
    );
  }
}
