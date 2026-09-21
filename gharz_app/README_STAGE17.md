# Gharz - Stage 17

## Manager notifications

Stage 17 adds audience-aware notifications and a dedicated notification entry point on the manager dashboard.

### Local behavior
- Member-originated actions are tagged for the manager audience.
- Manager-originated loan decisions are tagged for the member audience.
- Manager sees unread count and a dedicated "اعلان‌های مدیر" sheet.
- "همه خوانده شد" only marks notifications visible to the current role.
- Existing local persistence remains compatible with older notifications.

### Supabase foundation
`supabase/migrations/202609210002_stage17_notifications.sql` adds database-side fan-out triggers for:
- new loan requests
- member deposits/repayments represented in `transactions`
- invited members

The trigger creates one notification for each active management user in the relevant fund. The migration also enables Realtime delivery for `notifications` when supported by the Supabase project.

> Cross-device cloud delivery becomes active when the app's Supabase authentication/data flow is connected to a real Supabase project. No service-role key belongs in the Flutter app.
