import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sodium/sodium_sumo.dart';

/// An ID is an Ed25519 public key plus a 4 byte checksum, in lowercase hex.
String encodeId(List<int> key) => [
  ...key,
  ...sha256.convert(key).bytes.take(4),
].map((b) => b.toRadixString(16).padLeft(2, '0')).join();

final _idShape = RegExp(r'^[0-9a-f]{72}$');

/// The public key inside an ID, or null when it is damaged.
Uint8List? keyFromId(String id) {
  if (!_idShape.hasMatch(id)) return null;
  final key = Uint8List.fromList([
    for (var i = 0; i < 64; i += 2)
      int.parse(id.substring(i, i + 2), radix: 16),
  ]);
  return encodeId(key) == id ? key : null;
}

/// This phone's keys. Private keys stay in the Keychain or Keystore and in
/// libsodium's guarded memory. They are never sent anywhere.
///
/// Messages use the format of the original Session protocol, built only from
/// libsodium calls: sign with your Ed25519 key, then seal the message, your
/// key and the signature to the friend's key. The server cannot read it, and
/// the friend can check who wrote it. It has no forward secrecy: somebody who
/// steals a phone's private key can read past messages they had recorded.
class Account {
  static const _vaultKey = 'identity_seed_v2';
  static const _pad = 160;

  final SodiumSumo _na;
  final KeyPair _sign;
  final KeyPair _box;
  final SecureKey _local;
  final String id;

  Account._(this._na, this._sign, this._box, this._local)
    : id = encodeId(_sign.publicKey);

  factory Account.fromSeed(SodiumSumo na, Uint8List seedBytes) {
    final seed = na.secureCopy(seedBytes);
    final sign = na.crypto.sign.seedKeyPair(seed);
    final box = KeyPair(
      publicKey: na.crypto.sign.pkToCurve25519(sign.publicKey),
      secretKey: na.crypto.sign.skToCurve25519(sign.secretKey),
    );
    // A separate key, derived from the seed, for chats stored on this phone.
    final local = na.secureCopy(
      Uint8List.fromList(
        sha256.convert([...utf8.encode('nudge-local-v1'), ...seedBytes]).bytes,
      ),
    );
    seed.dispose();
    return Account._(na, sign, box, local);
  }

  static const _vault = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  /// Without its keys, everything saved on this phone is unreadable for good.
  static Future<void> forget() => _vault.delete(key: _vaultKey);

  /// Loads this phone's keys, making them on first run.
  static Future<Account> load() async {
    final na = await SodiumSumoInit.init();
    final saved = await _vault.read(key: _vaultKey);
    if (saved != null) return Account.fromSeed(na, base64Decode(saved));
    final seed = na.randombytes.buf(32);
    await _vault.write(key: _vaultKey, value: base64Encode(seed));
    return Account.fromSeed(na, seed);
  }

  /// Proves to the server that this phone holds the key behind [id].
  Uint8List signIn(String domain, List<int> nonce) => _na.crypto.sign.detached(
    message: Uint8List.fromList([
      ...utf8.encode('nudge-auth-v1\n$domain\n$id\n'),
      ...nonce,
    ]),
    secretKey: _sign.secretKey,
  );

  /// Whether [publicKey] (hex) signed [message].
  bool verify(List<int> signature, List<int> message, String publicKey) =>
      signature.length == 64 &&
      _na.crypto.sign.verifyDetached(
        message: Uint8List.fromList(message),
        signature: Uint8List.fromList(signature),
        publicKey: _hexBytes(publicKey),
      );

  static Uint8List _hexBytes(String hex) => Uint8List.fromList([
    for (var i = 0; i + 1 < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ]);

  Uint8List encryptFor(String friendId, List<int> plain) {
    final theirs = _na.crypto.sign.pkToCurve25519(keyFromId(friendId)!);
    // Padding hides the length, so a sticker and a short text look the same.
    final body = <int>[...plain, 0x80];
    while (body.length % _pad != 0) {
      body.add(0);
    }
    final signature = _na.crypto.sign.detached(
      message: Uint8List.fromList([...body, ..._sign.publicKey, ...theirs]),
      secretKey: _sign.secretKey,
    );
    return _na.crypto.box.seal(
      message: Uint8List.fromList([...body, ..._sign.publicKey, ...signature]),
      publicKey: theirs,
    );
  }

  /// Opens a message for this phone. Null when it was not meant for us, was
  /// changed on the way, or its signature is wrong.
  ({String from, Uint8List plain})? decrypt(Uint8List cipher) {
    try {
      final all = _na.crypto.box.sealOpen(
        cipherText: cipher,
        publicKey: _box.publicKey,
        secretKey: _box.secretKey,
      );
      if (all.length < _pad + 96) return null;
      final cut = all.length - 96;
      final body = Uint8List.sublistView(all, 0, cut);
      final from = Uint8List.fromList(all.sublist(cut, cut + 32));
      final ok = _na.crypto.sign.verifyDetached(
        message: Uint8List.fromList([...body, ...from, ..._box.publicKey]),
        signature: Uint8List.fromList(all.sublist(cut + 32)),
        publicKey: from,
      );
      if (!ok) return null;
      final end = body.lastIndexWhere((b) => b != 0);
      if (end < 0 || body[end] != 0x80) return null;
      return (
        from: encodeId(from),
        plain: Uint8List.fromList(body.sublist(0, end)),
      );
    } on SodiumException {
      return null;
    } on RangeError {
      return null;
    }
  }

  /// The same for files, kept as bytes.
  Uint8List sealBytes(Uint8List plain) {
    final box = _na.crypto.secretBox;
    final nonce = _na.randombytes.buf(box.nonceBytes);
    return Uint8List.fromList([
      ...nonce,
      ...box.easy(message: plain, nonce: nonce, key: _local),
    ]);
  }

  Uint8List openBytes(Uint8List sealed) {
    final n = _na.crypto.secretBox.nonceBytes;
    return _na.crypto.secretBox.openEasy(
      cipherText: sealed.sublist(n),
      nonce: sealed.sublist(0, n),
      key: _local,
    );
  }

  String sealLocal(String text) {
    final box = _na.crypto.secretBox;
    final nonce = _na.randombytes.buf(box.nonceBytes);
    return base64Encode([
      ...nonce,
      ...box.easy(
        message: Uint8List.fromList(utf8.encode(text)),
        nonce: nonce,
        key: _local,
      ),
    ]);
  }

  String openLocal(String sealed) {
    final all = base64Decode(sealed);
    final n = _na.crypto.secretBox.nonceBytes;
    return utf8.decode(
      _na.crypto.secretBox.openEasy(
        cipherText: Uint8List.fromList(all.sublist(n)),
        nonce: Uint8List.fromList(all.sublist(0, n)),
        key: _local,
      ),
    );
  }
}
