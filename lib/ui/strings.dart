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
    required this.loading,
    required this.setupTitle,
    required this.setupExplanation,
    required this.setupButton,
    required this.setupRefused,
    required this.setupOpenSettings,
    required this.about,
    required this.search,
    required this.searchHint,
    required this.searchNoResults,
    required this.searchResultOf,
    required this.olderResult,
    required this.newerResult,
    required this.closeSearch,
    required this.searchAll,
    required this.searchAllHint,
    required this.searchConversations,
    required this.searchMessages,
    required this.searchNothingFound,
    // Trusted senders and websites.
    required this.settings,
    required this.trustSender,
    required this.trustedByYou,
    required this.trustQuestion,
    required this.trustExplanation,
    required this.trustConfirm,
    required this.cancel,
    required this.trustSaveFailed,
    required this.trustedList,
    required this.trustedSenders,
    required this.noTrustedSenders,
    required this.addSenderHint,
    required this.senderRefused,
    required this.trustedWebsites,
    required this.noTrustedWebsites,
    required this.addWebsiteHint,
    required this.websiteRefused,
    required this.addTrusted,
    required this.removeTrustedOf,
    required this.removeQuestionOf,
    required this.removeConfirm,
    // Trust labels.
    required this.trustedSender,
    required this.checkedMessage,
    required this.unknownSender,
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
    loading: 'טוען',
    setupTitle: 'ברוכים הבאים ל-$appName',
    setupExplanation:
        '$appName מסתיר הודעות הונאה לפני שהן מגיעות אליכם. '
        'לחצו על הכפתור ובחרו ב-$appName.',
    setupButton: 'התחילו',
    setupRefused: '$appName עדיין לא מגן עליכם. לחצו שוב ובחרו ב-$appName.',
    setupOpenSettings: 'פתיחת הגדרות הטלפון',
    about: 'מידע על האפליקציה',
    search: 'חיפוש בשיחה',
    searchHint: 'מה לחפש?',
    searchNoResults: 'לא נמצאו הודעות',
    searchResultOf: '{i} מתוך {n}',
    olderResult: 'תוצאה ישנה יותר',
    newerResult: 'תוצאה חדשה יותר',
    closeSearch: 'סגירת החיפוש',
    searchAll: 'חיפוש',
    searchAllHint: 'שם, מספר או מילה',
    searchConversations: 'שיחות',
    searchMessages: 'נמצא בהודעות',
    searchNothingFound: 'לא נמצא דבר. נסו מילה אחרת.',
    // Trusted senders and websites.
    settings: 'הגדרות',
    trustSender: 'סמכו על השולח הזה',
    trustedByYou: 'בחרתם לסמוך על השולח הזה',
    trustQuestion: 'לסמוך על השולח הזה?',
    trustExplanation:
        'סמכו רק על מי שאתם מכירים. גם אחרי זה, הודעה עם קישור חשוד או '
        'לא מוכר יכולה להיחסם.',
    trustConfirm: 'כן, לסמוך',
    cancel: 'ביטול',
    trustSaveFailed: 'השמירה נכשלה. נסו שוב.',
    trustedList: 'רשימת מהימנים',
    trustedSenders: 'שולחים',
    noTrustedSenders: 'עדיין לא הוספתם שולחים',
    addSenderHint: 'שם או מספר של שולח',
    senderRefused: 'כתבו שם או מספר',
    trustedWebsites: 'אתרים',
    noTrustedWebsites: 'עדיין לא הוספתם אתרים',
    addWebsiteHint: 'כתובת של אתר',
    websiteRefused:
        'אי אפשר להוסיף את הכתובת הזאת. כתבו כתובת של אתר אחד, למשל '
        'example.co.il',
    addTrusted: 'הוספה',
    removeTrustedOf: 'הסרת {x}',
    removeQuestionOf: 'להפסיק לסמוך על {x}?',
    removeConfirm: 'כן, להסיר',
    // Trust labels.
    trustedSender: 'שולח מהימן',
    checkedMessage: 'נבדק',
    unknownSender: 'שולח לא מוכר',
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
    loading: 'جارٍ التحميل',
    setupTitle: 'مرحبًا بك في $appName',
    setupExplanation:
        'يخفي $appName رسائل الاحتيال قبل أن تصل إليك. '
        'اضغط على الزر واختر $appName.',
    setupButton: 'ابدأ',
    setupRefused: '$appName لا يحميك بعد. اضغط مرة أخرى واختر $appName.',
    setupOpenSettings: 'فتح إعدادات الهاتف',
    about: 'حول التطبيق',
    search: 'البحث في المحادثة',
    searchHint: 'عمّ تبحث؟',
    searchNoResults: 'لم يتم العثور على رسائل',
    searchResultOf: '{i} من {n}',
    olderResult: 'نتيجة أقدم',
    newerResult: 'نتيجة أحدث',
    closeSearch: 'إغلاق البحث',
    searchAll: 'بحث',
    searchAllHint: 'اسم أو رقم أو كلمة',
    searchConversations: 'المحادثات',
    searchMessages: 'وُجد في الرسائل',
    searchNothingFound: 'لم يتم العثور على شيء. جرّب كلمة أخرى.',
    // Trusted senders and websites.
    settings: 'الإعدادات',
    trustSender: 'ثق بهذا المرسل',
    trustedByYou: 'لقد اخترت الوثوق بهذا المرسل',
    trustQuestion: 'هل تثق بهذا المرسل؟',
    trustExplanation:
        'ثق فقط بمن تعرفه. حتى بعد ذلك، قد يتم حظر رسالة فيها رابط '
        'مشبوه أو غير معروف.',
    trustConfirm: 'نعم، أثق به',
    cancel: 'إلغاء',
    trustSaveFailed: 'فشل الحفظ. حاول مرة أخرى.',
    trustedList: 'قائمة الموثوقين',
    trustedSenders: 'المرسلون',
    noTrustedSenders: 'لم تضف مرسلين بعد',
    addSenderHint: 'اسم المرسل أو رقمه',
    senderRefused: 'اكتب اسمًا أو رقمًا',
    trustedWebsites: 'المواقع',
    noTrustedWebsites: 'لم تضف مواقع بعد',
    addWebsiteHint: 'عنوان الموقع',
    websiteRefused:
        'لا يمكن إضافة هذا العنوان. اكتب عنوان موقع واحد، مثل '
        'example.co.il',
    addTrusted: 'إضافة',
    removeTrustedOf: 'إزالة {x}',
    removeQuestionOf: 'هل تريد إلغاء الثقة بـ {x}؟',
    removeConfirm: 'نعم، إزالة',
    // Trust labels.
    trustedSender: 'مرسل موثوق',
    checkedMessage: 'تم الفحص',
    unknownSender: 'مرسل غير معروف',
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

  /// Trust label of a sender saved in the contacts.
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

  /// Read by a screen reader while a list is loading (never shown).
  final String loading;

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

  /// Button in a conversation that searches its messages.
  final String search;

  /// Hint inside the search field.
  final String searchHint;

  /// Shown when no message in the conversation has the searched text.
  final String searchNoResults;

  /// Which result is shown, with `{i}` and `{n}`; see [resultOf].
  final String searchResultOf;

  /// Button that moves to the next older result.
  final String olderResult;

  /// Button that moves to the next newer result.
  final String newerResult;

  /// Button that closes the search.
  final String closeSearch;

  /// Button on the inbox that searches every conversation.
  final String searchAll;

  /// Hint inside the inbox search field.
  final String searchAllHint;

  /// Heading over the conversations whose name or number matches.
  final String searchConversations;

  /// Heading over the messages whose text matches.
  final String searchMessages;

  /// Shown when the inbox search finds nothing.
  final String searchNothingFound;

  /// Button on the inbox and title of the settings screen.
  final String settings;

  /// Button in a conversation with an unknown sender.
  final String trustSender;

  /// In a conversation with a sender the user trusted.
  final String trustedByYou;

  /// Title of the question before trusting a sender.
  final String trustQuestion;

  /// What trusting means, before it and over the list.
  final String trustExplanation;

  /// Button that agrees to trust the sender.
  final String trustConfirm;

  /// Button that closes a question without doing anything.
  final String cancel;

  /// Shown when the list could not be saved.
  final String trustSaveFailed;

  /// Settings row and title of the list of trusted entries.
  final String trustedList;

  /// Heading over the trusted senders.
  final String trustedSenders;

  /// Shown when the user added no senders.
  final String noTrustedSenders;

  /// Hint in the field that adds a sender.
  final String addSenderHint;

  /// Shown when the sender field is empty.
  final String senderRefused;

  /// Heading over the trusted websites.
  final String trustedWebsites;

  /// Shown when the user added no websites.
  final String noTrustedWebsites;

  /// Hint in the field that adds a website.
  final String addWebsiteHint;

  /// Shown when the text is not one website that can be trusted.
  final String websiteRefused;

  /// Button that adds what was typed.
  final String addTrusted;

  /// Button that removes an entry, with `{x}`; see [removeTrusted].
  final String removeTrustedOf;

  /// Asked before an entry is removed, with `{x}`; see [removeQuestion].
  final String removeQuestionOf;

  /// Button that agrees to remove the entry.
  final String removeConfirm;

  /// "Result [i] of [n]".
  String resultOf(int i, int n) =>
      searchResultOf.replaceAll('{i}', '$i').replaceAll('{n}', '$n');

  /// "Remove [entry]", for the button beside a trusted entry.
  String removeTrusted(String entry) =>
      removeTrustedOf.replaceAll('{x}', entry);

  /// "Stop trusting [entry]?"
  String removeQuestion(String entry) =>
      removeQuestionOf.replaceAll('{x}', entry);

  /// Trust label of a sender on a list of trusted senders.
  final String trustedSender;

  /// Trust label of a message that passed the checks.
  final String checkedMessage;

  /// Trust label of a sender nothing is known about.
  final String unknownSender;
}
