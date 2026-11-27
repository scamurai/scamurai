import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/main.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/ui/strings.dart';

void main() {
  testWidgets('app starts on the inbox', (tester) async {
    await tester.pumpWidget(SafeSmsApp(repository: FakeMessageRepository()));
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.inboxTitle), findsOneWidget);
  });
}
