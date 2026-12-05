import 'package:flutter_test/flutter_test.dart';
import 'package:sandogh_yar/utils/loan_totals.dart';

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

  test('includes settled historical loans and counts paired schedule rows once', () {
    final source = <String, Object?>{
      'oldLoans': [
        {'principal': 500, 'remaining': null},
        {'principal': 200, 'remaining': 100},
        {'principal': 300, 'remaining': 0},
      ],
      'loanSchedules': [
        {'principal': 200, 'remaining': 100},
      ],
    };

    // 500 old settled + 200 schedule/main pair; the matched main row is not doubled.
    expect(sourceLifetimeLoanTotal(source), 700000);
  });
  });
}
