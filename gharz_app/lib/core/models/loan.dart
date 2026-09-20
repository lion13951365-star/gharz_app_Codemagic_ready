class Loan {
  Loan({
    required this.id,
    required this.title,
    required this.amount,
    required this.installmentAmount,
    required this.totalInstallments,
    required this.paidInstallments,
    required this.dueDate,
    this.overdueDays = 0,
  });

  final String id;
  final String title;
  final int amount;
  final int installmentAmount;
  final int totalInstallments;
  int paidInstallments;
  final String dueDate;
  int overdueDays;

  int get remainingInstallments => totalInstallments - paidInstallments;
  double get progress => totalInstallments == 0 ? 0 : paidInstallments / totalInstallments;
  int get remainingAmount => remainingInstallments * installmentAmount;
}
