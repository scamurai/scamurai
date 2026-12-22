import 'package:safesms/sms/message_repository.dart';

/// Made-up conversations for the design directions, in Hebrew or Arabic.
/// Clock times are fixed so that screenshots do not change from run to run.
List<Message> designSamples(String languageCode) {
  final arabic = languageCode == 'ar';
  final now = DateTime.now();
  DateTime at(int daysAgo, int hour, int minute) =>
      DateTime(now.year, now.month, now.day - daysAgo, hour, minute);
  var id = 0;
  Message message(
    String address,
    DateTime time, {
    required String he,
    required String ar,
    (String, String)? name,
    bool incoming = true,
  }) => Message(
    id: '${id++}',
    address: address,
    body: arabic ? ar : he,
    timestamp: time,
    isIncoming: incoming,
    contactName: name == null ? null : (arabic ? name.$2 : name.$1),
  );

  const daughter = ('מיכל', 'ميسون');
  const neighbour = ('רחל', 'رحاب');
  const grandson = ('יונתן', 'يوسف');
  return [
    message(
      '+972500000001',
      at(0, 9, 5),
      name: daughter,
      he: 'בוקר טוב אמא, איך ישנת?',
      ar: 'صباح الخير يا أمي، كيف نمتِ؟',
    ),
    message(
      '+972500000001',
      at(0, 9, 12),
      name: daughter,
      incoming: false,
      he: 'בוקר טוב מתוקה, ישנתי טוב',
      ar: 'صباح النور يا حبيبتي، نمت جيدًا',
    ),
    message(
      '+972500000001',
      at(0, 9, 30),
      name: daughter,
      he: 'אני מגיעה אלייך ב-17:00 עם הילדים',
      ar: 'سأصل إليكِ الساعة 17:00 مع الأولاد',
    ),
    message(
      '+972500000001',
      at(0, 9, 41),
      name: daughter,
      he: 'אל תשכחי לקחת את הכדורים',
      ar: 'لا تنسي أن تأخذي الدواء',
    ),
    message(
      '+972500000099',
      at(0, 9, 20),
      he: 'שלום, המרשם שלך מוכן לאיסוף בבית המרקחת',
      ar: 'مرحبًا، وصفتك الطبية جاهزة للاستلام من الصيدلية',
    ),
    message(
      '+972500000003',
      at(0, 8, 15),
      name: neighbour,
      incoming: false,
      he: 'כן, בואי',
      ar: 'نعم، تعالي',
    ),
    message(
      '+972500000002',
      at(1, 18, 0),
      name: grandson,
      he: 'סבתא, מזל טוב! אוהב אותך ❤️',
      ar: 'جدتي، كل عام وأنتِ بخير! أحبك ❤️',
    ),
    message(
      'Clinic',
      at(1, 10, 0),
      he: 'תזכורת: תור לד"ר כהן ביום ראשון בשעה 09:30',
      ar: 'تذكير: موعدك مع الدكتور كوهين يوم الأحد الساعة 09:30',
    ),
  ];
}
