import 'package:flutter/material.dart';
import '../../../../core/state/app_state.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/soft_card.dart';
import '../../../dashboard/presentation/screens/dashboard_screen.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final phone = TextEditingController(text: '09120000000');
  final otp = TextEditingController();
  final invite = TextEditingController();
  UserRole role = UserRole.member;
  bool otpSent = false;

  @override
  void dispose() {
    phone.dispose();
    otp.dispose();
    invite.dispose();
    super.dispose();
  }

  void _sendCode() {
    if (phone.text.trim().isEmpty) return;
    appState.startLogin(phoneNumber: phone.text.trim(), loginRole: role, inviteCode: invite.text.trim().isEmpty ? null : invite.text.trim());
    setState(() => otpSent = true);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('کد آزمایشی ارسال شد. برای تست کد ۱۲۳۴ را وارد کنید.')));
  }

  Future<void> _verify() async {
  if (await appState.verifyOtp(otp.text)) {
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const DashboardScreen()), (_) => false);
  } else {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('کد واردشده صحیح نیست.')));
  }
}

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 50, 24, 30),
              children: [
                Container(width: 68, height: 68, decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(23)), child: const Icon(Icons.account_balance_rounded, color: AppColors.primary, size: 36)),
                const SizedBox(height: 20),
                const Text('همراه صندوق', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: AppColors.ink)),
                const SizedBox(height: 8),
                const Text('ورود امن با شماره موبایل؛ اعضا با دعوت صندوق بدون خرید اشتراک وارد می‌شوند.', style: TextStyle(height: 1.7, color: AppColors.muted)),
                const SizedBox(height: 28),
                SoftCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('نوع ورود', style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    SegmentedButton<UserRole>(segments: const [ButtonSegment(value: UserRole.member, label: Text('عضو')), ButtonSegment(value: UserRole.manager, label: Text('مدیر صندوق'))], selected: {role}, onSelectionChanged: (value) => setState(() => role = value.first)),
                    const SizedBox(height: 18),
                    TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'شماره موبایل', prefixIcon: Icon(Icons.phone_rounded))),
                    if (role == UserRole.member) ...[
                      const SizedBox(height: 12),
                      TextField(controller: invite, decoration: const InputDecoration(labelText: 'کد دعوت صندوق (اختیاری)', prefixIcon: Icon(Icons.link_rounded))),
                    ],
                    const SizedBox(height: 16),
                    if (!otpSent)
                      SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _sendCode, icon: const Icon(Icons.sms_outlined), label: const Text('دریافت کد ورود')))
                    else ...[
                      TextField(controller: otp, keyboardType: TextInputType.number, maxLength: 4, decoration: const InputDecoration(labelText: 'کد پیامک‌شده', prefixIcon: Icon(Icons.verified_user_outlined))),
                      const SizedBox(height: 4),
                      SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _verify, icon: const Icon(Icons.login_rounded), label: const Text('ورود به صندوق'))),
                      TextButton(onPressed: _sendCode, child: const Text('ارسال دوباره کد')),
                    ],
                  ]),
                ),
                const SizedBox(height: 18),
                const SoftCard(color: AppColors.primarySoft, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(Icons.info_outline_rounded, color: AppColors.primary), SizedBox(width: 10), Expanded(child: Text('در این نسخه OTP شبیه‌سازی شده است. در مرحله Backend به سرویس واقعی پیامک متصل می‌شود.', style: TextStyle(fontSize: 11, height: 1.7, color: AppColors.ink)))])),
              ],
            ),
          ),
        ),
      );
}
