enum TransactionType { share, savings, donation, installment, loanDisbursement }

class AccountTransaction {
  const AccountTransaction({
    required this.id,
    required this.title,
    required this.date,
    required this.amount,
    required this.type,
    required this.inflow,
    this.memberId,
  });

  final String id;
  final String title;
  final String date;
  final int amount;
  final TransactionType type;
  final bool inflow;
  final String? memberId;

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'date': date,
        'amount': amount,
        'type': type.name,
        'inflow': inflow,
        'memberId': memberId,
      };

  factory AccountTransaction.fromMap(Map<String, dynamic> map) => AccountTransaction(
        id: map['id'] as String? ?? '',
        title: map['title'] as String? ?? '',
        date: map['date'] as String? ?? '',
        amount: (map['amount'] as num?)?.toInt() ?? 0,
        type: TransactionType.values.firstWhere(
          (e) => e.name == map['type'],
          orElse: () => TransactionType.savings,
        ),
        inflow: map['inflow'] == true,
        memberId: map['memberId'] as String?,
      );
}
