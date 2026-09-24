import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/app_notification.dart';
import '../models/member.dart';

/// Cloud layer for Stages 22-26.
///
/// The mobile app only uses the Supabase anon/publishable key. Database access
/// is protected by RLS and the membership-claim RPC defined in the migrations.
class CloudSyncService {
  CloudSyncService();

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  bool get isReady => _client != null;
  bool get currentSessionExists => _client?.auth.currentSession != null;
  String? get currentUserPhone => _client?.auth.currentUser?.phone;
  String? get currentUserId => _client?.auth.currentUser?.id;

  Future<bool> sendOtp(String phone) async {
    final client = _client;
    if (client == null) return false;
    try {
      await client.auth.signInWithOtp(phone: _toE164(phone));
      return true;
    } catch (error) {
      debugPrint('Supabase OTP error: $error');
      return false;
    }
  }

  Future<bool> verifyOtp({required String phone, required String token}) async {
    final client = _client;
    if (client == null) return false;
    try {
      await client.auth.verifyOTP(
        phone: _toE164(phone),
        token: token,
        type: OtpType.sms,
      );
      return client.auth.currentSession != null;
    } catch (error) {
      debugPrint('Supabase OTP verification error: $error');
      return false;
    }
  }

  Future<int> claimMembershipForCurrentUser() async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) return 0;
    try {
      final result = await client.rpc('claim_memberships_for_current_user');
      return result is num ? result.toInt() : 0;
    } catch (error) {
      debugPrint('Supabase membership claim error: $error');
      return 0;
    }
  }

  Future<void> signOut() async {
    final client = _client;
    if (client == null) return;
    try {
      await client.auth.signOut();
    } catch (error) {
      debugPrint('Supabase sign out error: $error');
    }
  }

  Future<String?> roleForCurrentUser() async {
    final client = _client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return null;
    try {
      final rows = await client
          .from('fund_members')
          .select('role')
          .eq('user_id', userId)
          .eq('status', 'active');
      final roles = (rows as List)
          .map((row) => row['role'] as String?)
          .whereType<String>()
          .toList();
      if (roles.any((role) =>
          role == 'manager' ||
          role == 'accountant' ||
          role == 'operator' ||
          role == 'super_admin')) {
        return 'manager';
      }
      if (roles.contains('member')) return 'member';
      return null;
    } catch (error) {
      debugPrint('Supabase role lookup error: $error');
      return null;
    }
  }

  Future<List<Member>> fetchMembersForManager() async {
    final client = _client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return const [];
    try {
      // RLS limits this result to funds managed by the current user.
      final rows = await client
          .from('fund_members')
          .select('id,phone,full_name,national_id,joined_at,role,status')
          .eq('status', 'active');
      return (rows as List)
          .map((row) => Member(
                id: row['id'] as String,
                name: row['full_name'] as String? ?? '',
                phone: row['phone'] as String? ?? '',
                nationalId: row['national_id'] as String? ?? '',
                joinDate: (row['joined_at'] as String? ?? '').split('T').first,
                score: 0,
                balance: 0,
                activeLoans: 0,
              ))
          .toList();
    } catch (error) {
      debugPrint('Supabase members fetch error: $error');
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> fetchLoanRequests({required bool manager}) async {
    final client = _client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return const [];
    try {
      final rows = manager
          ? await client
              .from('loan_requests')
              .select('id,amount,term_months,status,created_at,fund_members!inner(full_name,user_id)')
              .order('created_at', ascending: false)
          : await client
              .from('loan_requests')
              .select('id,amount,term_months,status,created_at,fund_members!inner(full_name,user_id)')
              .eq('fund_members.user_id', userId)
              .order('created_at', ascending: false);
      return (rows as List).map<Map<String, dynamic>>((row) {
        final member = row['fund_members'] as Map<String, dynamic>? ?? const {};
        return {
          'id': row['id'] as String? ?? '',
          'memberName': member['full_name'] as String? ?? '',
          'amount': (row['amount'] as num?)?.toInt() ?? 0,
          'term': (row['term_months'] as num?)?.toInt() ?? 0,
          'date': (row['created_at'] as String? ?? '').split('T').first,
          'status': _statusLabel(row['status'] as String? ?? 'pending'),
        };
      }).toList();
    } catch (error) {
      debugPrint('Supabase loan request fetch error: $error');
      return const [];
    }
  }

  Future<bool> createLoanRequest({required int amount, required int term, String note = ''}) async {
    final client = _client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return false;
    try {
      final member = await client
          .from('fund_members')
          .select('id,fund_id')
          .eq('user_id', userId)
          .eq('status', 'active')
          .eq('role', 'member')
          .limit(1)
          .maybeSingle();
      if (member == null) return false;
      await client.from('loan_requests').insert({
        'fund_id': member['fund_id'],
        'member_id': member['id'],
        'amount': amount,
        'term_months': term,
        'note': note,
      });
      return true;
    } catch (error) {
      debugPrint('Supabase loan request create error: $error');
      return false;
    }
  }

  Future<bool> updateLoanRequestStatus({required String requestId, required String status}) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) return false;
    try {
      await client
          .from('loan_requests')
          .update({'status': status, 'decided_by': client.auth.currentUser!.id, 'decided_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', requestId);
      return true;
    } catch (error) {
      debugPrint('Supabase loan request update error: $error');
      return false;
    }
  }

  Future<List<AppNotification>> fetchNotifications() async {
    final client = _client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return const [];
    try {
      final rows = await client
          .from('notifications')
          .select('id,type,title,body,read_at,created_at')
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(50);
      return (rows as List)
          .map((row) => AppNotification(
                id: row['id'] as String? ?? '',
                title: row['title'] as String? ?? '',
                message: row['body'] as String? ?? '',
                createdAt: DateTime.tryParse(row['created_at'] as String? ?? '') ?? DateTime.now(),
                type: _notificationType(row['type'] as String?),
                read: row['read_at'] != null,
                audience: NotificationAudience.all,
              ))
          .toList();
    } catch (error) {
      debugPrint('Supabase notification fetch error: $error');
      return const [];
    }
  }

  Future<bool> markNotificationRead(String id) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) return false;
    try {
      await client.from('notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);
      return true;
    } catch (error) {
      debugPrint('Supabase notification update error: $error');
      return false;
    }
  }

  RealtimeChannel? subscribeToUserChanges({required VoidCallback onChanged}) {
    final client = _client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return null;
    final channel = client.channel('gharz-user-$userId');
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'notifications',
      filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: userId),
      callback: (_) => onChanged(),
    );
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'loan_requests',
      callback: (_) => onChanged(),
    );
    channel.subscribe();
    return channel;
  }

  static String _toE164(String phone) {
    var value = phone.trim().replaceAll(' ', '').replaceAll('-', '');
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    for (var i = 0; i < 10; i++) {
      value = value.replaceAll(persian[i], '$i').replaceAll(arabic[i], '$i');
    }
    if (value.startsWith('+')) return value;
    if (value.startsWith('0')) return '+98${value.substring(1)}';
    return value;
  }

  static String _statusLabel(String status) {
    switch (status) {
      case 'approved':
        return 'تأیید شد';
      case 'rejected':
        return 'رد شد';
      case 'cancelled':
        return 'لغو شد';
      default:
        return 'در انتظار';
    }
  }

  static NotificationType _notificationType(String? value) {
    switch (value) {
      case 'payment':
        return NotificationType.payment;
      case 'loan':
        return NotificationType.loan;
      case 'reminder':
        return NotificationType.reminder;
      default:
        return NotificationType.info;
    }
  }
}
