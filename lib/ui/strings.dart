import 'package:flutter/widgets.dart';

/// Every text shown on the screens, in Hebrew ([he]) and Arabic ([ar]).
///
/// The language follows the phone's language (see `pickLocale` in
/// `app.dart`). Widgets read it with `Strings.of(context)`. Keeping all
/// wording here means it can change after the senior test without hunting
/// through widgets.
class Strings {
  const Strings._({
    required this.inboxTitle,
    required this.inboxEmpty,
    required this.knownContact,
    required this.youPrefix,
    required this.replyHint,
    required this.send,
    required this.sendFailed,
    required this.notSent,
    required this.tryAgain,
    required this.newMessage,
    required this.toNumber,
    required this.writeTo,
    required this.noContactsFound,
    required this.yesterday,
    required this.setupTitle,
    required this.setupExplanation,
    required this.setupButton,
    required this.setupRefused,
    required this.setupOpenSettings,
    required this.about,
  });

  static const appName = 'Scamurai';

  /// Hebrew, the default.
  static const he = Strings._(
    inboxTitle: 'הודעות',
    inboxEmpty: 'אין הודעות עדיין',
    knownContact: 'איש קשר מוכר',
    youPrefix: 'אני: ',
    replyHint: 'כתבו הודעה…',
    send: 'שלח',
    sendFailed: 'ההודעה לא נשלחה. נסו שוב.',
    notSent: 'לא נשלחה',
    tryAgain: 'שלחו שוב',
    newMessage: 'הודעה חדשה',
    toNumber: 'אל: שם או מספר',
    writeTo: 'כתיבה למספר',
    noContactsFound: 'לא נמצא איש קשר בשם הזה',
    yesterday: 'אתמול',
    setupTitle: 'ברוכים הבאים ל-$appName',
    setupExplanation:
        '$appName מסתיר הודעות הונאה לפני שהן מגיעות אליכם. '
        'לחצו על הכפתור ובחרו ב-$appName.',
    setupButton: 'התחילו',
    setupRefused: '$appName עדיין לא מגן עליכם. לחצו שוב ובחרו ב-$appName.',
    setupOpenSettings: 'פתיחת הגדרות הטלפון',
    about: 'מידע על האפליקציה',
  );

  /// Arabic.
  static const ar = Strings._(
    inboxTitle: 'الرسائل',
    inboxEmpty: 'لا توجد رسائل بعد',
    knownContact: 'جهة اتصال معروفة',
    youPrefix: 'أنا: ',
    replyHint: 'اكتب رسالة…',
    send: 'إرسال',
    sendFailed: 'لم تُرسل الرسالة. حاول مرة أخرى.',
    notSent: 'لم تُرسل',
    tryAgain: 'أعد الإرسال',
    newMessage: 'رسالة جديدة',
    toNumber: 'إلى: اسم أو رقم',
    writeTo: 'اكتب إلى الرقم',
    noContactsFound: 'لا توجد جهة اتصال بهذا الاسم',
    yesterday: 'أمس',
    setupTitle: 'مرحبًا بك في $appName',
    setupExplanation:
        'يخفي $appName رسائل الاحتيال قبل أن تصل إليك. '
        'اضغط على الزر واختر $appName.',
    setupButton: 'ابدأ',
    setupRefused: '$appName لا يحميك بعد. اضغط مرة أخرى واختر $appName.',
    setupOpenSettings: 'فتح إعدادات الهاتف',
    about: 'حول التطبيق',
  );

  /// The strings for [languageCode]; Hebrew for anything but Arabic.
  static Strings forLanguage(String languageCode) =>
      languageCode == 'ar' ? ar : he;

  /// The strings for the app's current language.
  static Strings of(BuildContext context) =>
      forLanguage(Localizations.localeOf(context).languageCode);

  /// Inbox screen title.
  final String inboxTitle;

  /// Shown when there are no conversations.
  final String inboxEmpty;

  /// The MVP's only trust label.
  final String knownContact;

  /// Prefix before the preview of a message the user sent.
  final String youPrefix;

  /// Hint inside the reply box.
  final String replyHint;

  /// Send button label.
  final String send;

  /// Shown when sending fails.
  final String sendFailed;

  /// Under a sent message that did not go out.
  final String notSent;

  /// Button that sends a failed message again.
  final String tryAgain;

  /// Button on the inbox and title of the new-message screen.
  final String newMessage;

  /// Label of the recipient field (search by name, or type a number).
  final String toNumber;

  /// Row on the new-message screen that opens the chat with a typed number.
  final String writeTo;

  /// Shown when a name search finds no contact.
  final String noContactsFound;

  /// "Yesterday", for message times.
  final String yesterday;

  /// Setup screen title.
  final String setupTitle;

  /// One-sentence explanation on the setup screen.
  final String setupExplanation;

  /// The one big button.
  final String setupButton;

  /// Shown if the user said no in Android's dialog.
  final String setupRefused;

  /// Opens Android's default-apps settings.
  final String setupOpenSettings;

  /// Opens app information and software licenses.
  final String about;
}
