import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nowt_store/nowt_store.dart';
import 'package:nowt_store/nowt_store_method_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final platform = MethodChannelNowtStore();
  const channel = MethodChannel('nowt_store');
  final testSeed = Uint8List.fromList(List.generate(32, (index) => index + 1));
  late List<MethodCall> receivedMethodCalls;

  // Answers every call with [nativeReply], or throws it if it is a
  // PlatformException.
  void answerNativeCallsWith(Object? nativeReply) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (methodCall) async {
          receivedMethodCalls.add(methodCall);
          if (nativeReply is PlatformException) throw nativeReply;
          return nativeReply;
        });
  }

  setUp(() => receivedMethodCalls = []);

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('hasStoredSeed returns the native answer', () async {
    answerNativeCallsWith(true);

    expect(await platform.hasStoredSeed(), isTrue);
    expect(receivedMethodCalls.single.method, 'hasStoredSeed');
  });

  test('storeSeed sends the seed and prompt reason', () async {
    answerNativeCallsWith(null);

    await platform.storeSeed(testSeed, promptReason: 'Protect your wallet');

    expect(receivedMethodCalls.single.method, 'storeSeed');
    expect(receivedMethodCalls.single.arguments, {
      'seed': testSeed,
      'promptReason': 'Protect your wallet',
    });
  });

  test('readSeed returns a seed the caller can zero', () async {
    // On a device the engine delivers replies in read-only buffers, so the
    // decoded seed is a read-only view unless readSeed copies it.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          channel.name,
          (_) async => channel.codec
              .encodeSuccessEnvelope(testSeed)
              .asUnmodifiableView(),
        );

    final seed = await platform.readSeed(promptReason: 'Approve send');
    seed.fillRange(0, seed.length, 0);

    expect(seed, everyElement(0));
  });

  test('readSeed sends the prompt reason and returns the seed', () async {
    answerNativeCallsWith(testSeed);

    expect(await platform.readSeed(promptReason: 'Approve send'), testSeed);
    expect(receivedMethodCalls.single.method, 'readSeed');
    expect(receivedMethodCalls.single.arguments, {
      'promptReason': 'Approve send',
    });
  });

  test('wipeSeed calls the native side', () async {
    answerNativeCallsWith(null);

    await platform.wipeSeed();

    expect(receivedMethodCalls.single.method, 'wipeSeed');
  });

  group('turns native error codes into typed exceptions', () {
    final exceptionTypesByErrorCode = <String, TypeMatcher<Exception>>{
      'biometricCancelled': isA<BiometricCancelledException>(),
      'biometricUnavailable': isA<BiometricUnavailableException>(),
      'seedInvalidated': isA<SeedInvalidatedException>(),
      'seedNotFound': isA<SeedNotFoundException>(),
      'seedAlreadyStored': isA<SeedAlreadyStoredException>(),
    };
    for (final MapEntry(key: errorCode, value: exceptionType)
        in exceptionTypesByErrorCode.entries) {
      test(errorCode, () {
        answerNativeCallsWith(PlatformException(code: errorCode));

        expect(
          platform.readSeed(promptReason: 'Approve send'),
          throwsA(exceptionType),
        );
      });
    }

    test('and passes unknown codes through', () {
      answerNativeCallsWith(PlatformException(code: 'keystoreFailure'));

      expect(
        platform.readSeed(promptReason: 'Approve send'),
        throwsA(
          isA<PlatformException>().having(
            (exception) => exception.code,
            'code',
            'keystoreFailure',
          ),
        ),
      );
    });
  });
}
