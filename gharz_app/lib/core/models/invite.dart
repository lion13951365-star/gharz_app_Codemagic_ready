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

  Map<String, dynamic> toMap() => {
        'id': id,
        'memberName': memberName,
        'phone': phone,
        'fundName': fundName,
        'createdAt': createdAt.toIso8601String(),
        'used': used,
      };

  factory MemberInvite.fromMap(Map<String, dynamic> map) => MemberInvite(
        id: map['id'] as String? ?? '',
        memberName: map['memberName'] as String? ?? '',
        phone: map['phone'] as String? ?? '',
        fundName: map['fundName'] as String? ?? '',
        createdAt: DateTime.tryParse(map['createdAt'] as String? ?? '') ?? DateTime.now(),
        used: map['used'] == true,
      );
}
