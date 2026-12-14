import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:nowt_store/nowt_store.dart';
import 'package:wallet/app/app.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/core/network/indexer_query.dart';
import 'package:wallet/features/gnot_price/models/gnot_price.dart';
import 'package:wallet/features/gnot_price/widgets/gnot_price_summary.dart';
import 'package:wallet/features/home/widgets/notched_sheet.dart';
import 'package:wallet/features/home/widgets/send_again_grid.dart';
import 'package:wallet/features/receive/widgets/address_qr_code.dart';
import 'package:wallet/features/transfers/models/gnot_account.dart';
import 'package:wallet/features/transfers/models/transfer.dart';
import 'package:wallet/features/transfers/widgets/transfer_row.dart';
import 'package:wallet/features/wallet_setup/widgets/launch_intro.dart';

import '../../fakes.dart';
import '../../fixtures/test_account.dart';

const _recipientAddress = 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj';
const _friendAddress = 'g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg';

void main() {
  late FakeGnoRpcClient rpcClient;
  late FakeTransferHistoryClient transferHistoryClient;
  late FakeGuardedVaultClient guardedVaultClient;
  late FakeGnotPriceClient priceClient;
  late FakeGnotPriceStorage priceStorage;
  late FakeNowtStore seedStore;
  late FakePublicKeyStorage publicKeyStorage;
  late FakeBackupRecordStorage backupRecordStorage;
  late FakeBackupFilePicker backupFilePicker;
  String? clipboardText;

  setUp(() {
    seedStore = FakeNowtStore()..storedSeed = deriveTestSeed();
    publicKeyStorage = FakePublicKeyStorage()
      ..savedPublicKey = deriveTestPublicKey();
    backupRecordStorage = FakeBackupRecordStorage()
      ..backedUpAddress = testAddress;
    backupFilePicker = FakeBackupFilePicker();
    rpcClient = FakeGnoRpcClient();
    transferHistoryClient = FakeTransferHistoryClient();
    guardedVaultClient = FakeGuardedVaultClient();
    priceClient = FakeGnotPriceClient();
    priceStorage = FakeGnotPriceStorage();
    clipboardText = null;
  });

  Future<void> pumpHomeScreen(
    WidgetTester tester, {
    Size phoneSize = const Size(393, 852),
    bool isMotionReduced = true,
  }) async {
    // The onboarding's drawings loop, so they would never settle.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: isMotionReduced);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.view
      ..physicalSize = phoneSize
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
          backupRecordStorageProvider.overrideWithValue(backupRecordStorage),
          backupFilePickerProvider.overrideWithValue(backupFilePicker),
          rpcClientProvider.overrideWithValue(rpcClient),
          transferHistoryClientProvider.overrideWithValue(
            transferHistoryClient,
          ),
          guardedVaultClientProvider.overrideWithValue(guardedVaultClient),
          gnotPriceClientProvider.overrideWithValue(priceClient),
          gnotPriceStorageProvider.overrideWithValue(priceStorage),
        ],
        child: const GnowtWalletApp(),
      ),
    );
    if (isMotionReduced) await tester.pumpAndSettle();
  }

  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('Request shows the address as a QR code and copies it', (
    tester,
  ) async {
    await pumpHomeScreen(tester);

    await tester.tap(find.text('Request'));
    await tester.pumpAndSettle();
    expect(find.text(testAddress), findsOneWidget);
    expect(
      tester.widget<AddressQrCode>(find.byType(AddressQrCode)).address,
      testAddress,
    );
    await tester.tap(find.text('Copy address'));
    await tester.pumpAndSettle();

    expect(clipboardText, testAddress);
    expect(find.text('Address copied'), findsOneWidget);
  });

  Future<void> swipeToVault(WidgetTester tester) async {
    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();
  }

  testWidgets('swiping the card switches between wallet and vault', (
    tester,
  ) async {
    rpcClient
      ..balances = [Coin(denomination: 'ugnot', amount: BigInt.from(12329200))]
      ..vault = (balanceInUgnot: 3500000, remainingDailyLimitInUgnot: 7500000);
    transferHistoryClient
      ..transfers = [
        Transfer(
          counterpartyAddress: testAddress,
          counterpartyAccount: GnotAccount.vault,
          amountInUgnot: 4000000,
          isReceived: false,
          confirmedAt: DateTime.now(),
        ),
      ]
      ..vaultTransfers = [
        Transfer(
          counterpartyAddress: _recipientAddress,
          amountInUgnot: 500000,
          isReceived: false,
          confirmedAt: DateTime.now(),
        ),
      ];
    await pumpHomeScreen(tester);
    expect(find.text('12.3292', findRichText: true), findsOneWidget);
    expect(find.text('Request'), findsOneWidget);
    expect(find.text('Your vault'), findsOneWidget);
    expect(find.textContaining('left to send today'), findsNothing);

    await swipeToVault(tester);
    expect(find.text('3.5', findRichText: true), findsOneWidget);
    expect(find.text('7.5 GNOT left to send today'), findsOneWidget);
    expect(find.text('Request'), findsNothing);
    expect(find.text('Add'), findsOneWidget);
    expect(find.text('-0.5 GNOT'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Request'), findsOneWidget);
  });

  group('the GNOT price', () {
    GnotPrice buildPrice({
      double priceInUsd = 0.0367,
      double dayChangeInPercent = -13.27,
      Duration age = Duration.zero,
    }) => GnotPrice(
      priceInUsd: priceInUsd,
      dayChangeInPercent: dayChangeInPercent,
      updatedAt: DateTime.now().subtract(age),
    );

    Future<void> waitForNextPriceCheck(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
    }

    testWidgets('shows with its change in a day and is stored', (tester) async {
      priceClient.price = buildPrice();
      await pumpHomeScreen(tester);

      expect(find.text(r'$0.0367'), findsOneWidget);
      expect(find.text('-13.3% in 24h'), findsOneWidget);
      expect(priceStorage.savedPrice, priceClient.price);
      expect(
        tester.getSize(find.byType(GnotPriceSummary)).height,
        tester.getSize(find.byType(SendAgainGrid)).height,
      );
    });

    testWidgets('follows the market while the app is open', (tester) async {
      priceClient.price = buildPrice();
      await pumpHomeScreen(tester);

      priceClient.price = buildPrice(priceInUsd: 1.5, dayChangeInPercent: 4);
      await waitForNextPriceCheck(tester);

      expect(find.text(r'$1.50'), findsOneWidget);
      expect(find.text('+4.0% in 24h'), findsOneWidget);
      expect(priceStorage.savedPrice, priceClient.price);
    });

    testWidgets('shows the stored one with its age when none can be read', (
      tester,
    ) async {
      final storedPrice = buildPrice(age: const Duration(hours: 3));
      priceStorage.savedPrice = storedPrice;
      await pumpHomeScreen(tester);
      expect(find.text(r'$0.0367'), findsOneWidget);
      expect(find.text('Updated 3h ago'), findsOneWidget);
      expect(find.textContaining('in 24h'), findsNothing);
      expect(priceStorage.savedPrice, storedPrice);

      priceClient.price = buildPrice(priceInUsd: 0.04);
      await waitForNextPriceCheck(tester);
      expect(find.text(r'$0.0400'), findsOneWidget);
      expect(find.textContaining('Updated'), findsNothing);
    });

    testWidgets('shows its age when the service stops updating it', (
      tester,
    ) async {
      priceClient.price = buildPrice(age: const Duration(hours: 5));
      await pumpHomeScreen(tester);

      expect(find.text('Updated 5h ago'), findsOneWidget);
    });

    testWidgets('says when there has never been one', (tester) async {
      await pumpHomeScreen(tester);

      expect(find.text('Not available'), findsOneWidget);
    });

    testWidgets('is not read in the background', (tester) async {
      await pumpHomeScreen(tester);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      final requestCount = priceClient.requestCount;
      await tester.pump(const Duration(minutes: 5));
      expect(priceClient.requestCount, requestCount);

      priceClient.price = buildPrice();
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text(r'$0.0367'), findsOneWidget);
    });

    testWidgets('fits a small phone with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      priceStorage.savedPrice = buildPrice(age: const Duration(days: 12));
      await pumpHomeScreen(tester, phoneSize: const Size(320, 568));

      expect(find.text('Updated 12 days ago'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('while the app is open', () {
    void receiveGnot() {
      rpcClient.balances = [
        Coin(denomination: 'ugnot', amount: BigInt.from(8000000)),
      ];
      transferHistoryClient.transfers = [
        Transfer(
          counterpartyAddress: _recipientAddress,
          amountInUgnot: 3000000,
          isReceived: true,
          confirmedAt: DateTime.now(),
        ),
      ];
    }

    Future<void> waitForNextCheck(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }

    testWidgets('GNOT that arrives shows up by itself', (tester) async {
      await pumpHomeScreen(tester);
      expect(find.text('5', findRichText: true), findsOneWidget);

      receiveGnot();
      await waitForNextCheck(tester);

      expect(find.text('8', findRichText: true), findsOneWidget);
      expect(find.text('+3 GNOT'), findsOneWidget);
    });

    testWidgets('a transfer the indexer lists late still shows up', (
      tester,
    ) async {
      await pumpHomeScreen(tester);

      receiveGnot();
      final lateTransfers = transferHistoryClient.transfers;
      transferHistoryClient.transfers = [];
      await waitForNextCheck(tester);
      expect(find.text('8', findRichText: true), findsOneWidget);
      expect(find.text('+3 GNOT'), findsNothing);

      transferHistoryClient.transfers = lateTransfers;
      await waitForNextCheck(tester);
      expect(find.text('+3 GNOT'), findsOneWidget);
    });

    testWidgets('a failed check keeps the balance, and the next one works', (
      tester,
    ) async {
      await pumpHomeScreen(tester);

      rpcClient.nextRequestFailure = const RpcRequestException('502');
      receiveGnot();
      await waitForNextCheck(tester);
      expect(find.text('5', findRichText: true), findsOneWidget);

      await waitForNextCheck(tester);
      expect(find.text('8', findRichText: true), findsOneWidget);
    });

    testWidgets('a balance that could not be read recovers by itself', (
      tester,
    ) async {
      rpcClient.nextRequestFailure = const RpcRequestException('502');
      await pumpHomeScreen(tester);
      expect(find.textContaining('Could not reach onyx-1'), findsOneWidget);

      await waitForNextCheck(tester);
      expect(find.text('5', findRichText: true), findsOneWidget);
    });

    testWidgets('a failed reload keeps the last balance and flags it', (
      tester,
    ) async {
      await pumpHomeScreen(tester);

      rpcClient.nextRequestFailure = const RpcRequestException('502');
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('5', findRichText: true), findsOneWidget);
      expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);

      await waitForNextCheck(tester);
      expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
    });

    testWidgets('checks stop in the background and catch up on return', (
      tester,
    ) async {
      await pumpHomeScreen(tester);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);

      // Only a check would use up the failure.
      const unusedFailure = RpcRequestException('502');
      rpcClient.nextRequestFailure = unusedFailure;
      await tester.pump(const Duration(minutes: 1));
      expect(rpcClient.nextRequestFailure, unusedFailure);

      rpcClient.nextRequestFailure = null;
      receiveGnot();
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('8', findRichText: true), findsOneWidget);
    });
  });

  testWidgets('the arrows on the cards switch between them', (tester) async {
    await pumpHomeScreen(tester);

    await tester.tap(find.byTooltip('Go to your vault'));
    await tester.pumpAndSettle();
    expect(find.text('Add'), findsOneWidget);

    await tester.tap(find.byTooltip('Go to your wallet'));
    await tester.pumpAndSettle();
    expect(find.text('Request'), findsOneWidget);
  });

  testWidgets('the vault card sends from the vault', (tester) async {
    rpcClient.vault = (
      balanceInUgnot: 3000000,
      remainingDailyLimitInUgnot: 7500000,
    );
    await pumpHomeScreen(tester);
    await swipeToVault(tester);
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(find.text('Send from your vault'), findsOneWidget);
    expect(
      find.text('3 GNOT in your vault, 7.5 GNOT left to send today'),
      findsOneWidget,
    );

    await tester.tap(find.text('My wallet'));
    await tester.enterText(find.byType(TextField).last, '2');
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text(testAddress), findsOneWidget);
    expect(find.text('Your vault'), findsOneWidget);
    expect(find.text('5.5 GNOT'), findsOneWidget);
    await scrollTo(tester, find.text('Approve and send'));
    await tester.tap(find.text('Approve and send'));
    await tester.pumpAndSettle();

    expect(find.text('Sent'), findsOneWidget);
    expect(seedStore.promptReasons, ['Send 2 GNOT from your vault']);
  });

  group('a payment above the daily limit', () {
    PendingVaultWithdrawal createPendingWithdrawal() => PendingVaultWithdrawal(
      id: 1,
      recipientAddress: _recipientAddress,
      amountInUgnot: 4000000,
      requestedAt: DateTime.now().toUtc(),
    );
    VaultGuardianship guardedBy(
      String guardianAddress, {
      bool isRequestWaiting = false,
    }) => VaultGuardianship(
      guardianAddress: guardianAddress,
      dailyLimitInUgnot: 2000000,
      pendingWithdrawals: [if (isRequestWaiting) createPendingWithdrawal()],
    );

    // Past the next check for requests, and the reload it can start.
    Future<void> waitForRequestCheck(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();
    }

    testWidgets('asks the guardian, then shows once it is paid', (
      tester,
    ) async {
      rpcClient
        ..vault = (
          balanceInUgnot: 9000000,
          remainingDailyLimitInUgnot: 2000000,
        )
        ..guardianshipsByOwner = {testAddress: guardedBy(_friendAddress)};
      await pumpHomeScreen(tester);
      await swipeToVault(tester);
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(find.text('Ask your guardian'), findsNothing);
      await tester.enterText(find.byType(TextField).first, _recipientAddress);
      await tester.enterText(find.byType(TextField).last, '4');
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.textContaining('past your daily limit of 2 GNOT'),
        ),
        findsOneWidget,
      );

      // The toast leaves the button it points to free.
      await tester.tap(find.text('Ask your guardian'));
      await tester.pumpAndSettle();
      expect(find.text('You ask to send'), findsOneWidget);
      expect(find.text(_friendAddress), findsOneWidget);
      await scrollTo(tester, find.text('Approve and ask'));
      await tester.tap(find.text('Approve and ask'));
      await tester.pumpAndSettle();
      expect(find.text('Asked'), findsOneWidget);
      expect(find.text('Sent'), findsNothing);

      rpcClient.guardianshipsByOwner = {
        testAddress: guardedBy(_friendAddress, isRequestWaiting: true),
      };
      await scrollTo(tester, find.text('Done'));
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Waiting for your guardian'), findsOneWidget);
      expect(find.text('9', findRichText: true), findsOneWidget);

      // The guardian approves: the vault pays, the wallet stays as it was.
      rpcClient
        ..guardianshipsByOwner = {testAddress: guardedBy(_friendAddress)}
        ..vault = (
          balanceInUgnot: 5000000,
          remainingDailyLimitInUgnot: 2000000,
        );
      await waitForRequestCheck(tester);

      expect(find.text('Waiting for your guardian'), findsNothing);
      expect(find.text('9', findRichText: true), findsNothing);
    });

    testWidgets('reaches the guardian by itself, who approves it', (
      tester,
    ) async {
      await pumpHomeScreen(tester);
      guardedVaultClient.ownerAddresses = {_friendAddress};
      rpcClient.guardianshipsByOwner = {
        _friendAddress: guardedBy(testAddress),
      };
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.text('Approve 4 GNOT?'), findsNothing);

      rpcClient.guardianshipsByOwner = {
        _friendAddress: guardedBy(testAddress, isRequestWaiting: true),
      };
      await waitForRequestCheck(tester);
      expect(find.text('Approve 4 GNOT?'), findsOneWidget);
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve 4 GNOT?'));
      await tester.pumpAndSettle();
      expect(find.text(_recipientAddress), findsOneWidget);
      expect(find.text('The vault of $_friendAddress'), findsOneWidget);
      expect(find.textContaining('Call them'), findsOneWidget);
      expect(seedStore.promptReasons, isEmpty);

      await scrollTo(tester, find.text('Approve payment'));
      await tester.tap(find.text('Approve payment'));
      await tester.pumpAndSettle();
      expect(find.text('Approved'), findsOneWidget);

      rpcClient.guardianshipsByOwner = {
        _friendAddress: guardedBy(testAddress),
      };
      await scrollTo(tester, find.text('Done'));
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Approve 4 GNOT?'), findsNothing);
    });

    testWidgets('fits a small phone with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      guardedVaultClient.ownerAddresses = {_friendAddress};
      rpcClient.guardianshipsByOwner = {
        testAddress: guardedBy(_friendAddress, isRequestWaiting: true),
        _friendAddress: guardedBy(testAddress, isRequestWaiting: true),
      };
      await pumpHomeScreen(tester, phoneSize: const Size(320, 568));

      await scrollTo(tester, find.text('Waiting for your guardian'));
      await tester.tap(find.text('Waiting for your guardian'));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.text('Cancel request'));
      await tester.tap(find.text('Cancel request'));
      await tester.pumpAndSettle();

      expect(find.text('Cancelled'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('the vault card adds GNOT from the wallet', (tester) async {
    await pumpHomeScreen(tester);
    await swipeToVault(tester);
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('5 GNOT in your wallet'), findsOneWidget);
    expect(find.text('Recipient address'), findsNothing);

    await tester.enterText(find.byType(TextField), '2');
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text('You add'), findsOneWidget);
    await scrollTo(tester, find.text('Approve and add'));
    await tester.tap(find.text('Approve and add'));
    await tester.pumpAndSettle();

    expect(find.text('Added'), findsOneWidget);
    expect(seedStore.promptReasons, ['Add 2 GNOT to your vault']);
  });

  testWidgets('without a vault the wallet works and raises no alert', (
    tester,
  ) async {
    rpcClient.vault = null;
    await pumpHomeScreen(tester);
    expect(find.textContaining('vault'), findsNothing);

    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Needs your attention'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(find.text('Recipient address'), findsOneWidget);
  });

  testWidgets('says when onyx-1 cannot be reached', (tester) async {
    rpcClient.nextRequestFailure = const RpcRequestException('offline');
    await pumpHomeScreen(tester);

    expect(find.textContaining('Could not reach onyx-1'), findsOneWidget);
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

  testWidgets('the send screen scans a recipient and keeps the amount', (
    tester,
  ) async {
    final scanner = FakeMobileScannerPlatform();
    MobileScannerPlatform.instance = scanner;
    await pumpHomeScreen(tester);
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(find.text('5 GNOT in your wallet'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '2');

    await tester.tap(find.byTooltip('Scan the address'));
    await tester.pumpAndSettle();
    scanner.detectCode(_recipientAddress);
    await tester.pumpAndSettle();

    expect(find.text(_recipientAddress), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    // The scanner stops the camera outside the test's fake clock.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  });

  testWidgets('send and receive fit a small phone with large text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpHomeScreen(tester, phoneSize: const Size(320, 568));
    await tester.tap(find.text('Request'));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Copy address'));
    expect(find.text('Copy address').hitTestable(), findsOneWidget);
    await scrollTo(tester, find.byType(BackButton));
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '2.123456');
    await tester.enterText(find.byType(TextField).first, _recipientAddress);
    // Typing scrolls to the cursor first.
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Review'));
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Approve and send'));
    expect(find.text('Approve and send').hitTestable(), findsOneWidget);
  });

  testWidgets('each failed review shows its error again as a toast', (
    tester,
  ) async {
    await pumpHomeScreen(tester);
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    final toast = find.widgetWithText(
      SnackBar,
      'Enter a valid g1 address. Check it for typos.',
    );

    for (var attempt = 0; attempt < 2; attempt++) {
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(toast, findsOneWidget);

      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(toast, findsNothing);
    }
  });

  testWidgets('a send that may have gone through stays on screen', (
    tester,
  ) async {
    rpcClient.isConfirmationSlow = true;
    await pumpHomeScreen(tester);
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, _recipientAddress);
    await tester.enterText(find.byType(TextField).last, '2');
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Approve and send'));
    await tester.tap(find.text('Approve and send'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();

    expect(find.textContaining('look up transaction AB01'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a cancelled approval says so and can be retried', (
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
    seedStore.nextPromptFailure = const BiometricCancelledException();
    await pumpHomeScreen(tester);
    await tester.tap(find.byTooltip('Send to $_recipientAddress'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '2');
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Approve and send'));
    await tester.tap(find.text('Approve and send'));
    await tester.pumpAndSettle();

    expect(find.textContaining('approval was cancelled'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    await scrollTo(tester, find.text('Approve and send'));
    await tester.tap(find.text('Approve and send'));
    await tester.pumpAndSettle();
    expect(find.text('Sent'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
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
    transferHistoryClient.nextRequestFailure = const IndexerException(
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
    expect(find.text('2 GNOT'), findsOneWidget);
    expect(find.text('2.001078 GNOT'), findsOneWidget);
    await scrollTo(tester, find.text('Approve and send'));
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

  testWidgets('creates a wallet in one tap and opens home', (tester) async {
    seedStore.storedSeed = null;
    publicKeyStorage.savedPublicKey = null;
    rpcClient
      ..balances = []
      ..vault = null;
    await pumpHomeScreen(tester);
    expect(find.textContaining('Without a backup'), findsOneWidget);

    await tester.tap(find.text('Create wallet'));
    await tester.pumpAndSettle();

    expect(find.text('Recent Activity'), findsOneWidget);
  });

  testWidgets('the launch intro gives way to the onboarding', (tester) async {
    seedStore.storedSeed = null;
    await pumpHomeScreen(tester, isMotionReduced: false);
    await tester.pump();
    expect(find.byType(LaunchIntro), findsOneWidget);
    await tester.tap(find.text('Create wallet'), warnIfMissed: false);
    expect(seedStore.promptReasons, isEmpty);

    // Its clock starts on the frame after the one that shows it, and it
    // ends on the first frame past its duration.
    await tester.pump();
    await tester.pump(launchIntroDuration + const Duration(milliseconds: 16));

    expect(find.byType(LaunchIntro), findsNothing);
    expect(find.textContaining('ready in one tap'), findsOneWidget);
  });

  for (final (screen, size) in [
    ('a small phone', const Size(320, 568)),
    ('a tablet', const Size(820, 1180)),
    ('a tablet on its side', const Size(1180, 820)),
  ]) {
    testWidgets('the onboarding fits $screen with large text', (tester) async {
      seedStore.storedSeed = null;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpHomeScreen(tester, phoneSize: size);

      for (final title in [
        'ready in one tap',
        'Nothing moves',
        'A daily limit',
      ]) {
        expect(find.textContaining(title), findsOneWidget);
        expect(find.text('Create wallet').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.drag(find.byType(PageView), Offset(-size.width * 0.7, 0));
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets('imports a wallet, then opens home', (tester) async {
    seedStore.storedSeed = null;
    publicKeyStorage.savedPublicKey = null;
    await pumpHomeScreen(tester);

    await tester.tap(find.text('I already have a wallet'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), testMnemonic);
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();

    expect(find.text('Recent Activity'), findsOneWidget);
    expect(publicKeyStorage.savedPublicKey, deriveTestPublicKey());
  });

  // Making the backup's key runs in an isolate, which needs real time.
  Future<void> pumpUntilFound(WidgetTester tester, Finder finder) async {
    for (var attempt = 0; attempt < 200 && !tester.any(finder); attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(finder, findsOneWidget);
  }

  testWidgets('backs up the wallet, and restores it on a new phone', (
    tester,
  ) async {
    backupRecordStorage.backedUpAddress = null;
    await pumpHomeScreen(tester);
    await scrollTo(tester, find.text('Back up your wallet'));
    await tester.tap(find.text('Back up your wallet'));
    await tester.pumpAndSettle();

    for (final field in [0, 1]) {
      await tester.enterText(find.byType(TextField).at(field), 'TEST ONLY key');
    }
    await scrollTo(tester, find.text('Back up'));
    await tester.tap(find.text('Back up'));
    await pumpUntilFound(tester, find.text('Backup saved'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Back up your wallet'), findsNothing);
    expect(backupRecordStorage.backedUpAddress, testAddress);

    seedStore.storedSeed = null;
    publicKeyStorage.savedPublicKey = null;
    await tester.pumpWidget(const SizedBox());
    await pumpHomeScreen(tester);
    await tester.tap(find.text('I already have a wallet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore from a backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose backup file'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).hitTestable(),
      'TEST ONLY key',
    );
    await tester.tap(find.text('Restore'));
    await pumpUntilFound(tester, find.text('Recent Activity'));

    expect(seedStore.storedSeed, deriveTestSeed());
  });

  testWidgets('a backed up wallet can be backed up again', (tester) async {
    await pumpHomeScreen(tester);
    expect(find.text('Back up your wallet'), findsNothing);

    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wallet backup'));
    await tester.pumpAndSettle();

    expect(find.text('Backup password'), findsOneWidget);
    // Shown or hidden, the keyboard must not change what the user types, or
    // the password they know would not open the backup.
    await tester.tap(find.byTooltip('Show password').first);
    await tester.pumpAndSettle();
    final passwordField = tester.widget<TextField>(
      find.byType(TextField).first,
    );
    expect(passwordField.obscureText, isFalse);
    expect(passwordField.smartDashesType, SmartDashesType.disabled);
    expect(passwordField.smartQuotesType, SmartQuotesType.disabled);
  });

  testWidgets('deletes a locked wallet only once confirmed', (tester) async {
    publicKeyStorage.savedPublicKey = null;
    await pumpHomeScreen(tester);
    expect(find.text('Unlock wallet'), findsOneWidget);
    expect(find.text('Create wallet'), findsNothing);

    await tester.tap(find.text('Delete it and start over'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep it'));
    await tester.pumpAndSettle();
    expect(seedStore.storedSeed, isNotNull);

    await tester.tap(find.text('Delete it and start over'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(seedStore.storedSeed, isNull);
    expect(find.text('Create wallet'), findsOneWidget);
  });

  group('deleting the wallet from the More screen', () {
    Future<void> openWalletDeletion(WidgetTester tester) async {
      await pumpHomeScreen(tester);
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete wallet from this phone'));
      await tester.pumpAndSettle();
    }

    Future<void> tapDelete(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(FilledButton, 'Delete wallet'));
      await tester.pumpAndSettle();
    }

    // A list builds an item only once it is near the screen.
    Future<void> scrollToLazyItem(WidgetTester tester, Finder finder) async {
      await tester.scrollUntilVisible(
        finder,
        100,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .last,
      );
      await scrollTo(tester, finder);
    }

    testWidgets('needs the user to agree first, then starts over', (
      tester,
    ) async {
      await openWalletDeletion(tester);
      expect(find.textContaining('your backup file'), findsOneWidget);
      expect(find.text('Back up your wallet'), findsNothing);

      await tapDelete(tester);
      expect(seedStore.storedSeed, isNotNull);

      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tapDelete(tester);
      expect(seedStore.storedSeed, isNull);
      expect(publicKeyStorage.savedPublicKey, isNull);
      expect(backupRecordStorage.backedUpAddress, isNull);

      await tester.tap(find.text('Create wallet'));
      await tester.pumpAndSettle();
      final newAddress = deriveAddressFromPublicKey(
        publicKeyStorage.savedPublicKey!,
      );
      expect(newAddress, isNot(testAddress));
      expect(find.text(shortenAddress(newAddress)), findsOneWidget);
      expect(find.text(shortenAddress(testAddress)), findsNothing);
      expect(find.text('Back up your wallet'), findsOneWidget);
    });

    testWidgets('warns that a wallet without a backup can be lost', (
      tester,
    ) async {
      backupRecordStorage.backedUpAddress = null;
      await openWalletDeletion(tester);

      expect(find.textContaining('has no backup'), findsOneWidget);
      await tester.tap(find.text('Back up your wallet'));
      await tester.pumpAndSettle();
      expect(find.text('Backup password'), findsOneWidget);
    });

    testWidgets('keeps the wallet and says so when deleting fails', (
      tester,
    ) async {
      await openWalletDeletion(tester);
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();

      seedStore.nextWipeFailure = PlatformException(code: 'keychain');
      await tapDelete(tester);
      expect(find.textContaining('could not be deleted'), findsOneWidget);
      expect(seedStore.storedSeed, isNotNull);

      await tapDelete(tester);
      expect(seedStore.storedSeed, isNull);
      expect(find.text('Create wallet').hitTestable(), findsOneWidget);
    });

    testWidgets('fits a small phone with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      backupRecordStorage.backedUpAddress = null;
      await pumpHomeScreen(tester, phoneSize: const Size(320, 568));
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await scrollToLazyItem(
        tester,
        find.text('Delete wallet from this phone'),
      );
      await tester.tap(find.text('Delete wallet from this phone'));
      await tester.pumpAndSettle();
      await scrollToLazyItem(tester, find.byType(Checkbox));
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      final deleteButton = find.widgetWithText(FilledButton, 'Delete wallet');
      await scrollToLazyItem(tester, deleteButton);
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      expect(seedStore.storedSeed, isNull);
    });
  });

  testWidgets('the vault card opens a vault with a chosen limit', (
    tester,
  ) async {
    rpcClient.vault = null;
    await pumpHomeScreen(tester);

    await swipeToVault(tester);
    expect(find.text('Not open yet'), findsOneWidget);
    expect(find.text('Send'), findsNothing);
    await tester.tap(find.text('Open a vault'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('50'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      '50',
    );
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '25');
    await scrollTo(tester, find.text('Review'));
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text('Open a vault'), findsOneWidget);
    expect(find.text('Approve and open'), findsNothing);
    await scrollTo(tester, find.byType(TextField).last);
    await tester.enterText(find.byType(TextField).last, _friendAddress);
    await scrollTo(tester, find.text('Review'));
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text('25 GNOT'), findsOneWidget);
    expect(find.text(_friendAddress), findsOneWidget);
    expect(seedStore.promptReasons, isEmpty);

    await scrollTo(tester, find.text('Approve and open'));
    await tester.tap(find.text('Approve and open'));
    await tester.pumpAndSettle();
    expect(seedStore.promptReasons, [
      'Open your vault, limited to 25 GNOT a day',
    ]);
    rpcClient.vault = (balanceInUgnot: 0, remainingDailyLimitInUgnot: 25000000);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(find.text('25 GNOT left to send today'), findsOneWidget);
    expect(find.text('Add'), findsOneWidget);
  });
}
