import '../data/app_database.dart';
import '../domain/loan_score.dart';

class CreditAssessment {
  final LoanScore score;
  final int averageEffectiveCapital;
  final int suggestedAmount;

  const CreditAssessment(
    this.score,
    this.averageEffectiveCapital,
    this.suggestedAmount,
  );
}

class CreditService {
  Future<CreditAssessment> assess(int fundId, int memberId) async {
    final db = await AppDatabase.instance.database;
    final fundRows = await db.query(
      'funds',
      where: 'id = ?',
      whereArgs: [fundId],
      limit: 1,
    );
    if (fundRows.isEmpty) throw StateError('صندوق پیدا نشد.');
    final fund = fundRows.first;

    final lookbackMonths = (fund['score_lookback'] as int?) ?? 12;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month - lookbackMonths + 1, 1);
    final grantsCount = (fund['grant_counts_saving'] as int? ?? 0) == 1;

    // All financial movements are replayed locally from SQLite. This rebuilds
    // historical capital/debt without daily background jobs or internet access.
    final rows = await db.query(
      'transactions',
      columns: ['id', 'type', 'amount', 'date'],
      where: 'fund_id = ? AND member_id = ? AND date <= ?',
      whereArgs: [fundId, memberId, now.toIso8601String()],
      orderBy: 'date ASC, id ASC',
    );

    var memberCapital = 0;
    var outstandingLoan = 0;

    void applyMovement(Map<String, Object?> row) {
      final type = row['type'] as String;
      final amount = (row['amount'] as num).toInt();
      switch (type) {
        case 'share':
        case 'opening_share':
        case 'saving_in':
        case 'opening_saving':
          memberCapital += amount;
          break;
        case 'saving_out':
        case 'share_out':
        case 'adjustment_out':
          memberCapital -= amount;
          break;
        case 'adjustment_in':
          memberCapital += amount;
          break;
        case 'grant':
          if (grantsCount) memberCapital += amount;
          break;
        case 'loan_given':
          outstandingLoan += amount;
          break;
        case 'opening_loan':
          outstandingLoan = amount;
          break;
        case 'loan_payment':
          outstandingLoan -= amount;
          break;
      }
      if (memberCapital < 0) memberCapital = 0;
      if (outstandingLoan < 0) outstandingLoan = 0;
    }

    int effectiveCapital() {
      // Shares and savings are treated identically. Outstanding loans offset
      // that capital; only any remaining net capital earns capital points.
      return (memberCapital - outstandingLoan).clamp(0, 1 << 62).toInt();
    }

    var cursor = start;
    var weightedCapitalMilliseconds = 0.0;
    for (final row in rows) {
      final movementDate = DateTime.parse(row['date'] as String);
      if (!movementDate.isBefore(start)) break;
      applyMovement(row);
    }

    for (final row in rows) {
      final movementDate = DateTime.parse(row['date'] as String);
      if (movementDate.isBefore(start)) continue;
      if (movementDate.isAfter(now)) break;
      if (movementDate.isAfter(cursor)) {
        weightedCapitalMilliseconds +=
            effectiveCapital().toDouble() * movementDate.difference(cursor).inMilliseconds;
        cursor = movementDate;
      }
      applyMovement(row);
    }
    if (now.isAfter(cursor)) {
      weightedCapitalMilliseconds +=
          effectiveCapital().toDouble() * now.difference(cursor).inMilliseconds;
    }
    final elapsedMilliseconds = now.difference(start).inMilliseconds;
    final averageEffectiveCapital = elapsedMilliseconds <= 0
        ? effectiveCapital()
        : (weightedCapitalMilliseconds / elapsedMilliseconds).round();

    // Monthly share discipline: a period counts only when the full configured
    // share amount was received during that month, not merely any transaction.
    final shareAmount = (fund['share_amount'] as num?)?.toInt() ?? 0;
    final joinedRows = await db.query(
      'members',
      columns: ['joined_at'],
      where: 'id = ? AND fund_id = ?',
      whereArgs: [memberId, fundId],
      limit: 1,
    );
    if (joinedRows.isEmpty) throw StateError('عضو پیدا نشد.');
    final joinedAt = DateTime.parse(joinedRows.first['joined_at'] as String);
    final duePeriods = <String>[];
    for (var offset = 0; offset < lookbackMonths; offset++) {
      final month = DateTime(start.year, start.month + offset, 1);
      final monthEnd = DateTime(month.year, month.month + 1, 1);
      if (!monthEnd.isAfter(now) &&
          !month.isBefore(DateTime(joinedAt.year, joinedAt.month, 1))) {
        duePeriods.add(_monthKey(month));
      }
    }

    final paidShareRows = await db.query(
      'transactions',
      columns: ['amount', 'date'],
      where: "fund_id = ? AND member_id = ? AND type = 'share' AND date >= ? AND date <= ?",
      whereArgs: [fundId, memberId, start.toIso8601String(), now.toIso8601String()],
    );
    final paidByMonth = <String, int>{};
    for (final row in paidShareRows) {
      final date = DateTime.parse(row['date'] as String);
      final key = _monthKey(date);
      paidByMonth[key] = (paidByMonth[key] ?? 0) + (row['amount'] as num).toInt();
    }
    final timelyShares = shareAmount <= 0
        ? 0
        : duePeriods.where((key) => (paidByMonth[key] ?? 0) >= shareAmount).length;
    final scoredSharePeriods = shareAmount > 0 ? duePeriods.length : 0;

    final installmentRows = await db.rawQuery(
      '''SELECT i.due_date, i.amount, i.paid_amount, i.paid_at
         FROM installments i
         JOIN loans l ON l.id = i.loan_id
         WHERE l.fund_id = ? AND l.member_id = ? AND i.due_date <= ?''',
      [fundId, memberId, now.toIso8601String()],
    );
    final timelyInstallments = installmentRows.where((row) {
      final paidAt = row['paid_at'];
      return paidAt != null &&
          (row['paid_amount'] as num) >= (row['amount'] as num) &&
          !DateTime.parse(paidAt as String)
              .isAfter(DateTime.parse(row['due_date'] as String));
    }).length;

    final score = LoanScore.calculate(
      averageEffectiveCapital: averageEffectiveCapital.toDouble(),
      target: ((fund['score_target'] as num?) ?? 10000000).toDouble(),
      timelyShares: timelyShares,
      dueShares: scoredSharePeriods,
      timelyInstallments: timelyInstallments,
      dueInstallments: installmentRows.length,
    );

    final multiplier = ((fund['loan_multiplier'] as num?) ?? 3).toDouble();
    final cap = (fund['loan_cap'] as num?)?.toInt() ?? 0;
    final suggested = score.suggestedLoan(
      averageEffectiveCapital,
      multiplier,
      cap,
    );
    return CreditAssessment(score, averageEffectiveCapital, suggested);
  }

  String _monthKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}';
}
