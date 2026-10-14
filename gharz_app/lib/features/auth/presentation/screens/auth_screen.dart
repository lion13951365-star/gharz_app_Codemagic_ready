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
  final phone = TextEditingController();
  final password = TextEditingController();
  final otp = TextEditingController();
  bool usePassword = true;
  bool registerMode = false;
  bool otpSent = false;
  bool busy = false;
  bool obscurePassword = true;

  @override
  void dispose() {
    phone.dispose();
    password.dispose();
    otp.dispose();
    super.dispose();
  }

  Future<void> _loginWithPassword() async {
    if (phone.text.trim().isEmpty || password.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('شماره موبایل و رمز عبور را وارد کنید.')));
      return;
    }
    setState(() => busy = true);
    final ok = await appState.startPasswordLoginAsync(phoneNumber: phone.text.trim(), password: password.text);
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('شماره موبایل یا رمز عبور صحیح نیست.')));
  }

  Future<void> _registerManager() async {
    if (phone.text.trim().isEmpty || password.text.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('شماره موبایل و رمز حداقل ۸ کاراکتری را وارد کنید.')));
      return;
    }
    setState(() => busy = true);
    final created = await appState.registerAccountAsync(phoneNumber: phone.text.trim(), password: password.text);
    if (!mounted) return;
    if (!created) {
      // A previous attempt may already have created the Supabase Auth user.
      // Try signing in with the same credentials before telling the user to start over.
      final signedIn = await appState.startPasswordLoginAsync(
        phoneNumber: phone.text.trim(),
        password: password.text,
      );
      if (!mounted) return;
      setState(() => busy = false);
      if (signedIn) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 7),
          content: Text(
            'ثبت‌نام جدید انجام نشد و ورود خودکار هم موفق نبود. اگر قبلاً با این شماره ثبت‌نام کرده‌اید، از «حساب دارم؛ ورود» استفاده کنید. اگر باز هم وارد نشد، تنظیمات حساب مدیر در سوپابیس باید اصلاح شود.',
          ),
        ),
      );
      return;
    }
    // If Supabase permits password sign-in immediately after registration,
    // finish setup without requiring an SMS provider. Otherwise use OTP as fallback.
    final signedIn = await appState.startPasswordLoginAsync(
      phoneNumber: phone.text.trim(),
      password: password.text,
    );
    if (!mounted) return;
    if (signedIn) {
      setState(() => busy = false);
      return;
    }

    final sent = await appState.startLoginAsync(phoneNumber: phone.text.trim());
    if (!mounted) return;
    setState(() { busy = false; otpSent = sent; });
    if (!sent) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        duration: Duration(seconds: 8),
        content: Text('حساب ساخته شده است، اما ورود فوری ممکن نشد و ارسال پیامک هم انجام نشد. اگر این اولین مدیر صندوق نیستید، باید مدیر فعلی شماره شما را از بخش دعوت مدیر اضافه کند؛ در غیر این صورت تنظیمات تأیید شماره در Supabase باید بررسی شود.'),
      ));
    }
  }

  Future<void> _sendCode() async {
    if (phone.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('شماره موبایل را وارد کنید.')));
      return;
    }
    setState(() => busy = true);
    final ok = await appState.startLoginAsync(phoneNumber: phone.text.trim());
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ارسال کد ورود انجام نشد. تنظیمات SMS صندوق را بررسی کنید.')));
      return;
    }
    setState(() => otpSent = true);
  }

  Future<void> _verify() async {
    setState(() => busy = true);
    final ok = await appState.verifyOtp(otp.text);
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('کد واردشده صحیح نیست.')));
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
            const Text('با شماره موبایل وارد شوید؛ نقش مدیر و عضو از حساب سرور تشخیص داده می‌شود.', style: TextStyle(height: 1.7, color: AppColors.muted)),
            const SizedBox(height: 28),
            SoftCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('ورود به صندوق', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(color: const Color(0xFFEDEDE8), borderRadius: BorderRadius.circular(15)),
                  child: Row(children: [
                    Expanded(child: _ModeButton(title: 'رمز عبور', active: usePassword, onTap: () => setState(() { usePassword = true; otpSent = false; }))),
                    Expanded(child: _ModeButton(title: 'کد پیامکی', active: !usePassword, onTap: () => setState(() => usePassword = false))),
                  ]),
                ),
                const SizedBox(height: 18),
                TextField(controller: phone, keyboardType: TextInputType.phone, enabled: !otpSent || usePassword, decoration: const InputDecoration(labelText: 'شماره موبایل', hintText: 'مثلاً ۰۹۱۲۱۲۳۴۵۶۷', prefixIcon: Icon(Icons.phone_rounded))),
                const SizedBox(height: 14),
                if (registerMode && !otpSent) ...[
                  TextField(controller: password, obscureText: obscurePassword, decoration: const InputDecoration(labelText: 'رمز عبور جدید', prefixIcon: Icon(Icons.lock_outline_rounded))),
                  const SizedBox(height: 14),
                  SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: busy ? null : _registerManager, icon: const Icon(Icons.person_add_alt_1_rounded), label: Text(busy ? 'در حال ساخت...' : 'ساخت حساب مدیر'))),
                ] else if (usePassword) ...[
                  TextField(controller: password, obscureText: obscurePassword, decoration: InputDecoration(labelText: 'رمز عبور', prefixIcon: const Icon(Icons.lock_outline_rounded), suffixIcon: IconButton(onPressed: () => setState(() => obscurePassword = !obscurePassword), icon: Icon(obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined)))),
                  const SizedBox(height: 14),
                  SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: busy ? null : _loginWithPassword, icon: const Icon(Icons.login_rounded), label: Text(busy ? (registerMode ? 'در حال ساخت...' : 'در حال ورود...') : (registerMode ? 'ساخت حساب مدیر' : 'ورود')))),
                ] else if (!otpSent) ...[
                  SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: busy ? null : _sendCode, icon: const Icon(Icons.sms_outlined), label: const Text('دریافت کد ورود'))),
                ] else ...[
                  TextField(controller: otp, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(labelText: 'کد پیامک‌شده', prefixIcon: Icon(Icons.verified_user_outlined))),
                  const SizedBox(height: 4),
                  SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: busy ? null : _verify, icon: const Icon(Icons.login_rounded), label: const Text('ورود به صندوق'))),
                  TextButton(onPressed: busy ? null : () => setState(() => otpSent = false), child: const Text('تغییر شماره موبایل')),
                ],
              ]),
            ),
            const SizedBox(height: 12),
            TextButton(onPressed: busy ? null : () => setState(() { registerMode = !registerMode; otpSent = false; usePassword = true; }), child: Text(registerMode ? 'حساب دارم؛ ورود' : 'ثبت‌نام مدیر جدید')),
            const SizedBox(height: 18),
            const SoftCard(color: AppColors.primarySoft, child: Text('ورود اصلی با رمز عبور است. کد پیامکی به‌عنوان مسیر جایگزین استفاده می‌شود.', style: TextStyle(fontSize: 11, height: 1.7, color: AppColors.ink))),
          ],
        ),
      ),
    ),
  );
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({required this.title, required this.active, required this.onTap});
  final String title;
  final bool active;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(color: active ? AppColors.primary : Colors.transparent, borderRadius: BorderRadius.circular(12)),
      alignment: Alignment.center,
      child: Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: active ? Colors.white : AppColors.muted)),
    ),
  );
}
