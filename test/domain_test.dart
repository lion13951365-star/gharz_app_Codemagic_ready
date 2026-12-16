import 'package:flutter_test/flutter_test.dart';
import 'package:sandogh_yar/domain/ledger.dart';
import 'package:sandogh_yar/domain/loan_score.dart';
import 'package:sandogh_yar/domain/cash_adjustments.dart';

void main() {
  test('ledger distinguishes deposits and withdrawals', () {
    expect(
      Ledger.net({
        'share': 100,
        'saving_in': 50,
        'opening_saving': 25,
        'saving_out': 20,
        'loan_given': 30,
        'grant': 10,
      }),
      135,
    );
  });

  test('capital-only score is normalized when no other history exists', () {
    final score = LoanScore.calculate(
      averageEffectiveCapital: 100,
      target: 100,
      timelyShares: 0,
      dueShares: 0,
      timelyInstallments: 0,
      dueInstallments: 0,
    );
    expect(score.hasLoanHistory, false);
    expect(score.total, closeTo(100, 0.01));
  });

  test('missing share and loan history does not penalize capital score', () {
    final score = LoanScore.calculate(
      averageEffectiveCapital: 100,
      target: 100,
      timelyShares: 0,
      dueShares: 0,
      timelyInstallments: 0,
      dueInstallments: 0,
    );
    expect(score.total, 100);
  });

  test('uses 85 percent capital and 7.5 percent for each behavior factor', () {
    final score = LoanScore.calculate(
      averageEffectiveCapital: 100,
      target: 100,
      timelyShares: 1,
      dueShares: 2,
      timelyInstallments: 0,
      dueInstallments: 2,
    );
    expect(score.saving, closeTo(85, 0.01));
    expect(score.shares, closeTo(3.75, 0.01));
    expect(score.repayment, closeTo(0, 0.01));
    expect(score.total, closeTo(88.75, 0.01));
  });

  test('score and suggested loan stay within configured limits', () {
    final score = LoanScore.calculate(
      averageEffectiveCapital: 200,
      target: 100,
      timelyShares: 5,
      dueShares: 5,
      timelyInstallments: 5,
      dueInstallments: 5,
    );
    expect(score.total, 100);
    expect(score.suggestedLoan(100, 3, 250), 250);
  });
  test('unclaimed money increases cash and shortage decreases it', () {
    expect(fundCashAdjustmentNet(unclaimed: 1000, shortage: 250), 750);
    expect(fundCashAdjustmentNet(unclaimed: 0, shortage: 205000), -205000);
    expect(fundCashAdjustmentNet(unclaimed: 0, shortage: 2580000), -2580000);
  });

  test('moving legacy negative adjustment into shortage preserves the net', () {
    const legacyImamHasan = -205000;
    const legacyJavanan = -2580000;
    expect(fundCashAdjustmentNet(unclaimed: 0, shortage: legacyImamHasan.abs()), legacyImamHasan);
    expect(fundCashAdjustmentNet(unclaimed: 0, shortage: legacyJavanan.abs()), legacyJavanan);
  });

}
