import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'crypto.dart';
import 'mailbox.dart';
import 'ratchet.dart';

/// Every [Ratchet], kept encrypted on this phone. It belongs to a pair of IDs,
/// ours and theirs, and is worth nothing for any other pair. Only call inside
/// the transport's serial executor.
///
/// Every use starts from what was saved last. If something fails halfway, the
/// message can come again and still be opened.
class Ratchets {
  final Account account;
  final SharedPreferences prefs;
  final _saved = <String, Map<String, dynamic>>{};
  static const _prefix = 'ratchet.';

  Ratchets(this.account, this.prefs) {
    for (final key in prefs.getKeys().where((k) => k.startsWith(_prefix))) {
      final Map<String, dynamic> record = jsonDecode(
        account.openLocal(prefs.getString(key)!),
      );
      if (_slot(record['me'], record['peer']) != key) {
        throw StateError('Incorrect ratchet');
      }
      _saved[key] = record;
    }
  }

  String _slot(String me, String peer) =>
      '$_prefix${Hmac(sha256, account.sessionKey).convert(ascii.encode('$me$peer'))}';

  /// [opened] is the packet that it has just opened.
  Future<void> save(
    Mailbox box,
    String peer,
    Ratchet r, {
    Uint8List? opened,
  }) async {
    final slot = _slot(box.id, peer);
    final done = [...?(_saved[slot]?['done'] as List?)];
    // In a group nobody can tell whose a strange packet would be.
    if (opened != null && box.group == null) done.add(_short(opened));
    if (done.length > _mostDone) done.removeRange(0, done.length - _mostDone);
    final record = {
      'me': box.id,
      'peer': peer,
      'state': r.toJson(),
      if (done.isNotEmpty) 'done': done,
    };
    final value = account.sealLocal(jsonEncode(record));
    if (!await prefs.setString(slot, value)) {
      throw StateError('Could not save a ratchet');
    }
    _saved[slot] = record;
  }

  /// The server gives a packet again when it did not hear that it came.
  static const _mostDone = 40;
  static String _short(Uint8List packet) =>
      base64Encode(sha256.convert(packet).bytes.sublist(0, 9));

  /// Whether it was opened here before.
  bool had(Mailbox box, String peer, Uint8List packet) =>
      (_saved[_slot(box.id, peer)]?['done'] as List?)?.contains(
        _short(packet),
      ) ??
      false;

  /// Null until one of the two has started.
  Ratchet? of(Mailbox box, String peer) => switch (_saved[_slot(
    box.id,
    peer,
  )]?['state']) {
    final Map<String, dynamic> state => Ratchet.load(box.account, peer, state),
    _ => null,
  };

  /// Whose packet this is. It does not say so itself, only which mailbox it
  /// was for.
  (String, Ratchet)? find(Mailbox box, Uint8List packet) {
    for (final peer in box.people.keys) {
      final r = of(box, peer);
      if (r != null && r.fits(packet)) return (peer, r);
    }
    return null;
  }

  Future<void> forget(Mailbox box, [String? peer]) async {
    for (final MapEntry(:key, :value) in _saved.entries.toList()) {
      if (value['me'] != box.id || peer != null && value['peer'] != peer) {
        continue;
      }
      _saved.remove(key);
      await prefs.remove(key);
    }
  }
}
