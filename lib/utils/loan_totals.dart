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

/// خواندن عددهای ذخیره‌شده در فایل اکسل واردشده؛ بعضی سلول‌ها مقدار cached دارند.
int? sourceLoanNumber(dynamic value) {
  if (value is num) return value.toInt();
  if (value is Map) {
    for (final key in ['cached','value','result','v','text']) {
      if (value[key] != null) return sourceLoanNumber(value[key]);
    }
  }
  if (value is String) {
    return int.tryParse(value.replaceAll(',', '').replaceAll('٬', '').trim());
  }
  return null;
}

/// مجموع عمر وام‌های فایل اولیه؛ جدول وام و جدول اقساط یک وام فقط یک بار شمرده می‌شوند.
int sourceLifetimeLoanTotal(Map payload) {
  final oldLoans = payload['oldLoans'] is List ? payload['oldLoans'] as List : const [];
  final schedules = payload['loanSchedules'] is List ? payload['loanSchedules'] as List : const [];
  final matchedOldRows = <int>{};
  var total = 0;
  for (final rawSchedule in schedules) {
    if (rawSchedule is! Map) continue;
    final principal = sourceLoanNumber(rawSchedule['principal']);
    final remaining = sourceLoanNumber(rawSchedule['remaining']);
    for (var i = 0; i < oldLoans.length; i++) {
      if (matchedOldRows.contains(i) || oldLoans[i] is! Map) continue;
      final mainRow = oldLoans[i] as Map;
      final label = (mainRow['label'] ?? '').toString().trim();
      final explicitlyMain = label.startsWith('اصلی') || label.startsWith('وام اصلی');
      final explicitlyPrevious = label.contains('قبلی');
      if (!explicitlyPrevious &&
          (explicitlyMain ||
              (label.isEmpty &&
                  sourceLoanNumber(mainRow['principal']) == principal &&
                  sourceLoanNumber(mainRow['remaining']) == remaining))) {
        matchedOldRows.add(i);
        break;
      }
    }
    total += principal != null && principal > 0
        ? principal
        : (remaining != null && remaining > 0 ? remaining : 0);
  }
  for (var i = 0; i < oldLoans.length; i++) {
    if (matchedOldRows.contains(i) || oldLoans[i] is! Map) continue;
    final old = oldLoans[i] as Map;
    final principal = sourceLoanNumber(old['principal'] ?? old['amount'] ?? old['loan_amount'] ?? old['value']);
    final remaining = sourceLoanNumber(old['remaining']);
    // ردیف‌های دارای اصل وام و مانده صفر، وام‌های تسویه‌شده قبلی هستند
    // و باید در مجموع کل وام عضو محاسبه شوند.
    if (principal != null && principal > 0) {
      total += principal;
    } else if (remaining != null && remaining != 0) {
      total += remaining.abs();
    }
  }
  // مبالغ فایل اصلی بر حسب هزار تومان ثبت شده‌اند.
  return total * 1000;
}

/// یکسان‌سازی نام برای تطبیق عضو با ردیف‌های فایل اولیه.
String normalizeLoanMemberName(String value) =>
    value.replaceAll(' ', '').replaceAll('‌', '');
/// Find the matching source schedule for an imported main loan.
/// The exact source row is authoritative; the visible loan number is only a fallback.
int? importedMainLoanScheduleIndex({
  required String loanLabel,
  required int sourceRow,
  required List schedules,
}) {
  if (sourceRow > 0) {
    for (var i = 0; i < schedules.length; i++) {
      final raw = schedules[i];
      if (raw is! Map) continue;
      final row = raw['startRow'];
      if (row is num && row.toInt() == sourceRow) return i;
    }
  }
  final label = loanLabel.trim();
  if (!label.startsWith('وام اصلی') && !label.startsWith('اصلی')) return null;
  const fa = '۰۱۲۳۴۵۶۷۸۹', ar = '٠١٢٣٤٥٦٧٨٩', en = '0123456789';
  var normalized = label;
  for (var i = 0; i < 10; i++) {
    normalized = normalized.replaceAll(fa[i], en[i]).replaceAll(ar[i], en[i]);
  }
  final number = RegExp(r'([0-9]+)').firstMatch(normalized);
  if (number == null) return schedules.length == 1 ? 0 : null;
  final index = (int.tryParse(number.group(1)!) ?? 0) - 1;
  return index >= 0 && index < schedules.length ? index : null;
}

/// Sum specifically the two settled historical rows labelled «وام قبلی».
/// Source amounts are stored in thousand-toman units.
int sourceSettledPreviousLoanTotal(Map payload) {
  final oldLoans=payload['oldLoans'] is List ? payload['oldLoans'] as List : const [];
  var total=0;
  for(final raw in oldLoans){
    if(raw is! Map)continue;
    final label=(raw['label']??'').toString().replaceAll('‌',' ').trim();
    const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';
    var normalized=label.toLowerCase();
    for(var i=0;i<10;i++)normalized=normalized.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);
    final isPreviousOneOrTwo=RegExp(r'(?:وام\s*)?قبلی\s*(?:شماره\s*)?([12])(?:\D|$)').hasMatch(normalized)||
      RegExp(r'previous\s*loan\s*(?:no\.?\s*)?([12])(?:\D|$)').hasMatch(normalized);
    if(!isPreviousOneOrTwo)continue;
    final principal=sourceLoanNumber(raw['principal']??raw['amount']??raw['loan_amount']??raw['value']);
    final remaining=sourceLoanNumber(raw['remaining']);
    final amount=principal!=null&&principal>0?principal:(remaining!=null&&remaining>0?remaining:0);
    total+=amount;
  }
  return total*1000;
}

/// Extract the ordinal from labels such as «وام اصلی ۲».
int? mainLoanOrdinal(String label) {
  if(!label.startsWith('وام اصلی')&&!label.startsWith('اصلی'))return null;
  const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';
  var value=label;
  for(var i=0;i<10;i++){
    value=value.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);
  }
  final match=RegExp(r'([0-9]+)').firstMatch(value);
  return match==null?null:int.tryParse(match.group(1)!);
}
