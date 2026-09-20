enum SubscriptionPlan { free, semiProfessional, professional }

class Fund {
  const Fund({
    required this.id,
    required this.name,
    required this.plan,
    required this.memberCount,
    required this.monthlyShare,
  });

  final String id;
  final String name;
  final SubscriptionPlan plan;
  final int memberCount;
  final int monthlyShare;

  int get fundLimit => switch (plan) {
        SubscriptionPlan.free => 1,
        SubscriptionPlan.semiProfessional => 1,
        SubscriptionPlan.professional => 3,
      };

  String get planTitle => switch (plan) {
        SubscriptionPlan.free => 'رایگان',
        SubscriptionPlan.semiProfessional => 'نیمه‌حرفه‌ای',
        SubscriptionPlan.professional => 'حرفه‌ای',
      };
}
