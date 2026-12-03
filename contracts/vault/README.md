# vault realm

Gno realm deployed to onyx-1 at `gno.land/r/gnowt/vault/v1`. It holds funds
with a daily spend limit, and withdrawals above the limit need approval from
a guardian.

## How it works

One realm holds a vault for each owner address. The owner withdraws up to
a daily limit, counted over a rolling 24 hours, on their own signature.
Anything larger, and any change to the limit or the guardian, waits for the
vault's guardian. A thief holding the owner's key can take at most one
day's limit.

| Function | Called by | Effect |
|---|---|---|
| `OpenVault(guardian, dailyLimitInUgnot)` | owner | opens the caller's vault |
| `Deposit()` with `-send` ugnot | owner | adds the sent ugnot |
| `Withdraw(recipient, amountInUgnot)` | owner | pays now, within the limit |
| `RequestWithdrawal(recipient, amountInUgnot)` | owner | queues a payment, returns its id |
| `CancelWithdrawal(withdrawalID)` | owner | drops a queued payment |
| `ApproveWithdrawal(owner, withdrawalID)` | guardian | pays a queued payment |
| `ProposeRuleChange(guardian, dailyLimitInUgnot)` | owner | proposes new rules |
| `ApproveRuleChange(owner, guardian, dailyLimitInUgnot)` | guardian | applies them |

`ApproveRuleChange` repeats the proposed values, so the proposal cannot be
swapped while the guardian's approval is on its way. Approved withdrawals
do not count against the daily limit. Failed calls abort with one of the
`Err...` messages in `errors.gno`.

Read without a transaction:

```bash
gnokey query vm/qeval -data 'gno.land/r/gnowt/vault/v1.BalanceInUgnot("g1...")'
gnokey query vm/qeval -data 'gno.land/r/gnowt/vault/v1.RemainingDailyLimitInUgnot("g1...")'
```

gnoweb shows a vault at `/r/gnowt/vault/v1:<owner address>`.

## Versioning

Deployed Gno code cannot be changed in place, so a breaking change ships as a
new package path (`gno.land/r/gnowt/vault/v2`) and the old one stays live.
The current version is in `VERSION`; tags look like `vault-realm-v0.1.0`.

## Testing

```bash
gno test .
```

The integration test deploys the realm to a fresh local `gnodev` chain and
calls it with `gnokey` as the wallet does: open, deposit, withdraw within and
above the limit, then a guardian-approved withdrawal. It needs `gnodev`,
`gnokey` and `curl`, uses throwaway keys, and listens on port 26757 unless
`VAULT_TEST_RPC_PORT` is set.

```bash
integration/deploy_and_call.sh
```

It starts gnodev without this package and deploys it with
`gnokey maketx addpkg`: gnodev type-checks packages given on its command
line before it loads `gno.land/p/nt/avl/v0`, and refuses the realm.

## Deploying

The `gnowt` namespace must be registered to the deploying address on onyx-1
first. Deploy with `gnokey maketx addpkg` and record the transaction hash in
this module's changelog entry.
