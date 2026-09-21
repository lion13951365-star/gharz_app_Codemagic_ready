class Member {
  const Member({
    required this.id,
    required this.name,
    required this.phone,
    required this.nationalId,
    required this.joinDate,
    required this.score,
    required this.balance,
    required this.activeLoans,
  });

  final String id;
  final String name;
  final String phone;
  final String nationalId;
  final String joinDate;
  final int score;
  final int balance;
  final int activeLoans;

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'phone': phone,
        'nationalId': nationalId,
        'joinDate': joinDate,
        'score': score,
        'balance': balance,
        'activeLoans': activeLoans,
      };

  factory Member.fromMap(Map<String, dynamic> map) => Member(
        id: map['id'] as String? ?? '',
        name: map['name'] as String? ?? '',
        phone: map['phone'] as String? ?? '',
        nationalId: map['nationalId'] as String? ?? '',
        joinDate: map['joinDate'] as String? ?? '',
        score: (map['score'] as num?)?.toInt() ?? 0,
        balance: (map['balance'] as num?)?.toInt() ?? 0,
        activeLoans: (map['activeLoans'] as num?)?.toInt() ?? 0,
      );
}
