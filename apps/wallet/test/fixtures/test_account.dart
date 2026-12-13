import 'dart:typed_data';

import 'package:kosmos_dart/kosmos_dart.dart';

// TEST ONLY. The public gnodev test1 mnemonic. It must never hold real funds.
const testMnemonic =
    'source bonus chronic canvas draft south burst lottery vacant surface '
    'solve popular case indicate oppose farm nothing bullet exhibit title '
    'speed wink action roast';

const testAddress = 'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5';

Uint8List deriveTestSeed() =>
    deriveSeedFromMnemonic(Uint8List.fromList(testMnemonic.codeUnits));

Uint8List deriveTestPublicKey() =>
    derivePublicKeyFromPrivateKey(derivePrivateKeyFromSeed(deriveTestSeed()));
