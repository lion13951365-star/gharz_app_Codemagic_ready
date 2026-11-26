import 'dart:math' as math;

class LoanScore {
  final double total;
  final double saving;
  final double shares;
  final double repayment;
  final bool hasLoanHistory;

  const LoanScore(this.total, this.saving, this.shares, this.repayment, this.hasLoanHistory);

  static LoanScore calculate({
    required double averageSaving,
    required double target,
    required int timelyShares,
    required int dueShares,
    required int timelyInstallments,
    required int dueInstallments,
    required double savingWeight,
    required double shareWeight,
    required double repaymentWeight,
  }) {
    final sw = math.max(0.0, savingWeight);
    final mw = math.max(0.0, shareWeight);
    final rw = math.max(0.0, repaymentWeight);
    final hasHistory = dueInstallments > 0;
    final useSaving = target > 0;
    final useShares = dueShares > 0;
    final weights = (useSaving ? sw : 0.0) + (useShares ? mw : 0.0) + (hasHistory ? rw : 0.0);
    if (weights <= 0) return const LoanScore(0, 0, 0, 0, false);
    final savingRatio = target <= 0 ? 0.0 : math.max(0.0, math.min(averageSaving / target, 1.0));
    final shareRatio = dueShares <= 0 ? 0.0 : math.min(timelyShares / dueShares, 1.0);
    final repaymentRatio = dueInstallments <= 0 ? 0.0 : math.min(timelyInstallments / dueInstallments, 1.0);
    final savingScore = useSaving ? (100.0 * sw / weights * savingRatio).toDouble() : 0.0;
    final shareScore = useShares ? (100.0 * mw / weights * shareRatio).toDouble() : 0.0;
    final repaymentScore = hasHistory ? (100.0 * rw / weights * repaymentRatio).toDouble() : 0.0;
    final totalScore = (savingScore + shareScore + repaymentScore).clamp(0.0, 100.0).toDouble();
    return LoanScore(totalScore, savingScore, shareScore, repaymentScore, hasHistory);
  }

  int suggestedLoan(int averageSaving, double multiplier, int cap) {
    final estimate = math.max(0, (averageSaving * multiplier * total / 100).round()).toInt();
    return cap > 0 ? math.min(estimate, cap) : estimate;
  }
}
