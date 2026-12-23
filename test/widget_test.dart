import 'package:flutter_test/flutter_test.dart';
import 'package:jom_jalan/main.dart';

void main() {
  testWidgets('JomJalan smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const JomJalanApp());
    expect(find.text('JomJalan'), findsNothing);
  });
}