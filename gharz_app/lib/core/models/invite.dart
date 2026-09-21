class MemberInvite {
  MemberInvite({
    required this.id,
    required this.memberName,
    required this.phone,
    required this.fundName,
    required this.createdAt,
    this.used = false,
  });

  final String id;
  final String memberName;
  final String phone;
  final String fundName;
  final DateTime createdAt;
  bool used;

  String get shortCode => id.length > 8 ? id.substring(0, 8).toUpperCase() : id.toUpperCase();
}
