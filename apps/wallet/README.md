# wallet

The nowt Flutter app for iOS and Android: a gno.land wallet whose key is
protected by the phone's secure hardware.

It joins the two packages: `nowt_store` unwraps the seed after a biometric
approval, and `kosmos_dart` builds, signs and broadcasts the transaction. Before
the biometric prompt of every signature, for a send or for opening the vault,
the app shows a readable preview of the transaction (realm, function,
arguments, amount, fee, storage deposit). No blind signing.

Identifiers: `app.nowt.xyz` (iOS bundle ID and Android application ID).

## Usage

The app talks to onyx-1 at `https://rpc.apollo-validator.eu/gnoland-onyx/`,
a public node run by Apollo Validator. It reads past transfers from the
gno.land team's transaction indexer,
`https://indexer.onyx.testnets.gno.land/graphql/query`, which therefore sees
the wallet's address. The price of GNOT comes from
`https://api.onbloc.xyz/v1/prices/gno-land`, which Onbloc serves to its
explorer, Gnoscan; that request names no address.

The app holds GNOT in two accounts. The user switches between them by swiping
the card at the top of the home screen, or by tapping the arrow on its edge:

- The **wallet** is the address itself. It sends GNOT directly, to anyone,
  with no limit.
- The **vault** is optional, and the user opens it when they want one. It is
  kept in the [vault realm](../../contracts/vault/README.md) on onyx-1,
  `gno.land/r/g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg/vault/v1`, which holds
  what leaves it to a daily limit the user chose. Payments above the limit
  wait for the vault's guardian, someone the user trusts and chose when
  opening it. See [Guardian](#guardian).

1. Set up a wallet. A short launch animation opens three pages about the app,
   with one button: **Create wallet** makes a random seed, stores it with
   `nowt_store` and opens the home screen. It needs no network, no GNOT and
   shows no recovery phrase. **I already have a wallet** brings one back
   instead, in one of two ways. A 12 to 24-word recovery phrase: the app
   rejects a misspelled word or a failed BIP-39 checksum and derives the
   gnokey address `m/44'/118'/0'/0/0`. Or a [backup file](#backup) and its
   password.
   An iPhone keeps the stored seed when the app is deleted. Installed again,
   the app offers to unlock that wallet with biometrics and replaces it only
   after the user confirms deleting it.
2. Back up the wallet. The home screen asks for it until a backup is saved,
   and the notifications and More screens always offer it. See
   [Backup](#backup).
3. Open a vault, if wanted: swipe to its card and tap Open a vault.
   Choose a limit for any 24 hours: 10, 50 or 100 GNOT, or a custom amount
   above 0. Then enter or scan the address of a [guardian](#guardian).
   Before the preview the app checks that the node serves onyx-1, that the
   wallet has no vault yet and that it holds the network fee plus the storage
   deposit (about 0.345 GNOT on onyx-1). The preview lists the network,
   owner, guardian, limit, fee and deposit, then the user approves with
   biometrics. If onyx-1 does not confirm the vault within
   30 seconds, the next review looks for it before opening another.
4. The home screen shows one account at a time: its balance, its buttons, and
   in the sheet below the addresses it paid lately, the price
   of GNOT, and its recent activity. While the app is open it checks the
   wallet's balance every 5 seconds and reloads everything when it changed,
   so GNOT that arrives shows up by itself. Pull the sheet up for more, or
   down to reload at once.
   - The price is what GNOT trades for in US dollars, with its change in 24
     hours, read every 30 seconds while the app is open. The phone keeps
     the latest price. Once that is over 2 minutes old, its age replaces the
     change, as in "Updated 3h ago". With no price stored, the card says "Not
     available".
   - On the wallet, Send pays an address, the button beside it scans one from
     a QR code, and Request shows the wallet's address as a QR code and as
     text to copy. The code holds the bare `g1` address.
   - On the vault, the green pill shows how much more it lets out in any 24
     hours. Send and the scanner pay from the vault, and Add moves GNOT into
     it from the wallet.

   The bell opens the notifications: what needs attention, then GNOT sent and
   received by either account. The button beside it opens More, which holds
   the backup and **Delete wallet from this phone**. Deleting takes a screen
   of its own, which offers a backup first if there is none, says what is
   needed to get the wallet back and waits for the user to tick that they
   agree. It wipes the seed, the public key and the backup record from the
   phone, and touches neither the GNOT on onyx-1 nor a saved backup file.
5. Send GNOT from either account: enter a `g1` address, typed or scanned, and
   an amount, then tap Review. The vault's form also fills in the wallet's
   own address, to move GNOT back. Add asks only for an amount. Each is one
   transaction with one message:

   | From | To | Message |
   |---|---|---|
   | wallet | an address | `MsgSend` |
   | vault | an address | `MsgCall` of the realm's `Withdraw` |
   | wallet | vault | `MsgCall` of the realm's `Deposit` |

   The wallet always pays the network fee and any storage deposit. Before the
   preview, and before any signature, the app checks, in order: the node
   serves onyx-1; the wallet has an account; for the vault, that it is open
   and that the amount is within its daily limit and its balance; and that
   the wallet holds all it has to pay. Each error names the amounts in a
   toast that goes away by itself. The app
   refuses to send to the vault realm's own address, where GNOT would belong
   to no vault and be lost. The preview lists the recipient, sender, amount,
   network fee, storage deposit, the most the wallet pays in total, the
   network and, when the vault pays, the daily limit left after the send. Approve with Face ID or a fingerprint. The app shows the
   transaction hash, block and gas used once a block includes the
   transaction, or the hash alone if none does within 30 seconds. If the
   vault refuses after the preview, for example after a send from another
   phone, the app shows a plain-language reason, never the realm's error
   text.

Storage deposits: gno.land locks ugnot from the caller for the realm state
a call adds. The app measures each call's deposit on the node before
signing (see `estimateFundedTransaction` in `kosmos_dart`), shows it, counts
it in the funds check, and signs each call with `max_deposit` set to it, so
the chain cannot lock more than the preview shows. On onyx-1, opening a
vault locked 344,500 to 345,000 ugnot. A send that deposited and withdrew
locked about 100,000 to 137,000 ugnot, since the vault records every spend
for 24 hours; a deposit alone was measured at 100 ugnot. A direct send locks
none.

### Guardian

A vault's guardian approves what its daily limit does not allow. They need
nowt on their own phone and a little GNOT for the network fee, but never hold
the owner's GNOT or key.

1. When opening the vault, the owner enters or scans their guardian's `g1`
   address. The app refuses the owner's own address and the vault realm's.
2. When a payment is above what the limit has left, the send screen offers
   **Ask your guardian**. The request is one `MsgCall` of the realm's
   `RequestWithdrawal`, previewed and approved like a send. No GNOT moves yet.
3. The request shows on the guardian's home and notifications screens as
   **Approve 50 GNOT?**. Its preview lists the recipient, the vault's owner,
   the amount and the costs, all read from the realm again, and tells the
   guardian to call the owner first. Approving is one `MsgCall` of
   `ApproveWithdrawal`, after which the vault pays at once.
4. Until then the owner sees **Waiting for your guardian**, and can open it to
   cancel the request (`CancelWithdrawal`).

| Who holds the key | What they can take from the vault |
|---|---|
| A thief with the owner's key | up to the daily limit in any 24 hours |
| A thief with the guardian's key | nothing |
| Both | everything |

An approved payment does not count against the daily limit. A request locks a
storage deposit, about 0.16 to 0.19 GNOT on a local chain, and gno.land pays
it out to whoever ends the request, so an approval can earn the guardian more
than its fee.

The realm keeps vaults by owner only, so the app asks the transaction indexer
which vaults were opened with the user as guardian, when it opens and once a
minute, then reads their requests from the node every 15 seconds.

### Backup

A backup is the wallet's seed, encrypted with a password of at least 12
characters, in one small file. The app hands it to the phone's own file
picker, where the user chooses a place such as iCloud Drive or Google Drive.
The app has no account with either, asks for no sign-in and never sees the
user's other files. The same file restores the wallet on iOS and Android.

The file is JSON:

| Field | Value |
|---|---|
| `format`, `version` | `gnowt-wallet-backup`, `1` |
| `saltBase64` | 16 random bytes |
| `nonceBase64` | 12 random bytes |
| `ciphertextBase64` | the 64-byte BIP-39 seed and its 16-byte tag, encrypted with AES-256-GCM, with `gnowt-wallet-backup-v1` as additional data |

The AES key is Argon2id (version 1.3) of the password in UTF-8, with 64 MiB of
memory, 3 iterations and 1 lane. Version 1 fixes these settings, so a file
cannot ask for weaker ones. The file does not hold the wallet's address.

The app makes the key before it asks for biometrics, so the seed is unlocked
only while it is encrypted.

On Android the app turns off the system's own backup and phone-to-phone copy.
They would copy the stored seed without the hardware key that opens it.

Known limits:

- A backup is protected by its password alone, not by the phone's hardware or
  biometrics. Whoever has the file and guesses the password has the wallet.
  Deleting or replacing the file does not change that for copies already made.
- A forgotten backup password cannot be reset.
- A backup holds the seed, not a recovery phrase, so only nowt can open it.
- The app knows that the user saved a file, not that the file is still there.
- The GNOT price is the one on the open market, so it says nothing about the
  onyx-1 GNOT in the wallet, which has no value. Onbloc does not document the
  service, so it may change or stop without notice.
- The vault realm exposes only what the daily limit has left, not when
  each earlier send leaves the 24-hour window, so the app cannot name a
  reset time.
- Only the owner can add GNOT to a vault: v1 of the realm has no way for
  someone else to pay into one, so the vault card has no QR code.
- The app cannot change a vault's limit or guardian after it is opened, nor
  replace a guardian who lost their key. The daily limit still lets the owner move everything out over time.
- A guardian cannot decline a request. One they do not approve waits until the
  owner cancels it.
- Nothing notifies a guardian while the app is closed, so the owner has to
  tell them.
- Activity covers the last 100 transactions that moved GNOT to or from the
  wallet or that used its vault, whichever app sent them, including payments
  a guardian approved. Transactions that move none, such as opening the
  vault, are not listed.
- A created wallet's recovery phrase is never shown or kept, only the seed
  derived from it. Without a backup, losing the phone or changing its enrolled
  biometrics loses the wallet, and so does deleting the app on Android. The
  first screen says so.
- Deleting the wallet asks for no biometrics, so it still works once the
  seed can no longer be unlocked. Anyone holding the unlocked phone can do it.
- An imported recovery phrase and a backup password are Dart `String`s while
  they are in their fields, since a text field can hold nothing else. Only the
  seed is kept, in bytes that are zeroed after use.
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
  services/                signing with the stored seed, backup files, public key
                           storage
  shared/                  utilities and widgets that several features use
  features/<name>/         backup, gnot_price, guardian, home, more,
                           notifications, receive, send, transfers,
                           vault_opening, wallet_setup
    data_source/           reads from the network, or kept on the phone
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

Run on Dec 9, 2026 against onyx-1 with the app's code of that day, when
importing a wallet also opened its vault with a fixed 10 GNOT limit and every
send deposited into the vault and withdrew in one transaction, an in-memory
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
