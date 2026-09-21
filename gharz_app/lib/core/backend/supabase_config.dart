/// Supabase configuration is supplied at build time through dart-define.
///
/// Codemagic variables:
///   SUPABASE_URL
///   SUPABASE_ANON_KEY
///
/// Never put a Supabase service-role key in the Flutter app.
class SupabaseConfig {
  const SupabaseConfig._();

  static const url = String.fromEnvironment('SUPABASE_URL');
  static const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;
}
