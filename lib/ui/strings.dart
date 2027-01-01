import 'package:flutter/widgets.dart';

import '../filter/rules_sms_filter.dart';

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
    required this.today,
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
    // Protection mode.
    required this.modeSetting,
    required this.modeQuestion,
    required this.modeStrict,
    required this.modeStrictNote,
    required this.modeStrictNoContacts,
    required this.modeFilter,
    required this.modeFilterNote,
    required this.modeFilterNumbers,
    required this.modeChangeLater,
    required this.modeSaveFailed,
    // PIN.
    required this.pinField,
    required this.pinChoose,
    required this.pinChooseNote,
    required this.pinRepeat,
    required this.pinMismatch,
    required this.pinEnter,
    required this.pinTooShort,
    required this.pinWrong,
    required this.pinLocked,
    required this.pinFailed,
    required this.pinContinue,
    // Spam folder.
    required this.spamFolder,
    required this.spamFolderFailed,
    required this.unknownSenders,
    required this.unknownSendersNote,
    required this.blockedAsScam,
    required this.blockedAsScamNote,
    required this.hiddenCountOf,
    required this.noHiddenMessages,
    required this.releaseMessage,
    required this.releaseQuestion,
    required this.releaseWarning,
    required this.releaseConfirm,
    required this.releaseDone,
    required this.releaseFailed,
    // Picture messages (MMS).
    required this.picture,
    required this.pictureFailed,
    required this.otherFile,
    required this.hiddenPicture,
    required this.reportMessage,
    required this.reportQuestion,
    required this.reportExplanation,
    required this.reportStaysHere,
    required this.reportConfirm,
    required this.reportDone,
    required this.reportFailed,
    required this.blockQuestion,
    required this.blockExplanation,
    required this.blockConfirm,
    required this.blockDone,
    required this.blockFailed,
    required this.senderBlocked,
    required this.unblockSender,
    required this.scamLinkLabel,
    required this.scamLinkWarning,
    required this.openLinkQuestion,
    required this.openLinkConfirm,
    required this.openLinkUnknown,
    required this.openLinkFailed,
    required this.openLinkStopped,
    required this.openLinkInside,
    required this.browserClose,
    required this.browserLookOnly,
    required this.browserNoDownloads,
    required this.browserNoApps,
    required this.browserScam,
    required this.guardianSetting,
    required this.guardianExplanation,
    required this.guardianSearch,
    required this.guardianQuestion,
    required this.guardianGetsOf,
    required this.guardianGetsFirst,
    required this.guardianGetsFirstText,
    required this.guardianGetsAlert,
    required this.guardianGetsAlertText,
    required this.guardianGetsQuestion,
    required this.guardianGetsQuestionText,
    required this.guardianPrivacy,
    required this.guardianConfirm,
    required this.guardianFirstSms,
    required this.guardianFailed,
    required this.guardianAlertOf,
    required this.guardianAlertMoreOf,
    required this.scamKinds,
    required this.guardianRemove,
    required this.guardianRemoveQuestion,
    required this.guardianRemoveExplanationOf,
    required this.guardianRemoveConfirm,
    required this.askGuardianOf,
    required this.askGuardianQuestion,
    required this.askGuardianOnlyThis,
    required this.askGuardianNote,
    required this.askGuardianConfirm,
    required this.askGuardianDoneOf,
  });

  static const appName = 'SafeSMS';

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
    today: 'היום',
    yesterday: 'אתמול',
    loading: 'טוען',
    setupTitle: 'ברוכים הבאים ל-$appName',
    setupExplanation: '$appName מסתיר הודעות הונאה. לחצו ובחרו ב-$appName.',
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
    // Protection mode.
    modeSetting: 'אופן ההגנה',
    modeQuestion: 'ממי תרצו לקבל הודעות?',
    modeStrict: 'רק מאנשים שאני מכיר',
    modeStrictNote: 'הודעות מכל השאר יעברו לתיקיית הספאם, בלי התראה.',
    modeStrictNoContacts:
        'בלי גישה לאנשי הקשר הבחירה הזאת לא תפעל. אפשר לתת גישה בהגדרות '
        'הטלפון.',
    modeFilter: 'סננו בשבילי',
    modeFilterNote:
        'הודעות חשודות יעברו לתיקיית הספאם. הסינון לא מדויק ב-100%.',
    modeFilterNumbers:
        'בבדיקה נחסמו 22 מתוך 23 הונאות, ואף אחת מ-21 הודעות רגילות.',
    modeChangeLater: 'אפשר לשנות אחר כך בהגדרות.',
    modeSaveFailed: 'השמירה נכשלה. נסו שוב.',
    // PIN.
    pinField: 'קוד סודי',
    pinChoose: 'בחרו קוד של 4 ספרות',
    pinChooseNote:
        'אי אפשר לשחזר את הקוד. רשמו אותו במקום בטוח. הקוד מגן על ההגדרות ועל ההודעות שנחסמו כהונאה.',
    pinRepeat: 'הקלידו את הקוד שוב',
    pinMismatch: 'הקודים לא זהים. בחרו קוד מחדש.',
    pinEnter: 'הקלידו את הקוד הסודי',
    pinTooShort: 'צריך להקליד 4 ספרות',
    pinWrong: 'הקוד שגוי. נסו שוב.',
    pinLocked: 'יותר מדי ניסיונות. חכו דקה ונסו שוב.',
    pinFailed: 'משהו השתבש. נסו שוב.',
    pinContinue: 'המשך',
    // Spam folder.
    spamFolder: 'תיקיית ספאם',
    spamFolderFailed: 'לא הצלחנו לפתוח את התיקייה. נסו שוב.',
    unknownSenders: 'שולחים לא מוכרים',
    unknownSendersNote: 'הודעות ממי שאינו ברשימה שלכם',
    blockedAsScam: 'נחסמו כהונאה',
    blockedAsScamNote: 'הודעות שעלולות להיות מסוכנות. נפתח עם קוד.',
    hiddenCountOf: 'הודעות: {n}',
    noHiddenMessages: 'אין כאן הודעות',
    releaseMessage: 'החזירו להודעות',
    releaseQuestion: 'להחזיר את ההודעה?',
    releaseWarning:
        'ההודעה נחסמה כי היא עלולה להיות הונאה. החזירו אותה רק אם אתם '
        'בטוחים שהיא אמיתית. אם יש ספק, שאלו קודם מישהו שאתם סומכים עליו.',
    releaseConfirm: 'כן, להחזיר',
    releaseDone: 'ההודעה חזרה להודעות, לפי השעה שבה התקבלה.',
    releaseFailed: 'לא הצלחנו להחזיר את ההודעה. נסו שוב.',
    picture: 'תמונה',
    pictureFailed: 'אי אפשר להציג את התמונה',
    otherFile: 'קובץ שאי אפשר להציג כאן',
    hiddenPicture:
        'בהודעה יש תמונה או קובץ. אפשר לראות אותם רק אחרי שמחזירים את '
        'ההודעה.',
    reportMessage: 'דווחו על ההודעה',
    reportQuestion: 'לדווח על האתר?',
    reportExplanation: 'שם האתר יישלח לצוות SafeSMS:',
    reportStaysHere: 'תוכן ההודעה ופרטי השולח לא יישלחו.',
    reportConfirm: 'כן, לדווח',
    reportDone: 'הדיווח נשלח. תודה!',
    reportFailed: 'לא הצלחנו לשלוח את הדיווח. נסו שוב.',
    blockQuestion: 'לחסום את השולח?',
    blockExplanation:
        'אין בהודעה אתר לדווח עליו, ולכן לא יישלח דבר. הודעות חדשות מהשולח הזה יעברו לתיקיית הספאם.',
    blockConfirm: 'כן, לחסום',
    blockDone: 'השולח נחסם.',
    blockFailed: 'לא הצלחנו לשמור. נסו שוב.',
    senderBlocked: 'חסמתם את השולח הזה',
    unblockSender: 'בטלו את החסימה',
    scamLinkLabel: 'קישור לאתר הונאה',
    scamLinkWarning:
        'זהירות! בהודעה הזאת יש קישור לאתר הונאה מוכר. '
        'אל תיכנסו אליו, גם אם אתם מכירים את השולח.',
    openLinkQuestion: 'לפתוח את האתר הזה?',
    openLinkConfirm: 'כן, לפתוח',
    openLinkUnknown: 'אי אפשר לדעת מראש לאן הקישור הזה מוביל.',
    openLinkFailed: 'לא הצלחנו לפתוח את האתר.',
    openLinkStopped: 'לא פתחנו את הקישור, כי אי אפשר לוודא שהוא בטוח.',
    openLinkInside:
        'השולח לא מוכר, ולכן האתר ייפתח כאן, בתוך SafeSMS. אפשר להסתכל, אבל לא להקליד.',
    browserClose: 'סגירת האתר',
    browserLookOnly: 'אפשר רק להסתכל, לא להקליד',
    browserNoDownloads: 'חסמנו הורדה של קובץ.',
    browserNoApps: 'האתר ניסה לפתוח אפליקציה אחרת. חסמנו את זה.',
    browserScam:
        'עצרנו את האתר הזה, כי הוא ידוע כאתר הונאה. הוא לא נפתח. אל תיכנסו אליו גם בדרך אחרת.',
    guardianSetting: 'עזרה מהמשפחה',
    guardianExplanation:
        'בחרו אדם אחד שאתם סומכים עליו, למשל בת או נכד. אפשר יהיה לשאול אותו כשהודעה נראית חשודה.',
    guardianSearch: 'חיפוש שם',
    guardianQuestion: 'לבחור באדם הזה?',
    guardianGetsOf: 'מה יישלח אל {x}?',
    guardianGetsFirst: 'עכשיו',
    guardianGetsFirstText: 'הודעה אחת: שביקשתם עזרה, ואיך אפשר להפסיק.',
    guardianGetsAlert: 'כשנחסמת הונאה',
    guardianGetsAlertText:
        'מתי זה קרה ואיזה סוג הונאה. לא יותר מהודעה אחת בשעה.',
    guardianGetsQuestion: 'כשאתם שואלים על הודעה',
    guardianGetsQuestionText: 'רק ההודעה שבחרתם, ורק אחרי שתאשרו.',
    guardianPrivacy: 'תוכן ההודעות שלכם לא יישלח בלי שתאשרו.',
    guardianConfirm: 'כן, לבחור',
    guardianFirstSms:
        'הודעה מאפליקציית SafeSMS: נבחרתם לעזור לי לזהות הודעות הונאה. אם תיחסם אצלי הונאה, או שארצה לשאול על הודעה, תקבלו ממני SMS. כדי להפסיק, בקשו ממני להסיר אתכם בהגדרות האפליקציה.',
    guardianFailed: 'זה לא הצליח. נסו שוב.',
    guardianAlertOf:
        'עדכון מאפליקציית SafeSMS: ב-{date} בשעה {time} נחסמה אצלי הודעת הונאה. הסוג: {kind}.',
    guardianAlertMoreOf: 'הונאות נוספות שנחסמו מאז העדכון הקודם: {n}.',
    scamKinds: {
      ScamKind.website: 'קישור לאתר הונאה מוכר',
      ScamKind.parcel: 'תשלום על חבילה',
      ScamKind.account: 'אימות חשבון',
      ScamKind.payment: 'עדכון אמצעי תשלום',
      ScamKind.prize: 'זכייה בפרס',
      ScamKind.tax: 'החזר מס',
    },
    guardianRemove: 'הפסיקו את העזרה',
    guardianRemoveQuestion: 'להפסיק את העזרה?',
    guardianRemoveExplanationOf:
        'אל {x} לא יישלחו יותר הודעות. אפשר לבחור שוב בכל זמן.',
    guardianRemoveConfirm: 'כן, להפסיק',
    askGuardianOf: 'שאלו את {x}',
    askGuardianQuestion: 'לשלוח את ההודעה?',
    askGuardianOnlyThis: 'רק הטקסט הזה יישלח, ב-SMS:',
    askGuardianNote: 'אי אפשר יהיה ללחוץ על קישורים. המספר של השולח לא יישלח.',
    askGuardianConfirm: 'כן, לשלוח',
    askGuardianDoneOf: 'ההודעה נשלחה אל {x}',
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
    today: 'اليوم',
    yesterday: 'أمس',
    loading: 'جارٍ التحميل',
    setupTitle: 'مرحبًا بك في $appName',
    setupExplanation: 'يخفي $appName رسائل الاحتيال. اضغط واختر $appName.',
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
    // Protection mode.
    modeSetting: 'طريقة الحماية',
    modeQuestion: 'ممن تريد استقبال الرسائل؟',
    modeStrict: 'فقط من أشخاص أعرفهم',
    modeStrictNote: 'رسائل الآخرين تنتقل إلى مجلد الرسائل المزعجة، بدون إشعار.',
    modeStrictNoContacts:
        'بدون الوصول إلى جهات الاتصال لن يعمل هذا الخيار. يمكنك السماح '
        'بالوصول من إعدادات الهاتف.',
    modeFilter: 'أخفِ الرسائل المشبوهة',
    modeFilterNote:
        'الرسائل المشبوهة تنتقل إلى مجلد الرسائل المزعجة. التصفية ليست دقيقة 100%.',
    modeFilterNumbers:
        'في الاختبار حُجبت 22 من 23 رسالة احتيال، ولم تُحجب أي من 21 رسالة عادية.',
    modeChangeLater: 'يمكنك التغيير لاحقًا من الإعدادات.',
    modeSaveFailed: 'فشل الحفظ. حاول مرة أخرى.',
    // PIN.
    pinField: 'الرمز السري',
    pinChoose: 'اختر رمزًا من 4 أرقام',
    pinChooseNote:
        'لا يمكن استعادة الرمز. اكتبه في مكان آمن. يحمي الرمز الإعدادات والرسائل المحظورة كاحتيال.',
    pinRepeat: 'أدخل الرمز مرة أخرى',
    pinMismatch: 'الرمزان غير متطابقين. اختر رمزًا من جديد.',
    pinEnter: 'أدخل الرمز السري',
    pinTooShort: 'يجب إدخال 4 أرقام',
    pinWrong: 'الرمز غير صحيح. حاول مرة أخرى.',
    pinLocked: 'محاولات كثيرة. انتظر دقيقة ثم حاول مرة أخرى.',
    pinFailed: 'حدث خطأ. حاول مرة أخرى.',
    pinContinue: 'متابعة',
    // Spam folder.
    spamFolder: 'مجلد الرسائل المزعجة',
    spamFolderFailed: 'تعذّر فتح المجلد. حاول مرة أخرى.',
    unknownSenders: 'مرسلون غير معروفين',
    unknownSendersNote: 'رسائل ممن ليسوا في قائمتك',
    blockedAsScam: 'محظورة كاحتيال',
    blockedAsScamNote: 'رسائل قد تكون خطيرة. تُفتح برمز.',
    hiddenCountOf: 'الرسائل: {n}',
    noHiddenMessages: 'لا توجد رسائل هنا',
    releaseMessage: 'أعدها إلى الرسائل',
    releaseQuestion: 'هل تريد إعادة الرسالة؟',
    releaseWarning:
        'حُظرت هذه الرسالة لأنها قد تكون احتيالًا. أعدها فقط إذا كنت متأكدًا '
        'أنها حقيقية. إذا كان لديك شك، اسأل أولًا شخصًا تثق به.',
    releaseConfirm: 'نعم، أعدها',
    releaseDone: 'عادت الرسالة إلى الرسائل، حسب وقت وصولها.',
    releaseFailed: 'تعذّرت إعادة الرسالة. حاول مرة أخرى.',
    picture: 'صورة',
    pictureFailed: 'لا يمكن عرض الصورة',
    otherFile: 'ملف لا يمكن عرضه هنا',
    hiddenPicture:
        'في الرسالة صورة أو ملف. لا يمكن رؤيتهما إلا بعد إعادة الرسالة.',
    reportMessage: 'أبلغ عن الرسالة',
    reportQuestion: 'هل تريد الإبلاغ عن الموقع؟',
    reportExplanation: 'سيُرسل اسم الموقع إلى فريق SafeSMS:',
    reportStaysHere: 'لن يُرسل نص الرسالة ولا بيانات المرسل.',
    reportConfirm: 'نعم، أبلغ',
    reportDone: 'تم إرسال البلاغ. شكرًا!',
    reportFailed: 'تعذّر إرسال البلاغ. حاول مرة أخرى.',
    blockQuestion: 'هل تريد حظر المرسل؟',
    blockExplanation:
        'لا يوجد في الرسالة موقع للإبلاغ عنه، لذلك لن يُرسل أي شيء. ستنتقل الرسائل الجديدة من هذا المرسل إلى مجلد الرسائل المزعجة.',
    blockConfirm: 'نعم، احظره',
    blockDone: 'تم حظر المرسل.',
    blockFailed: 'تعذّر الحفظ. حاول مرة أخرى.',
    senderBlocked: 'لقد حظرت هذا المرسل',
    unblockSender: 'ألغِ الحظر',
    scamLinkLabel: 'رابط لموقع احتيال',
    scamLinkWarning:
        'احذروا! في هذه الرسالة رابط لموقع احتيال معروف. '
        'لا تدخلوا إليه، حتى لو كنتم تعرفون المرسل.',
    openLinkQuestion: 'هل تريد فتح هذا الموقع؟',
    openLinkConfirm: 'نعم، افتح',
    openLinkUnknown: 'لا يمكن أن نعرف مسبقًا إلى أين يؤدي هذا الرابط.',
    openLinkFailed: 'تعذّر فتح الموقع.',
    openLinkStopped: 'لم نفتح الرابط، لأنه لا يمكن التأكد من أنه آمن.',
    openLinkInside:
        'المرسل غير معروف، لذلك سيُفتح الموقع هنا، داخل SafeSMS. يمكنك أن تنظر، لكن لا يمكنك الكتابة.',
    browserClose: 'إغلاق الموقع',
    browserLookOnly: 'للنظر فقط، لا يمكن الكتابة',
    browserNoDownloads: 'منعنا تنزيل ملف.',
    browserNoApps: 'حاول الموقع فتح تطبيق آخر. منعنا ذلك.',
    browserScam:
        'أوقفنا هذا الموقع لأنه معروف كموقع احتيال. لم يُفتح. لا تدخلوا إليه بطريقة أخرى أيضًا.',
    guardianSetting: 'مساعدة من العائلة',
    guardianExplanation:
        'اختر شخصًا واحدًا تثق به، مثل ابنتك أو حفيدك. يمكنك أن تسأله عندما تبدو رسالة ما مشبوهة.',
    guardianSearch: 'ابحث عن اسم',
    guardianQuestion: 'هل تختار هذا الشخص؟',
    guardianGetsOf: 'ماذا سيُرسل إلى {x}؟',
    guardianGetsFirst: 'الآن',
    guardianGetsFirstText: 'رسالة واحدة: أنك طلبت المساعدة، وكيف يمكن إيقافها.',
    guardianGetsAlert: 'عند حظر رسالة احتيال',
    guardianGetsAlertText:
        'متى حدث ذلك وما نوع الاحتيال. رسالة واحدة في الساعة على الأكثر.',
    guardianGetsQuestion: 'عندما تسأل عن رسالة',
    guardianGetsQuestionText: 'الرسالة التي اخترتها فقط، وفقط بعد موافقتك.',
    guardianPrivacy: 'لن يُرسل محتوى رسائلك دون موافقتك.',
    guardianConfirm: 'نعم، أختاره',
    guardianFirstSms:
        'رسالة من تطبيق SafeSMS: اخترتك لمساعدتي في اكتشاف رسائل الاحتيال. إذا حُظرت عندي رسالة احتيال، أو أردت أن أسألك عن رسالة، فستصلك رسالة SMS مني. لإيقاف ذلك، اطلب مني أن أزيلك في إعدادات التطبيق.',
    guardianFailed: 'لم ينجح ذلك. حاول مرة أخرى.',
    guardianAlertOf:
        'تحديث من تطبيق SafeSMS: في {date} الساعة {time} حُظرت عندي رسالة احتيال. النوع: {kind}.',
    guardianAlertMoreOf: 'رسائل احتيال أخرى حُظرت منذ التحديث السابق: {n}.',
    scamKinds: {
      ScamKind.website: 'رابط إلى موقع احتيال معروف',
      ScamKind.parcel: 'دفع رسوم طرد',
      ScamKind.account: 'التحقق من حساب',
      ScamKind.payment: 'تحديث وسيلة دفع',
      ScamKind.prize: 'الفوز بجائزة',
      ScamKind.tax: 'استرداد ضريبة',
    },
    guardianRemove: 'أوقف المساعدة',
    guardianRemoveQuestion: 'هل تريد إيقاف المساعدة؟',
    guardianRemoveExplanationOf:
        'لن تُرسل رسائل أخرى إلى {x}. يمكنك الاختيار من جديد في أي وقت.',
    guardianRemoveConfirm: 'نعم، أوقفها',
    askGuardianOf: 'اسأل {x}',
    askGuardianQuestion: 'هل تريد إرسال الرسالة؟',
    askGuardianOnlyThis: 'سيُرسل هذا النص فقط، في رسالة SMS:',
    askGuardianNote: 'لن يكون بالإمكان الضغط على الروابط. لن يُرسل رقم المرسل.',
    askGuardianConfirm: 'نعم، أرسلها',
    askGuardianDoneOf: 'أُرسلت الرسالة إلى {x}',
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

  /// Above today's messages in a conversation.
  final String today;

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

  /// Settings row and title of the screen that changes the mode.
  final String modeSetting;

  /// Title over the two protection modes.
  final String modeQuestion;

  /// Button that chooses strict mode.
  final String modeStrict;

  /// What strict mode does.
  final String modeStrictNote;

  /// Warning under the strict choice when the app may not read the contacts.
  final String modeStrictNoContacts;

  /// Button that chooses filter mode.
  final String modeFilter;

  /// What filter mode does, and that it makes mistakes.
  final String modeFilterNote;

  /// The numbers of docs/sprint1-sms-accuracy.md (project corpus).
  final String modeFilterNumbers;

  /// Under the two modes during setup.
  final String modeChangeLater;

  /// Shown when the choice could not be saved.
  final String modeSaveFailed;

  /// Label of the PIN field.
  final String pinField;

  /// Title when the user chooses a PIN.
  final String pinChoose;

  /// Under the PIN field: that the PIN cannot be recovered, said first since a
  /// small phone shows only the start above the keyboard, and what it is for.
  final String pinChooseNote;

  /// Title when the user types the new PIN again.
  final String pinRepeat;

  /// Shown when the two PINs differ.
  final String pinMismatch;

  /// Title when the PIN is asked for.
  final String pinEnter;

  /// Shown when fewer than 4 digits were typed.
  final String pinTooShort;

  /// Shown after a wrong PIN.
  final String pinWrong;

  /// Shown after too many wrong PINs.
  final String pinLocked;

  /// Shown when the phone could not read or save the PIN.
  final String pinFailed;

  /// Button that sends the typed PIN.
  final String pinContinue;

  /// Title of the spam folder and the button that opens it.
  final String spamFolder;

  /// Shown when the hidden messages could not be read.
  final String spamFolderFailed;

  /// Group of messages from senders the user does not know.
  final String unknownSenders;

  /// Under it: which messages are there.
  final String unknownSendersNote;

  /// Group of messages blocked as scam; opens with the PIN.
  final String blockedAsScam;

  /// Under it: which messages are there.
  final String blockedAsScamNote;

  /// How many messages a group has, with `{n}`; see [hiddenCount].
  final String hiddenCountOf;

  /// Shown in a group without messages.
  final String noHiddenMessages;

  /// Button that moves a hidden message back to the inbox.
  final String releaseMessage;

  /// Title of the question before a message blocked as scam is released.
  final String releaseQuestion;

  /// The warning under it.
  final String releaseWarning;

  /// Button that agrees to release the message.
  final String releaseConfirm;

  /// Shown after a message was released.
  final String releaseDone;

  /// Shown when a message could not be released.
  final String releaseFailed;

  /// Stands for a picture where there is only room for words.
  final String picture;

  /// Shown in place of a picture that cannot be read.
  final String pictureFailed;

  /// Stands for a video or another file the app cannot show.
  final String otherFile;

  /// Under a hidden message that has a picture or a file.
  final String hiddenPicture;

  /// Button that reports a message.
  final String reportMessage;

  /// Title of the question before a website is reported.
  final String reportQuestion;

  /// Under it, followed by the names of the websites.
  final String reportExplanation;

  /// Under the names: what is not sent.
  final String reportStaysHere;

  /// Button that agrees to report the website.
  final String reportConfirm;

  /// Shown after the server confirmed the report.
  final String reportDone;

  /// Shown when the report could not be sent.
  final String reportFailed;

  /// Title of the question for a message without a website.
  final String blockQuestion;

  /// What blocking does, and that nothing is sent.
  final String blockExplanation;

  /// Button that agrees to block the sender.
  final String blockConfirm;

  /// Shown after the sender was blocked.
  final String blockDone;

  /// Shown when blocking or unblocking could not be saved.
  final String blockFailed;

  /// In a conversation with a sender the user blocked.
  final String senderBlocked;

  /// Button that stops blocking the sender.
  final String unblockSender;

  /// "Result [i] of [n]".
  String resultOf(int i, int n) =>
      searchResultOf.replaceAll('{i}', '$i').replaceAll('{n}', '$n');

  /// "Messages: [n]".
  String hiddenCount(int n) => hiddenCountOf.replaceAll('{n}', '$n');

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

  // A saved contact's message with a link to a known scam website.

  /// Short warning in place of the trust label, in the lists.
  final String scamLinkLabel;

  /// The warning above the message, in the conversation.
  final String scamLinkWarning;

  /// Asked before a link in a message opens, above the website's name.
  final String openLinkQuestion;

  /// The button that opens it.
  final String openLinkConfirm;

  /// Shown for a link shortener and for a site where anyone can publish.
  final String openLinkUnknown;

  /// Shown when no app on the phone could open the website.
  final String openLinkFailed;

  /// Shown when the check after the yes no longer allows the link.
  final String openLinkStopped;

  // The mini browser, for links of unknown senders.

  /// Under the question, for a link that opens in the mini browser.
  final String openLinkInside;

  /// Read for the button that closes the mini browser.
  final String browserClose;

  /// Under the name of a website where typing is blocked.
  final String browserLookOnly;

  /// Shown when the website tried to download a file.
  final String browserNoDownloads;

  /// Shown when the website tried to open another app.
  final String browserNoApps;

  /// Shown in place of a known scam website.
  final String browserScam;

  // The guardian: one person from the contacts who helps the user.

  /// Settings row and title of the screen where one person is picked who
  /// helps the user (the guardian).
  final String guardianSetting;

  /// Above the contacts.
  final String guardianExplanation;

  /// Label of the field that searches the contacts.
  final String guardianSearch;

  /// Title of the question before a guardian is set.
  final String guardianQuestion;

  /// With `{x}` for the name; see [guardianGets].
  final String guardianGetsOf;

  /// Heading over what will be sent to [name].
  String guardianGets(String name) =>
      guardianGetsOf.replaceAll('{x}', '\u2068$name\u2069');

  /// When the first SMS is sent.
  final String guardianGetsFirst;

  /// What the first SMS says.
  final String guardianGetsFirstText;

  /// When an alert is sent.
  final String guardianGetsAlert;

  /// What an alert says.
  final String guardianGetsAlertText;

  /// When a hidden message is sent.
  final String guardianGetsQuestion;

  /// What is sent then.
  final String guardianGetsQuestionText;

  /// Under the list of what is sent.
  final String guardianPrivacy;

  /// Button that sets the guardian.
  final String guardianConfirm;

  /// The SMS a new guardian gets: that they were named, what they will get
  /// and how to stop it. Without links, so that it does not look like a scam.
  final String guardianFirstSms;

  /// Shown when the guardian could not be set or removed.
  final String guardianFailed;

  /// The SMS about a blocked scam; see [guardianAlert].
  final String guardianAlertOf;

  /// Added to it when more were blocked since the last one.
  final String guardianAlertMoreOf;

  /// What each kind of scam is called in the alert.
  final Map<ScamKind, String> scamKinds;

  /// The SMS that tells the guardian about a scam of this [kind], blocked at
  /// [at], and that [more] were blocked since the last alert.
  String guardianAlert(ScamKind kind, DateTime at, {int more = 0}) {
    final minute = at.minute.toString().padLeft(2, '0');
    final alert = guardianAlertOf
        .replaceAll('{date}', '${at.day}.${at.month}')
        .replaceAll('{time}', '${at.hour}:$minute')
        .replaceAll('{kind}', scamKinds[kind]!);
    if (more == 0) return alert;
    return '$alert ${guardianAlertMoreOf.replaceAll('{n}', '$more')}';
  }

  /// Button that removes the guardian.
  final String guardianRemove;

  /// Asked before the guardian is removed.
  final String guardianRemoveQuestion;

  /// With `{x}` for the name; see [guardianRemoveExplanation].
  final String guardianRemoveExplanationOf;

  /// What stopping means, for [name].
  String guardianRemoveExplanation(String name) =>
      guardianRemoveExplanationOf.replaceAll('{x}', '\u2068$name\u2069');

  /// Button that removes the guardian.
  final String guardianRemoveConfirm;

  /// With `{x}` for the name; see [askGuardian].
  final String askGuardianOf;

  /// Button on a hidden message that asks [name] about it.
  String askGuardian(String name) =>
      askGuardianOf.replaceAll('{x}', '\u2068$name\u2069');

  /// Title of the question before a hidden message is sent to the guardian.
  final String askGuardianQuestion;

  /// Above the text that will be sent.
  final String askGuardianOnlyThis;

  /// Under the text that will be sent.
  final String askGuardianNote;

  /// Button that sends it.
  final String askGuardianConfirm;

  /// With `{x}` for the name; see [askGuardianDone].
  final String askGuardianDoneOf;

  /// Shown when the message went out to [name].
  String askGuardianDone(String name) =>
      askGuardianDoneOf.replaceAll('{x}', '\u2068$name\u2069');
}
