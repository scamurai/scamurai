import 'dart:async';
import 'dart:typed_data';

import 'message_repository.dart';

/// In-memory [MessageRepository] with Hebrew sample conversations.
///
/// For building and testing screens before the real SMS store (A2) is ready.
class FakeMessageRepository implements MessageRepository {
  /// Creates the repository, pre-filled with sample data.
  FakeMessageRepository() {
    _messages.addAll(_samples());
  }

  final _messages = <Message>[];
  final _controller = StreamController<Message>.broadcast();
  int _nextId = 1000;

  @override
  Future<List<Message>> conversations() async {
    final latest = <String, Message>{};
    for (final m in _messages) {
      final current = latest[m.address];
      if (current == null || m.timestamp.isAfter(current.timestamp)) {
        latest[m.address] = m;
      }
    }
    return latest.values.toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  }

  @override
  Future<List<Message>> messages(
    String address, {
    DateTime? before,
    int limit = messagePageSize,
  }) async {
    final all =
        _messages
            .where((m) => m.address == address)
            .where((m) => before == null || m.timestamp.isBefore(before))
            .toList()
          ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return all.length <= limit ? all : all.sublist(all.length - limit);
  }

  @override
  Future<List<Message>> search(
    String text, {
    String? address,
    int limit = messagePageSize,
  }) async {
    final needle = text.trim().toLowerCase();
    if (needle.isEmpty) return const [];
    final found =
        _messages
            .where((m) => address == null || m.address == address)
            .where((m) => m.body.toLowerCase().contains(needle))
            .toList()
          ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return found.take(limit).toList();
  }

  @override
  Future<void> send(String address, String body) async {
    final known = _messages.where((m) => m.address == address);
    _store(
      Message(
        id: '${_nextId++}',
        address: address,
        body: body,
        timestamp: DateTime.now(),
        isIncoming: false,
        contactName: known.isEmpty ? null : known.first.contactName,
      ),
    );
  }

  @override
  Future<void> resend(Message message) async => announceChanged(
    Message(
      id: message.id,
      address: message.address,
      body: message.body,
      timestamp: DateTime.now(),
      isIncoming: false,
      contactName: message.contactName,
    ),
  );

  @override
  Future<void> saveIncoming(Message message) async => _store(message);

  @override
  Future<Uint8List?> picture(String id) async => null;

  @override
  Future<String?> contactName(String address) async {
    for (final m in _messages) {
      if (m.address == address && m.contactName != null) return m.contactName;
    }
    return null;
  }

  @override
  Stream<Message> get newMessages => _controller.stream;

  /// Replaces the stored message with [changed]'s id and announces it, the
  /// way the phone reports a send that failed after the fact.
  void announceChanged(Message changed) {
    final index = _messages.indexWhere((m) => m.id == changed.id);
    if (index >= 0) _messages[index] = changed;
    _controller.add(changed);
  }

  void _store(Message m) {
    _messages.add(m);
    _controller.add(m);
  }
}

List<Message> _samples() {
  final now = DateTime.now();
  DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));
  var id = 0;
  Message msg(
    String address,
    String body,
    int minutesAgo, {
    bool incoming = true,
    String? name,
  }) => Message(
    id: '${id++}',
    address: address,
    body: body,
    timestamp: ago(minutesAgo),
    isIncoming: incoming,
    contactName: name,
  );

  const daughter = '+972500000001';
  const grandson = '+972500000002';
  const neighbour = '+972500000003';
  const clinic = 'Clinic';
  const unknown = '+972500000099';

  return [
    msg(daughter, 'בוקר טוב אמא, איך ישנת?', 300, name: 'מיכל'),
    msg(
      daughter,
      'בוקר טוב מתוקה, ישנתי טוב',
      290,
      incoming: false,
      name: 'מיכל',
    ),
    msg(daughter, 'אני מגיעה אלייך ב-17:00 עם הילדים', 45, name: 'מיכל'),
    msg(grandson, 'סבתא, מזל טוב! אוהב אותך ❤️', 1440, name: 'יונתן'),
    msg(grandson, 'תודה חמוד שלי', 1430, incoming: false, name: 'יונתן'),
    msg(clinic, 'תזכורת: תור לד"ר כהן ביום ראשון 1.12 בשעה 09:30', 600),
    msg(neighbour, 'יש לך במקרה ביצים? אני עוברת עוד רגע', 120, name: 'רחל'),
    msg(neighbour, 'כן, בואי', 115, incoming: false, name: 'רחל'),
    msg(unknown, 'שלום, המרשם שלך מוכן לאיסוף בבית המרקחת', 20),
    msg(daughter, 'אל תשכחי לקחת את הכדורים', 10, name: 'מיכל'),
  ];
}
