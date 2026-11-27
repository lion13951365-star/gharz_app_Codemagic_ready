import 'dart:math' as math;

/// Credit score: 85% capital held over time, 7.5% share discipline,
/// and 7.5% timely loan repayment. Missing history is neutral: available
/// criteria are proportionally normalized instead of penalizing the member.
class LoanScore {
  final double total;
  final double saving;
  final double shares;
  final double repayment;
  final bool hasLoanHistory;

  const LoanScore(
    this.total,
    this.saving,
    this.shares,
    this.repayment,
    this.hasLoanHistory,
  );

  static LoanScore calculate({
    required double averageEffectiveCapital,
    required double target,
    required int timelyShares,
    required int dueShares,
    required int timelyInstallments,
    required int dueInstallments,
  }) {
    const capitalWeight = 85.0;
    const shareWeight = 7.5;
    const repaymentWeight = 7.5;

    final hasCapitalTarget = target > 0;
    final hasShareHistory = dueShares > 0;
    final hasLoanHistory = dueInstallments > 0;
    final activeWeight = (hasCapitalTarget ? capitalWeight : 0.0) +
        (hasShareHistory ? shareWeight : 0.0) +
        (hasLoanHistory ? repaymentWeight : 0.0);

    if (activeWeight <= 0) {
      return const LoanScore(0, 0, 0, 0, false);
    }

    final capitalRatio = hasCapitalTarget
        ? (averageEffectiveCapital / target).clamp(0.0, 1.0).toDouble()
        : 0.0;
    final shareRatio = hasShareHistory
        ? (timelyShares / dueShares).clamp(0.0, 1.0).toDouble()
        : 0.0;
    final repaymentRatio = hasLoanHistory
        ? (timelyInstallments / dueInstallments).clamp(0.0, 1.0).toDouble()
        : 0.0;

    final capitalScore = hasCapitalTarget
        ? (capitalWeight * capitalRatio * 100 / activeWeight).toDouble()
        : 0.0;
    final shareScore = hasShareHistory
        ? (shareWeight * shareRatio * 100 / activeWeight).toDouble()
        : 0.0;
    final repaymentScore = hasLoanHistory
        ? (repaymentWeight * repaymentRatio * 100 / activeWeight).toDouble()
        : 0.0;

    final total = (capitalScore + shareScore + repaymentScore)
        .clamp(0.0, 100.0)
        .toDouble();
    return LoanScore(
      total,
      capitalScore,
      shareScore,
      repaymentScore,
      hasLoanHistory,
    );
  }

  int suggestedLoan(int averageEffectiveCapital, double multiplier, int cap) {
    final estimate = math.max(
      0,
      (averageEffectiveCapital * multiplier * total / 100).round(),
    ).toInt();
    return cap > 0 ? math.min(estimate, cap) : estimate;
  }
}
