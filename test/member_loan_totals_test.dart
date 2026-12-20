import 'package:flutter_test/flutter_test.dart';
import 'package:sandogh_yar/utils/loan_totals.dart';
import 'package:sandogh_yar/utils/formatters.dart';

void main() {
  test('sums current, previous and settled loan principals exactly once', () {
    final loans = <Map<String, Object?>>[
      {'principal': 1000000, 'remaining': 400000}, // active current loan
      {'principal': 500000, 'remaining': 0}, // settled historical loan
      {'principal': 0, 'remaining': 250000}, // old row without principal
      {'principal': 0, 'remaining': 0},
    ];

    expect(totalMemberLoanPrincipal(loans), 1750000);
    expect(totalMemberLoanOutstanding(loans), 650000);
  });

  test('calculates four overdue installments from the 25-month repayment plan', () {
    final overdue = legacyOverdueDueDates(
      issueDate: DateTime(2024, 12, 8),
      principal: 50000000,
      remaining: 11000000,
      asOf: DateTime(2026, 12, 7),
    );
    expect(overdue.length, 4);
  });

  test('includes settled historical loans and counts paired schedule rows once', () {
    final source = <String, Object?>{
      'oldLoans': [
        {'label': 'وام قبلی ۱', 'principal': 500, 'remaining': 0},
        {'label': 'اصلی ۱', 'principal': 200, 'remaining': 100},
        {'label': 'وام قبلی ۲', 'principal': 300, 'remaining': 0},
      ],
      'loanSchedules': [
        {'principal': 200, 'remaining': 100},
      ],
    };

    // 500 old settled + 200 schedule/main pair + 300 settled row with zero balance.
    expect(sourceLifetimeLoanTotal(source), 1000000);
  });
  test('matches main loan schedules by exact source row before label ordinal', () {
    final schedules = [
      {'startRow': 41, 'principal': 200, 'remaining': 100},
      {'startRow': 52, 'principal': 300, 'remaining': 150},
      {'startRow': 63, 'principal': 400, 'remaining': 200},
    ];
    expect(
      importedMainLoanScheduleIndex(
        loanLabel: 'وام اصلی ۲',
        sourceRow: 52,
        schedules: schedules,
      ),
      1,
    );
    expect(
      importedMainLoanScheduleIndex(
        loanLabel: 'وام اصلی ۳',
        sourceRow: 0,
        schedules: schedules,
      ),
      2,
    );
  });

  test('sums both settled previous-loan rows from source data', () {
    final source = {
      'oldLoans': [
        {'label': 'وام قبلی ۱', 'principal': 450, 'remaining': 0},
        {'label': 'وام اصلی ۱', 'principal': 700, 'remaining': 300},
        {'label': 'وام قبلی ۲', 'principal': 250, 'remaining': 0},
      ],
    };
    expect(sourceSettledPreviousLoanTotal(source), 700000);
  });

  test('creates exactly 25 monthly installments and allocates paid amount', () {
    final rows = buildLegacy25InstallmentSchedule(
      issueDate: DateTime(2024, 12, 8),
      principal: 50000000,
      remaining: 11000000,
    );
    expect(rows, hasLength(25));
    expect(rows.first['due'], DateTime(2025, 1, 8).toIso8601String());
    expect(rows.last['due'], DateTime(2027, 1, 8).toIso8601String());
    expect(rows.fold<int>(0, (sum, row) => sum + (row['amount'] as int)), 50000000);
    expect(rows.fold<int>(0, (sum, row) => sum + (row['paid_amount'] as int)), 39000000);
    expect(rows.every((row) => row['synthetic_25'] == true), isTrue);
  });

  test('reads main loan ordinals written with Persian digits', () {
    expect(mainLoanOrdinal('وام اصلی ۲'), 2);
    expect(mainLoanOrdinal('اصلی ۳'), 3);
    expect(mainLoanOrdinal('وام قبلی ۲'), isNull);
  });

}
