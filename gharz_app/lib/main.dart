import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/state/app_state.dart';
import 'core/backend/supabase_bootstrap.dart';
import 'core/data/local_repository.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/screens/auth_screen.dart';
import 'features/auth/presentation/screens/change_password_screen.dart';
import 'features/dashboard/presentation/screens/dashboard_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeSupabase();
  final prefs = await SharedPreferences.getInstance();
  await appState.hydrate(LocalAppRepository(prefs));
  if (appState.cloudEnabled && appState.cloudUserSignedIn) {
    await appState.restoreCloudSessionIfAvailable();
  }
  runApp(const GharzApp());
}

class GharzApp extends StatelessWidget {
  const GharzApp({super.key});

  @override
  Widget build(BuildContext context) => ScreenUtilInit(
        designSize: const Size(390, 844),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, child) => MaterialApp(
          title: 'همراه صندوق',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          locale: const Locale('fa', 'IR'),
          supportedLocales: const [Locale('fa', 'IR')],
          localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
          home: child,
        ),
        child: const _AuthGate(),
      );
}

class _AuthGate extends StatelessWidget {
  const _AuthGate();
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: appState,
        builder: (_, __) {
          if (!appState.authenticated) return const AuthScreen();
          if (appState.mustChangePassword) return const ChangePasswordScreen();
          return const DashboardScreen();
        },
      );
}
