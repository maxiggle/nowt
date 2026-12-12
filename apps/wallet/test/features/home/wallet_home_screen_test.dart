import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:wallet/app/app.dart';
import 'package:wallet/core/di/providers.dart';

import '../../fakes.dart';
import '../../fixtures/test_account.dart';

void main() {
  late FakeGnoRpcClient rpcClient;
  late FakeGnowtStore seedStore;
  late FakePublicKeyStorage publicKeyStorage;
  String? clipboardText;

  setUp(() {
    seedStore = FakeGnowtStore()..storedSeed = deriveTestSeed();
    publicKeyStorage = FakePublicKeyStorage()
      ..savedPublicKey = deriveTestPublicKey();
    rpcClient = FakeGnoRpcClient();
    clipboardText = null;
  });

  Future<void> pumpHomeScreen(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(393, 852)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
      ProviderScope(
        overrides: [
          seedStoreProvider.overrideWithValue(seedStore),
          publicKeyStorageProvider.overrideWithValue(publicKeyStorage),
          rpcClientProvider.overrideWithValue(rpcClient),
        ],
        child: const GnowtWalletApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the copy button puts the address on the clipboard', (
    tester,
  ) async {
    await pumpHomeScreen(tester);

    await tester.tap(find.byTooltip('Copy address'));
    await tester.pump();

    expect(find.text(testAddress), findsOneWidget);
    expect(clipboardText, testAddress);
    expect(find.text('Address copied'), findsOneWidget);
  });

  testWidgets('importing a wallet retries its vault, then opens home', (
    tester,
  ) async {
    seedStore.storedSeed = null;
    rpcClient
      ..nextRequestFailure = const RpcRequestException('offline')
      ..vault = null;
    await pumpHomeScreen(tester);

    await tester.enterText(find.byType(TextField), testMnemonic);
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
    expect(find.text('Your vault is not open yet'), findsOneWidget);
    expect(find.text(testAddress), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Send GNOT'), findsOneWidget);
    expect(publicKeyStorage.savedPublicKey, isNotNull);
  });
}
