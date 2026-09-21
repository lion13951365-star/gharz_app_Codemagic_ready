import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_notification.dart';
import '../models/invite.dart';
import '../models/loan.dart';
import '../models/member.dart';
import '../models/transaction.dart';

/// Persistent repository used by the current offline-first build.
/// The app talks to this abstraction instead of writing directly to storage,
/// so a cloud API can replace it later without rewriting the UI.
abstract class AppRepository {
  Future<AppSnapshot?> load();
  Future<void> save(AppSnapshot snapshot);
  Future<void> clear();
}

class AppSnapshot {
  const AppSnapshot({
    required this.authenticated,
    required this.role,
    required this.phone,
    required this.balance,
    required this.memberScore,
    required this.fundCashBalance,
    required this.members,
    required this.invites,
    required this.transactions,
    required this.loans,
    required this.loanRequests,
    required this.notifications,
  });

  final bool authenticated;
  final String role;
  final String phone;
  final int balance;
  final int memberScore;
  final int fundCashBalance;
  final List<Member> members;
  final List<MemberInvite> invites;
  final List<AccountTransaction> transactions;
  final List<Loan> loans;
  final List<Map<String, dynamic>> loanRequests;
  final List<AppNotification> notifications;
}

class LocalAppRepository implements AppRepository {
  LocalAppRepository(this.prefs);
  final SharedPreferences prefs;

  static const _key = 'gharz_app_snapshot_v1';

  @override
  Future<AppSnapshot?> load() async {
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return AppSnapshot(
        authenticated: map['authenticated'] == true,
        role: map['role'] as String? ?? 'member',
        phone: map['phone'] as String? ?? '',
        balance: (map['balance'] as num?)?.toInt() ?? 0,
        memberScore: (map['memberScore'] as num?)?.toInt() ?? 0,
        fundCashBalance: (map['fundCashBalance'] as num?)?.toInt() ?? 180000000,
        members: ((map['members'] as List?) ?? const [])
            .map((e) => Member.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList(),
        invites: ((map['invites'] as List?) ?? const [])
            .map((e) => MemberInvite.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList(),
        transactions: ((map['transactions'] as List?) ?? const [])
            .map((e) => AccountTransaction.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList(),
        loans: ((map['loans'] as List?) ?? const [])
            .map((e) => Loan.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList(),
        loanRequests: ((map['loanRequests'] as List?) ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList(),
        notifications: ((map['notifications'] as List?) ?? const [])
            .map((e) => AppNotification.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(AppSnapshot snapshot) async {
    final payload = {
      'authenticated': snapshot.authenticated,
      'role': snapshot.role,
      'phone': snapshot.phone,
      'balance': snapshot.balance,
      'memberScore': snapshot.memberScore,
      'fundCashBalance': snapshot.fundCashBalance,
      'members': snapshot.members.map((e) => e.toMap()).toList(),
      'invites': snapshot.invites.map((e) => e.toMap()).toList(),
      'transactions': snapshot.transactions.map((e) => e.toMap()).toList(),
      'loans': snapshot.loans.map((e) => e.toMap()).toList(),
      'loanRequests': snapshot.loanRequests,
      'notifications': snapshot.notifications.map((e) => e.toMap()).toList(),
    };
    await prefs.setString(_key, jsonEncode(payload));
  }

  @override
  Future<void> clear() async => prefs.remove(_key);
}
