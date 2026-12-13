import 'dart:convert';

import 'package:kosmos_dart/src/address_derivation.dart';
import 'package:kosmos_dart/src/gno_rpc_client.dart';
import 'package:kosmos_dart/src/rpc_exceptions.dart';
import 'package:kosmos_dart/src/transaction.dart';

/// Package path of the realm that registers GRC20 tokens, so wallets can
/// read any of them the same way.
const grc20RegistryPackagePath = 'gno.land/r/nt/grc20reg/v0';

// A token path is the registering realm's package path, a dot and the
// token's symbol. Neither part can hold a quote or a backslash, so a path
// that matches is safe to write into a Gno string literal.
final _tokenPathPattern = RegExp(
  r'^([a-z0-9][a-z0-9._\-/]*)\.([A-Za-z0-9_-]+)$',
);

// vm/qeval writes a result as its value and type in parentheses.
final _integerResultPattern = RegExp(r'^\((-?\d+) u?int(?:8|16|32|64)?\)$');
final _stringResultPattern = RegExp(r'^\((".*") string\)$');

// vm/qfuncs writes a parameter declared as `address` with its universe
// package; realms that take addresses as strings declare `string`.
const _addressParameterTypes = {'string', '.uverse.address'};

/// A GRC20 token in the [grc20RegistryPackagePath] registry.
///
/// ```dart
/// final token = await rpcClient.fetchGrc20Token(
///   'gno.land/r/gnoland/wugnot.wugnot',
/// );
/// print('${token.name} (${token.symbol})'); // wrapped GNOT (wugnot)
/// ```
class Grc20Token {
  /// Creates the token registered at [tokenPath].
  const Grc20Token({
    required this.tokenPath,
    required this.name,
    required this.symbol,
    required this.decimals,
  });

  /// The registry's key for the token: the package path of the realm that
  /// registered it, a dot and its symbol, such as
  /// `gno.land/r/gnoland/wugnot.wugnot`.
  final String tokenPath;

  /// The token's display name, such as `wrapped GNOT`.
  final String name;

  /// The token's symbol, such as `wugnot`.
  final String symbol;

  /// Decimal places between the token's base unit and one token, for
  /// formatting with `formatBaseUnitsAsTokenAmount`.
  final int decimals;
}

/// Reads GRC20 tokens through the [grc20RegistryPackagePath] registry and
/// builds their transfers.
extension Grc20TokenQueries on GnoRpcClient {
  /// Fetches the name, symbol and decimals of the token registered at
  /// [tokenPath].
  ///
  /// ```dart
  /// final token = await rpcClient.fetchGrc20Token(
  ///   'gno.land/r/demo/defi/grc20factory.GBLD',
  /// );
  /// print(token.decimals); // 6
  /// ```
  ///
  /// Throws [InvalidGrc20TokenPathException] if [tokenPath] is not a realm
  /// package path and a symbol joined by a dot,
  /// [Grc20TokenNotFoundException] if no token is registered at it, and
  /// [RpcRequestException] if a request fails.
  Future<Grc20Token> fetchGrc20Token(String tokenPath) async {
    _splitTokenPath(tokenPath);
    final [nameResult, symbolResult, decimalsResult] = await Future.wait([
      _evaluateTokenMethod(tokenPath, 'GetName()'),
      _evaluateTokenMethod(tokenPath, 'GetSymbol()'),
      _evaluateTokenMethod(tokenPath, 'GetDecimals()'),
    ]);
    return Grc20Token(
      tokenPath: tokenPath,
      name: _readStringResult(nameResult),
      symbol: _readStringResult(symbolResult),
      decimals: _readIntegerResult(decimalsResult).toInt(),
    );
  }

  /// Fetches how much of the token registered at [tokenPath] [ownerAddress]
  /// holds, in the token's base units.
  ///
  /// ```dart
  /// final balanceInBaseUnits = await rpcClient.fetchGrc20TokenBalance(
  ///   token.tokenPath,
  ///   address,
  /// );
  /// print(
  ///   formatBaseUnitsAsTokenAmount(
  ///     balanceInBaseUnits,
  ///     decimals: token.decimals,
  ///   ),
  /// );
  /// ```
  ///
  /// Throws [InvalidGrc20TokenPathException] for a malformed [tokenPath],
  /// [InvalidAddressException] for a malformed [ownerAddress], which the
  /// registry would otherwise report as holding nothing,
  /// [Grc20TokenNotFoundException] if no token is registered at
  /// [tokenPath], and [RpcRequestException] if the request fails.
  Future<BigInt> fetchGrc20TokenBalance(
    String tokenPath,
    String ownerAddress,
  ) async {
    _splitTokenPath(tokenPath);
    decodeAddress(ownerAddress);
    final balanceResult = await _evaluateTokenMethod(
      tokenPath,
      'BalanceOf("$ownerAddress")',
    );
    return _readIntegerResult(balanceResult);
  }

  /// Builds the `MsgCall` that sends [amountInBaseUnits] of the token
  /// registered at [tokenPath] from [fromAddress] to [toAddress].
  ///
  /// Users can only move a token through the `Transfer` function of the
  /// realm that registered it, and realms declare it in one of two ways:
  /// `Transfer(to, amount)` for a realm with one token, and
  /// `Transfer(symbol, to, amount)` for a realm that issues several, such
  /// as `gno.land/r/demo/defi/grc20factory`. This reads the realm's
  /// functions to pick the right arguments.
  ///
  /// ```dart
  /// final transfer = await rpcClient.buildGrc20TokenTransfer(
  ///   'gno.land/r/demo/defi/grc20factory.GBLD',
  ///   fromAddress: senderAddress,
  ///   toAddress: recipientAddress,
  ///   amountInBaseUnits: parseTokenAmountToBaseUnits('2.5', decimals: 6)!,
  /// );
  /// final fee = await rpcClient.estimateTransactionFee(
  ///   [transfer],
  ///   publicKey: publicKey,
  /// );
  /// ```
  ///
  /// Throws [InvalidGrc20TokenPathException] for a malformed [tokenPath],
  /// [InvalidAddressException] for a malformed [toAddress],
  /// [Grc20TokenNotFoundException] if no token is registered at
  /// [tokenPath], [UnsupportedGrc20TransferException] if the realm's
  /// `Transfer` is missing, declared another way, or shared by several
  /// tokens, and [RpcRequestException] if a request fails.
  Future<MsgCall> buildGrc20TokenTransfer(
    String tokenPath, {
    required String fromAddress,
    required String toAddress,
    required BigInt amountInBaseUnits,
  }) async {
    final (realmPackagePath, symbol) = _splitTokenPath(tokenPath);
    decodeAddress(toAddress);
    final registeredTokenPaths = await _fetchTokenPathsRegisteredBy(
      realmPackagePath,
    );
    if (!registeredTokenPaths.contains(tokenPath)) {
      throw Grc20TokenNotFoundException(tokenPath);
    }
    final transferParameters = await _fetchTransferParameters(
      tokenPath,
      realmPackagePath,
    );
    final List<String> arguments;
    if (_isTransferToAmount(transferParameters)) {
      // Transfer(to, amount) names no token, so it can only be trusted to
      // move this one when the realm registered no other.
      if (registeredTokenPaths.length != 1) {
        throw UnsupportedGrc20TransferException(
          tokenPath: tokenPath,
          reason:
              '$realmPackagePath registers ${registeredTokenPaths.length} '
              'tokens behind one Transfer(to, amount)',
        );
      }
      arguments = [toAddress, '$amountInBaseUnits'];
    } else if (_isTransferSymbolToAmount(transferParameters)) {
      arguments = [symbol, toAddress, '$amountInBaseUnits'];
    } else {
      final declaredParameters = transferParameters
          .map((parameter) => '${parameter.name} ${parameter.type}')
          .join(', ');
      throw UnsupportedGrc20TransferException(
        tokenPath: tokenPath,
        reason:
            '$realmPackagePath declares Transfer($declaredParameters), '
            'not (to, amount) or (symbol, to, amount)',
      );
    }
    return MsgCall(
      callerAddress: fromAddress,
      packagePath: realmPackagePath,
      functionName: 'Transfer',
      arguments: arguments,
    );
  }

  Future<String> _evaluateTokenMethod(
    String tokenPath,
    String methodCall,
  ) async {
    try {
      return await evaluateRealmExpression(
        grc20RegistryPackagePath,
        'MustGet("$tokenPath").$methodCall',
      );
    } on QueryRejectedException catch (exception) {
      if (exception.isRealmPanic &&
          exception.reason == 'unknown token: $tokenPath') {
        throw Grc20TokenNotFoundException(tokenPath);
      }
      rethrow;
    }
  }

  // Registry keys sort by realm, and '/' follows '.', so one realm's
  // tokens are exactly the keys from "<path>." up to "<path>/".
  Future<List<String>> _fetchTokenPathsRegisteredBy(
    String realmPackagePath,
  ) async {
    final tokenPathsResult = await evaluateRealmExpression(
      grc20RegistryPackagePath,
      'func() string { tokenPaths := ""; '
      'GetRegistry().Iterate("$realmPackagePath.", "$realmPackagePath/", '
      'func(tokenPath string, token any) bool { '
      r'tokenPaths += tokenPath + "\n"; return false }); '
      'return tokenPaths }()',
    );
    return const LineSplitter().convert(_readStringResult(tokenPathsResult));
  }

  Future<List<RealmValue>> _fetchTransferParameters(
    String tokenPath,
    String realmPackagePath,
  ) async {
    final realmFunctions = await fetchRealmFunctions(realmPackagePath);
    final transferFunction = realmFunctions
        .where((function) => function.name == 'Transfer' && function.isCrossing)
        .firstOrNull;
    if (transferFunction == null) {
      throw UnsupportedGrc20TransferException(
        tokenPath: tokenPath,
        reason: '$realmPackagePath has no Transfer function users can call',
      );
    }
    return transferFunction.parameters;
  }
}

/// Thrown when a token path is not a realm package path and a symbol joined
/// by a dot, such as `gno.land/r/gnoland/wugnot.wugnot`.
///
/// ```dart
/// try {
///   await rpcClient.fetchGrc20Token(typedTokenPath);
/// } on InvalidGrc20TokenPathException catch (exception) {
///   print('Not a token path: ${exception.tokenPath}');
/// }
/// ```
class InvalidGrc20TokenPathException implements Exception {
  /// Creates the exception for the rejected [tokenPath].
  const InvalidGrc20TokenPathException(this.tokenPath);

  /// The rejected token path, as given.
  final String tokenPath;

  @override
  String toString() =>
      'InvalidGrc20TokenPathException: $tokenPath is not a realm package '
      'path and a symbol joined by a dot';
}

/// Thrown when no token is registered at a token path.
///
/// ```dart
/// try {
///   await rpcClient.fetchGrc20Token(tokenPath);
/// } on Grc20TokenNotFoundException {
///   print('No such token on this chain');
/// }
/// ```
class Grc20TokenNotFoundException implements Exception {
  /// Creates the exception for the unregistered [tokenPath].
  const Grc20TokenNotFoundException(this.tokenPath);

  /// The token path no token is registered at.
  final String tokenPath;

  @override
  String toString() =>
      'Grc20TokenNotFoundException: no token is registered at $tokenPath';
}

/// Thrown when a token's realm offers no `Transfer` this SDK can call
/// safely, so the wallet should not offer to send the token.
///
/// ```dart
/// try {
///   await rpcClient.buildGrc20TokenTransfer(
///     tokenPath,
///     fromAddress: senderAddress,
///     toAddress: recipientAddress,
///     amountInBaseUnits: amountInBaseUnits,
///   );
/// } on UnsupportedGrc20TransferException catch (exception) {
///   print(exception.reason);
/// }
/// ```
class UnsupportedGrc20TransferException implements Exception {
  /// Creates the exception for the token at [tokenPath], for [reason].
  const UnsupportedGrc20TransferException({
    required this.tokenPath,
    required this.reason,
  });

  /// The token that cannot be sent.
  final String tokenPath;

  /// Why its realm's `Transfer` cannot be used, fit for a log.
  final String reason;

  @override
  String toString() => 'UnsupportedGrc20TransferException: $reason';
}

(String realmPackagePath, String symbol) _splitTokenPath(String tokenPath) {
  final match = _tokenPathPattern.firstMatch(tokenPath);
  if (match == null) throw InvalidGrc20TokenPathException(tokenPath);
  return (match.group(1)!, match.group(2)!);
}

bool _isTransferToAmount(List<RealmValue> parameters) =>
    parameters.length == 2 &&
    _addressParameterTypes.contains(parameters[0].type) &&
    parameters[1].type == 'int64';

bool _isTransferSymbolToAmount(List<RealmValue> parameters) =>
    parameters.length == 3 &&
    parameters[0].name == 'symbol' &&
    parameters[0].type == 'string' &&
    _isTransferToAmount(parameters.sublist(1));

BigInt _readIntegerResult(String resultText) => BigInt.parse(
  _integerResultPattern.firstMatch(resultText.trim())!.group(1)!,
);

String _readStringResult(String resultText) => _unquoteGoString(
  _stringResultPattern.firstMatch(resultText.trim())!.group(1)!,
);

// vm/qeval quotes strings as Go's strconv.Quote does: printable runes as
// they are, others as escapes. A \x escape is a single byte, possibly part
// of invalid UTF-8, so the string is rebuilt as bytes and decoded once.
String _unquoteGoString(String quotedText) {
  final runes = quotedText.substring(1, quotedText.length - 1).runes.toList();
  final bytes = <int>[];
  for (var index = 0; index < runes.length; index++) {
    final rune = runes[index];
    if (rune != 0x5C) {
      bytes.addAll(utf8.encode(String.fromCharCode(rune)));
      continue;
    }
    final escapeLetter = String.fromCharCode(runes[++index]);
    final hexDigitCount = switch (escapeLetter) {
      'x' => 2,
      'u' => 4,
      'U' => 8,
      _ => 0,
    };
    if (hexDigitCount == 0) {
      bytes.add(_singleCharacterEscapes[escapeLetter]!);
      continue;
    }
    final codePoint = int.parse(
      String.fromCharCodes(runes.sublist(index + 1, index + 1 + hexDigitCount)),
      radix: 16,
    );
    index += hexDigitCount;
    if (escapeLetter == 'x') {
      bytes.add(codePoint);
    } else {
      bytes.addAll(utf8.encode(String.fromCharCode(codePoint)));
    }
  }
  return utf8.decode(bytes, allowMalformed: true);
}

const _singleCharacterEscapes = {
  'a': 0x07,
  'b': 0x08,
  'f': 0x0C,
  'n': 0x0A,
  'r': 0x0D,
  't': 0x09,
  'v': 0x0B,
  r'\': 0x5C,
  '"': 0x22,
  "'": 0x27,
};
