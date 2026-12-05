/// مجموع اصل تمام وام‌های عضو، شامل وام‌های جاری، قبلی و تسویه‌شده.
int totalMemberLoanPrincipal(Iterable<Map<String, Object?>> loans) {
  return loans.fold<int>(0, (sum, loan) {
    final principal = (loan['principal'] as num?)?.toInt() ?? 0;
    final remaining = (loan['remaining'] as num?)?.toInt() ?? 0;
    // در بعضی ردیف‌های قدیمی اصل وام خالی است؛ مانده ثبت‌شده جایگزین می‌شود.
    return sum + (principal > 0 ? principal : remaining);
  });
}

/// مانده بدهی فعلی؛ وام‌های تسویه‌شده در این عدد وارد نمی‌شوند.
int totalMemberLoanOutstanding(Iterable<Map<String, Object?>> loans) {
  return loans.fold<int>(
    0,
    (sum, loan) {
      final remaining = (loan['remaining'] as num?)?.toInt() ?? 0;
      return sum + (remaining > 0 ? remaining : 0);
    },
  );
}
