import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:kosmos_dart/src/address_derivation.dart';
import 'package:kosmos_dart/src/amino_binary_encoding.dart';
import 'package:kosmos_dart/src/funded_transaction_estimation.dart';
import 'package:kosmos_dart/src/gno_rpc_client.dart';
import 'package:kosmos_dart/src/rpc_exceptions.dart';
import 'package:kosmos_dart/src/signed_transaction.dart';
import 'package:kosmos_dart/src/transaction.dart';
import 'package:kosmos_dart/src/transaction_signer.dart';

const _x402Version = 2;
// The longest extra.memo gno.land's x402 sellers and facilitators accept.
const _maxMemoLengthInBytes = 256;
// One block above the chain's gas target can double the lowest gas price
// between signing and settlement.
const _gasPriceMultiplier = 2;

final _positiveIntegerPattern = RegExp(r'^[1-9][0-9]*$');
final _transactionHashHexPattern = RegExp(r'^[0-9a-fA-F]{64}$');

/// The response header in which a 402 answer carries its
/// [X402PaymentRequest].
///
/// ```dart
/// final header = response.headers[x402PaymentRequiredHeaderName];
/// ```
const x402PaymentRequiredHeaderName = 'payment-required';

/// The request header that carries a signed [X402Payment].
///
/// ```dart
/// final headers = {
///   x402PaymentSignatureHeaderName: await payment.createSignatureHeader(
///     signer,
///   ),
/// };
/// ```
const x402PaymentSignatureHeaderName = 'payment-signature';

/// The response header in which the seller reports the [X402Settlement].
///
/// ```dart
/// final header = response.headers[x402PaymentResponseHeaderName];
/// ```
const x402PaymentResponseHeaderName = 'payment-response';

/// What a seller asks for when it answers a request with HTTP 402, in
/// version 2 of the x402 protocol.
///
/// ```dart
/// final response = await http.get(url);
/// if (response.statusCode == 402) {
///   final paymentRequest = X402PaymentRequest.fromHeader(
///     response.headers[x402PaymentRequiredHeaderName]!,
///   );
/// }
/// ```
class X402PaymentRequest {
  X402PaymentRequest._({
    required this.resourceUrl,
    required this.resourceDescription,
    required this.error,
    required List<Map<String, Object?>> offers,
    required Object? resource,
    required Object? extensions,
  }) : _offers = offers,
       _resource = resource,
       _extensions = extensions;

  /// Reads the value of a 402 answer's [x402PaymentRequiredHeaderName]
  /// header.
  ///
  /// ```dart
  /// final paymentRequest = X402PaymentRequest.fromHeader(header);
  /// print(paymentRequest.resourceDescription); // such as Weather data
  /// ```
  ///
  /// Throws [FormatException] if [header] is not an x402 version 2 payment
  /// request.
  factory X402PaymentRequest.fromHeader(String header) {
    final requestJson = _decodeHeader(header);
    if (requestJson['x402Version'] != _x402Version) {
      throw FormatException(
        'Unsupported x402 version ${requestJson['x402Version']}',
        header,
      );
    }
    final offers = requestJson['accepts'];
    if (offers is! List<Object?>) {
      throw FormatException('x402 payment request has no offers', header);
    }
    final resource = requestJson['resource'];
    final resourceFields = resource is Map<String, Object?>
        ? resource
        : const <String, Object?>{};
    return X402PaymentRequest._(
      resourceUrl: _readText(resourceFields, 'url'),
      resourceDescription: _readText(resourceFields, 'description'),
      error: _readText(requestJson, 'error'),
      offers: offers.whereType<Map<String, Object?>>().toList(),
      resource: resource,
      extensions: requestJson['extensions'],
    );
  }

  /// URL of what is for sale, as the seller states it.
  final String? resourceUrl;

  /// What is for sale, in the seller's words.
  final String? resourceDescription;

  /// Why the seller wants a payment. When it refused one, this is the
  /// reason, such as `invalid_exact_gno_payload_amount_mismatch`.
  final String? error;

  // Kept as received, since a payment repeats them to the seller.
  final List<Map<String, Object?>> _offers;
  final Object? _resource;
  final Object? _extensions;
}

/// A payment that meets an [X402PaymentRequest], not yet signed.
///
/// Show the user [transaction] before calling [createSignatureHeader].
///
/// ```dart
/// final payment = await rpcClient.prepareX402Payment(
///   paymentRequest,
///   publicKey: signer.publicKey,
/// );
/// print('${payment.amountInUgnot} ugnot to ${payment.payToAddress}');
/// ```
class X402Payment {
  X402Payment._({
    required this.transaction,
    required this.chainId,
    required this.accountNumber,
    required this.sequence,
    required X402PaymentRequest paymentRequest,
    required Map<String, Object?> offer,
  }) : _paymentRequest = paymentRequest,
       _offer = offer;

  /// The transaction to sign: a single [MsgSend] of the price to the
  /// seller.
  final Transaction transaction;

  /// The chain the payment is made on, such as `onyx-1`.
  final String chainId;

  /// Account number of the payer.
  final int accountNumber;

  /// The payer's sequence the payment uses.
  final int sequence;

  final X402PaymentRequest _paymentRequest;
  final Map<String, Object?> _offer;

  MsgSend get _send => transaction.messages.single as MsgSend;

  /// The price, in ugnot. The payer pays the transaction's fee on top.
  int get amountInUgnot => _send.amountInUgnot;

  /// Address the price is paid to.
  String get payToAddress => _send.toAddress;

  /// Signs the payment with [signer], which is asked for exactly one
  /// signature, and returns the value of the
  /// [x402PaymentSignatureHeaderName] header.
  ///
  /// Repeat the request with this header to pay. The seller broadcasts the
  /// transaction, so do not broadcast it as well. The signature does not
  /// expire: until the account signs another transaction with this
  /// [sequence], whoever holds the header can broadcast the payment.
  ///
  /// ```dart
  /// final paidResponse = await http.get(
  ///   url,
  ///   headers: {
  ///     x402PaymentSignatureHeaderName: await payment.createSignatureHeader(
  ///       signer,
  ///     ),
  ///   },
  /// );
  /// ```
  Future<String> createSignatureHeader(TransactionSigner signer) async {
    final signedTransaction = await signTransaction(
      transaction,
      signer: signer,
      chainId: chainId,
      accountNumber: accountNumber,
      sequence: sequence,
    );
    final paymentJson = {
      'x402Version': _x402Version,
      'resource': ?_paymentRequest._resource,
      'accepted': _offer,
      'payload': {
        'transaction': base64.encode(
          encodeSignedTransactionToAminoBinary(signedTransaction),
        ),
      },
      'extensions': ?_paymentRequest._extensions,
    };
    return base64.encode(utf8.encode(jsonEncode(paymentJson)));
  }
}

/// How a seller says a payment was settled.
///
/// It is the seller's word. Pass [transactionHash] to
/// [GnoRpcClient.waitForTransaction] to check it on chain.
///
/// ```dart
/// final settlement = X402Settlement.fromHeader(
///   paidResponse.headers[x402PaymentResponseHeaderName]!,
/// );
/// if (settlement.isPending) print('Check again before paying twice');
/// ```
class X402Settlement {
  const X402Settlement._({
    required this.isSuccessful,
    required this.transactionHash,
    required this.errorReason,
  });

  /// Reads the value of an answer's [x402PaymentResponseHeaderName] header.
  ///
  /// ```dart
  /// final settlement = X402Settlement.fromHeader(header);
  /// print(settlement.isSuccessful);
  /// ```
  ///
  /// Throws [FormatException] if [header] is not an x402 settlement.
  factory X402Settlement.fromHeader(String header) {
    final settlementJson = _decodeHeader(header);
    final isSuccessful = settlementJson['success'];
    if (isSuccessful is! bool) {
      throw FormatException('Not an x402 settlement', header);
    }
    final transactionHashHex = _readText(settlementJson, 'transaction') ?? '';
    return X402Settlement._(
      isSuccessful: isSuccessful,
      transactionHash: _transactionHashHexPattern.hasMatch(transactionHashHex)
          ? _decodeHex(transactionHashHex)
          : null,
      errorReason: _readText(settlementJson, 'errorReason'),
    );
  }

  /// Whether a block executed the payment.
  final bool isSuccessful;

  /// SHA-256 hash of the payment's transaction, or null if the seller names
  /// none.
  final Uint8List? transactionHash;

  /// Why the payment was not settled, such as `settlement_pending`.
  final String? errorReason;

  /// Whether the payment was broadcast but no block had executed it yet, so
  /// it may still go through. Look up [transactionHash] before paying
  /// again.
  bool get isPending => errorReason == 'settlement_pending';
}

/// Thrown when none of a seller's offers can be paid in ugnot on the chain
/// the node serves. Nothing was signed or sent.
///
/// ```dart
/// try {
///   await rpcClient.prepareX402Payment(paymentRequest, publicKey: publicKey);
/// } on UnsupportedX402OffersException catch (exception) {
///   print('Nothing to pay on ${exception.chainId}');
/// }
/// ```
class UnsupportedX402OffersException implements Exception {
  /// Creates the exception for a node serving [chainId].
  const UnsupportedX402OffersException(this.chainId);

  /// The chain the node serves.
  final String chainId;

  @override
  String toString() =>
      'UnsupportedX402OffersException: no offer can be paid in ugnot on '
      '$chainId';
}

/// Prepares x402 payments from what the chain reports.
extension X402Payments on GnoRpcClient {
  /// Builds the payment [paymentRequest] asks the owner of [publicKey] for,
  /// from its first offer that can be paid in ugnot on the chain this node
  /// serves.
  ///
  /// The payment is simulated, so one that would fail stops here, before
  /// the user is asked to approve it. The fee pays twice the current gas
  /// price, since the seller withholds what was bought if the price rises
  /// above the fee before it settles the payment.
  ///
  /// ```dart
  /// final payment = await rpcClient.prepareX402Payment(
  ///   paymentRequest,
  ///   publicKey: signer.publicKey,
  /// );
  /// final header = await payment.createSignatureHeader(signer);
  /// ```
  ///
  /// Throws [UnsupportedX402OffersException] if no offer can be paid,
  /// [InsufficientFundsException] if the payer holds too little,
  /// [TransactionSimulationFailedException] if the payment would fail for
  /// another reason, [QueryRejectedException] if the node rejects a query,
  /// and [RpcRequestException] if a request fails.
  Future<X402Payment> prepareX402Payment(
    X402PaymentRequest paymentRequest, {
    required Uint8List publicKey,
  }) async {
    final NodeStatus(:chainId) = await fetchNodeStatus();
    final offer = paymentRequest._offers
        .where((offer) => _isPayableOffer(offer, chainId: chainId))
        .firstOrNull;
    if (offer == null) throw UnsupportedX402OffersException(chainId);

    final payerAddress = deriveAddressFromPublicKey(publicKey);
    final memo = _readExtra(offer)['memo'] as String? ?? '';
    final messages = [
      MsgSend(
        fromAddress: payerAddress,
        toAddress: offer['payTo']! as String,
        amountInUgnot: int.parse(offer['amount']! as String),
      ),
    ];
    final funded = await messages.estimateFundedTransaction(
      this,
      publicKey: publicKey,
      memo: memo,
    );
    final gasPrice = await fetchGasPrice();
    final account = await fetchAccount(payerAddress);
    return X402Payment._(
      transaction: Transaction(
        messages: messages,
        fee: TransactionFee(
          gasWanted: funded.fee.gasWanted,
          gasFeeInUgnot: max(
            funded.fee.gasFeeInUgnot,
            gasPrice.calculateFeeInUgnot(funded.fee.gasWanted) *
                _gasPriceMultiplier,
          ),
        ),
        memo: memo,
      ),
      chainId: chainId,
      accountNumber: account.accountNumber,
      sequence: account.sequence,
      paymentRequest: paymentRequest,
      offer: offer,
    );
  }
}

// An offer comes from a seller over the network, so every term that ends up
// in the transaction is checked, and terms this SDK does not know are
// refused, as the x402 specification requires.
bool _isPayableOffer(Map<String, Object?> offer, {required String chainId}) {
  final amount = offer['amount'];
  final payTo = offer['payTo'];
  final extra = _readExtra(offer);
  final memo = extra['memo'];
  return offer['scheme'] == 'exact' &&
      offer['network'] == 'gno:$chainId' &&
      offer['asset'] == 'ugnot' &&
      amount is String &&
      _positiveIntegerPattern.hasMatch(amount) &&
      int.tryParse(amount) != null &&
      payTo is String &&
      isValidAddress(payTo) &&
      // Sellers compare addresses as text, so an uppercase one never matches.
      payTo == payTo.toLowerCase() &&
      const [null, 'bank-send'].contains(extra['assetTransferMethod']) &&
      const [null, 'authorization'].contains(extra['paymentFlow']) &&
      (memo == null ||
          memo is String && utf8.encode(memo).length <= _maxMemoLengthInBytes);
}

Map<String, Object?> _readExtra(Map<String, Object?> offer) {
  final extra = offer['extra'];
  return extra is Map<String, Object?> ? extra : const {};
}

Map<String, Object?> _decodeHeader(String header) {
  final headerJson = jsonDecode(utf8.decode(base64.decode(header)));
  if (headerJson is! Map<String, Object?>) {
    throw FormatException('x402 header is not a JSON object', header);
  }
  return headerJson;
}

String? _readText(Map<String, Object?> jsonObject, String key) {
  final text = jsonObject[key];
  return text is String ? text : null;
}

Uint8List _decodeHex(String hex) => Uint8List.fromList([
  for (var index = 0; index < hex.length; index += 2)
    int.parse(hex.substring(index, index + 2), radix: 16),
]);
