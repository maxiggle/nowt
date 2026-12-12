import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/features/home/view/wallet_home_screen.dart';
import 'package:wallet/features/wallet_setup/view_model/wallet_setup_view_model.dart';

import '../../fakes.dart';
import '../../fixtures/test_account.dart';

void main() {
  testWidgets('the copy button puts the address on the clipboard', (
    tester,
  ) async {
    final seedStore = FakeGnowtStore();
    final rpcClient = FakeGnoRpcClient();
    final walletSetup = WalletSetupViewModel(
      seedStore: seedStore,
      publicKeyStorage: FakePublicKeyStorage(),
      rpcClient: rpcClient,
    );
    await walletSetup.importWallet(testMnemonic);
    String? clipboardText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboardText = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: WalletHomeScreen(
          walletSetup: walletSetup,
          seedStore: seedStore,
          rpcClient: rpcClient,
        ),
      ),
    );

    await tester.tap(find.byTooltip('Copy address'));
    await tester.pump();

    expect(find.text(testAddress), findsOneWidget);
    expect(clipboardText, testAddress);
    expect(find.text('Address copied'), findsOneWidget);
  });
}
