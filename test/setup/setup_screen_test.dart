import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/setup/default_sms_role.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/strings.dart';

void main() {
  Future<void> pump(WidgetTester tester, FakeDefaultSmsRole role) async {
    await tester.pumpWidget(
      SafeSmsApp(repository: FakeMessageRepository(), role: role),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('first run shows one big button, not the inbox', (tester) async {
    await pump(tester, FakeDefaultSmsRole());
    expect(find.text(Strings.he.setupButton), findsOneWidget);
    expect(find.text(Strings.he.inboxTitle), findsNothing);
  });

  testWidgets('accepting the role opens the inbox', (tester) async {
    final role = FakeDefaultSmsRole();
    await pump(tester, role);
    await tester.tap(find.text(Strings.he.setupButton));
    await tester.pumpAndSettle();
    expect(role.requests, 1);
    expect(find.text(Strings.he.inboxTitle), findsOneWidget);
  });

  testWidgets('refusing explains and offers the phone settings', (
    tester,
  ) async {
    final role = FakeDefaultSmsRole(grantOnRequest: false);
    await pump(tester, role);
    await tester.tap(find.text(Strings.he.setupButton));
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.setupRefused), findsOneWidget);
    expect(find.text(Strings.he.inboxTitle), findsNothing);

    await tester.tap(find.text(Strings.he.setupOpenSettings));
    await tester.pumpAndSettle();
    expect(role.settingsOpened, 1);
  });

  testWidgets('already the default app: straight to the inbox', (tester) async {
    await pump(tester, FakeDefaultSmsRole(held: true));
    expect(find.text(Strings.he.inboxTitle), findsOneWidget);
    expect(find.text(Strings.he.setupButton), findsNothing);
  });
}
