# Stage 21 - Release candidate and two-role test readiness

This stage freezes the Stage 20 feature set for the first integrated Codemagic build.

## Included
- Manager/member role detection from the demo account data.
- Local notification center with audience separation and unread count.
- Loan request, manager decision, installment payment confirmation, receipt and ledger flow from previous stages.
- Persistent local state through the repository layer.
- Supabase bootstrap/config foundation retained for the next backend integration stage.

## Two-role test plan after Codemagic build
1. Install the build in the main app and in a cloned/parallel app if available.
2. Main app: manager `09120000000`, OTP `1234`.
3. Clone: member `09121234567`, OTP `1234`.
4. From the member account, submit a loan request.
5. Switch to manager and verify the request/notification behavior.
6. Approve/reject the request and verify the member sees the decision.
7. Test installment payment confirmation and receipt.
8. Verify transaction history and notification counts.

## Important limitation
The current notification service is local/offline-first. Cross-device synchronization is not claimed until the Supabase project is configured and the backend notification/payment operations are wired to it.
