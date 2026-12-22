import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  testWidgets('licenses are accessible before taking the SMS role', (
    tester,
  ) async {
    final role = FakeDefaultSmsRole();
    await pump(tester, role);
    await tester.tap(find.text(Strings.he.about));
    await tester.pumpAndSettle();

    expect(find.text(Strings.appName), findsOneWidget);
    final about = tester.element(find.text(Strings.he.about));
    final licenses = MaterialLocalizations.of(about).viewLicensesButtonLabel;
    await tester.tap(find.text(licenses));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
    expect(role.requests, 0);
  });

  testWidgets('accepting the role opens the inbox', (tester) async {
    final role = FakeDefaultSmsRole();
    await pump(tester, role);
    await tester.tap(find.text(Strings.he.setupButton));
    await tester.pumpAndSettle();
    expect(role.requests, 1);
    expect(find.text(Strings.he.inboxTitle), findsOneWidget);
  });

  testWidgets('setup asks for contacts, then cleans existing scams, '
      'before the inbox', (tester) async {
    final role = FakeDefaultSmsRole();
    await pump(tester, role);
    expect(role.steps, isEmpty); // Nothing is deleted before the role.
    await tester.tap(find.text(Strings.he.setupButton));
    await tester.pumpAndSettle();
    expect(role.steps, ['permissions', 'clean']);
    expect(find.text(Strings.he.inboxTitle), findsOneWidget);
  });

  testWidgets('the role given in the phone settings also cleans up', (
    tester,
  ) async {
    final role = FakeDefaultSmsRole(grantOnRequest: false);
    await pump(tester, role);
    role.held = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(role.steps, ['permissions', 'clean']);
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
    final role = FakeDefaultSmsRole(held: true);
    await pump(tester, role);
    expect(find.text(Strings.he.inboxTitle), findsOneWidget);
    expect(find.text(Strings.he.setupButton), findsNothing);
    expect(role.steps, ['clean']);
  });

  testWidgets('an error from Android brings the button back with the '
      'explanation', (tester) async {
    final role = _ThrowingRole();
    await pump(tester, role);
    await tester.tap(find.text(Strings.he.setupButton));
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.setupRefused), findsOneWidget);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNotNull);

    await tester.tap(find.text(Strings.he.setupButton));
    await tester.pumpAndSettle();
    expect(role.requests, 2);
  });
}

/// The role request fails the way a platform error would.
class _ThrowingRole extends FakeDefaultSmsRole {
  @override
  Future<bool> request() async {
    requests++;
    throw PlatformException(code: 'ActivityNotFoundException');
  }
}
