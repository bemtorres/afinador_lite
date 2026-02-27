import 'package:flutter_test/flutter_test.dart';

import 'package:afinador_lite/main.dart';

void main() {
  testWidgets('App start smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const TunerApp());

    // Verify that the title is present.
    expect(find.text('Afinador Lite'), findsWidgets);
  });
}
