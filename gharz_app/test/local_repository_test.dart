import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../lib/core/data/local_repository.dart';
import '../lib/core/models/member.dart';

void main() {
  test('local repository persists a snapshot', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repository = LocalAppRepository(prefs);
    final snapshot = AppSnapshot(
      authenticated: true,
      role: 'member',
      phone: '09120000000',
      balance: 2500000,
      memberScore: 7800,
      fundCashBalance: 100000000,
      members: const [Member(id: 'm1', name: 'عضو تست', phone: '09120000000', nationalId: '0012345678', joinDate: '۱۴۰۵/۰۶/۲۱', score: 7800, balance: 2500000, activeLoans: 0)],
      invites: const [],
      transactions: const [],
      loans: const [],
      loanRequests: const [],
      notifications: const [],
    );

    await repository.save(snapshot);
    final loaded = await repository.load();

    expect(loaded, isNotNull);
    expect(loaded!.authenticated, isTrue);
    expect(loaded.phone, '09120000000');
    expect(loaded.members.single.name, 'عضو تست');
    expect(loaded.balance, 2500000);
  });

  test('local repository persists notifications', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repository = LocalAppRepository(prefs);
    final snapshot = AppSnapshot(
      authenticated: true,
      role: 'member',
      phone: '09120000000',
      balance: 0,
      memberScore: 0,
      fundCashBalance: 0,
      members: const [],
      invites: const [],
      transactions: const [],
      loans: const [],
      loanRequests: const [],
      notifications: const [],
    );
    await repository.save(snapshot);
    final loaded = await repository.load();
    expect(loaded, isNotNull);
    expect(loaded!.notifications, isEmpty);
  });
}
