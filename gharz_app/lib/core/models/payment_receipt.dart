class PaymentReceipt {
  const PaymentReceipt({
    required this.id,
    required this.loanTitle,
    required this.installmentNumber,
    required this.principalAmount,
    required this.lateFee,
    required this.totalAmount,
    required this.paidAt,
    required this.remainingBalance,
  });

  final String id;
  final String loanTitle;
  final int installmentNumber;
  final int principalAmount;
  final int lateFee;
  final int totalAmount;
  final String paidAt;
  final int remainingBalance;
}
