# Gharz — Stage 27

This stage makes the core runtime suitable for real multi-device operation.

Included:
- phone + password authentication through Supabase Auth
- optional SMS OTP login
- first-account manager onboarding
- manager-created member accounts with temporary passwords
- mandatory password change on first member login
- cloud loan requests, approvals, loans, installments and ledger transactions
- realtime refresh for requests, loans, installments, transactions and notifications
- secure Edge Function for member Auth account creation
- tighter RLS for member financial privacy
- signed Codemagic APK configuration

One-time setup:
1. Apply the new Stage 27 migration after the previous migrations.
2. Let the GitHub Edge Function workflow deploy provision-member.
3. Create the first manager Auth user in Supabase Auth, or use SMS OTP onboarding if Phone Auth and an SMS provider are configured.
4. The first authenticated account without a manager membership can create the fund automatically.
5. Keep the Supabase service-role key only on the Supabase server; never put it in Flutter.
