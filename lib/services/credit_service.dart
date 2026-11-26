import '../data/app_database.dart';
import '../domain/loan_score.dart';

class CreditAssessment {
  final LoanScore score;
  final int averageSaving;
  final int suggestedAmount;
  const CreditAssessment(this.score, this.averageSaving, this.suggestedAmount);
}

class CreditService {
  Future<CreditAssessment> assess(int fundId, int memberId) async {
    final db = await AppDatabase.instance.database;
    final fund = (await db.query('funds', where: 'id=?', whereArgs: [fundId])).first;
    final months = fund['score_lookback'] as int;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month - months + 1, 1);
    final grantsCount = (fund['grant_counts_saving'] as int) == 1;
    final savingTypes = grantsCount ? "'saving_in','saving_out','opening_saving','grant'" : "'saving_in','saving_out','opening_saving'";
    final savingsRows = await db.rawQuery(
      'SELECT type,amount,date FROM transactions WHERE fund_id=? AND member_id=? AND date<? AND type IN ($savingTypes) ORDER BY date,id',
      [fundId, memberId, now.toIso8601String()],
    );
    var balance = 0;
    var rowIndex = 0;
    final monthlyBalances = <int>[];
    for (var offset = 0; offset < months; offset++) {
      final month = DateTime(start.year, start.month + offset, 1);
      final nextMonth = DateTime(month.year, month.month + 1, 1);
      while (rowIndex < savingsRows.length && DateTime.parse(savingsRows[rowIndex]['date'] as String).isBefore(nextMonth)) {
        final row = savingsRows[rowIndex++];
        final amount = row['amount'] as int;
        final type = row['type'] as String;
        if (type == 'saving_in' || type == 'opening_saving' || type == 'grant') {
          balance += amount;
        } else if (type == 'saving_out') {
          balance -= amount;
        }
      }
      monthlyBalances.add(balance < 0 ? 0 : balance);
    }
    final averageSaving = monthlyBalances.isEmpty ? 0 : (monthlyBalances.reduce((a, b) => a + b) / monthlyBalances.length).round();

    final shareAmount = fund['share_amount'] as int;
    final joinedValue = (await db.query('members', columns: ['joined_at'], where: 'id=?', whereArgs: [memberId])).first['joined_at'] as String;
    final joinedAt = DateTime.parse(joinedValue);
    final duePeriods = <String>[];
    for (var offset = 0; offset < months; offset++) {
      final month = DateTime(start.year, start.month + offset, 1);
      final dueDate = DateTime(month.year, month.month + 1, 1).subtract(const Duration(milliseconds: 1));
      if (!dueDate.isAfter(now) && !month.isBefore(DateTime(joinedAt.year, joinedAt.month, 1))) {
        duePeriods.add('${month.year}-${month.month.toString().padLeft(2, '0')}');
      }
    }
    final paidRows = await db.query(
      'transactions',
      columns: ['date'],
      where: "fund_id=? AND member_id=? AND type='share'",
      whereArgs: [fundId, memberId],
    );
    final timelyPeriods = <String>{};
    for (final row in paidRows) {
      final paidDate = DateTime.parse(row['date'] as String);
      final key = '${paidDate.year}-${paidDate.month.toString().padLeft(2, '0')}';
      final dueDate = DateTime(paidDate.year, paidDate.month + 1, 1).subtract(const Duration(milliseconds: 1));
      if (!paidDate.isAfter(dueDate)) timelyPeriods.add(key);
    }

    final installmentRows = await db.rawQuery(
      'SELECT i.due_date,i.amount,i.paid_amount,i.paid_at FROM installments i JOIN loans l ON l.id=i.loan_id WHERE l.fund_id=? AND l.member_id=? AND i.due_date<=?',
      [fundId, memberId, now.toIso8601String()],
    );
    final timelyInstallments = installmentRows.where((row) {
      final paidAt = row['paid_at'];
      return paidAt != null &&
          (row['paid_amount'] as int) >= (row['amount'] as int) &&
          !DateTime.parse(paidAt as String).isAfter(DateTime.parse(row['due_date'] as String));
    }).length;

    final score = LoanScore.calculate(
      averageSaving: averageSaving.toDouble(),
      target: (fund['score_target'] as int).toDouble(),
      timelyShares: duePeriods.where(timelyPeriods.contains).length,
      dueShares: shareAmount > 0 ? duePeriods.length : 0,
      timelyInstallments: timelyInstallments,
      dueInstallments: installmentRows.length,
      savingWeight: (fund['weight_saving'] as num).toDouble(),
      shareWeight: (fund['weight_share'] as num).toDouble(),
      repaymentWeight: (fund['weight_repayment'] as num).toDouble(),
    );
    final suggested = score.suggestedLoan(averageSaving, (fund['loan_multiplier'] as num).toDouble(), fund['loan_cap'] as int);
    return CreditAssessment(score, averageSaving, suggested);
  }
}
