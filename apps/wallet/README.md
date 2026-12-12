# wallet

The gnowt Flutter app for iOS and Android: a gno.land wallet whose key is
protected by the phone's secure hardware.

It joins the two packages: `gnowt_store` unwraps the seed after a biometric
approval, and `gno_dart` builds, signs and broadcasts the transaction. Before
the biometric prompt of every send, the app shows a readable preview of the
transaction (realm, function, arguments, amount, fee, storage deposit). No
blind signing of sends. Opening the vault at import is the one signature
without a preview of its own: the import screen describes it before the
user taps Import.

Identifiers: `app.gnowt.xyz` (iOS bundle ID and Android application ID).

## Usage

The app talks to onyx-1 at `https://rpc.apollo-validator.eu/gnoland-onyx/`,
a public node run by Apollo Validator. It reads past transfers from the
gno.land team's transaction indexer,
`https://indexer.onyx.testnets.gno.land/graphql/query`, which therefore sees
the wallet's address.

Every wallet the app keeps has a vault in the
[vault realm](../../contracts/vault/README.md) on onyx-1,
`gno.land/r/g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg/vault/v1`, and every
send passes through it, so the realm holds sends to 10 GNOT in any 24
hours. The vault's guardian is `g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg`.
The app has no vault screen.

1. Import a wallet by typing its 12 to 24-word recovery phrase. The app
   rejects a misspelled word or a failed BIP-39 checksum, derives the gnokey
   address `m/44'/118'/0'/0/0` and stores the seed with `gnowt_store`
   (first biometric prompt). It then opens the wallet's vault with
   `OpenVault(guardian, 10000000)`, signed after a second biometric prompt.
   A card reads "Wait, we are setting up your wallet" with a progress
   indicator and the current step: protecting the wallet, checking the
   vault, checking the GNOT covers the fee and storage deposit, opening the
   vault, waiting for onyx-1 to confirm it. Before signing, the app checks
   that the node serves onyx-1 and that the wallet holds the network fee
   plus the storage deposit the chain locks for the new vault (about 0.345
   GNOT on onyx-1). A wallet whose vault is already open is kept without
   signing anything. The import screen says what opening the vault costs
   before the user taps Import; the vault's own signature has no separate
   preview.
2. If the vault cannot be opened, the wallet is not kept yet and the import
   screen shows a card with the reason, the address with a copy button, a
   Retry button and "Use a different recovery phrase". Reasons are plain
   language: no GNOT yet (fund from the faucet), too little for the fee
   and storage deposit (with the amount needed, the balance and the
   shortfall), biometric approval cancelled, onyx-1 unreachable, a vault
   not confirmed within 30 seconds, or the guardian's own wallet. Retry
   first looks for the vault, so a vault confirmed late is found, not
   opened twice. Closing the app before the vault opens drops the
   half-imported wallet; importing the phrase again picks up where it
   stopped.
3. The home screen shows the GNOT balance and, in the green pill, how much
   more the vault lets the wallet send in any 24 hours. Send opens an empty
   send, the button beside it scans an address from a QR code, and
   Request shows the wallet's address to copy. The bell opens the
   notifications: what needs attention, such as a missing vault, then GNOT
   sent and received. The sheet below lists the addresses paid lately, the
   last 30 days of sends as a curve, and recent activity; pull it up for
   more, or pull down to refresh the balance and activity.
4. Send GNOT: enter a `g1` address and an amount, then tap Review. The send
   is one transaction of two vault calls: `Deposit` of the amount from the
   wallet, then `Withdraw` of it to the recipient. A `Withdraw` over the
   limit fails the whole transaction, so the chain enforces the limit even
   if the app's checks are bypassed. Before the preview, and before any
   signature, the app checks, in order: the node serves onyx-1; the
   wallet has an account; the wallet has a vault; the amount is within
   what the daily limit has left (the error names that amount and explains
   that the limit frees up as each send passes 24 hours); the wallet holds
   the amount, the storage deposit and the fee (the error names the
   amount needed, the balance and the shortfall). Offline, the app cannot
   check the vault, so it refuses to send. The preview lists the network,
   sender, realm calls, recipient, amount, network fee, storage deposit and
   the daily limit left after the send. Approve with Face ID or a
   fingerprint. The app shows the transaction hash, block and gas used
   once a block includes the transaction, or the hash alone if none does
   within 30 seconds. If the vault refuses after the preview, for example
   after a send from another phone, the app shows a plain-language reason,
   never the realm's error text.

Storage deposits: gno.land locks ugnot from the caller for the realm state
a call adds. The app measures each call's deposit on the node before
signing (see `estimateFundedTransaction` in `gno_dart`), shows it, counts
it in the funds check, and signs each call with `max_deposit` set to it, so
the chain cannot lock more than the preview shows. On onyx-1, opening a
vault locked 344,500 to 345,000 ugnot, and each send locked about 100,000
to 137,000 ugnot, since the vault records every spend for 24 hours.

Known limits:

- The vault realm exposes only what the daily limit has left, not when
  each earlier send leaves the 24-hour window, so the app explains the
  rolling window instead of naming a reset time.
- Withdrawals above the limit need the guardian; the app does not request
  them.
- Activity covers the last 100 transactions that moved GNOT to or from the
  wallet, whichever app sent them. Transactions that move none, such as
  opening the vault, are not listed.
- The app has no way to remove a wallet: uninstall it instead.
- A wallet imported before vaults were added has no vault and cannot send:
  reinstall the app and import it again.
- The recovery phrase is a Dart `String` while it is in the import field,
  since a text field can hold nothing else. Only the seed derived from it is
  kept, in bytes that are zeroed after use.
- On iOS, storing and unlocking a seed needs a physical iPhone: the
  simulator cannot create a Secure Enclave key bound to biometrics. An
  Android emulator with an enrolled fingerprint can run the flow, though its
  keystore is not backed by real hardware.

## Network settings

The node, indexer, chain id and vault addresses come from `.env`, which
[`envied`](https://pub.dev/packages/envied) turns into the `Env` class when
code is generated. `.env` is ignored by Git. The generated
`lib/core/config/env.g.dart` is committed, so a fresh clone builds and tests
without it.

To change a setting, edit `.env.example`, then:

```bash
cp .env.example .env
dart run build_runner clean
dart run build_runner build
```

Without the clean, `build_runner` does not notice that `.env` changed and
keeps the old values.

Commit `.env.example` and `env.g.dart` together; a test fails if they differ.
Both are public, as is everything in the app, so neither may hold a secret.

## Folder structure

```
lib/
  main.dart                wiring and startup
  app/                     the app widget
  core/                    settings, dependencies, text styles, colors
  services/                signing with the stored seed, public key storage
  shared/utilities/        code that several features use
  features/<name>/         home, notifications, send, transfers, wallet_setup
    data_source/           reads from the network
    models/                the feature's data
    providers/             the Riverpod state behind its screens
    view/                  screens
    widgets/               parts of its screens
test/features/<name>/      tests, by feature
```

A feature has only the folders it needs.

## Testing

```bash
flutter test                    # providers and screens
flutter test integration_test   # end-to-end flow on a device
```

### Vault paths run on onyx-1

Run on Dec 9, 2026 with the app's send and setup code against onyx-1, an in-memory
seed store standing in for biometrics, the public gnodev test1 key and
throwaway keys (TEST ONLY).

| Path | What happened |
|---|---|
| Import an unfunded wallet | Not kept; card: no GNOT yet, fund from the faucet, retry. Nothing signed. |
| Import a wallet holding 10 ugnot | Not kept; card: opening the vault needs at least 0.3444 GNOT with the network fee and storage deposit, at least 0.34439 GNOT short. Nothing signed. |
| Import test1, whose vault is open | Kept after the seed prompt alone; no transaction. |
| Send 10 GNOT, 9.28998 GNOT left today | Refused before signing: the limit lets you send 9.28998 GNOT more right now, and frees up as each send passes 24 hours. |
| Send 1 GNOT from 0.117844 GNOT | Refused before signing: at least 0.882156 GNOT short. |
| Send 0.1 GNOT from 0.117844 GNOT | Refused before signing: needs at least 0.203 GNOT with the storage deposit, at least 0.085156 GNOT short. |
| test1's sequence across the three refusals | 95 before and after: nothing was signed or broadcast. |
| Send 0.01 GNOT within the limit | Preview: fee 6,851 ugnot, storage deposit 136,600 ugnot, 9.99 GNOT left today. Confirmed in block 1726504; the balance fell by exactly the amount, fee and deposit. |
| Send or import with no node reachable | Send refused: could not reach onyx-1 to check your vault. Import card: could not reach onyx-1, retry. |
| Open a vault for a wallet holding 5 GNOT | Kept after two prompts (seed, then "Open your vault, limited to 10 GNOT a day"), with every progress step shown. Vault open with 10 GNOT left today; the wallet paid 349,483 ugnot in fee and storage deposit. Importing the phrase again kept it without signing. |

A vault not confirmed within 30 seconds cannot be forced on a live chain;
the provider tests cover it, including a retry that finds the vault.
