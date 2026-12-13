import 'dart:convert';
import 'dart:typed_data';

const _wireTypeVarint = 0;
const _wireTypeFixed64 = 1;
const _wireTypeLengthDelimited = 2;
const _wireTypeFixed32 = 5;

/// The parts of a tm2 `abci.ResponseDeliverTx` a simulation needs.
typedef DeliverTransactionResponse = ({
  String? errorType,
  String log,
  int gasUsed,
});

/// Decodes the amino binary `abci.ResponseDeliverTx` that `.app/simulate`
/// returns. Its `errorType` is null when the transaction succeeded.
DeliverTransactionResponse decodeDeliverTransactionResponse(Uint8List bytes) {
  // Field numbers follow tm2's Go structs: ResponseDeliverTx is
  // {ResponseBase, GasWanted, GasUsed}; ResponseBase is
  // {Error, Data, Events, Log, Info}; Error is an Any {TypeURL, Value}.
  String? errorType;
  var log = '';
  var gasUsed = 0;
  for (final (fieldNumber, value) in _readFields(bytes)) {
    switch (fieldNumber) {
      case 1:
        for (final (baseFieldNumber, baseValue) in _readFields(
          value as Uint8List,
        )) {
          if (baseFieldNumber == 1) {
            errorType = _readAnyTypeUrl(baseValue as Uint8List);
          } else if (baseFieldNumber == 4) {
            log = utf8.decode(baseValue as Uint8List);
          }
        }
      case 3:
        gasUsed = _decodeZigzag(value as int);
    }
  }
  return (errorType: errorType, log: log, gasUsed: gasUsed);
}

String _readAnyTypeUrl(Uint8List anyBytes) {
  for (final (fieldNumber, value) in _readFields(anyBytes)) {
    if (fieldNumber == 1) return utf8.decode(value as Uint8List);
  }
  return '';
}

// Amino encodes Go int64 fields as zigzag varints.
int _decodeZigzag(int value) => (value >>> 1) ^ -(value & 1);

// Yields each field's number with its varint value as an int or its
// length-delimited value as bytes. Fixed-width fields, which these structs
// do not use, are skipped.
Iterable<(int, Object)> _readFields(Uint8List bytes) sync* {
  var offset = 0;
  int readVarint() {
    var value = 0;
    var shift = 0;
    while (true) {
      final byte = bytes[offset++];
      value |= (byte & 0x7f) << shift;
      if (byte < 0x80) return value;
      shift += 7;
    }
  }

  while (offset < bytes.length) {
    final key = readVarint();
    final fieldNumber = key >> 3;
    switch (key & 7) {
      case _wireTypeVarint:
        yield (fieldNumber, readVarint());
      case _wireTypeLengthDelimited:
        final length = readVarint();
        yield (
          fieldNumber,
          Uint8List.sublistView(bytes, offset, offset + length),
        );
        offset += length;
      case _wireTypeFixed64:
        offset += 8;
      case _wireTypeFixed32:
        offset += 4;
      default:
        throw FormatException('Unknown amino wire type', bytes, offset);
    }
  }
}
