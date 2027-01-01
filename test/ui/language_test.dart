import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/strings.dart';

void main() {
  group('pickLocale follows the phone', () {
    test('Arabic phone gets Arabic', () {
      expect(pickLocale(const [Locale('ar', 'IL')]), const Locale('ar'));
    });

    test('Hebrew phone gets Hebrew', () {
      expect(pickLocale(const [Locale('he', 'IL')]), const Locale('he'));
    });

    test('first supported language in the list wins', () {
      const locales = [Locale('en'), Locale('ar'), Locale('he')];
      expect(pickLocale(locales), const Locale('ar'));
    });

    test('anything else gets Hebrew', () {
      expect(pickLocale(const [Locale('ru')]), const Locale('he'));
      expect(pickLocale(null), const Locale('he'));
    });
  });

  testWidgets('Arabic: Arabic texts, right-to-left', (tester) async {
    // Tall enough for every sample conversation.
    tester.view.physicalSize = const Size(2400, 2700);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      SafeSmsApp(
        repository: FakeMessageRepository(),
        locale: const Locale('ar'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(Strings.ar.inboxTitle), findsOneWidget);
    expect(find.text(Strings.ar.knownContact), findsNWidgets(3));
    expect(find.text(Strings.he.inboxTitle), findsNothing);
    final context = tester.element(find.text(Strings.ar.inboxTitle));
    expect(Directionality.of(context), TextDirection.rtl);
  });

  test('every Arabic text is filled in', () {
    const ar = Strings.ar;
    final texts = [
      ar.inboxTitle,
      ar.inboxEmpty,
      ar.knownContact,
      ar.replyHint,
      ar.send,
      ar.sendFailed,
      ar.notSent,
      ar.tryAgain,
      ar.newMessage,
      ar.toNumber,
      ar.writeTo,
      ar.noContactsFound,
      ar.today,
      ar.openLinkQuestion,
      ar.openLinkConfirm,
      ar.openLinkUnknown,
      ar.openLinkFailed,
      ar.openLinkStopped,
      ar.openLinkInside,
      ar.browserClose,
      ar.browserLookOnly,
      ar.browserNoDownloads,
      ar.browserNoApps,
      ar.browserScam,
      ar.guardianSetting,
      ar.guardianExplanation,
      ar.guardianSearch,
      ar.guardianQuestion,
      ar.guardianGetsOf,
      ar.guardianGetsFirst,
      ar.guardianGetsFirstText,
      ar.guardianGetsAlert,
      ar.guardianGetsAlertText,
      ar.guardianGetsQuestion,
      ar.guardianGetsQuestionText,
      ar.guardianPrivacy,
      ar.guardianConfirm,
      ar.guardianRemove,
      ar.guardianRemoveQuestion,
      ar.guardianRemoveExplanationOf,
      ar.guardianRemoveConfirm,
      ar.guardianFirstSms,
      ar.guardianFailed,
      ar.guardianAlertOf,
      ar.guardianAlertMoreOf,
      ...ar.scamKinds.values,
      ar.askGuardianOf,
      ar.askGuardianQuestion,
      ar.askGuardianOnlyThis,
      ar.askGuardianNote,
      ar.askGuardianConfirm,
      ar.askGuardianDoneOf,
      ar.yesterday,
      ar.setupTitle,
      ar.setupExplanation,
      ar.setupButton,
      ar.setupRefused,
      ar.setupOpenSettings,
      ar.about,
      ar.settings,
      ar.trustSender,
      ar.trustedByYou,
      ar.trustQuestion,
      ar.trustExplanation,
      ar.trustConfirm,
      ar.cancel,
      ar.trustSaveFailed,
      ar.trustedList,
      ar.trustedSenders,
      ar.noTrustedSenders,
      ar.addSenderHint,
      ar.senderRefused,
      ar.trustedWebsites,
      ar.noTrustedWebsites,
      ar.addWebsiteHint,
      ar.websiteRefused,
      ar.addTrusted,
      ar.removeTrustedOf,
      ar.removeQuestionOf,
      ar.removeConfirm,
      ar.trustedSender,
      ar.checkedMessage,
      ar.unknownSender,
      ar.modeSetting,
      ar.modeQuestion,
      ar.modeStrict,
      ar.modeStrictNote,
      ar.modeStrictNoContacts,
      ar.modeFilter,
      ar.modeFilterNote,
      ar.modeFilterNumbers,
      ar.modeChangeLater,
      ar.modeSaveFailed,
      ar.pinField,
      ar.pinChoose,
      ar.pinChooseNote,
      ar.pinRepeat,
      ar.pinMismatch,
      ar.pinEnter,
      ar.pinTooShort,
      ar.pinWrong,
      ar.pinLocked,
      ar.pinFailed,
      ar.pinContinue,
      ar.spamFolder,
      ar.spamFolderFailed,
      ar.unknownSenders,
      ar.unknownSendersNote,
      ar.blockedAsScam,
      ar.blockedAsScamNote,
      ar.hiddenCountOf,
      ar.noHiddenMessages,
      ar.releaseMessage,
      ar.releaseQuestion,
      ar.releaseWarning,
      ar.releaseConfirm,
      ar.releaseDone,
      ar.releaseFailed,
      ar.picture,
      ar.pictureFailed,
      ar.otherFile,
      ar.hiddenPicture,
      ar.trustedSender,
      ar.checkedMessage,
      ar.unknownSender,
    ];
    expect(texts.where((t) => t.trim().isEmpty), isEmpty);
  });
}
