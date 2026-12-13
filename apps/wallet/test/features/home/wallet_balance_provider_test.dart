import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/features/home/providers/wallet_balance_provider.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_state.dart';

import '../../fakes.dart';
import '../../fixtures/test_account.dart';

void main() {
  late FakeGnoRpcClient rpcClient;
  late ProviderContainer container;

  setUp(() {
    rpcClient = FakeGnoRpcClient();
    container = ProviderContainer.test(
      overrides: [
        rpcClientProvider.overrideWithValue(rpcClient),
        readyWalletProvider.overrideWithBuild(
          (_, _) => WalletReady(deriveTestPublicKey()),
        ),
      ],
    );
  });

  test('walletBalanceProvider keeps only the ugnot balance', () async {
    rpcClient.balances = [
      Coin(denomination: '/gno.land/r/demo/foo:token', amount: BigInt.two),
      Coin(denomination: 'ugnot', amount: BigInt.from(425239300)),
    ];

    final walletBalance = await container.read(walletBalanceProvider.future);

    expect(walletBalance.balanceInUgnot, 425239300);
  });

  test(
    'walletBalanceProvider reports zero for an address with no coins',
    () async {
      rpcClient.balances = [];

      final walletBalance = await container.read(walletBalanceProvider.future);

      expect(walletBalance.balanceInUgnot, 0);
    },
  );

  test('walletBalanceProvider reports an unreachable node', () async {
    rpcClient.nextRequestFailure = const RpcRequestException('offline');

    container.listen(walletAlertProvider, (_, _) {});
    await expectLater(
      container.read(walletBalanceProvider.future),
      throwsA(isA<RpcRequestException>()),
    );

    expect(container.read(walletAlertProvider), balanceErrorMessage);
  });
}
