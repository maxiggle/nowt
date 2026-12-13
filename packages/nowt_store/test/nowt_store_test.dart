import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nowt_store/nowt_store.dart';
import 'package:nowt_store/nowt_store_method_channel.dart';
import 'package:nowt_store/nowt_store_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

// Keeps the seed in memory and records every prompt it was asked to show.
class FakeNowtStorePlatform
    with MockPlatformInterfaceMixin
    implements NowtStorePlatform {
  Uint8List? storedSeed;
  final List<String> shownPromptReasons = [];
  Uint8List? lastReadSeed;

  @override
  Future<bool> hasStoredSeed() async => storedSeed != null;

  @override
  Future<void> storeSeed(Uint8List seed, {required String promptReason}) async {
    if (storedSeed != null) throw const SeedAlreadyStoredException();
    shownPromptReasons.add(promptReason);
    storedSeed = Uint8List.fromList(seed);
  }

  @override
  Future<Uint8List> readSeed({required String promptReason}) async {
    final seed = storedSeed;
    if (seed == null) throw const SeedNotFoundException();
    shownPromptReasons.add(promptReason);
    return lastReadSeed = Uint8List.fromList(seed);
  }

  @override
  Future<void> wipeSeed() async => storedSeed = null;
}

void main() {
  final initialPlatform = NowtStorePlatform.instance;
  late FakeNowtStorePlatform fakePlatform;
  final store = NowtStore();
  final testSeed = Uint8List.fromList(List.generate(32, (index) => index + 1));

  setUp(() {
    fakePlatform = FakeNowtStorePlatform();
    NowtStorePlatform.instance = fakePlatform;
  });

  test('$MethodChannelNowtStore is the default instance', () {
    expect(initialPlatform, isInstanceOf<MethodChannelNowtStore>());
  });

  test('reports a seed as stored only between store and wipe', () async {
    expect(await store.hasStoredSeed(), isFalse);

    await store.storeSeed(testSeed, promptReason: 'Protect your wallet');
    expect(await store.hasStoredSeed(), isTrue);

    await store.wipeSeed();
    expect(await store.hasStoredSeed(), isFalse);
  });

  test('refuses to replace a stored seed', () async {
    await store.storeSeed(testSeed, promptReason: 'Protect your wallet');

    expect(
      store.storeSeed(testSeed, promptReason: 'Protect your wallet'),
      throwsA(isA<SeedAlreadyStoredException>()),
    );
  });

  group('useSeed', () {
    setUp(() => fakePlatform.storedSeed = Uint8List.fromList(testSeed));

    test('passes the unlocked seed and returns what the action returns', () {
      expect(
        store.useSeed(
          (seed) async => seed.toList(),
          promptReason: 'Approve send',
        ),
        completion(testSeed),
      );
    });

    test('zeroes the seed once the action completes', () async {
      await store.useSeed((seed) async {}, promptReason: 'Approve send');

      expect(fakePlatform.lastReadSeed, Uint8List(32));
    });

    test('zeroes the seed when the action throws', () async {
      await expectLater(
        store.useSeed(
          (seed) async => throw StateError('signing failed'),
          promptReason: 'Approve send',
        ),
        throwsStateError,
      );

      expect(fakePlatform.lastReadSeed, Uint8List(32));
    });

    test('prompts on every call', () async {
      await store.useSeed((seed) async {}, promptReason: 'Approve send');
      await store.useSeed((seed) async {}, promptReason: 'Approve call');

      expect(fakePlatform.shownPromptReasons, ['Approve send', 'Approve call']);
    });

    test('does not run the action when no seed is stored', () async {
      fakePlatform.storedSeed = null;
      var hasActionRun = false;

      await expectLater(
        store.useSeed(
          (seed) async => hasActionRun = true,
          promptReason: 'Approve send',
        ),
        throwsA(isA<SeedNotFoundException>()),
      );
      expect(hasActionRun, isFalse);
    });
  });
}
