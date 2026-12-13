# kosmos_dart

Pure Dart SDK for [gno.land](https://gno.land): reads chain state over RPC,
derives keys and addresses, builds amino-encoded transactions, signs them and
broadcasts them, with no Go runtime.

It does not import Flutter, so it runs in apps, on servers and in CLIs.

## Examples

Each runs with `dart run` from this package, against the node in
`GNO_RPC_URL`.

| Example | What it does | Default node |
|---|---|---|
| [`kosmos_dart_example.dart`](example/kosmos_dart_example.dart) | Reads an address's GNOT balance, the chain and the gas price | onyx-1 |
| [`send_gnot.dart`](example/send_gnot.dart) | Signs and broadcasts a `MsgSend` | local gnodev |
| [`call_realm.dart`](example/call_realm.dart) | Signs and broadcasts a `MsgCall`, then renders the realm | local gnodev |
| [`pay_x402.dart`](example/pay_x402.dart) | Buys a URL that answers HTTP 402, up to a price you set | local gnodev |

```bash
dart run example/kosmos_dart_example.dart g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5
dart run example/send_gnot.dart <g1 address> 1.5 < test_phrase.txt
dart run example/call_realm.dart gno.land/r/demo/counter Increment < test_phrase.txt
dart run example/pay_x402.dart http://localhost:8401/weather 1 < test_phrase.txt
```

The signing examples read a recovery phrase from standard input as bytes
and sign with [`MnemonicSigner`](example/mnemonic_signer.dart), which keeps
it in memory. Use them only with test phrases that hold no real funds; an
app keeps its key in secure storage behind its own `TransactionSigner`.

## Usage

```dart
final rpcClient = GnoRpcClient(
  Uri.parse('https://rpc.onyx.testnets.gno.land:443'),
);

// Create: a new 24-word recovery phrase, as UTF-8 bytes to zero after use.
final newMnemonicUtf8Bytes = generateMnemonic();

// Import: reject a mistyped recovery phrase before deriving its wallet.
validateMnemonic(mnemonicUtf8Bytes); // throws InvalidMnemonicException

// Read: balances, the chain the node serves, the gas price and realms.
final balances = await rpcClient.fetchBalances(address);
final nodeStatus = await rpcClient.fetchNodeStatus(); // chainId: onyx-1
final gasPrice = await rpcClient.fetchGasPrice(); // 1 ugnot per 1000 gas
final markdown = await rpcClient.renderRealm('gno.land/r/sys/users');
final isTaken = await rpcClient.evaluateRealmExpression(
  'gno.land/r/sys/users',
  'IsNameTaken("alice")',
); // Gno text form, such as (true bool)

// Send: check the recipient, estimate the fee, sign, submit, then wait for
// a block.
if (!isValidAddress(recipientAddress)) return;
final amountInUgnot = parseGnotAmountToUgnot('1.5')!; // 1500000
final messages = [
  MsgSend(
    fromAddress: address,
    toAddress: recipientAddress,
    amountInUgnot: amountInUgnot,
  ),
];
// Simulated without signing; throws TransactionSimulationFailedException
// if the send would fail.
final fee = await rpcClient.estimateTransactionFee(
  messages,
  publicKey: publicKey,
);
final account = await rpcClient.fetchAccount(address);
final signedTransaction = await signTransaction(
  Transaction(messages: messages, fee: fee),
  signer: signer,
  chainId: nodeStatus.chainId,
  accountNumber: account.accountNumber,
  sequence: account.sequence,
);
final transactionHash = await rpcClient.submitTransaction(
  encodeSignedTransactionToAminoBinary(signedTransaction),
);
try {
  final confirmedTransaction = await rpcClient.waitForTransaction(
    transactionHash,
  );
} on TransactionRejectedException catch (exception) {
  // A realm's own panic message, such as "vault: balance is too low".
  print(exception.reason);
}
```

A request the node leaves unanswered for 20 seconds fails with
`RpcRequestException`, like any other failed request. Set `requestTimeout`
on `GnoRpcClient` to change that.

`fetchRealmFunctions` lists a realm's functions with their parameter names
and types, to label `MsgCall` arguments in a transaction preview.

`simulateTransaction` runs a transaction on the node without signing or
broadcasting it, with only the signer's public key, and returns the gas it
used. A transaction that would fail throws
`TransactionSimulationFailedException` with the same readable `reason`, so
an app can stop before asking the user to approve.
`estimateTransactionFee` builds on it: it wants the simulated gas plus 5%
and pays the current gas price for all of it, plus 10% in case the price
rises before the next block.

### GRC20 tokens

Tokens are read through the `gno.land/r/nt/grc20reg/v0` registry, which
names each one by a token path: the package path of the realm that
registered it, a dot and its symbol.

```dart
const tokenPath = 'gno.land/r/demo/defi/grc20factory.GBLD';
final token = await rpcClient.fetchGrc20Token(tokenPath); // decimals: 6
final balanceInBaseUnits = await rpcClient.fetchGrc20TokenBalance(
  tokenPath,
  address,
);
print(
  formatBaseUnitsAsTokenAmount(balanceInBaseUnits, decimals: token.decimals),
);

// Send: a MsgCall to the token realm's own Transfer, then estimate, sign
// and submit it like any other message.
final transfer = await rpcClient.buildGrc20TokenTransfer(
  tokenPath,
  fromAddress: address,
  toAddress: recipientAddress,
  amountInBaseUnits: parseTokenAmountToBaseUnits(
    '2.5',
    decimals: token.decimals,
  )!,
);
```

Users can only move a token through its realm's own `Transfer`, and realms
declare it in different ways. `buildGrc20TokenTransfer` reads the realm's
functions and supports `Transfer(to, amount)` and
`Transfer(symbol, to, amount)`. It throws
`UnsupportedGrc20TransferException` for any other declaration, for a realm
without `Transfer`, and for a `Transfer(to, amount)` shared by several
tokens, where it cannot tell which token would move.

### Storage deposits and funds

gno.land locks ugnot from the caller of a `MsgCall` for the realm state the
call adds: its storage deposit. `estimateFundedTransaction` measures it
before anything is signed: it simulates each call with `max_deposit` at 1
ugnot, raises the cap to what the node says the call needs, and repeats
until the simulation succeeds. It returns the messages capped at their
deposits, the fee and the total deposit, after checking that the signer
holds what the messages send plus the deposits and the fee.

```dart
final funded = await messages.estimateFundedTransaction(
  rpcClient,
  publicKey: publicKey,
);
print(funded.storageDepositInUgnot); // show it in the preview
final transaction = Transaction(messages: funded.messages, fee: funded.fee);
```

It throws `InsufficientFundsException` with the balance, the amount needed
and the shortfall when the signer holds too little.
`isNeededAmountComplete` is false when the balance ran out before the
node could measure the fee or every deposit, so the amount needed is a
lower bound. `MsgCall.maxDepositInUgnot` sets the cap by hand.

### Vault realm

Reads and calls a vault realm such as
`gno.land/r/g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg/vault/v1` (see
`contracts/vault`), where an owner sends up to a daily limit in any 24
hours.

```dart
final vault = await rpcClient.fetchVault(vaultPackagePath, address);
if (vault == null) {
  final openVault = [
    buildOpenVaultCall(
      packagePath: vaultPackagePath,
      ownerAddress: address,
      guardianAddress: guardianAddress,
      dailyLimitInUgnot: 10000000,
    ),
  ];
} else if (amountInUgnot <= vault.remainingDailyLimitInUgnot) {
  // Fill the vault from the wallet, and pay from what it holds.
  final deposit = buildVaultDepositCall(
    packagePath: vaultPackagePath,
    ownerAddress: address,
    amountInUgnot: amountInUgnot,
  );
  final withdraw = buildVaultWithdrawCall(
    packagePath: vaultPackagePath,
    ownerAddress: address,
    recipientAddress: recipientAddress,
    amountInUgnot: amountInUgnot,
  );
  // Or hold the wallet's own sends to the limit: Deposit from the wallet,
  // then Withdraw to the recipient, in one transaction. A Withdraw over the
  // limit fails the whole transaction.
  final send = buildVaultSendCalls(
    packagePath: vaultPackagePath,
    ownerAddress: address,
    recipientAddress: recipientAddress,
    amountInUgnot: amountInUgnot,
  );
}
```

Above the limit, the owner asks the vault's guardian, who approves from
their own account:

```dart
final request = buildVaultWithdrawalRequestCall(
  packagePath: vaultPackagePath,
  ownerAddress: address,
  recipientAddress: recipientAddress,
  amountInUgnot: amountInUgnot,
);

// On the guardian's side.
final guardianship = await rpcClient.fetchVaultGuardianship(
  vaultPackagePath,
  ownerAddress,
);
for (final withdrawal in guardianship!.pendingWithdrawals) {
  print('${withdrawal.amountInUgnot} to ${withdrawal.recipientAddress}');
  final approval = buildVaultWithdrawalApprovalCall(
    packagePath: vaultPackagePath,
    guardianAddress: guardianAddress,
    ownerAddress: ownerAddress,
    withdrawalId: withdrawal.id,
  );
}
```

`buildVaultWithdrawalCancellationCall` lets the owner take a request back.

`readVaultRefusal` turns a realm panic's `reason` into a `VaultRefusal`,
such as `dailyLimitExceeded`, so an app can show its own message.

### x402 payments

[x402](https://x402.org) sells HTTP resources: a server answers `402` with
its price, the client repeats the request with a signed payment, and the
server settles it on chain before answering. The SDK is the buyer's side of
version 2 of the protocol with gno.land's `exact` scheme, and works with
sellers built on [gnolang/x402](https://github.com/gnolang/x402).

```dart
final response = await http.get(url);
if (response.statusCode != 402) return;
final paymentRequest = X402PaymentRequest.fromHeader(
  response.headers[x402PaymentRequiredHeaderName]!,
);
// Simulated without signing; throws UnsupportedX402OffersException if the
// seller takes no ugnot on this node's chain.
final payment = await rpcClient.prepareX402Payment(
  paymentRequest,
  publicKey: signer.publicKey,
);
// Show the price, the recipient and payment.transaction.fee, then sign.
final paidResponse = await http.get(
  url,
  headers: {
    x402PaymentSignatureHeaderName: await payment.createSignatureHeader(
      signer,
    ),
  },
);
final settlementHeader = paidResponse.headers[x402PaymentResponseHeaderName];
if (settlementHeader != null) {
  final settlement = X402Settlement.fromHeader(settlementHeader);
  print(settlement.isSuccessful);
}
```

- The payer pays the network fee on top of the price. It is twice the
  current gas price, so a price rise before the seller settles does not lose
  the purchase.
- A signed payment does not expire. If the seller neither serves nor settles
  it, signing any other transaction from the account voids it.
- When `settlement.isPending` is true, or no answer arrives, the payment may
  still go through. Look up its `transactionHash` or the account's sequence
  before paying again.
- Only prices in ugnot are supported.

## Key storage

The SDK never stores or loads keys. Callers pass signing in through a
`TransactionSigner` so key storage stays with the app.

## Testing

```bash
dart test
```

Tests check results byte for byte against values produced by `gnokey`,
written directly into each test. RPC tests replay raw responses captured
from a local `gnodev` or from onyx-1, as each test notes.

The integration test runs the SDK against a real chain: it starts a fresh
local `gnodev` with the `gno.land/r/demo/counter` realm, reads it, then
signs and broadcasts a `MsgSend` and a `MsgCall`. It needs `gnodev` and
`curl`, and `dart test` alone skips it.

```bash
integration/test_against_gnodev.sh
```
