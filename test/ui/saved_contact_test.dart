import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/strings.dart';

const _number = '+972500000088';

void main() {
  Future<void> returnToApp(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  Future<_Contacts> open(WidgetTester tester) async {
    final repository = _Contacts();
    await tester.pumpWidget(SafeSmsApp(repository: repository));
    await tester.pumpAndSettle();
    expect(find.text(_number), findsOneWidget);
    return repository;
  }

  testWidgets('a sender saved as a contact outside the app shows by name in '
      'the inbox on return', (tester) async {
    final repository = await open(tester);
    repository.name = 'Rina';
    await returnToApp(tester);
    expect(find.text('Rina'), findsOneWidget);
    expect(find.text(_number), findsNothing);
  });

  testWidgets('and in the conversation that is open', (tester) async {
    final repository = await open(tester);
    await tester.tap(find.text(_number));
    await tester.pumpAndSettle();
    repository.name = 'Rina';
    await returnToApp(tester);
    expect(find.text('Rina'), findsOneWidget);
    expect(find.text(Strings.he.trustSender), findsNothing);
  });
}

/// One unknown sender, until [name] is saved in the phone's contacts.
class _Contacts extends FakeMessageRepository {
  String? name;

  late final _received = DateTime.now();

  Message get _message => Message(
    id: '1',
    address: _number,
    body: 'שלום',
    timestamp: _received,
    isIncoming: true,
    contactName: name,
  );

  @override
  Future<List<Message>> conversations() async => [_message];

  @override
  Future<List<Message>> messages(
    String address, {
    DateTime? before,
    int limit = messagePageSize,
  }) async => [_message];

  @override
  Future<String?> contactName(String address) async => name;
}
