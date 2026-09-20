enum InstallmentStatus { paid, next, overdue, upcoming }

class LoanInstallment {
  const LoanInstallment({
    required this.number,
    required this.amount,
    required this.dueDate,
    required this.status,
    this.lateFee = 0,
  });

  final int number;
  final int amount;
  final String dueDate;
  final InstallmentStatus status;
  final int lateFee;

  int get totalPayable => amount + lateFee;
}
