/// Encodes [bytes] as uppercase hex, the form the wallet shows transaction
/// hashes in.
String encodeHexUppercase(List<int> bytes) => bytes
    .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
    .join()
    .toUpperCase();
