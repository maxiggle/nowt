import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:wallet/app/app.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/features/home/widgets/notched_sheet.dart';
import 'package:wallet/features/transfers/data_source/transfer_history_client.dart';
import 'package:wallet/features/transfers/models/transfer.dart';

import '../../fakes.dart';
import '../../fixtures/test_account.dart';

const _recipientAddress = 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj';

void main() {
  late FakeGnoRpcClient rpcClient;
  late FakeTransferHistoryClient transferHistoryClient;
  late FakeGnowtStore seedStore;
  late FakePublicKeyStorage publicKeyStorage;
  String? clipboardText;

  setUp(() {
    seedStore = FakeGnowtStore()..storedSeed = deriveTestSeed();
    publicKeyStorage = FakePublicKeyStorage()
      ..savedPublicKey = deriveTestPublicKey();
    rpcClient = FakeGnoRpcClient();
    transferHistoryClient = FakeTransferHistoryClient();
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
          transferHistoryClientProvider.overrideWithValue(
            transferHistoryClient,
          ),
        ],
        child: const GnowtWalletApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Request shows the address and copies it', (tester) async {
    await pumpHomeScreen(tester);

    await tester.tap(find.text('Request'));
    await tester.pumpAndSettle();
    expect(find.text(testAddress), findsOneWidget);
    await tester.tap(find.text('Copy address'));
    await tester.pumpAndSettle();

    expect(clipboardText, testAddress);
    expect(find.text('Address copied'), findsOneWidget);
  });

  testWidgets('shows the balance and what the vault lets it send', (
    tester,
  ) async {
    rpcClient
      ..balances = [Coin(denomination: 'ugnot', amount: BigInt.from(12329200))]
      ..vault = (balanceInUgnot: 0, remainingDailyLimitInUgnot: 7500000);

    await pumpHomeScreen(tester);

    expect(find.text('12.3292', findRichText: true), findsOneWidget);
    expect(find.text('7.5 GNOT left today'), findsOneWidget);
  });

  testWidgets('explains a missing vault in notifications', (tester) async {
    await pumpHomeScreen(tester);
    rpcClient.vault = null;
    await tester.fling(
      find.text('Recent Activity'),
      const Offset(0, 300),
      1000,
    );
    await tester.pumpAndSettle();

    expect(find.text('No vault'), findsOneWidget);
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.textContaining('has no vault'), findsOneWidget);
  });

  testWidgets('says when onyx-1 cannot be reached', (tester) async {
    rpcClient.nextRequestFailure = const RpcRequestException('offline');
    await pumpHomeScreen(tester);

    expect(find.textContaining('Could not reach onyx-1'), findsOneWidget);
    expect(find.textContaining('left today'), findsNothing);
  });

  testWidgets('the handle drags the sheet over the header', (tester) async {
    await pumpHomeScreen(tester);
    final sheetTop = tester.getTopLeft(find.byType(NotchedSheet));

    await tester.dragFrom(
      sheetTop + const Offset(393 / 2, 3),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.byType(NotchedSheet)).dy, 0);
  });

  testWidgets('amounts line up on the right', (tester) async {
    transferHistoryClient.transfers = [
      for (final amountInUgnot in [1, 2000000])
        Transfer(
          counterpartyAddress: _recipientAddress,
          amountInUgnot: amountInUgnot,
          isReceived: false,
          confirmedAt: DateTime.now(),
        ),
    ];
    await pumpHomeScreen(tester);

    expect(
      tester.getTopRight(find.text('-2 GNOT')).dx,
      tester.getTopRight(find.text('-0.000001 GNOT')).dx,
    );
  });

  testWidgets('Send Again fills in the recipient', (tester) async {
    transferHistoryClient.transfers = [
      Transfer(
        counterpartyAddress: _recipientAddress,
        amountInUgnot: 1500000,
        isReceived: false,
        confirmedAt: DateTime.now(),
      ),
    ];
    await pumpHomeScreen(tester);
    expect(find.text('-1.5 GNOT'), findsOneWidget);

    await tester.tap(find.byTooltip('Send to $_recipientAddress'));
    await tester.pumpAndSettle();

    expect(find.text(_recipientAddress), findsOneWidget);
    expect(find.text('Review'), findsOneWidget);
  });

  testWidgets('a scanned address opens a send once', (tester) async {
    final scanner = FakeMobileScannerPlatform();
    MobileScannerPlatform.instance = scanner;
    await pumpHomeScreen(tester);
    await tester.tap(find.byTooltip('Scan an address to send to'));
    await tester.pumpAndSettle();

    scanner.detectCode('https://gno.land');
    await tester.pumpAndSettle();
    expect(find.textContaining('does not hold a gno.land'), findsOneWidget);

    // The camera keeps reporting a code it sees.
    scanner
      ..detectCode(_recipientAddress)
      ..detectCode(_recipientAddress);
    await tester.pumpAndSettle();
    expect(find.text(_recipientAddress), findsOneWidget);
    expect(find.text('Review'), findsOneWidget);
    // The scanner stops the camera outside the test's fake clock.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(scanner.isRunning, isFalse);
  });

  testWidgets('scanning without camera access says what to do', (tester) async {
    MobileScannerPlatform.instance = FakeMobileScannerPlatform()
      ..startFailure = const MobileScannerException(
        errorCode: MobileScannerErrorCode.permissionDenied,
      );
    await pumpHomeScreen(tester);

    await tester.tap(find.byTooltip('Scan an address to send to'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Allow it in Settings'), findsOneWidget);
  });

  testWidgets('notifications list transfers both ways', (tester) async {
    transferHistoryClient.transfers = [
      for (final isReceived in [true, false])
        Transfer(
          counterpartyAddress: _recipientAddress,
          amountInUgnot: 2000000,
          isReceived: isReceived,
          confirmedAt: DateTime.now().subtract(const Duration(hours: 3)),
        ),
    ];
    await pumpHomeScreen(tester);
    expect(find.text('+2 GNOT'), findsOneWidget);
    expect(find.text('-2 GNOT'), findsOneWidget);

    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();

    expect(find.text('You received 2 GNOT'), findsOneWidget);
    expect(find.text('From g1us84…njlj · 3h ago'), findsOneWidget);
    expect(find.text('You sent 2 GNOT'), findsOneWidget);
    expect(find.text('To g1us84…njlj · 3h ago'), findsOneWidget);
  });

  testWidgets('says when the activity cannot be loaded, then retries', (
    tester,
  ) async {
    transferHistoryClient.nextRequestFailure = const TransferHistoryException(
      'offline',
    );
    await pumpHomeScreen(tester);
    expect(find.textContaining('Could not load your activity'), findsOneWidget);

    await tester.fling(
      find.text('Recent Activity'),
      const Offset(0, 300),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.text('No activity yet.'), findsOneWidget);
  });

  testWidgets('a send shows in the activity once the user is back', (
    tester,
  ) async {
    transferHistoryClient.transfers = [
      Transfer(
        counterpartyAddress: _recipientAddress,
        amountInUgnot: 1500000,
        isReceived: false,
        confirmedAt: DateTime.now(),
      ),
    ];
    await pumpHomeScreen(tester);
    await tester.tap(find.byTooltip('Send to $_recipientAddress'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '2');
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text(testAddress), findsOneWidget);
    await tester.tap(find.text('Approve and send'));
    await tester.pumpAndSettle();
    expect(find.text('Sent'), findsOneWidget);
    expect(seedStore.promptReasons, ['Send 2 GNOT']);

    transferHistoryClient.transfers = [
      Transfer(
        counterpartyAddress: _recipientAddress,
        amountInUgnot: 2000000,
        isReceived: false,
        confirmedAt: DateTime.now(),
      ),
    ];
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(find.text('-2 GNOT'), findsOneWidget);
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

    expect(find.text('Recent Activity'), findsOneWidget);
    expect(publicKeyStorage.savedPublicKey, isNotNull);
  });
}
