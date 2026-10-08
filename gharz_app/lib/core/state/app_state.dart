import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/local_repository.dart';
import '../models/app_notification.dart';
import '../services/notification_service.dart';
import '../data/mock_data.dart';
import '../finance/financial_engine.dart';
import '../models/fund.dart';
import '../models/installment.dart';
import '../models/invite.dart';
import '../models/loan.dart';
import '../models/member.dart';
import '../models/payment_receipt.dart';
import '../models/transaction.dart';
import '../backend/cloud_sync_service.dart';

final appState = AppState();

class LoanRequest {
  LoanRequest({required this.id, required this.memberName, required this.amount, required this.term, required this.date, this.status = 'در انتظار'});
  final String id;
  final String memberName;
  final int amount;
  final int term;
  final String date;
  String status;

  Map<String, dynamic> toMap() => {'id': id, 'memberName': memberName, 'amount': amount, 'term': term, 'date': date, 'status': status};

  factory LoanRequest.fromMap(Map<String, dynamic> map) => LoanRequest(
        id: map['id'] as String? ?? '',
        memberName: map['memberName'] as String? ?? '',
        amount: (map['amount'] as num?)?.toInt() ?? 0,
        term: (map['term'] as num?)?.toInt() ?? 0,
        date: map['date'] as String? ?? '',
        status: map['status'] as String? ?? 'در انتظار',
      );
}

enum UserRole { member, manager }

class AppState extends ChangeNotifier {
  bool managerMode = false;
  bool balanceVisible = true;
  bool authenticated = false;
  bool mustChangePassword = false;
  UserRole role = UserRole.member;
  String phone = '';
  String? pendingOtp;
  MemberInvite? activeInvite;
  AppRepository? _repository;
  bool hydrated = false;

  Fund fund = Fund(
    id: 'fund-1',
    name: 'صندوق همدلی',
    plan: SubscriptionPlan.growth,
    memberCount: 43,
    monthlyShare: 1000000,
  );

  List<Loan> loans = List<Loan>.from(MockData.loans.map((e) => Loan.fromMap(e.toMap())));
  List<AccountTransaction> transactions = List<AccountTransaction>.from(MockData.transactions);
  List<Member> members = List<Member>.from(MockData.members);
  final invites = <MemberInvite>[];
  final loanRequests = <LoanRequest>[
    LoanRequest(id: 'r1', memberName: 'مریم احمدی', amount: 40000000, term: 16, date: '۱۴۰۵/۰۶/۱۹'),
    LoanRequest(id: 'r2', memberName: 'حسین کریمی', amount: 25000000, term: 12, date: '۱۴۰۵/۰۶/۲۰'),
    LoanRequest(id: 'r3', memberName: 'سارا محمدی', amount: 60000000, term: 24, date: '۱۴۰۵/۰۶/۲۱'),
  ];

  int balance = MockData.member.balance;
  int memberScore = MockData.member.score;
  int fundCashBalance = 180000000;
  final financialEngine = const FinancialEngine();
  final notificationService = const NotificationService();
  final cloud = CloudSyncService();
  bool get cloudEnabled => cloud.isReady;
  RealtimeChannel? _realtimeChannel;
  final notifications = <AppNotification>[];

  bool get cloudUserSignedIn => cloud.isReady && _cloudSessionExists;

  bool get _cloudSessionExists {
    try {
      return cloud.currentSessionExists;
    } catch (_) {
      return false;
    }
  }

  Future<void> restoreCloudSessionIfAvailable() async {
    if (!cloudUserSignedIn) return;
    final sessionPhone = cloud.currentUserPhone;
    if (sessionPhone == null || sessionPhone.isEmpty) return;
    phone = _normalizePhone(sessionPhone);
    await cloud.claimMembershipForCurrentUser();
    final cloudRole = await cloud.roleForCurrentUser();
    if (cloudRole == null) {
      await cloud.signOut();
      return;
    }
    role = cloudRole == 'manager' ? UserRole.manager : UserRole.member;
    managerMode = role == UserRole.manager;
    authenticated = true;
    mustChangePassword = await cloud.mustChangePassword();
    await refreshCloudData();
    _subscribeRealtime();
    notifyListeners();
  }

  Future<void> hydrate(AppRepository repository) async {
    _repository = repository;
    final snapshot = await repository.load();
    if (snapshot != null) {
      // Local storage keeps app data, but authentication is restored only when
      // the cloud session is still valid. This prevents reopening an old local
      // demo session after a restart.
      authenticated = cloudEnabled ? (cloudUserSignedIn) : false;
      mustChangePassword = false;
      phone = snapshot.phone;
      balance = snapshot.balance;
      memberScore = snapshot.memberScore;
      fundCashBalance = snapshot.fundCashBalance;
      role = snapshot.role == 'manager' ? UserRole.manager : UserRole.member;
      managerMode = role == UserRole.manager;
      members = snapshot.members;
      invites
        ..clear()
        ..addAll(snapshot.invites);
      transactions = snapshot.transactions;
      loans = snapshot.loans;
      loanRequests
        ..clear()
        ..addAll(snapshot.loanRequests.map(LoanRequest.fromMap));
      notifications
        ..clear()
        ..addAll(snapshot.notifications);
      fund.memberCount = members.length > fund.memberLimit ? fund.memberLimit : members.length;
    }
    if (authenticated && role == UserRole.member) {
      balance = currentMember?.balance ?? balance;
    }
    hydrated = true;
    notifyListeners();
  }

  Future<void> _persist() async {
    final repository = _repository;
    if (repository == null) return;
    await repository.save(AppSnapshot(
      authenticated: authenticated,
      role: role.name,
      phone: phone,
      balance: balance,
      memberScore: memberScore,
      fundCashBalance: fundCashBalance,
      members: List.unmodifiable(members),
      invites: List.unmodifiable(invites),
      transactions: List.unmodifiable(transactions),
      loans: List.unmodifiable(loans),
      loanRequests: loanRequests.map((e) => e.toMap()).toList(),
      notifications: List.unmodifiable(notifications),
    ));
  }

  void _addNotification({required String title, required String message, NotificationType type = NotificationType.info, NotificationAudience audience = NotificationAudience.all}) {
    notifications.insert(0, notificationService.buildPreview(title: title, message: message, type: type, audience: audience));
    if (notifications.length > 50) notifications.removeLast();
  }

  bool _notificationVisible(AppNotification item) => item.audience == NotificationAudience.all ||
      (managerMode && item.audience == NotificationAudience.manager) ||
      (!managerMode && item.audience == NotificationAudience.member);

  List<AppNotification> get visibleNotifications => notifications.where(_notificationVisible).toList(growable: false);

  int get unreadNotificationCount => visibleNotifications.where((item) => !item.read).length;

  Future<void> markAllNotificationsRead() async {
    for (final item in notifications.where(_notificationVisible)) {
      item.read = true;
    }
    await _persist();
    notifyListeners();
  }

  Future<bool> sendSmsPreview({required String phoneNumber, required String message}) =>
      notificationService.sendSms(phone: phoneNumber, message: message);

  String _normalizePhone(String value) {
    var normalized = value.trim().replaceAll(' ', '').replaceAll('-', '');
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    for (var i = 0; i < 10; i++) {
      normalized = normalized.replaceAll(persian[i], '$i').replaceAll(arabic[i], '$i');
    }
    if (normalized.startsWith('+98')) normalized = '0${normalized.substring(3)}';
    return normalized;
  }

  UserRole? roleForPhone(String value) {
    final normalized = _normalizePhone(value);
    // Demo accounts intentionally remain available for local testing.
    // Production accounts are resolved from Supabase after authentication.
    if (normalized == '09120000000') return UserRole.manager;
    final isMember = members.any((member) => _normalizePhone(member.phone) == normalized);
    if (isMember) return UserRole.member;
    return null;
  }

  bool _isDemoPhone(String value) {
    const demoPhones = {
      '09120000000',
      '09121234567',
      '09132222222',
      '09143333333',
      '09154444444',
    };
    return demoPhones.contains(_normalizePhone(value));
  }

  Future<bool> _completeDemoLogin(String phoneNumber) async {
    phone = _normalizePhone(phoneNumber);
    final detectedRole = roleForPhone(phone);
    if (detectedRole == null) return false;
    role = detectedRole;
    managerMode = detectedRole == UserRole.manager;
    authenticated = true;
    mustChangePassword = false;
    pendingOtp = null;
    if (detectedRole == UserRole.member) {
      balance = currentMember?.balance ?? balance;
    }
    await _persist();
    notifyListeners();
    return true;
  }

  Future<bool> startPasswordLoginAsync({required String phoneNumber, required String password}) async {
    phone = _normalizePhone(phoneNumber);

    // Keep the documented test accounts working even when Supabase Auth/SMS
    // is enabled. This is deliberately limited to the five demo numbers.
    if (_isDemoPhone(phone) && password.trim() == '1234') {
      return _completeDemoLogin(phone);
    }

    if (!cloudEnabled) return false;
    final ok = await cloud.signInWithPassword(phone: phone, password: password);
    if (!ok) return false;
    await cloud.claimMembershipForCurrentUser();
    var cloudRole = await cloud.roleForCurrentUser();
    authenticated = true;
    if (cloudRole == null) {
      final bootstrapped = await bootstrapManagerAccount();
      if (!bootstrapped) {
        await cloud.signOut();
        authenticated = false;
        return false;
      }
      cloudRole = 'manager';
    }
    role = cloudRole == 'manager' ? UserRole.manager : UserRole.member;
    managerMode = role == UserRole.manager;
    authenticated = true;
    mustChangePassword = await cloud.mustChangePassword();
    await refreshCloudData();
    _subscribeRealtime();
    notifyListeners();
    return true;
  }

  Future<bool> changePassword(String newPassword) async {
    if (!cloudEnabled || !authenticated || newPassword.length < 8) return false;
    final updated = await cloud.updatePassword(newPassword);
    if (!updated) return false;
    await cloud.clearMustChangePassword();
    mustChangePassword = false;
    notifyListeners();
    return true;
  }

  Future<bool> bootstrapManagerAccount({String fundName = 'صندوق همدلی'}) async {
    if (!cloudEnabled || !authenticated) return false;
    final fundId = await cloud.bootstrapManager(fundName: fundName);
    if (fundId == null) return false;
    role = UserRole.manager;
    managerMode = true;
    mustChangePassword = false;
    await refreshCloudData();
    _subscribeRealtime();
    notifyListeners();
    return true;
  }

  Future<bool> startLoginAsync({required String phoneNumber}) async {
    phone = _normalizePhone(phoneNumber);

    // Demo accounts use the fixed test code 1234 and do not require an SMS.
    // Real accounts continue through Supabase SMS OTP.
    if (_isDemoPhone(phone)) {
      pendingOtp = '1234';
      notifyListeners();
      return true;
    }

    if (cloudEnabled) {
      final sent = await cloud.sendOtp(phone);
      if (sent) {
        pendingOtp = null;
        notifyListeners();
      }
      return sent;
    }
    startLogin(phoneNumber: phoneNumber);
    return true;
  }

  void startLogin({required String phoneNumber}) {
    phone = _normalizePhone(phoneNumber);
    pendingOtp = '1234';
    final detectedRole = roleForPhone(phone);
    if (detectedRole != null) {
      role = detectedRole;
      managerMode = detectedRole == UserRole.manager;
      if (detectedRole == UserRole.member) {
        balance = currentMember?.balance ?? balance;
      }
    }
    notifyListeners();
  }

  Future<bool> verifyOtp(String code) async {
    // Demo accounts intentionally bypass the real SMS provider.
    if (_isDemoPhone(phone)) {
      if (code.trim() != '1234') return false;
      return _completeDemoLogin(phone);
    }

    if (cloudEnabled) {
      final ok = await cloud.verifyOtp(phone: phone, token: code.trim());
      if (!ok) return false;
      await cloud.claimMembershipForCurrentUser();
      var cloudRole = await cloud.roleForCurrentUser();
      authenticated = true;
      if (cloudRole == null) {
        final bootstrapped = await bootstrapManagerAccount();
        if (!bootstrapped) {
          await cloud.signOut();
          authenticated = false;
          return false;
        }
        cloudRole = 'manager';
      }
      role = cloudRole == 'manager' ? UserRole.manager : UserRole.member;
      managerMode = role == UserRole.manager;
      mustChangePassword = await cloud.mustChangePassword();
      pendingOtp = null;
      await refreshCloudData();
      _subscribeRealtime();
      notifyListeners();
      return true;
    }
    if (pendingOtp == null || code.trim() != pendingOtp) return false;
    authenticated = true;
    pendingOtp = null;
    await _persist();
    notifyListeners();
    return true;
  }

  Future<void> logout() async {
    authenticated = false;
    mustChangePassword = false;
    managerMode = false;
    role = UserRole.member;
    phone = '';
    pendingOtp = null;
    activeInvite = null;
    if (cloudEnabled) {
      await cloud.signOut();
      _realtimeChannel?.unsubscribe();
      _realtimeChannel = null;
    }
    await _persist();
    notifyListeners();
  }

  // The user's role is determined by the authenticated account.
  // There is intentionally no client-side role switch in the production flow.

  void toggleBalanceVisibility() {
    balanceVisible = !balanceVisible;
    notifyListeners();
  }

  Future<MemberInvite?> createMemberAccount({
    required String name,
    required String phoneNumber,
    required String temporaryPassword,
    String nationalId = '',
  }) async {
    if (!cloudEnabled || !managerMode || temporaryPassword.length < 8) return null;
    final result = await cloud.provisionMember(
      name: name,
      phone: phoneNumber,
      temporaryPassword: temporaryPassword,
      nationalId: nationalId,
    );
    if (result == null) return null;
    await refreshCloudData();
    final memberId = (result['member'] as Map?)?['id']?.toString() ?? 'member-' + DateTime.now().millisecondsSinceEpoch.toString();
    return MemberInvite(
      id: memberId,
      memberName: name,
      phone: phoneNumber,
      fundName: fund.name,
      createdAt: DateTime.now(),
    );
  }

  MemberInvite? createInvite({required String name, required String phoneNumber, String nationalId = ''}) {
    if (!fund.canAddMember) return null;
    final now = DateTime.now();
    final invite = MemberInvite(
      id: 'INV${now.millisecondsSinceEpoch}',
      memberName: name,
      phone: phoneNumber,
      fundName: fund.name,
      createdAt: now,
    );
    invites.insert(0, invite);
    members.insert(0, Member(
      id: 'm-${now.millisecondsSinceEpoch}',
      name: name,
      phone: phoneNumber,
      nationalId: nationalId,
      joinDate: '۱۴۰۵/۰۶/۲۱',
      score: 0,
      balance: 0,
      activeLoans: 0,
    ));
    fund.memberCount = members.length;
    _addNotification(title: 'دعوت عضو آماده شد', message: 'دعوت‌نامه اختصاصی ${name} برای ${phoneNumber} ساخته شد.', audience: NotificationAudience.manager);
    _persist();
    notifyListeners();
    return invite;
  }

  void addMember({required String name, required String phone, String nationalId = ''}) => createInvite(name: name, phoneNumber: phone, nationalId: nationalId);

  Future<bool> createLoanRequestForMember({required Member member, required int amount, required int term}) async {
    if (amount <= 0 || term <= 0 || members.every((item) => item.id != member.id)) return false;
    loanRequests.insert(0, LoanRequest(
      id: 'request-${DateTime.now().millisecondsSinceEpoch}',
      memberName: member.name,
      amount: amount,
      term: term,
      date: '۱۴۰۵/۰۶/۲۱',
    ));
    _addNotification(
      title: 'درخواست وام ثبت شد',
      message: 'درخواست وام ${member.name} به مبلغ $amount تومان ثبت شد.',
      type: NotificationType.loan,
      audience: NotificationAudience.manager,
    );
    await _persist();
    notifyListeners();
    return true;
  }

  Future<bool> sendMemberSmsPreview({required Member member, required String message}) async {
    final ok = await sendSmsPreview(phoneNumber: member.phone, message: message);
    if (ok) {
      _addNotification(title: 'پیام برای عضو آماده شد', message: 'پیام آزمایشی برای ${member.name} ثبت شد.');
      await _persist();
      notifyListeners();
    }
    return ok;
  }

  Future<bool> approveRequest(LoanRequest request) async {
    if (request.status != 'در انتظار') return false;
    if (request.amount > fundCashBalance) return false;
    if (cloudEnabled) {
      final updated = await cloud.updateLoanRequestStatus(requestId: request.id, status: 'approved');
      if (!updated) return false;
      request.status = 'تأیید شد';
      await refreshCloudData();
      await _persist();
      notifyListeners();
      return true;
    }
    request.status = 'تأیید شد';
    _addNotification(title: 'درخواست وام تأیید شد', message: 'درخواست وام ${request.memberName} به مبلغ ${request.amount} تومان تأیید شد.', type: NotificationType.loan, audience: NotificationAudience.member);
    final installment = request.term <= 0 ? request.amount : (request.amount / request.term).ceil();
    final index = members.indexWhere((m) => m.name == request.memberName);
    final loan = Loan(
      id: 'loan-${DateTime.now().millisecondsSinceEpoch}',
      title: 'وام ${request.memberName}',
      amount: request.amount,
      installmentAmount: installment,
      totalInstallments: request.term,
      paidInstallments: 0,
      dueDate: '۱۴۰۵/۰۷/۲۱',
      memberId: index >= 0 ? members[index].id : null,
    );
    loans.insert(0, loan);
    fundCashBalance -= request.amount;
    if (index >= 0) {
      final member = members[index];
      members[index] = Member(
        id: member.id,
        name: member.name,
        phone: member.phone,
        nationalId: member.nationalId,
        joinDate: member.joinDate,
        score: member.score,
        balance: member.balance + request.amount,
        activeLoans: member.activeLoans + 1,
      );
    }
    transactions.insert(0, AccountTransaction(
      id: 'disbursement-${DateTime.now().millisecondsSinceEpoch}',
      title: 'پرداخت ${request.memberName} بابت وام',
      date: '۱۴۰۵/۰۶/۲۱',
      amount: request.amount,
      type: TransactionType.loanDisbursement,
      inflow: false,
      memberId: index >= 0 ? members[index].id : null,
    ));
    await _persist();
    notifyListeners();
    return true;
  }

  Future<void> rejectRequest(LoanRequest request) async {
    if (request.status != 'در انتظار') return;
    if (cloudEnabled) {
      final updated = await cloud.updateLoanRequestStatus(requestId: request.id, status: 'rejected');
      if (!updated) return;
      request.status = 'رد شد';
      await refreshCloudData();
      await _persist();
      notifyListeners();
      return;
    }
    request.status = 'رد شد';
    _addNotification(title: 'درخواست وام رد شد', message: 'درخواست وام ${request.memberName} توسط مدیر صندوق رد شد.', type: NotificationType.loan, audience: NotificationAudience.member);
    await _persist();
    notifyListeners();
  }

  Future<void> createLoanRequest({required int amount, required int term}) async {
    final name = currentMemberName;
    if (cloudEnabled) {
      final created = await cloud.createLoanRequest(amount: amount, term: term);
      if (!created) return;
      await refreshCloudData();
      await _persist();
      notifyListeners();
      return;
    }

    loanRequests.insert(0, LoanRequest(
      id: 'request-${DateTime.now().millisecondsSinceEpoch}',
      memberName: name,
      amount: amount,
      term: term,
      date: '۱۴۰۵/۰۶/۲۱',
    ));
    _addNotification(title: 'درخواست وام ثبت شد', message: 'درخواست ${amount} تومان برای ${term} قسط ثبت شد.', type: NotificationType.loan, audience: NotificationAudience.manager);
    await _persist();
    notifyListeners();
  }

  Member? get currentMember {
    final normalized = _normalizePhone(phone);
    for (final member in members) {
      if (_normalizePhone(member.phone) == normalized) return member;
    }
    return null;
  }

  String get currentMemberName => currentMember?.name ?? MockData.member.name;

  List<Loan> get visibleLoans => managerMode || currentMember == null
      ? loans
      : loans.where((loan) => loan.memberId == currentMember!.id).toList();

  List<AccountTransaction> get visibleTransactions => managerMode || currentMember == null
      ? transactions
      : transactions.where((item) => item.memberId == null || item.memberId == currentMember!.id).toList();

  List<LoanInstallment> installmentsFor(Loan loan) {
    return List.generate(loan.totalInstallments, (index) {
      final number = index + 1;
      final paid = number <= loan.paidInstallments;
      final next = !paid && number == loan.paidInstallments + 1;
      final overdue = next && loan.overdueDays > 0;
      return LoanInstallment(
        number: number,
        amount: loan.installmentAmount,
        dueDate: _installmentDate(loan, number),
        status: paid ? InstallmentStatus.paid : overdue ? InstallmentStatus.overdue : next ? InstallmentStatus.next : InstallmentStatus.upcoming,
        lateFee: overdue ? financialEngine.lateFee(loan.overdueDays) : 0,
      );
    });
  }

  LoanInstallment? nextInstallmentFor(Loan loan) => loan.remainingInstallments <= 0 ? null : financialEngine.nextInstallment(loan);

  int get totalOutstandingLoans => loans.fold(0, (sum, loan) => sum + financialEngine.remainingPrincipal(loan));
  int get overdueLoanCount => loans.where((loan) => loan.overdueDays > 0).length;
  bool canPayInstallment(Loan loan) {
    final installment = nextInstallmentFor(loan);
    return installment != null && financialEngine.payable(installment) <= balance;
  }

  Future<PaymentReceipt?> payInstallment(Loan loan) async {
    final installment = nextInstallmentFor(loan);
    if (installment == null || !canPayInstallment(loan)) return null;
    if (cloudEnabled) {
      final cloudInstallmentId = await cloud.nextInstallmentId(loan.id);
      if (cloudInstallmentId == null) return null;
      final paid = await cloud.payInstallment(cloudInstallmentId);
      if (!paid) return null;
      await refreshCloudData();
      return PaymentReceipt(
        id: 'cloud-payment-' + DateTime.now().millisecondsSinceEpoch.toString(),
        loanTitle: loan.title,
        installmentNumber: installment.number,
        principalAmount: installment.amount,
        lateFee: installment.lateFee,
        totalAmount: installment.totalPayable,
        paidAt: DateTime.now().toIso8601String().split('T').first,
        remainingBalance: balance,
      );
    }
    final payable = financialEngine.payable(installment);
    final transactionId = 'payment-${DateTime.now().millisecondsSinceEpoch}';

    loan.paidInstallments++;
    loan.overdueDays = 0;
    balance -= payable;
    fundCashBalance += payable;
    final memberIndex = currentMember == null ? -1 : members.indexWhere((item) => item.id == currentMember!.id);
    if (memberIndex >= 0) {
      final current = members[memberIndex];
      members[memberIndex] = Member(
        id: current.id, name: current.name, phone: current.phone, nationalId: current.nationalId,
        joinDate: current.joinDate, score: current.score, balance: balance, activeLoans: current.activeLoans,
      );
    }
    transactions.insert(0, AccountTransaction(
      id: transactionId,
      title: installment.lateFee > 0 ? 'پرداخت قسط + جریمه ${loan.title}' : 'پرداخت قسط ${loan.title}',
      date: '۱۴۰۵/۰۶/۲۱',
      amount: payable,
      type: TransactionType.installment,
      inflow: false,
      memberId: loan.memberId,
    ));
    memberScore = financialEngine.calculateScore(baseScore: MockData.member.score, loans: loans);
    _addNotification(title: 'پرداخت قسط ثبت شد', message: '${payable} تومان برای ${loan.title} پرداخت شد.', type: NotificationType.payment, audience: NotificationAudience.manager);
    await _persist();
    notifyListeners();
    return PaymentReceipt(
      id: transactionId,
      loanTitle: loan.title,
      installmentNumber: installment.number,
      principalAmount: installment.amount,
      lateFee: installment.lateFee,
      totalAmount: payable,
      paidAt: '۱۴۰۵/۰۶/۲۱',
      remainingBalance: balance,
    );
  }

  Future<bool> recordMemberDeposit({required Member member, required TransactionType type, required int amount}) async {
    if (amount <= 0 || !{TransactionType.share, TransactionType.savings, TransactionType.donation}.contains(type)) return false;
    if (cloudEnabled) {
      final ok = await cloud.recordMemberTransaction(
        memberId: member.id,
        type: type,
        amount: amount,
        description: _transactionTitle(type, member.name),
      );
      if (!ok) return false;
      await refreshCloudData();
      notifyListeners();
      return true;
    }
    final titles = {
      TransactionType.share: 'دریافت سهم ${member.name}',
      TransactionType.savings: 'دریافت پس‌انداز ${member.name}',
      TransactionType.donation: 'دریافت بلاعوض ${member.name}',
    };
    final index = members.indexWhere((item) => item.id == member.id);
    if (index < 0) return false;
    final current = members[index];
    members[index] = Member(
      id: current.id,
      name: current.name,
      phone: current.phone,
      nationalId: current.nationalId,
      joinDate: current.joinDate,
      score: current.score,
      balance: current.balance + amount,
      activeLoans: current.activeLoans,
    );
    fundCashBalance += amount;
    if (_normalizePhone(member.phone) == _normalizePhone(phone)) {
      balance = members[index].balance;
    }
    transactions.insert(0, AccountTransaction(
      id: 'member-deposit-${DateTime.now().millisecondsSinceEpoch}',
      title: titles[type]!,
      date: '۱۴۰۵/۰۶/۲۱',
      amount: amount,
      type: type,
      inflow: true,
      memberId: member.id,
    ));
    _addNotification(title: 'دریافت جدید ثبت شد', message: '${titles[type]} به مبلغ $amount تومان ثبت شد.', type: NotificationType.payment);
    await _persist();
    notifyListeners();
    return true;
  }

  Future<bool> recordDeposit({required TransactionType type, required int amount}) async {
    if (amount <= 0 || !{TransactionType.share, TransactionType.savings, TransactionType.donation}.contains(type)) return false;
    if (cloudEnabled && role == UserRole.member) {
      final member = await cloud.fetchCurrentMember();
      if (member == null) return false;
      final ok = await cloud.recordMemberTransaction(
        memberId: member.id,
        type: type,
        amount: amount,
        description: _transactionTitle(type, member.name),
      );
      if (!ok) return false;
      await refreshCloudData();
      notifyListeners();
      return true;
    }
    final titles = {
      TransactionType.share: 'واریز سهم ماهانه',
      TransactionType.savings: 'افزایش پس‌انداز',
      TransactionType.donation: 'واریز بلاعوض',
    };
    balance += amount;
    fundCashBalance += amount;
    final currentIndex = currentMember == null ? -1 : members.indexWhere((item) => item.id == currentMember!.id);
    if (currentIndex >= 0) {
      final current = members[currentIndex];
      members[currentIndex] = Member(
        id: current.id, name: current.name, phone: current.phone, nationalId: current.nationalId,
        joinDate: current.joinDate, score: current.score, balance: balance, activeLoans: current.activeLoans,
      );
    }
    transactions.insert(0, AccountTransaction(
      id: 'deposit-${DateTime.now().millisecondsSinceEpoch}',
      title: titles[type]!,
      date: '۱۴۰۵/۰۶/۲۱',
      amount: amount,
      type: type,
      inflow: true,
      memberId: currentMember?.id,
    ));
    _addNotification(title: 'واریز ثبت شد', message: '${titles[type]} به مبلغ ${amount} تومان ثبت شد.', type: NotificationType.payment, audience: NotificationAudience.manager);
    await _persist();
    notifyListeners();
    return true;
  }

  Future<void> refreshCloudData() async {
    if (!cloudEnabled || !authenticated) return;
    final cloudRequests = await cloud.fetchLoanRequests(manager: managerMode);
    final cloudNotifications = await cloud.fetchNotifications();
    final cloudLoans = await cloud.fetchLoans(manager: managerMode);
    final cloudTransactions = await cloud.fetchTransactions(manager: managerMode);

    loanRequests
      ..clear()
      ..addAll(cloudRequests.map(LoanRequest.fromMap));
    loans
      ..clear()
      ..addAll(cloudLoans);
    transactions
      ..clear()
      ..addAll(cloudTransactions);
    notifications
      ..clear()
      ..addAll(cloudNotifications);

    if (managerMode) {
      final cloudMembers = await cloud.fetchMembersForManager();
      if (cloudMembers.isNotEmpty) {
        members
          ..clear()
          ..addAll(cloudMembers);
      }
      fundCashBalance = transactions.fold<int>(0, (sum, item) => sum + (item.inflow ? item.amount : -item.amount));
    } else {
      final member = await cloud.fetchCurrentMember();
      if (member != null) {
        final index = members.indexWhere((item) => item.id == member.id);
        if (index >= 0) {
          members[index] = member;
        } else {
          members.insert(0, member);
        }
        balance = transactions.where((item) => item.memberId == member.id).fold<int>(0, (sum, item) {
          if (item.type == TransactionType.loanDisbursement) return sum + item.amount;
          return sum + (item.inflow ? item.amount : -item.amount);
        });
        memberScore = financialEngine.calculateScore(baseScore: MockData.member.score, loans: loans);
      }
    }
    notifyListeners();
  }

  void _subscribeRealtime() {
    _realtimeChannel?.unsubscribe();
    _realtimeChannel = cloud.subscribeToUserChanges(onChanged: () async {
      await refreshCloudData();
    });
  }

  int get totalInflows => transactions.where((item) => item.inflow).fold(0, (sum, item) => sum + item.amount);
  int get totalOutflows => transactions.where((item) => !item.inflow).fold(0, (sum, item) => sum + item.amount);
  int get totalCollected => transactions.where((item) => item.inflow && item.type != TransactionType.loanDisbursement).fold(0, (sum, item) => sum + item.amount);

  int totalByType(TransactionType type) => transactions
      .where((item) => item.type == type && item.inflow)
      .fold(0, (sum, item) => sum + item.amount);

  int get totalSavings => totalByType(TransactionType.savings);
  int get totalDonations => totalByType(TransactionType.donation);
  int get totalShares => totalByType(TransactionType.share);

  String _transactionTitle(TransactionType type, String memberName) {
    switch (type) {
      case TransactionType.share:
        return 'دریافت سهم ' + memberName;
      case TransactionType.savings:
        return 'دریافت پس‌انداز ' + memberName;
      case TransactionType.donation:
        return 'دریافت بلاعوض ' + memberName;
      case TransactionType.installment:
        return 'پرداخت قسط ' + memberName;
      case TransactionType.loanDisbursement:
        return 'پرداخت وام ' + memberName;
    }
  }

  String _installmentDate(Loan loan, int number) {
    if (number == loan.paidInstallments + 1) return loan.dueDate;
    final month = ((number - 1) % 12) + 1;
    final day = loan.dueDate.length >= 2 ? loan.dueDate.substring(loan.dueDate.length - 2) : '۰۱';
    return '۱۴۰۵/${month.toString().padLeft(2, '0')}/$day';
  }
}
