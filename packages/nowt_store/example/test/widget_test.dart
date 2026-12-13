import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nowt_store_example/main.dart';

void main() {
  testWidgets('shows that no seed is stored', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('nowt_store'),
      (methodCall) async => false,
    );

    await tester.pumpWidget(const NowtStoreExampleApp());
    await tester.pumpAndSettle();

    expect(find.text('No seed stored'), findsOneWidget);
  });
}
