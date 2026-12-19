/// Definitions for the user-configurable fund reconciliation formula.
/// These are labels/keys only; actual amounts remain sourced from the existing
/// ledgers and are never copied into or used to rewrite bank-account balances.
class FundFormulaComponent {
  final String key;
  final String label;
  final String description;
  final bool subtractByDefault;
  const FundFormulaComponent({
    required this.key,
    required this.label,
    required this.description,
    this.subtractByDefault = false,
  });
}

class FundFormulaCatalog {
  FundFormulaCatalog._();

  /// Components requested for the main cash/reconciliation calculation.
  /// "fundCapital" is intentionally absent because it duplicates member
  /// shares and member grants. Total loans issued is informational only.
  static const cashBalance = <FundFormulaComponent>[
    FundFormulaComponent(key: 'memberShares', label: 'سهم اعضا', description: 'سهم‌های ثبت‌شده اعضا پس از کسر برگشتی‌ها'),
    FundFormulaComponent(key: 'memberGrants', label: 'بلاعوض اعضا', description: 'کمک‌های بلاعوض اعضا پس از کسر برگشتی‌ها'),
    FundFormulaComponent(key: 'miscDonations', label: 'وجوه بلاعوض و نذر متفرقه', description: 'دریافت‌ها و پرداخت‌های بلاعوض و نذر متفرقه'),
    FundFormulaComponent(key: 'memberSavings', label: 'سرمایه موقت (پس‌انداز اعضا)', description: 'پس‌انداز اعضا پس از کسر برداشت‌ها'),
    FundFormulaComponent(key: 'auxiliaryCapital', label: 'سرمایه کل صندوق‌های متفرقه', description: 'سرمایه حسابداری صندوق‌های فرعی'),
    FundFormulaComponent(key: 'miscLoans', label: 'قرض‌الحسنه متفرقه', description: 'مانده قرض‌الحسنه متفرقه؛ با توجه به ماهیت بدهی از جمع کسر می‌شود', subtractByDefault: true),
    FundFormulaComponent(key: 'memberDebt', label: 'بدهی اعضا', description: 'مانده بدهی اعضا؛ از موجودی نقدی صندوق کسر می‌شود', subtractByDefault: true),
    FundFormulaComponent(key: 'ordinaryLoanDebt', label: 'مانده وام‌های متفرقه', description: 'مانده وام‌های پرداخت‌شده از صندوق اصلی؛ از موجودی نقدی کسر می‌شود', subtractByDefault: true),
    FundFormulaComponent(key: 'husseinzadehBalance', label: 'مانده صندوق حسین‌زاده', description: 'مانده حسابداری صندوق حسین‌زاده'),
    FundFormulaComponent(key: 'pettyCash', label: 'تنخواه', description: 'مانده دفتر تنخواه؛ تنظیم جداگانه مشخص می‌کند در موجودی بانکی هست یا خیر'),
    FundFormulaComponent(key: 'acceptedShortage', label: 'کسری صندوق', description: 'کسری پذیرفته‌شده قبلی؛ در محاسبه تراز با علامت منفی لحاظ می‌شود', subtractByDefault: true),
    FundFormulaComponent(key: 'previousAcceptedShortage', label: 'کسری پذیرفته‌شده قبلی', description: 'جزء قدیمی کسری که قبلاً ثبت شده؛ باید از کسری جاری جدا و بدون دوباره‌شماری کنترل شود', subtractByDefault: true),
    FundFormulaComponent(key: 'unclaimedMoney', label: 'پول‌های بی‌صاحب', description: 'مانده دفتر پول‌های بی‌صاحب؛ مستقل از حساب بانکی و بدون تغییر موجودی بانک'),
  ];
}
