import 'package:flutter/material.dart';
import '../../../../core/state/app_state.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/soft_card.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final phone = TextEditingController(text: '09120000000');
  final otp = TextEditingController();
  bool otpSent = false;
  bool busy = false;

  @override
  void dispose() {
    phone.dispose();
    otp.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final value = phone.text.trim();
    if (value.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('شماره موبایل را وارد کنید.')));
      return;
    }
    setState(() => busy = true);
    final ok = await appState.startLoginAsync(phoneNumber: value);
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('این شماره در صندوق ثبت نشده است یا ارسال کد ورود انجام نشد.')));
      return;
    }
    setState(() => otpSent = true);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appState.cloudEnabled ? 'کد ورود پیامکی ارسال شد.' : 'کد آزمایشی ارسال شد. برای تست کد ۱۲۳۴ را وارد کنید.')));
  }

  Future<void> _verify() async {
    setState(() => busy = true);
    final ok = await appState.verifyOtp(otp.text);
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('کد واردشده صحیح نیست.')));
      return;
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
                const Text('با شماره موبایل وارد شوید. نرم‌افزار به‌صورت خودکار نقش شما را از حساب صندوق تشخیص می‌دهد.', style: TextStyle(height: 1.7, color: AppColors.muted)),
                const SizedBox(height: 28),
                SoftCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('ورود به صندوق', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 8),
                    const Text('عضو یا مدیر بودن را خودتان انتخاب نمی‌کنید؛ پس از تأیید شماره، دسترسی مناسب حساب شما فعال می‌شود.', style: TextStyle(fontSize: 11, height: 1.7, color: AppColors.muted)),
                    const SizedBox(height: 18),
                    TextField(controller: phone, keyboardType: TextInputType.phone, enabled: !otpSent, decoration: const InputDecoration(labelText: 'شماره موبایل', hintText: 'مثلاً ۰۹۱۲۱۲۳۴۵۶۷', prefixIcon: Icon(Icons.phone_rounded))),
                    const SizedBox(height: 16),
                    if (!otpSent)
                      SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: busy ? null : _sendCode, icon: const Icon(Icons.sms_outlined), label: const Text('دریافت کد ورود')))
                    else ...[
                      TextField(controller: otp, keyboardType: TextInputType.number, maxLength: 4, decoration: const InputDecoration(labelText: 'کد پیامک‌شده', prefixIcon: Icon(Icons.verified_user_outlined))),
                      const SizedBox(height: 4),
                      SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: busy ? null : _verify, icon: const Icon(Icons.login_rounded), label: Text(busy ? 'در حال بررسی...' : 'ورود به صندوق'))),
                      TextButton(onPressed: busy ? null : () => setState(() => otpSent = false), child: const Text('تغییر شماره موبایل')),
                    ],
                  ]),
                ),
                const SizedBox(height: 18),
                SoftCard(color: AppColors.primarySoft, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.lock_outline_rounded, color: AppColors.primary), const SizedBox(width: 10), Expanded(child: Text(appState.cloudEnabled ? 'کد ورود از طریق Supabase Auth و سرویس پیامکی تنظیم‌شده ارسال می‌شود.' : 'در نسخه آزمایشی OTP شبیه‌سازی شده است. با فعال‌سازی Backend، کد یکبارمصرف واقعی ارسال می‌شود.', style: const TextStyle(fontSize: 11, height: 1.7, color: AppColors.ink)))])),
              ],
            ),
          ),
        ),
      );
}
