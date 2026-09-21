import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'supabase_config.dart';

/// Initializes Supabase when credentials are present.
///
/// The app intentionally keeps its local repository fallback for now. This
/// allows Stage 16 to build before the cloud project is configured in
/// Codemagic. Stage 17 will switch authentication and data flows to the
/// authenticated Supabase session.
Future<bool> initializeSupabase() async {
  if (!SupabaseConfig.isConfigured) return false;

  try {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      anonKey: SupabaseConfig.anonKey,
    );
    return true;
  } catch (error) {
    debugPrint('Supabase initialization failed: $error');
    return false;
  }
}
