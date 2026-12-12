import 'package:flutter/foundation.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:wallet/core/network/onyx_network.dart';

/// The GNOT an address holds on the network and the state of its vault,
/// refreshed on request.
class WalletBalanceViewModel extends ChangeNotifier {
  WalletBalanceViewModel({
    required GnoRpcClient rpcClient,
    required this.address,
  }) : _rpcClient = rpcClient;

  final GnoRpcClient _rpcClient;
  final String address;

  /// Null until the first refresh succeeds.
  int? balanceInUgnot;

  /// Null until the first refresh succeeds, or when the address has no
  /// vault.
  Vault? vault;
  String? errorMessage;

  Future<void> refreshBalance() async {
    try {
      final balances = await _rpcClient.fetchBalances(address);
      balanceInUgnot = balances
          .where((coin) => coin.denomination == 'ugnot')
          .fold(BigInt.zero, (total, coin) => total + coin.amount)
          .toInt();
      vault = await _rpcClient.fetchVault(vaultPackagePath, address);
      errorMessage = null;
    } on RpcRequestException {
      errorMessage = 'Could not reach onyx-1 to read the balance.';
    }
    notifyListeners();
  }
}
