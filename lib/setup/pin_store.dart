import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// The answer to one try of the PIN.
enum PinCheck {
  /// The right PIN.
  correct,

  /// A wrong PIN.
  wrong,

  /// Too many wrong tries; wait [PinStore.lockTime].
  locked,
}

/// Keeps the user's PIN, one for the whole app: the settings and the messages
/// blocked as scam.
///
/// Only a salted hash is stored, in the app's own folder, which other apps
/// cannot read. Four digits are few, so what stops guessing is the wait after
/// [maxFailures] wrong tries; it also survives a restart.
class PinStore {
  /// Creates the store on [file]. [now] is for tests.
  const PinStore(this.file, {DateTime Function() now = DateTime.now})
    : _now = now;

  /// File name inside the app's files folder.
  static const fileName = 'pin.json';

  /// How many digits a PIN has.
  static const length = 4;

  /// Wrong tries before the wait.
  static const maxFailures = 5;

  /// How long to wait after that, and after every further wrong try.
  static const lockTime = Duration(minutes: 1);

  static const _rounds = 10000;

  /// Where the hash is kept.
  final File file;

  final DateTime Function() _now;

  /// Whether [pin] can be a PIN.
  static bool isValid(String pin) => RegExp(r'^[0-9]{4}$').hasMatch(pin);

  /// Whether the user has a PIN. False for a damaged file as well: the user
  /// then chooses a new one instead of being locked out for good.
  Future<bool> isSet() async => await _read() != null;

  /// Stores [pin] and forgets the wrong tries.
  Future<void> set(String pin) async {
    if (!isValid(pin)) throw ArgumentError('A PIN has $length digits');
    final random = Random.secure();
    final salt = [for (var i = 0; i < 16; i++) random.nextInt(256)];
    await _write(
      _Pin(salt: salt, hash: _hash(pin, salt, _rounds), rounds: _rounds),
    );
  }

  /// Tries [pin]. While locked, even the right PIN is not looked at.
  Future<PinCheck> check(String pin) async {
    final stored = await _read();
    if (stored == null) return PinCheck.wrong;
    final wait = stored.lockedUntil?.difference(_now());
    // A longer wait means that the phone's clock was turned back.
    if (wait != null && wait > Duration.zero && wait <= lockTime) {
      return PinCheck.locked;
    }
    if (_same(_hash(pin, stored.salt, stored.rounds), stored.hash)) {
      if (stored.failures > 0) await _write(stored.withFailures(0, null));
      return PinCheck.correct;
    }
    final failures = stored.failures + 1;
    final locks = failures >= maxFailures;
    await _write(
      stored.withFailures(failures, locks ? _now().add(lockTime) : null),
    );
    return locks ? PinCheck.locked : PinCheck.wrong;
  }

  Future<_Pin?> _read() async {
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    try {
      return _Pin.fromJson(jsonDecode(utf8.decode(bytes)));
    } on FormatException {
      return null;
    }
  }

  Future<void> _write(_Pin pin) async {
    await file.parent.create(recursive: true);
    // The new file replaces the old one in one step.
    final draft = File('${file.path}.tmp');
    await draft.writeAsString(jsonEncode(pin.toJson()), flush: true);
    await draft.rename(file.path);
  }

  /// PBKDF2 with HMAC-SHA-256 (RFC 8018), one block.
  static List<int> _hash(String pin, List<int> salt, int rounds) {
    final hmac = Hmac(sha256, utf8.encode(pin));
    var block = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    final result = [...block];
    for (var round = 1; round < rounds; round++) {
      block = hmac.convert(block).bytes;
      for (var i = 0; i < result.length; i++) {
        result[i] ^= block[i];
      }
    }
    return result;
  }

  static bool _same(List<int> a, List<int> b) {
    var difference = a.length ^ b.length;
    for (var i = 0; i < a.length && i < b.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }
}

class _Pin {
  const _Pin({
    required this.salt,
    required this.hash,
    required this.rounds,
    this.failures = 0,
    this.lockedUntil,
  });

  factory _Pin.fromJson(Object? json) {
    if (json case {
      'salt': final String salt,
      'hash': final String hash,
      'rounds': final int rounds,
      'failures': final int failures,
    } when rounds > 0) {
      final lockedUntil = json['lockedUntil'];
      return _Pin(
        salt: base64Decode(salt),
        hash: base64Decode(hash),
        rounds: rounds,
        failures: failures,
        lockedUntil: lockedUntil is int
            ? DateTime.fromMillisecondsSinceEpoch(lockedUntil)
            : null,
      );
    }
    throw const FormatException('Not a PIN file');
  }

  final List<int> salt;
  final List<int> hash;
  final int rounds;
  final int failures;
  final DateTime? lockedUntil;

  _Pin withFailures(int failures, DateTime? lockedUntil) => _Pin(
    salt: salt,
    hash: hash,
    rounds: rounds,
    failures: failures,
    lockedUntil: lockedUntil,
  );

  Map<String, Object?> toJson() => {
    'salt': base64Encode(salt),
    'hash': base64Encode(hash),
    'rounds': rounds,
    'failures': failures,
    'lockedUntil': lockedUntil?.millisecondsSinceEpoch,
  };
}
