# vault realm

Gno realm that holds funds with a daily spend limit; withdrawals above the
limit need approval from a guardian. It is deployed to onyx-1 under the
deployer's address, `gno.land/r/<deployer address>/vault/v1` (see
Deploying). Locally it is `gno.land/r/gnowt/vault/v1`, as `gnomod.toml`
names it.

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

Read without a transaction, with the realm's package path:

```bash
gnokey query vm/qeval -data '<package path>.BalanceInUgnot("g1...")'
gnokey query vm/qeval -data '<package path>.RemainingDailyLimitInUgnot("g1...")'
```

gnoweb shows a vault at `/r/<namespace>/vault/v1:<owner address>`.

## Versioning

Deployed Gno code cannot be changed in place, so a breaking change ships as a
new package path (`vault/v2`) and the old one stays live.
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

onyx-1 lets an address deploy only under its own address or under a name
registered to it, and names are granted through governance. So the vault
deploys to `gno.land/r/<deployer address>/vault/v1`; the chain replaces the
module path in `gnomod.toml` with that path.

1. Fund the deploying key at https://faucet.gno.land with about 5 GNOT. A
   deploy of v1 used about 24M gas (24,000 ugnot) and locked about 4 GNOT
   of storage deposit; the script caps the deposit at 6 GNOT.
2. Deploy, typing the key's password when gnokey asks:

   ```bash
   contracts/vault/deploy.sh <gnokey key name>
   ```

   The script leaves the tests out, refuses a version that already exists,
   and waits until onyx-1's package checks enable the realm. A refused
   package's reason is at https://gpas.onyx.testnets.gno.land.
3. Record the package path and transaction hash under Deployments.

`GNO_REMOTE`, `GNO_CHAIN_ID` and `GNOKEY_HOME` point the script at another
chain or keybase, such as a local gnodev to rehearse on.

## Sending from a wallet through the vault

A wallet can hold its funds itself and still be held to the daily limit:
each send is one transaction of `Deposit` (with `-send` of the amount)
followed by `Withdraw(recipient, amount)`. A `Withdraw` over the limit
fails the transaction, and the chain reverts the `Deposit` with it.

The gnowt wallet instead keeps the vault as a second account: `Deposit`
fills it from the wallet, and `Withdraw` pays from it.

## Costs on onyx-1

Besides gas, gno.land locks a storage deposit from the caller for the
state a call adds. Measured on onyx-1 in December 2026: `OpenVault` locked
344,500 to 345,000 ugnot, and a `Deposit` and `Withdraw` send locked about
100,000 to 137,000 ugnot, since the vault records each spend for 24 hours.
Gas for either was under 10,000 ugnot.

## Deployments

| Version | Chain | Package path | Transaction hash |
|---|---|---|---|
| v1 | onyx-1, height 1605829 | [`gno.land/r/g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg/vault/v1`](https://onyx.testnets.gno.land/r/g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg/vault/v1) | `/fX0OWtpQ2cJXCllp+24Qg3ynjiyx1/Net8PbtvcCXc=` |
