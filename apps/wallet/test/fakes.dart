import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:nowt_store/nowt_store.dart';
import 'package:wallet/core/network/indexer_query.dart';
import 'package:wallet/features/gnot_price/data_source/gnot_price_client.dart';
import 'package:wallet/features/gnot_price/data_source/gnot_price_storage.dart';
import 'package:wallet/features/gnot_price/models/gnot_price.dart';
import 'package:wallet/features/guardian/data_source/guarded_vault_client.dart';
import 'package:wallet/features/transfers/data_source/transfer_history_client.dart';
import 'package:wallet/features/transfers/models/transfer.dart';
import 'package:wallet/services/backup_file_picker.dart';
import 'package:wallet/services/backup_record_storage.dart';
import 'package:wallet/services/public_key_storage.dart';

class FakeNowtStore implements NowtStore {
  Uint8List? storedSeed;
  Exception? nextPromptFailure;
  Exception? nextWipeFailure;
  final promptReasons = <String>[];

  @override
  Future<bool> hasStoredSeed() async => storedSeed != null;

  @override
  Future<void> storeSeed(Uint8List seed, {required String promptReason}) async {
    _showPrompt(promptReason);
    storedSeed = Uint8List.fromList(seed);
  }

  @override
  Future<T> useSeed<T>(
    Future<T> Function(Uint8List seed) useUnlockedSeed, {
    required String promptReason,
  }) async {
    _showPrompt(promptReason);
    return useUnlockedSeed(Uint8List.fromList(storedSeed!));
  }

  @override
  Future<void> wipeSeed() async {
    final wipeFailure = nextWipeFailure;
    nextWipeFailure = null;
    if (wipeFailure != null) throw wipeFailure;
    storedSeed = null;
  }

  void _showPrompt(String promptReason) {
    promptReasons.add(promptReason);
    final promptFailure = nextPromptFailure;
    nextPromptFailure = null;
    if (promptFailure != null) throw promptFailure;
  }
}

class FakePublicKeyStorage implements PublicKeyStorage {
  Uint8List? savedPublicKey;

  @override
  Future<Uint8List?> loadPublicKey() async => savedPublicKey;

  @override
  Future<void> savePublicKey(Uint8List publicKey) async =>
      savedPublicKey = publicKey;

  @override
  Future<void> deletePublicKey() async => savedPublicKey = null;
}

class FakeBackupRecordStorage implements BackupRecordStorage {
  String? backedUpAddress;

  @override
  Future<String?> loadBackedUpAddress() async => backedUpAddress;

  @override
  Future<void> saveBackedUpAddress(String address) async =>
      backedUpAddress = address;

  @override
  Future<void> deleteBackedUpAddress() async => backedUpAddress = null;
}

/// A place in the phone's file picker that holds one backup.
class FakeBackupFilePicker implements BackupFilePicker {
  Uint8List? backupFile;
  bool isNextPickerCancelled = false;
  Exception? nextFailure;

  @override
  Future<bool> saveBackup(Uint8List backupFile, {required DateTime now}) async {
    if (_isCancelled()) return false;
    this.backupFile = backupFile;
    return true;
  }

  @override
  Future<Uint8List?> pickBackup() async => _isCancelled() ? null : backupFile;

  bool _isCancelled() {
    final failure = nextFailure;
    nextFailure = null;
    if (failure != null) throw failure;
    final isCancelled = isNextPickerCancelled;
    isNextPickerCancelled = false;
    return isCancelled;
  }
}

class FakeTransferHistoryClient implements TransferHistoryClient {
  /// Latest first, as the indexer answers.
  List<Transfer> transfers = [];
  List<Transfer> vaultTransfers = [];
  IndexerException? nextRequestFailure;

  @override
  Future<TransferHistory> fetchTransferHistory(String address) async {
    final requestFailure = nextRequestFailure;
    nextRequestFailure = null;
    if (requestFailure != null) throw requestFailure;
    return TransferHistory(
      walletTransfers: transfers,
      vaultTransfers: vaultTransfers,
    );
  }
}

class FakeGuardedVaultClient implements GuardedVaultClient {
  /// The owners whose vaults named the user as their guardian.
  Set<String> ownerAddresses = {};

  @override
  Future<Set<String>> fetchGuardedVaultOwners(String guardianAddress) async =>
      ownerAddresses;
}

class FakeGnotPriceClient implements GnotPriceClient {
  /// Null when Onbloc does not answer.
  GnotPrice? price;
  int requestCount = 0;

  @override
  Future<GnotPrice> fetchPrice() async {
    requestCount++;
    return price ?? (throw const GnotPriceException('offline'));
  }
}

class FakeGnotPriceStorage implements GnotPriceStorage {
  GnotPrice? savedPrice;

  @override
  Future<GnotPrice?> loadPrice() async => savedPrice;

  @override
  Future<void> savePrice(GnotPrice price) async => savedPrice = price;
}

class FakeGnoRpcClient implements GnoRpcClient {
  Account? account = const Account(
    address: 'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5',
    accountNumber: 7,
    sequence: 3,
  );
  final submittedTransactions = <Uint8List>[];
  final submittedTransactionHash = Uint8List.fromList([0xab, 0x01]);
  bool isConfirmationSlow = false;

  /// Holds back the answer to a submission until it completes.
  Future<void>? submissionAnswer;

  /// Fails the next submission after the node received the transaction, as
  /// when its answer is lost.
  RpcRequestException? nextSubmissionFailure;
  RpcRequestException? nextConfirmationFailure;
  List<Coin> balances = [
    Coin(denomination: 'ugnot', amount: BigInt.from(5000000)),
  ];
  RpcRequestException? nextRequestFailure;
  String chainId = 'onyx-1';
  TransactionFee estimatedFee = const TransactionFee(
    gasWanted: 979281,
    gasFeeInUgnot: 1078,
  );
  TransactionSimulationFailedException? simulationFailure;
  final simulatedMessages = <TransactionMessage>[];

  /// The storage deposit each message needs, by index, as onyx-1 measures
  /// it; messages past the end need none.
  List<int> requiredStorageDepositsInUgnot = [];

  /// The wallet's vault; null when it has none.
  ({int balanceInUgnot, int remainingDailyLimitInUgnot})? vault = (
    balanceInUgnot: 0,
    remainingDailyLimitInUgnot: 10000000,
  );

  /// Who guards each owner's vault and what waits for them.
  Map<String, VaultGuardianship> guardianshipsByOwner = {};

  @override
  Uri get rpcUrl => Uri.parse('http://fake-rpc');

  @override
  Future<Account> fetchAccount(String address) async =>
      account ?? (throw AccountNotFoundException(address));

  @override
  Future<Uint8List> submitTransaction(Uint8List transactionBytes) async {
    submittedTransactions.add(transactionBytes);
    if (submissionAnswer case final answer?) await answer;
    final submissionFailure = nextSubmissionFailure;
    nextSubmissionFailure = null;
    if (submissionFailure != null) throw submissionFailure;
    return submittedTransactionHash;
  }

  @override
  Future<ConfirmedTransaction> waitForTransaction(
    Uint8List transactionHash, {
    Duration timeout = const Duration(seconds: 30),
    Duration pollInterval = const Duration(seconds: 1),
  }) async {
    final confirmationFailure = nextConfirmationFailure;
    nextConfirmationFailure = null;
    if (confirmationFailure != null) throw confirmationFailure;
    if (isConfirmationSlow) {
      throw TransactionConfirmationTimeoutException(
        transactionHash,
        timeout: timeout,
      );
    }
    return ConfirmedTransaction(
      transactionHash: transactionHash,
      blockHeight: 1234,
      gasWanted: 2000000,
      gasUsed: 61000,
    );
  }

  @override
  Future<List<Coin>> fetchBalances(String address) async {
    final requestFailure = nextRequestFailure;
    nextRequestFailure = null;
    if (requestFailure != null) throw requestFailure;
    return balances;
  }

  @override
  Future<NodeStatus> fetchNodeStatus() async => NodeStatus(
    chainId: chainId,
    latestBlockHeight: 1234,
    latestBlockTime: DateTime.utc(2026, 12, 3),
  );

  @override
  Future<TransactionFee> estimateTransactionFee(
    List<TransactionMessage> messages, {
    required Uint8List publicKey,
    String memo = '',
  }) async {
    simulatedMessages.addAll(messages);
    for (final (index, message) in messages.indexed) {
      if (message is! MsgCall ||
          index >= requiredStorageDepositsInUgnot.length) {
        continue;
      }
      final requiredInUgnot = requiredStorageDepositsInUgnot[index];
      if (requiredInUgnot > message.maxDepositInUgnot) {
        throw TransactionSimulationFailedException(
          errorType: '/abci.StringError',
          log:
              'msg:$index,success:false,log:&fmt.wrapError{msg:"storage '
              'deposit processing encountered one or more errors: not enough '
              'deposit to cover the storage usage: requires '
              '${requiredInUgnot}ugnot for ${requiredInUgnot ~/ 100} bytes"}',
        );
      }
    }
    return switch (simulationFailure) {
      final failure? => throw failure,
      null => estimatedFee,
    };
  }

  // Answers the vault realm's read functions as onyx-1 does.
  @override
  Future<String> evaluateRealmExpression(
    String packagePath,
    String expression,
  ) async {
    final vault = this.vault;
    if (vault == null) {
      throw const QueryRejectedException(
        errorType: '/abci.StringError',
        log:
            'Msg Traces:\n    0  /gnoroot/tm2/pkg/errors/errors.go:103 - '
            'VM panic: vault: this address has no vault',
      );
    }
    return expression.startsWith('BalanceInUgnot(')
        ? '(${vault.balanceInUgnot} int64)'
        : '(${vault.remainingDailyLimitInUgnot} int64)';
  }

  // Describes a vault as the realm's Render does.
  @override
  Future<String> renderRealm(String packagePath, {String path = ''}) async {
    final guardianship = guardianshipsByOwner[path];
    if (guardianship == null) return '# Vault not found\n';
    return [
      '# Vault of $path',
      '| Guardian | ${guardianship.guardianAddress} |',
      '| Daily limit | ${guardianship.dailyLimitInUgnot} ugnot |',
      for (final PendingVaultWithdrawal(
            :id,
            :recipientAddress,
            :amountInUgnot,
            :requestedAt,
          )
          in guardianship.pendingWithdrawals)
        _renderRow(id, recipientAddress, amountInUgnot, requestedAt),
    ].join('\n');
  }

  String _renderRow(
    int id,
    String recipientAddress,
    int amountInUgnot,
    DateTime requestedAt,
  ) =>
      '| $id | $recipientAddress | $amountInUgnot ugnot '
      '| ${requestedAt.toIso8601String()} |';

  @override
  void close() {}

  // Calls a test does not stub fail loudly instead of answering.
  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A camera that sees only the codes a test shows it.
class FakeMobileScannerPlatform extends MobileScannerPlatform {
  final _captures = StreamController<BarcodeCapture?>.broadcast();
  MobileScannerException? startFailure;
  bool isRunning = false;

  void detectCode(String text) =>
      _captures.add(BarcodeCapture(barcodes: [Barcode(rawValue: text)]));

  @override
  Stream<BarcodeCapture?> get barcodesStream => _captures.stream;

  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();

  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();

  @override
  Widget buildCameraView() => const SizedBox.expand();

  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) async {
    final startFailure = this.startFailure;
    if (startFailure != null) throw startFailure;
    isRunning = true;
    return const MobileScannerViewAttributes(
      cameraDirection: CameraFacing.back,
      currentTorchMode: TorchState.unavailable,
      size: Size(1080, 1920),
    );
  }

  @override
  Future<void> stop() async => isRunning = false;

  @override
  Future<void> dispose() async {}
}
