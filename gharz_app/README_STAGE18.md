# Gharz - Stage 18

## Member notifications

Stage 18 completes the member-facing notification loop.

### App
- Member can open notifications from Profile > اعلان‌ها.
- Member sees only notifications addressed to the current role.
- Member can mark all visible notifications as read.
- Manager decision notifications are already generated locally for approve/reject actions.

### Supabase
Migration `supabase/migrations/202609210003_stage18_member_notifications.sql` adds database-side fan-out when a loan request changes to approved/rejected. The notification is delivered to the member account attached to the fund member record.

Run Stage 16, then Stage 17, then Stage 18 migrations in Supabase SQL Editor.
