import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../contacts/contacts_repository.dart';
import '../sms/confirmed_send.dart';
import '../sms/message_repository.dart';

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

  /// Makes [guardian] the only one. The new file replaces the old one in one
  /// step. [tell] runs just before that step, when everything else has worked.
  /// Throws when it cannot be saved or [tell] throws; then nothing changes.
  Future<void> write(Contact guardian, {Future<void> Function()? tell}) async {
    await file.parent.create(recursive: true);
    final draft = File('${file.path}.tmp');
    await draft.writeAsString(
      jsonEncode({'name': guardian.name, 'number': guardian.number}),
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

  /// Sends [contact] the [firstSms], which says that they were named and how
  /// to stop it, and makes them the guardian once it went out. Call it only
  /// after the user's yes.
  ///
  /// Throws when it fails, and then nothing changed: nobody is a guardian
  /// without having been told, also when the app is closed meanwhile.
  Future<void> name(Contact contact, {required String firstSms}) => store.write(
    contact,
    tell: () => sendSmsAndConfirm(messages, contact.number, firstSms),
  );

  /// Leaves the user without a guardian. Nothing is sent.
  Future<void> remove() => store.clear();
}
