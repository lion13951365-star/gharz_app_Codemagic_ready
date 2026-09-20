enum TransactionType { share, savings, donation, installment, loanDisbursement }

class AccountTransaction {
  const AccountTransaction({
    required this.id,
    required this.title,
    required this.date,
    required this.amount,
    required this.type,
    required this.inflow,
  });

  final String id;
  final String title;
  final String date;
  final int amount;
  final TransactionType type;
  final bool inflow;
}
