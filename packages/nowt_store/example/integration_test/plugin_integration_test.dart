import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nowt_store/nowt_store.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('no seed is stored after a wipe', (tester) async {
    final store = NowtStore();

    await store.wipeSeed();

    expect(await store.hasStoredSeed(), isFalse);
  });
}
