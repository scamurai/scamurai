import 'package:flutter/services.dart';

/// A saved contact with one phone number.
class Contact {
  /// Creates a contact.
  const Contact({required this.name, required this.number});

  /// Display name, as saved on the phone.
  final String name;

  /// Phone number, as saved on the phone.
  final String number;
}

/// Finds saved contacts for the new-message screen.
abstract interface class ContactsRepository {
  /// Contacts whose name or number matches [query], sorted by name. An empty
  /// [query] returns the first contacts in the address book.
  Future<List<Contact>> search(String query);
}

/// [ContactsRepository] on the phone's address book, through the
/// `safesms/contacts` channel (`ContactsChannel.kt`). Needs READ_CONTACTS;
/// without it every search is empty.
class AndroidContactsRepository implements ContactsRepository {
  /// Creates it. [channel] is for tests.
  const AndroidContactsRepository({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  /// Name of the platform channel; must match `ContactsChannel.NAME`.
  static const channelName = 'safesms/contacts';

  final MethodChannel _channel;

  @override
  Future<List<Contact>> search(String query) async {
    try {
      final args = {'query': query};
      final rows = await _channel.invokeListMethod<Object?>('search', args);
      return [
        for (final row in rows ?? const <Object?>[])
          if (row case {'name': final String name, 'number': final String n})
            Contact(name: name, number: n),
      ];
    } on PlatformException {
      return [];
    }
  }
}

/// In-memory [ContactsRepository] matching the people in
/// `FakeMessageRepository`, for tests and running off a phone.
class FakeContactsRepository implements ContactsRepository {
  /// Creates it with [contacts], or the default sample people.
  FakeContactsRepository([List<Contact>? contacts])
    : _contacts = contacts ?? _samples;

  static const _samples = [
    Contact(name: 'מיכל', number: '+972500000001'),
    Contact(name: 'יונתן', number: '+972500000002'),
    Contact(name: 'רחל', number: '+972500000003'),
    Contact(name: 'מיכאל כהן', number: '+972500000004'),
    Contact(name: 'أحمد', number: '+972500000005'),
  ];

  final List<Contact> _contacts;

  @override
  Future<List<Contact>> search(String query) async {
    final q = query.trim().toLowerCase();
    final digits = q.replaceAll(RegExp(r'\D'), '');
    bool matches(Contact c) =>
        q.isEmpty ||
        c.name.toLowerCase().contains(q) ||
        (digits.isNotEmpty && c.number.contains(digits));
    return _contacts.where(matches).toList();
  }
}
