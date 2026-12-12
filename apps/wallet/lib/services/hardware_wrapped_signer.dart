import 'dart:typed_data';

import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:wallet/core/network/onyx_network.dart';

/// Signs with the seed in [GnowtStore], which asks for biometrics with
/// the given prompt reason on every signature.
class HardwareWrappedSigner implements TransactionSigner {
  HardwareWrappedSigner({
    required this.publicKey,
    required GnowtStore seedStore,
    required String promptReason,
  }) : _seedStore = seedStore,
       _promptReason = promptReason;

  @override
  final Uint8List publicKey;

  final GnowtStore _seedStore;
  final String _promptReason;

  @override
  Future<Uint8List> createSignature(Uint8List signBytes) =>
      _seedStore.useSeed((seed) async {
        final privateKey = derivePrivateKeyFromSeed(seed);
        try {
          return createTransactionSignature(signBytes, privateKey: privateKey);
        } finally {
          privateKey.fillRange(0, privateKey.length, 0);
        }
      }, promptReason: _promptReason);
}

/// Signs [transaction] with the seed in [seedStore], after a biometric
/// prompt showing [promptReason], and submits it to onyx-1. Returns its
/// hash, to wait for its block.
///
/// Throws [RpcRequestException] only before signing. Once signed, the hash
/// is returned even if onyx-1 did not answer, since it may hold the
/// transaction.
Future<Uint8List> signAndSubmitTransaction(
  Transaction transaction, {
  required GnoRpcClient rpcClient,
  required GnowtStore seedStore,
  required Uint8List publicKey,
  required String promptReason,
}) async {
  final account = await rpcClient.fetchAccount(
    deriveAddressFromPublicKey(publicKey),
  );
  final signedTransaction = await signTransaction(
    transaction,
    signer: HardwareWrappedSigner(
      publicKey: publicKey,
      seedStore: seedStore,
      promptReason: promptReason,
    ),
    chainId: onyxChainId,
    accountNumber: account.accountNumber,
    sequence: account.sequence,
  );
  final transactionBytes = encodeSignedTransactionToAminoBinary(
    signedTransaction,
  );
  try {
    return await rpcClient.submitTransaction(transactionBytes);
  } on RpcRequestException {
    // The node may have received the transaction before the request failed,
    // so the caller waits for it as for any other.
    return computeTransactionHash(transactionBytes);
  }
}
