import 'dart:convert';
import 'dart:typed_data';

import 'package:kosmos_dart/src/transaction.dart';

const _ugnotDenomination = 'ugnot';

/// Builds the exact bytes gnokey signs for [transaction]: the amino JSON
/// sign document with sorted keys and no whitespace.
///
/// Since gno v1.8.0 the fee in the sign document is written as
/// `{"amount":[{"amount":"…","denom":"ugnot"}],"gas":"…"}`, not in the
/// `gas_wanted` / `gas_fee` shape the transaction itself uses.
///
/// ```dart
/// final signBytes = buildSignBytes(
///   transaction,
///   chainId: 'onyx-1',
///   accountNumber: 123456,
///   sequence: 42,
/// );
/// ```
Uint8List buildSignBytes(
  Transaction transaction, {
  required String chainId,
  required int accountNumber,
  required int sequence,
}) {
  final signDocument = <String, Object>{
    'account_number': '$accountNumber',
    'chain_id': chainId,
    'fee': {
      'amount': [
        {
          'amount': '${transaction.fee.gasFeeInUgnot}',
          'denom': _ugnotDenomination,
        },
      ],
      'gas': '${transaction.fee.gasWanted}',
    },
    'memo': transaction.memo,
    'msgs': [
      for (final message in transaction.messages)
        _convertMessageToJson(message),
    ],
    'sequence': '$sequence',
  };
  return Uint8List.fromList(utf8.encode(_encodeCanonicalJson(signDocument)));
}

Map<String, Object> _convertMessageToJson(TransactionMessage message) =>
    switch (message) {
      MsgSend() => {
        '@type': '/bank.MsgSend',
        'amount': '${message.amountInUgnot}$_ugnotDenomination',
        'from_address': message.fromAddress,
        'to_address': message.toAddress,
      },
      MsgCall() => {
        '@type': '/vm.m_call',
        // Amino omits an empty args list, so the key must be absent too.
        if (message.arguments.isNotEmpty) 'args': message.arguments,
        'caller': message.callerAddress,
        'func': message.functionName,
        'max_deposit': _formatUgnotCoins(message.maxDepositInUgnot),
        'pkg_path': message.packagePath,
        'send': _formatUgnotCoins(message.sendInUgnot),
      },
    };

// Amino JSON writes zero coins as an empty string.
String _formatUgnotCoins(int amountInUgnot) =>
    amountInUgnot == 0 ? '' : '$amountInUgnot$_ugnotDenomination';

String _encodeCanonicalJson(Object value) => switch (value) {
  String() => _encodeJsonString(value),
  List<Object>() => '[${value.map(_encodeCanonicalJson).join(',')}]',
  Map<String, Object>() => _encodeJsonObjectWithSortedKeys(value),
  _ => throw ArgumentError.value(
    value,
    'value',
    'not a JSON string, list or map',
  ),
};

// Keys are sorted at every level, as gno's sortJSON does. All keys are
// ASCII, so sorting by UTF-16 code unit matches Go's byte order.
String _encodeJsonObjectWithSortedKeys(Map<String, Object> jsonObject) {
  final sortedKeys = jsonObject.keys.toList()..sort();
  final encodedMembers = sortedKeys.map(
    (key) =>
        '${_encodeJsonString(key)}:${_encodeCanonicalJson(jsonObject[key]!)}',
  );
  return '{${encodedMembers.join(',')}}';
}

// Matches Go's encoding/json, which gnokey uses: HTML-sensitive characters
// and the JavaScript line separators are escaped, unlike Dart's jsonEncode.
String _encodeJsonString(String text) {
  final escapedText = StringBuffer('"');
  for (final rune in text.runes) {
    escapedText.write(switch (rune) {
      0x22 => r'\"',
      0x5c => r'\\',
      0x0a => r'\n',
      0x0d => r'\r',
      0x09 => r'\t',
      0x08 => r'\b',
      0x0c => r'\f',
      0x3c ||
      0x3e ||
      0x26 ||
      0x2028 ||
      0x2029 ||
      < 0x20 => '\\u${rune.toRadixString(16).padLeft(4, '0')}',
      _ => String.fromCharCode(rune),
    });
  }
  escapedText.write('"');
  return escapedText.toString();
}
