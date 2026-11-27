/// Every Hebrew text shown on the screens, in one place so wording can be
/// changed after the senior test without hunting through widgets.
abstract final class Strings {
  /// Inbox screen title.
  static const inboxTitle = 'הודעות';

  /// Shown when there are no conversations.
  static const inboxEmpty = 'אין הודעות עדיין';

  /// The MVP's only trust label.
  static const knownContact = 'איש קשר מוכר';

  /// Prefix before the preview of a message the user sent.
  static const youPrefix = 'אני: ';

  /// Hint inside the reply box.
  static const replyHint = 'כתבו הודעה…';

  /// Send button label.
  static const send = 'שלח';

  /// Shown when sending fails.
  static const sendFailed = 'ההודעה לא נשלחה. נסו שוב.';

  /// Button on the inbox and title of the new-message screen.
  static const newMessage = 'הודעה חדשה';

  /// Label of the phone number field.
  static const toNumber = 'למספר';

  /// Shown when sending without a number.
  static const numberMissing = 'כתבו מספר טלפון';

  /// "Yesterday", for message times.
  static const yesterday = 'אתמול';

  /// Setup screen title.
  static const setupTitle = 'ברוכים הבאים ל-SafeSMS';

  /// One-sentence explanation on the setup screen.
  static const setupExplanation =
      'SafeSMS מסתיר הודעות הונאה לפני שהן מגיעות אליכם. '
      'לחצו על הכפתור ובחרו ב-SafeSMS.';

  /// The one big button.
  static const setupButton = 'התחילו';

  /// Shown if the user said no in Android's dialog.
  static const setupRefused =
      'SafeSMS עדיין לא מגן עליכם. לחצו שוב ובחרו ב-SafeSMS.';

  /// Opens Android's default-apps settings.
  static const setupOpenSettings = 'פתיחת הגדרות הטלפון';
}
