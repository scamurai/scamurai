import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/main.dart';

void main() {
  testWidgets('app starts', (tester) async {
    await tester.pumpWidget(const SafeSmsApp());
    expect(find.text('SafeSMS'), findsOneWidget);
  });
}
