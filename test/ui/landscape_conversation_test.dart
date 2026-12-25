// A conversation on a small phone, on its side and upright: whatever is shown
// about the sender, there must be room to read and scroll the messages.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/sender_trust.dart';
import 'package:safesms/filter/whitelist.dart';
import 'package:safesms/sms/blocked_senders.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/sms/website_report.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/conversation_screen.dart';
import 'package:safesms/ui/report_button.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/whitelist_scope.dart';

const _address = '+972500000888';

class _Trusted implements PersonalWhitelistStore {
  @override
  Future<PersonalWhitelist> read() async => const PersonalWhitelist();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Blocked implements BlockedSendersStore {
  _Blocked(this.keys);

  final Set<String> keys;

  @override
  File get file => throw UnimplementedError();

  @override
  Set<String> read() => {...keys};

  @override
  void block(String sender) => keys.add(senderKey(sender));

  @override
  void unblock(String sender) => keys.remove(senderKey(sender));
}

class _Reporter implements WebsiteReporter {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final (size, room) in [
    (const Size(640, 360), 100),
    (const Size(320, 568), 150),
    (const Size(360, 640), 150),
  ]) {
    for (final blocked in [false, true]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        for (final locale in [const Locale('he'), const Locale('ar')]) {
          final sender = blocked ? 'a blocked' : 'an unknown';
          testWidgets('$sender sender, $size, text size $scale, $locale', (
            tester,
          ) async {
            tester.view
              ..devicePixelRatio = 1
              ..physicalSize = size
              ..padding = const FakeViewPadding(top: 24)
              ..viewPadding = const FakeViewPadding(top: 24);
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(tester.view.reset);
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            final strings = Strings.forLanguage(locale.languageCode);
            final whitelist = WhitelistController(_Trusted());
            addTearDown(whitelist.dispose);
            await tester.runAsync(whitelist.load);
            final reports = ReportController(
              _Reporter(),
              _Blocked({if (blocked) senderKey(_address)}),
            );
            addTearDown(reports.dispose);
            final repository = FakeMessageRepository();
            for (var i = 0; i < 10; i++) {
              await repository.saveIncoming(
                Message(
                  id: 'm$i',
                  address: _address,
                  body: 'word $i',
                  timestamp: DateTime(2026, 1, 1, 9, i),
                  isIncoming: true,
                ),
              );
            }
            await tester.pumpWidget(
              SafeSmsApp(
                repository: repository,
                whitelist: whitelist,
                reports: reports,
                locale: locale,
              ),
            );
            await tester.pumpAndSettle();
            tester
                .state<NavigatorState>(find.byType(Navigator))
                .push(
                  MaterialPageRoute<void>(
                    builder: (_) => ConversationScreen(
                      repository: repository,
                      address: _address,
                      contactName: null,
                    ),
                  ),
                )
                .ignore();
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            final list = tester.getRect(find.byType(ListView));
            expect(list.height, greaterThan(room));
            expect(
              tester.getRect(find.byType(ReplyBox)).bottom,
              lessThanOrEqualTo(size.height),
            );
            // Who it is stays, once.
            expect(find.text(_address).hitTestable(), findsOneWidget);
            expect(find.text(strings.unknownSender).hitTestable(), findsOne);
            // The button is above the oldest message.
            final action = find.text(
              blocked ? strings.unblockSender : strings.trustSender,
            );
            await tester.scrollUntilVisible(
              action,
              60,
              maxScrolls: 100,
              scrollable: find
                  .descendant(
                    of: find.byType(ListView),
                    matching: find.byType(Scrollable),
                  )
                  .first,
            );
            await tester.pumpAndSettle();
            expect(action.hitTestable(), findsOneWidget);
            // When it does not scroll, only the newest messages are built.
            for (final message
                in find
                    .textContaining('word ', skipOffstage: false)
                    .evaluate()) {
              final box = message.renderObject! as RenderBox;
              expect(
                tester.getRect(action).bottom,
                anyOf(
                  lessThan(box.localToGlobal(Offset.zero).dy),
                  lessThanOrEqualTo(tester.getRect(find.byType(ListView)).top),
                ),
              );
            }
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  }
}
