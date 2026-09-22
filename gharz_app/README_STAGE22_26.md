# Gharz — Stages 22 to 26

This release prepares the app for real multi-device cloud operation while retaining a safe local fallback when Supabase is not configured.

## Included

### Stage 22 — Cloud data layer
- Supabase client access layer.
- Cloud member, loan-request and notification reads.
- Cloud loan-request creation.

### Stage 23 — Real authentication foundation
- Supabase Phone OTP when cloud mode is configured.
- Role is resolved from `fund_members` after the phone is verified.
- Local demo OTP remains available when cloud mode is not configured.
- Local demo authentication is no longer restored after an app restart.

### Stage 24 — Shared loan requests
- Member loan requests can be inserted into Supabase.
- Managers can read requests belonging to their managed funds.
- Members can read only their own requests.

### Stage 25 — Realtime notifications
- Notifications are read from Supabase.
- Realtime listeners refresh loan requests and notifications when cloud changes arrive.

### Stage 26 — Security/runtime hardening
- Tighter RLS policies for loan requests and notifications.
- Indexes for member request history and notification history.
- Safe realtime publication setup.

## Important activation step

The Flutter project is cloud-ready, but real cross-device operation requires a Supabase project and its configuration. Add these Codemagic environment variables:

- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`

Then run the SQL migrations in `supabase/migrations/` in order.

For real SMS OTP, enable Phone Authentication and configure an SMS provider in Supabase.

Never put a Supabase service-role key in the Flutter app.
