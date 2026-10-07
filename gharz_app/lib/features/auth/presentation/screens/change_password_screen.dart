import 'package:flutter/material.dart';
import '../../../../core/state/app_state.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/soft_card.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});
  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final password = TextEditingController();
  final repeat = TextEditingController();
  bool busy = false;
  bool obscure = true;

  @override
  void dispose() {
    password.dispose();
    repeat.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (password.text.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('رمز جدید باید حداقل ۸ کاراکتر باشد.')));
      return;
    }
    if (password.text != repeat.text) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تکرار رمز عبور یکسان نیست.')));
      return;
    }
    setState(() => busy = true);
    final ok = await appState.changePassword(password.text);
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تغییر رمز انجام نشد. دوباره تلاش کنید.')));
      return;
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 70, 24, 30),
          children: [
            Container(width: 68, height: 68, decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(23)), child: const Icon(Icons.lock_reset_rounded, color: AppColors.primary, size: 36)),
            const SizedBox(height: 20),
            const Text('رمز عبور جدید', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: AppColors.ink)),
            const SizedBox(height: 8),
            const Text('مدیر برای شما یک رمز موقت ساخته است. برای امنیت حساب، قبل از ورود به صندوق آن را تغییر دهید.', style: TextStyle(height: 1.8, color: AppColors.muted)),
            const SizedBox(height: 26),
            SoftCard(child: Column(children: [
              TextField(controller: password, obscureText: obscure, decoration: InputDecoration(labelText: 'رمز جدید', prefixIcon: const Icon(Icons.lock_outline_rounded), suffixIcon: IconButton(onPressed: () => setState(() => obscure = !obscure), icon: Icon(obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined)))),
              const SizedBox(height: 14),
              TextField(controller: repeat, obscureText: obscure, decoration: const InputDecoration(labelText: 'تکرار رمز جدید', prefixIcon: Icon(Icons.verified_user_outlined))),
              const SizedBox(height: 18),
              SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: busy ? null : _save, icon: const Icon(Icons.check_rounded), label: Text(busy ? 'در حال ذخیره...' : 'ذخیره و ورود به صندوق'))),
            ])),
          ],
        ),
      ),
    ),
  );
}
