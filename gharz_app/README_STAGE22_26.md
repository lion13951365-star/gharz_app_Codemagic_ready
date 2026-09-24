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

## First Supabase setup

1. Run the migrations in this order:
   - `202609210001_stage16_foundation.sql`
   - `202609210002_stage17_notifications.sql`
   - `202609210003_stage18_member_notifications.sql`
   - `202609220001_stage22_26_cloud_runtime.sql`
2. In Supabase Auth, enable Phone provider and configure the SMS provider before testing real OTP.
3. Create/prepare the first fund and its manager/member membership rows. The app will securely link an authenticated phone to a matching `fund_members.phone` using `claim_memberships_for_current_user()`.
4. In Codemagic add `SUPABASE_URL` and `SUPABASE_ANON_KEY` as build environment variables and pass them to Flutter with `--dart-define` in the workflow.
5. Never add a service-role key to Flutter, GitHub, or Codemagic build variables used by the app.
