# Stage 20 - Payment confirmation, receipt and ledger

This stage upgrades installment payment from an immediate action to a confirmed financial operation.

- User sees installment amount and late fee before confirmation.
- Payment is only committed after explicit confirmation.
- A persistent transaction id is generated and stored in the account ledger.
- Balance, fund cash and loan installment counters are updated atomically within the local app state flow.
- A payment receipt is shown after a successful payment, including transaction id, installment number, amount, late fee, date and new balance.
- Manager payment notification remains enabled.
- All money values remain integer تومان values.

This build remains offline-first until the Supabase payment transaction is wired to the backend in the later integration stage.
