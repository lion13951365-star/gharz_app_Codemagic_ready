enum SubscriptionPlan { starter, growth, advanced, organization }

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

  int get memberLimit => switch (plan) {
        SubscriptionPlan.starter => 5,
        SubscriptionPlan.growth => 50,
        SubscriptionPlan.advanced => 100,
        SubscriptionPlan.organization => 1000,
      };

  int get fundLimit => switch (plan) {
        SubscriptionPlan.starter || SubscriptionPlan.growth || SubscriptionPlan.advanced => 1,
        SubscriptionPlan.organization => 3,
      };

  String get planTitle => switch (plan) {
        SubscriptionPlan.starter => 'شروع',
        SubscriptionPlan.growth => 'رشد',
        SubscriptionPlan.advanced => 'پیشرفته',
        SubscriptionPlan.organization => 'سازمانی',
      };

  bool get canAddMember => memberCount < memberLimit;
}
