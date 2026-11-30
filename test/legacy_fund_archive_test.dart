import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled legacy fund archive is valid and contains all members', () async {
    final parts = await Future.wait([
      rootBundle.loadString('assets/data/fund_data.b64'),
      rootBundle.loadString('assets/data/fund_data.b64.part1b'),
      rootBundle.loadString('assets/data/fund_data.b64.part2'),
      rootBundle.loadString('assets/data/fund_data.b64.part3'),
      rootBundle.loadString('assets/data/fund_data.b64.part4'),
    ]);
    final compressed = base64Decode(parts.join().trim());
    final jsonText = utf8.decode(gzip.decode(compressed));
    final package = jsonDecode(jsonText) as Map<String, dynamic>;
    expect(package['members'], isA<List<dynamic>>());
    final members = package['members'] as List;
    expect(members.length, 60);
    expect(members.map((m) => m[0]).toSet().length, 60);
    final memberLoanHistoryCount = members.fold<int>(0, (total, member) =>
        total + (member[6] as List).length + (member[7] as List).length);
    expect(memberLoanHistoryCount, greaterThan(5),
        reason: 'Member-level loan ledgers must be included, not only the five standalone fund loan sheets.');
    expect((package['groups'] as List).length, 4);
    final groupCounts = <String,int>{};
    for (final member in members) {
      final group = member[2] as String;
      groupCounts[group] = (groupCounts[group] ?? 0) + 1;
    }
    expect(groupCounts, {
      'شهید حاج قاسم سلیمانی': 9,
      'شهید بهشتی': 28,
      'شهید مطهری': 11,
      'شهید مصطفی خمینی': 12,
    });
    final loanSheets = (package['guarantees'] as List).map((row) => row[0] as String).toList();
    expect(loanSheets.length, 15);
    expect(loanSheets.where((name) => name.contains('حسین زاده')).length, 10);
    expect(loanSheets.where((name) => !name.contains('حسین زاده')).length, 5);
    expect((package['donations'] as List).length, 3);
    expect((package['grantHistory'] as List).length, 1);
    expect(package['mult'], 1000);
  });
}
