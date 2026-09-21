class Loan {
  Loan({
    required this.id,
    required this.title,
    required this.amount,
    required this.installmentAmount,
    required this.totalInstallments,
    required this.paidInstallments,
    required this.dueDate,
    this.memberId,
    this.overdueDays = 0,
  });

  final String id;
  final String title;
  final int amount;
  final int installmentAmount;
  final int totalInstallments;
  int paidInstallments;
  final String dueDate;
  final String? memberId;
  int overdueDays;

  int get remainingInstallments => totalInstallments - paidInstallments;
  double get progress => totalInstallments == 0 ? 0 : paidInstallments / totalInstallments;
  int get remainingAmount => remainingInstallments * installmentAmount;

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'amount': amount,
        'installmentAmount': installmentAmount,
        'totalInstallments': totalInstallments,
        'paidInstallments': paidInstallments,
        'dueDate': dueDate,
        'memberId': memberId,
        'overdueDays': overdueDays,
      };

  factory Loan.fromMap(Map<String, dynamic> map) => Loan(
        id: map['id'] as String? ?? '',
        title: map['title'] as String? ?? '',
        amount: (map['amount'] as num?)?.toInt() ?? 0,
        installmentAmount: (map['installmentAmount'] as num?)?.toInt() ?? 0,
        totalInstallments: (map['totalInstallments'] as num?)?.toInt() ?? 0,
        paidInstallments: (map['paidInstallments'] as num?)?.toInt() ?? 0,
        dueDate: map['dueDate'] as String? ?? '',
        memberId: map['memberId'] as String?,
        overdueDays: (map['overdueDays'] as num?)?.toInt() ?? 0,
      );
}
