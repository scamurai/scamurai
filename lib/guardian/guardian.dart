import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../contacts/contacts_repository.dart';
import '../sms/confirmed_send.dart';
import '../sms/message_repository.dart';
import 'guardian_question.dart';

/// Remembers the guardian: the one person from the contacts who helps the
/// user with suspicious messages. A small file inside the app's own folder.
/// The screens and the background engine that decides incoming SMS run
/// separately, so the file is read each time instead of kept in memory.
class GuardianStore {
  /// Creates the store on [file].
  const GuardianStore(this.file);

  /// File name inside the app's files folder.
  static const fileName = 'guardian.json';

  /// Where the guardian is kept.
  final File file;

  /// The guardian, or null without one. A damaged file also gives null:
  /// better no guardian than an SMS to a number the user did not choose.
  Future<Contact?> read() async {
    try {
      if (!await file.exists()) return null;
      final json = jsonDecode(await file.readAsString());
      if (json is! Map<String, Object?>) return null;
      final name = json['name'];
      final number = json['number'];
      if (name is String && number is String && number.trim().isNotEmpty) {
        return Contact(name: name, number: number);
      }
    } on Exception catch (e) {
      // Without the error's text, which can hold the name and the number.
      debugPrint('SafeSMS: reading the guardian failed: ${e.runtimeType}');
    }
    return null;
  }

  /// The language in which the guardian was told, `he` or `ar`. The background
  /// engine writes to them in it, because it does not know the app's language.
  Future<String> language() async {
    try {
      final json = jsonDecode(await file.readAsString());
      if (json is Map<String, Object?> && json['language'] == 'ar') return 'ar';
    } on Exception catch (e) {
      debugPrint('SafeSMS: reading the language failed: ${e.runtimeType}');
    }
    return 'he';
  }

  /// Makes [guardian] the only one, told in [language]. The new file replaces
  /// the old one in one step. [tell] runs just before that step, when
  /// everything else has worked. Throws when it cannot be saved or [tell]
  /// throws; then nothing changes.
  Future<void> write(
    Contact guardian, {
    String language = 'he',
    Future<void> Function()? tell,
  }) async {
    await file.parent.create(recursive: true);
    final draft = File('${file.path}.tmp');
    await draft.writeAsString(
      jsonEncode({
        'name': guardian.name,
        'number': guardian.number,
        'language': language,
      }),
      flush: true,
    );
    try {
      await tell?.call();
    } on Object {
      await draft.delete();
      rethrow;
    }
    await draft.rename(file.path);
  }

  /// Leaves the user without a guardian. Throws when that fails.
  Future<void> clear() async {
    if (await file.exists()) await file.delete();
  }
}

/// Names and removes the guardian. It all works by SMS from this phone: no
/// server, no account and no app on the guardian's phone (#230).
class GuardianController {
  /// Creates it on [store]. The first SMS goes out through [messages], so the
  /// user sees it in the conversation with the guardian.
  const GuardianController(this.store, this.messages);

  /// Keeps the guardian.
  final GuardianStore store;

  /// Sends the first SMS.
  final MessageRepository messages;

  /// The guardian right now, or null.
  Future<Contact?> read() => store.read();

  /// Sends [contact] the [firstSms], which says in [language] that they were
  /// named and how to stop it, and makes them the guardian once it went out.
  /// Call it only after the user's yes.
  ///
  /// Throws when it fails, and then nothing changed: nobody is a guardian
  /// without having been told, also when the app is closed meanwhile.
  Future<void> name(
    Contact contact, {
    required String firstSms,
    String language = 'he',
  }) => store.write(
    contact,
    language: language,
    tell: () => sendSmsAndConfirm(messages, contact.number, firstSms),
  );

  /// Asks [guardian] about a hidden message that says [body]. They get only
  /// [guardianQuestion] of it. Call it only after the user saw that text and
  /// [guardian], and said yes.
  ///
  /// Returns once it went out. Throws when it did not, and when [guardian] is
  /// not the guardian any more.
  Future<void> ask(Contact guardian, String body) async {
    final current = await store.read();
    if (current?.number != guardian.number) {
      throw StateError('not the guardian');
    }
    await sendSmsAndConfirm(messages, guardian.number, guardianQuestion(body));
  }

  /// Leaves the user without a guardian. Nothing is sent.
  Future<void> remove() => store.clear();
}
