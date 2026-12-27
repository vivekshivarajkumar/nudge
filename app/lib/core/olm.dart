import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vodozemac/vodozemac.dart' as olm;

import 'crypto.dart';
import 'quantum.dart';

/// One Olm session per pair. Only call inside the transport's serial executor.
/// All frames, including setup, are inside signed recipient-bound envelopes.
/// The lower ID initiates even when both contacts start at the same time.
class OlmChannel {
  final Account account;
  final String peer;
  final SharedPreferences prefs;
  late final bool initiator = account.id.compareTo(peer) < 0;
  late final String slot =
      'olm.${Hmac(sha256, account.sessionKey).convert(ascii.encode(peer))}';
  olm.Session? _session;
  olm.Account? _offer;
  String? _identity;
  bool get ready => _session != null;
  late final quantum = QuantumLock(account, peer, offers: !initiator);

  OlmChannel(this.account, this.peer, this.prefs) {
    final saved = prefs.getString(slot);
    if (saved == null) return;
    final record = jsonDecode(account.openLocal(saved));
    if (record['slot'] != slot) throw StateError('Incorrect session');
    if (record['quantum'] case final Map<String, dynamic> q) quantum.load(q);
    if (record['offer'] case final String pickle) {
      _offer = olm.Account.fromPickleEncrypted(
        pickle: pickle,
        pickleKey: account.sessionKey,
      );
    } else if (record['session'] != null) {
      _session = olm.Session.fromPickleEncrypted(
        pickle: record['session'],
        pickleKey: account.sessionKey,
      );
      _identity = record['identity'];
    }
  }

  Future<void> save() async {
    if (!ready && _offer == null && quantum.isEmpty) return;
    final key = account.sessionKey;
    final value = account.sealLocal(
      jsonEncode({
        'slot': slot,
        if (_offer != null) 'offer': _offer!.toPickleEncrypted(key),
        if (ready) 'session': _session!.toPickleEncrypted(key),
        if (_identity != null) 'identity': _identity,
        if (!quantum.isEmpty) 'quantum': quantum.toJson(),
      }),
    );
    if (!await prefs.setString(slot, value)) {
      throw StateError('Could not persist Olm state');
    }
  }

  // Binary framing avoids a second layer of base64 on large file chunks.
  // 2 is a request, 3 an offer, 0 and 1 are Olm pre-key and normal packets.
  static const _version = 0x82;
  Uint8List begin() {
    if (ready) throw StateError('Already connected');
    if (initiator) return Uint8List.fromList([_version, 2]);
    final keys = _offer ??= olm.Account()..generateOneTimeKeys(1);
    return Uint8List.fromList([
      _version,
      3,
      ...keys.curve25519Key.toBytes(),
      ...keys.oneTimeKeys.values.single.toBytes(),
    ]);
  }

  Uint8List encrypt(String text) {
    final packet = _session!.encrypt(text);
    final frame = Uint8List.fromList([
      _version,
      packet.messageType,
      if (packet.messageType == 0)
        ...base64.decode(base64.normalize(_identity!)),
      ...base64.decode(base64.normalize(packet.ciphertext)),
    ]);
    return quantum.close(frame);
  }

  /// Discard invalid frames and spent message keys without committing state.
  /// An empty Olm plaintext is a handshake confirmation.
  ({Uint8List? reply, String? text})? receive(
    Uint8List data, {
    required bool live,
  }) {
    if (data.isEmpty) return null;
    try {
      if (data.first == QuantumLock.version) {
        final inside = quantum.open(data);
        // Only Olm packets are ever locked twice.
        if (inside == null || inside.length < 2 || inside[1] > 1) return null;
        data = inside;
      }
      if (data.length < 2 || data.first != _version) return null;
      final kind = data[1];
      if (kind == 2 && !live && !initiator && !ready && data.length == 2) {
        return (reply: begin(), text: null);
      }
      if (kind == 3 && !live && initiator && data.length == 66) {
        if (ready && _session!.hasReceivedMessage) return null;
        if (!ready) {
          final local = olm.Account();
          _identity = local.curve25519Key.toBase64();
          _session = local.createOutboundSession(
            identityKey: olm.Curve25519PublicKey.fromBytes(data.sublist(2, 34)),
            oneTimeKey: olm.Curve25519PublicKey.fromBytes(data.sublist(34)),
          );
        }
        return (reply: encrypt(''), text: null);
      }
      if (kind > 1 || data.length <= (kind == 0 ? 34 : 2)) return null;
      final ciphertext = base64Encode(data.sublist(kind == 0 ? 34 : 2))
          .replaceAll('=', '');
      if (!ready) {
        if (kind != 0 || initiator || _offer == null || live) return null;
        final inbound = _offer!.createInboundSession(
          theirIdentityKey: olm.Curve25519PublicKey.fromBytes(
            data.sublist(2, 34),
          ),
          preKeyMessageBase64: ciphertext,
        );
        _session = inbound.session;
        _offer = null;
        return (reply: encrypt(''), text: inbound.plaintext);
      }
      final text = _session!.decrypt(messageType: kind, ciphertext: ciphertext);
      return (
        reply: kind == 0 && text.isEmpty ? encrypt('') : null,
        text: text,
      );
    } catch (_) {
      return null;
    }
  }
}
