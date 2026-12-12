import 'package:flutter_test/flutter_test.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:wallet/features/home/view_model/wallet_balance_view_model.dart';

import '../../fakes.dart';
import '../../fixtures/test_account.dart';

void main() {
  late FakeGnoRpcClient rpcClient;
  late WalletBalanceViewModel walletBalance;

  setUp(() {
    rpcClient = FakeGnoRpcClient();
    walletBalance = WalletBalanceViewModel(
      rpcClient: rpcClient,
      address: testAddress,
    );
  });

  test('refreshBalance keeps only the ugnot balance', () async {
    rpcClient.balances = [
      Coin(denomination: '/gno.land/r/demo/foo:token', amount: BigInt.two),
      Coin(denomination: 'ugnot', amount: BigInt.from(425239300)),
    ];

    await walletBalance.refreshBalance();

    expect(walletBalance.balanceInUgnot, 425239300);
    expect(walletBalance.errorMessage, isNull);
  });

  test('refreshBalance reports zero for an address with no coins', () async {
    rpcClient.balances = [];

    await walletBalance.refreshBalance();

    expect(walletBalance.balanceInUgnot, 0);
  });

  test('refreshBalance reports an unreachable node', () async {
    rpcClient.nextRequestFailure = const RpcRequestException('offline');

    await walletBalance.refreshBalance();

    expect(walletBalance.balanceInUgnot, isNull);
    expect(walletBalance.errorMessage, isNotNull);
  });
}
