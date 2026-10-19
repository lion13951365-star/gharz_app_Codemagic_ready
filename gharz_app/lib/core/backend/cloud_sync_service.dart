import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/app_notification.dart';
import '../models/member.dart';
import '../models/loan.dart';
import '../models/transaction.dart';

/// Cloud layer for Stages 22-26.
///
/// The mobile app only uses the Supabase anon/publishable key. Database access
/// is protected by RLS and the membership-claim RPC defined in the migrations.
class CloudSyncService {
  CloudSyncService();

  /// Last Supabase password-auth error, kept for the login screen's diagnostics.
  String? lastPasswordLoginError;

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  bool get isReady => _client != null;
  bool get currentSessionExists => _client?.auth.currentSession != null;
  String? get currentUserPhone => _client?.auth.currentUser?.phone ?? _client?.auth.currentUser?.userMetadata?['phone'] as String?;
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

  Future<bool> signUpWithPassword({required String phone, required String password}) async {
    final client = _client;
    if (client == null) return false;
    try {
      final normalizedPhone = _toE164(phone);
      final result = await client.auth.signUp(
        email: _emailForPhone(normalizedPhone),
        password: password,
        data: {'phone': normalizedPhone},
      );
      return result.user != null;
    } catch (error) {
      debugPrint('Supabase signup error: $error');
      return false;
    }
  }

  Future<bool> bootstrapFirstManager({required String phone, required String password}) async {
    final client = _client;
    if (client == null || password.length < 8) return false;
    try {
      final response = await client.functions.invoke('bootstrap-first-manager', body: {
        'phone': _toE164(phone),
        'password': password,
        'full_name': 'مدیر صندوق',
        'fund_name': 'صندوق همدلی',
      });
      if (response.status < 200 || response.status >= 300) {
        debugPrint('Supabase first manager bootstrap failed: ${response.data}');
        return false;
      }
      return response.data is Map && (response.data as Map)['created'] == true;
    } catch (error) {
      debugPrint('Supabase first manager bootstrap error: $error');
      return false;
    }
  }

  Future<bool> signInWithPassword({required String phone, required String password}) async {
    lastPasswordLoginError = null;
    final client = _client;
    if (client == null) {
      lastPasswordLoginError = 'Supabase client is not initialized';
      return false;
    }

    final normalizedPhone = _toE164(phone);
    final loginEmail = _emailForPhone(normalizedPhone);
    String? emailFailure;
    try {
      // Accounts created by the app use a synthetic email derived from the
      // normalized phone number. Keep this as the primary login path.
      final result = await client.auth.signInWithPassword(
        email: loginEmail,
        password: password,
      );
      if (result.session != null) return true;
      emailFailure = 'Supabase returned no session after email-based password sign-in';
    } on AuthException catch (error) {
      emailFailure = '${error.statusCode ?? 'no-status'}: ${error.message}';
    } catch (error) {
      emailFailure = 'Email-based login failed: ${error.runtimeType}';
    }

    // Some accounts may have been created directly in Supabase Auth with a
    // phone identity rather than the app's synthetic email. Try the native
    // phone/password route too, so those accounts are not rejected solely
    // because their Auth identity uses a different identifier.
    try {
      final result = await client.auth.signInWithPassword(
        phone: normalizedPhone,
        password: password,
      );
      if (result.session != null) return true;
      lastPasswordLoginError =
          'No session from either login method. Email login: $emailFailure';
      return false;
    } on AuthException catch (error) {
      lastPasswordLoginError =
          'Email login: $emailFailure; phone login: ${error.statusCode ?? 'no-status'}: ${error.message}';
      debugPrint('Supabase password login rejected: ${error.message}');
      return false;
    } catch (error) {
      lastPasswordLoginError =
          'Email login: $emailFailure; phone login unexpected error: ${error.runtimeType}';
      debugPrint('Supabase password login unexpected error: $error');
      return false;
    }
  }

  Future<bool> updatePassword(String newPassword) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) return false;
    try {
      await client.auth.updateUser(UserAttributes(password: newPassword));
      return true;
    } catch (error) {
      debugPrint('Supabase password update error: $error');
      return false;
    }
  }

  Future<bool> mustChangePassword() async {
    final client = _client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return false;
    try {
      final row = await client.from('fund_members').select('must_change_password').eq('user_id', userId).eq('status', 'active').limit(1).maybeSingle();
      return row?['must_change_password'] == true;
    } catch (error) {
      debugPrint('Supabase password flag error: $error');
      return false;
    }
  }

  Future<bool> clearMustChangePassword() async {
    final client = _client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return false;
    try {
      await client.from('fund_members').update({'must_change_password': false}).eq('user_id', userId);
      await client.auth.updateUser(UserAttributes(data: {'must_change_password': false}));
      return true;
    } catch (error) {
      debugPrint('Supabase password flag update error: $error');
      return false;
    }
  }

  Future<String?> bootstrapManager({required String fundName, int monthlyShare = 0}) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) return null;
    try {
      final result = await client.rpc('bootstrap_manager', params: {
        'target_fund_name': fundName,
        'target_monthly_share': monthlyShare,
      });
      return result?.toString();
    } catch (error) {
      debugPrint('Supabase manager bootstrap error: $error');
      return null;
    }
  }

  Future<Map<String, dynamic>?> provisionMember({
    required String name,
    required String phone,
    required String temporaryPassword,
    String nationalId = '',
  }) async {
    final client = _client;
    if (client == null || client.auth.currentSession == null) return null;
    try {
      final response = await client.functions.invoke('provision-member', body: {
        'full_name': name,
        'phone': _toE164(phone),
        'national_id': nationalId,
        'temporary_password': temporaryPassword,
      });
      if (response.data is Map) return Map<String, dynamic>.from(response.data as Map);
      return null;
    } catch (error) {
      debugPrint('Supabase member provisioning error: $error');
      return null;
    }
  }

  Future<bool> provisionManager({
    required String name,
    required String phone,
    required String temporaryPassword,
  }) async {
    final client = _client;
    if (client == null || client.auth.currentSession == null) return false;
    if (temporaryPassword.length < 8) return false;
    try {
      final response = await client.functions.invoke('provision-manager', body: {
        'full_name': name,
        'phone': _toE164(phone),
        'temporary_password': temporaryPassword,
      });
      if (response.status < 200 || response.status >= 300) {
        debugPrint('Supabase manager provisioning failed: ${response.data}');
        return false;
      }
      return true;
    } catch (error) {
      debugPrint('Supabase manager provisioning error: $error');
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
    final user = client?.auth.currentUser;
    if (client == null || user == null) return null;

    // Resolve role through the SECURITY DEFINER RPC first.
    try {
      final result = await client.rpc('get_current_user_role');
      if (result == 'manager' || result == 'member') return result as String;
      debugPrint('Supabase role RPC returned: $result for user ${user.id}');
    } catch (error) {
      debugPrint('Supabase role RPC failed for user ${user.id}: $error');
    }

    // Fallback for deployments where the role RPC is unavailable or stale.
    try {
      final row = await client
          .from('fund_members')
          .select('role,status')
          .eq('user_id', user.id)
          .eq('status', 'active')
          .limit(1)
          .maybeSingle();
      final rawRole = row?['role'] as String?;
      if (rawRole == 'manager' || rawRole == 'accountant' ||
          rawRole == 'operator' || rawRole == 'super_admin') {
        return 'manager';
      }
      if (rawRole == 'member') return 'member';
      debugPrint('Supabase membership role missing for user ${user.id}: $row');
    } catch (error) {
      debugPrint('Supabase membership role fallback failed for user ${user.id}: $error');
    }

    // Last-resort manager check: the recovery-created primary manager owns a fund.
    try {
      final fund = await client
          .from('funds')
          .select('id')
          .eq('owner_id', user.id)
          .limit(1)
          .maybeSingle();
      if (fund != null) return 'manager';
    } catch (error) {
      debugPrint('Supabase fund-owner role fallback failed for user ${user.id}: $error');
    }
    return null;
  }

  Future<Member?> fetchCurrentMember() async {
    final client = _client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return null;
    try {
      final row = await client.from('fund_members').select('id,phone,full_name,national_id,joined_at,role,status').eq('user_id', userId).eq('status', 'active').eq('role', 'member').limit(1).maybeSingle();
      if (row == null) return null;
      return Member(
        id: row['id'] as String,
        name: row['full_name'] as String? ?? '',
        phone: row['phone'] as String? ?? '',
        nationalId: row['national_id'] as String? ?? '',
        joinDate: (row['joined_at'] as String? ?? '').split('T').first,
        score: 0,
        balance: 0,
        activeLoans: 0,
      );
    } catch (error) {
      debugPrint('Supabase current member fetch error: $error');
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
          .eq('status', 'active')
          .eq('role', 'member');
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
      if (status == 'approved') {
        await client.rpc('approve_loan_request', params: {'target_request_id': requestId});
      } else {
        await client.from('loan_requests').update({
          'status': status,
          'decided_by': client.auth.currentUser!.id,
          'decided_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', requestId);
      }
      return true;
    } catch (error) {
      debugPrint('Supabase loan request update error: $error');
      return false;
    }
  }

  Future<List<Loan>> fetchLoans({required bool manager}) async {
    final client = _client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return const [];
    try {
      final base = client.from('loans').select('id,principal_amount,installment_amount,total_installments,paid_installments,status,member_id,fund_members!inner(full_name,user_id),installments(number,due_date,status,late_fee)');
      final rows = manager
          ? await base.order('created_at', ascending: false)
          : await base.eq('fund_members.user_id', userId).order('created_at', ascending: false);
      return (rows as List).map((row) {
        final member = row['fund_members'] as Map<String, dynamic>? ?? const {};
        final list = ((row['installments'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        list.sort((a, b) => ((a['number'] as num?)?.toInt() ?? 0).compareTo((b['number'] as num?)?.toInt() ?? 0));
        final next = list.where((e) => e['status'] != 'paid').firstOrNull;
        final dueDate = next?['due_date'] as String? ?? '';
        final due = DateTime.tryParse(dueDate);
        final overdueDays = due != null && due.isBefore(DateTime.now()) ? DateTime.now().difference(due).inDays : 0;
        return Loan(
          id: row['id'] as String? ?? '',
          title: 'وام ' + (member['full_name'] as String? ?? 'عضو صندوق'),
          amount: (row['principal_amount'] as num?)?.toInt() ?? 0,
          installmentAmount: (row['installment_amount'] as num?)?.toInt() ?? 0,
          totalInstallments: (row['total_installments'] as num?)?.toInt() ?? 0,
          paidInstallments: (row['paid_installments'] as num?)?.toInt() ?? 0,
          dueDate: dueDate,
          memberId: row['member_id'] as String?,
          overdueDays: next == null ? 0 : overdueDays,
        );
      }).toList();
    } catch (error) {
      debugPrint('Supabase loans fetch error: $error');
      return const [];
    }
  }

  Future<String?> _currentMemberId() async {
    final client = _client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return null;
    final row = await client.from('fund_members').select('id').eq('user_id', userId).eq('status', 'active').eq('role', 'member').limit(1).maybeSingle();
    return row?['id'] as String?;
  }

  Future<List<AccountTransaction>> fetchTransactions({required bool manager}) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) return const [];
    try {
      final base = client.from('transactions').select('id,member_id,type,direction,amount,description,created_at');
      final rows = manager
          ? await base.order('created_at', ascending: false)
          : await base.eq('member_id', (await _currentMemberId())!).order('created_at', ascending: false);
      return (rows as List).map((row) {
        final type = _transactionType(row['type'] as String?);
        return AccountTransaction(
          id: row['id'] as String? ?? '',
          title: (row['description'] as String?)?.isNotEmpty == true ? row['description'] as String : _transactionTitle(type),
          date: (row['created_at'] as String? ?? '').split('T').first,
          amount: (row['amount'] as num?)?.toInt() ?? 0,
          type: type,
          inflow: row['direction'] == 'credit',
          memberId: row['member_id'] as String?,
        );
      }).toList();
    } catch (error) {
      debugPrint('Supabase transactions fetch error: $error');
      return const [];
    }
  }

  Future<bool> recordMemberTransaction({required String memberId, required TransactionType type, required int amount, String description = ''}) async {
    final client = _client;
    if (client == null) return false;
    try {
      await client.rpc('record_member_transaction', params: {
        'target_member_id': memberId,
        'transaction_type': _dbTransactionType(type),
        'transaction_amount': amount,
        'transaction_description': description,
      });
      return true;
    } catch (error) {
      debugPrint('Supabase transaction record error: $error');
      return false;
    }
  }

  Future<String?> nextInstallmentId(String loanId) async {
    final client = _client;
    if (client == null) return null;
    try {
      final row = await client.from('installments').select('id,number,status').eq('loan_id', loanId).neq('status', 'paid').order('number').limit(1).maybeSingle();
      return row?['id'] as String?;
    } catch (error) {
      debugPrint('Supabase next installment lookup error: $error');
      return null;
    }
  }

  Future<bool> payInstallment(String installmentId) async {
    final client = _client;
    if (client == null) return false;
    try {
      await client.rpc('record_installment_payment', params: {'target_installment_id': installmentId});
      return true;
    } catch (error) {
      debugPrint('Supabase installment payment error: $error');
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
    channel.onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'loans', callback: (_) => onChanged());
    channel.onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'installments', callback: (_) => onChanged());
    channel.onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'transactions', callback: (_) => onChanged());
    channel.subscribe();
    return channel;
  }

  static String _emailForPhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    return '$digits@phone.gharz.invalid';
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

  static String _dbTransactionType(TransactionType type) {
    switch (type) {
      case TransactionType.share: return 'share';
      case TransactionType.savings: return 'savings';
      case TransactionType.donation: return 'donation';
      case TransactionType.installment: return 'installment_payment';
      case TransactionType.loanDisbursement: return 'loan_payout';
    }
  }

  static TransactionType _transactionType(String? value) {
    switch (value) {
      case 'share': return TransactionType.share;
      case 'savings': return TransactionType.savings;
      case 'donation': return TransactionType.donation;
      case 'installment_payment': return TransactionType.installment;
      case 'loan_payout': return TransactionType.loanDisbursement;
      default: return TransactionType.savings;
    }
  }

  static String _transactionTitle(TransactionType type) {
    switch (type) {
      case TransactionType.share: return 'سهم ماهانه';
      case TransactionType.savings: return 'پس‌انداز';
      case TransactionType.donation: return 'وجه بلاعوض';
      case TransactionType.installment: return 'پرداخت قسط';
      case TransactionType.loanDisbursement: return 'پرداخت وام';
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

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
