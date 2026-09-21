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
}
