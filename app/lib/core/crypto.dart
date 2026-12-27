import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show Hmac, sha256;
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

/// The platform's secure storage holds a seed and independent storage keys.
/// Everything saved on this phone is locked with them. For every chat there is
/// [another] one with an ID of its own.
class Account {
  static const _vaultKey = 'identity_seed_v2';

  final SodiumSumo _na;
  final KeyPair _sign;
  final KeyPair _box;
  final SecureKey _local;
  late SecureKey _hidden;
  late SecureKey _media;
  late Uint8List sessionKey;

  final String id;

  Account._(this._na, this._sign, this._box, this._local)
    : id = encodeId(_sign.publicKey);

  factory Account.fromSeed(
    SodiumSumo na,
    Uint8List seedBytes, {
    Uint8List? hidden,
    Uint8List? media,
    Uint8List? sessions,
  }) {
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
    return Account._(na, sign, box, local)
      .._hidden = na.secureCopy(hidden ?? na.randombytes.buf(32))
      .._media = na.secureCopy(media ?? na.randombytes.buf(32))
      ..sessionKey = sessions ?? na.randombytes.buf(32);
  }

  /// Another ID on this phone. What is stored here is locked as before.
  Account another(Uint8List seedBytes) {
    final seed = _na.secureCopy(seedBytes);
    final sign = _na.crypto.sign.seedKeyPair(seed);
    seed.dispose();
    final box = KeyPair(
      publicKey: _na.crypto.sign.pkToCurve25519(sign.publicKey),
      secretKey: _na.crypto.sign.skToCurve25519(sign.secretKey),
    );
    return Account._(_na, sign, box, _local)
      .._hidden = _hidden
      .._media = _media
      ..sessionKey = sessionKey;
  }

  Uint8List fresh(int bytes) => _na.randombytes.buf(bytes);

  static const _vault = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  /// Without its keys, everything saved on this phone is unreadable for good.
  static Future<void> forget() async {
    for (final key in [_vaultKey, 'hidden_v1', 'media_v1', 'sessions_v1']) {
      await _vault.delete(key: key);
    }
  }

  /// Loads this phone's keys, making them on first run.
  static Future<Account> load() async {
    final na = await SodiumSumoInit.init();
    Future<Uint8List> secret(String name) async {
      final saved = await _vault.read(key: name);
      if (saved != null) return base64Decode(saved);
      final value = na.randombytes.buf(32);
      await _vault.write(key: name, value: base64Encode(value));
      return value;
    }

    return Account.fromSeed(
      na,
      await secret(_vaultKey),
      hidden: await secret('hidden_v1'),
      media: await secret('media_v1'),
      sessions: await secret('sessions_v1'),
    );
  }

  // Direction matters. Scanning one's own code cannot verify the peer.
  Uint8List _qrBody(String sender, String recipient) =>
      utf8.encode('nudge-contact-v1\n$sender\n$recipient');

  String contactCode(String peer) {
    final proof = _na.crypto.sign.detached(
      message: _qrBody(id, peer),
      secretKey: _sign.secretKey,
    );
    return 'nudge-verify-v1:${base64UrlEncode(proof)}';
  }

  bool matchesContact(String peer, String code) {
    const prefix = 'nudge-verify-v1:';
    if (peer == id ||
        keyFromId(peer) == null ||
        !code.startsWith(prefix) ||
        code.length != prefix.length + 88) {
      return false;
    }
    try {
      return verify(
        base64Url.decode(code.substring(prefix.length)),
        _qrBody(peer, id),
        peer.substring(0, 64),
      );
    } on FormatException {
      return false;
    }
  }

  /// Proves to the server that this phone holds the key behind [id].
  Uint8List signIn(String domain, List<int> nonce) => _na.crypto.sign.detached(
    message: Uint8List.fromList([
      ...utf8.encode('nudge-auth-v1\n$domain\n$id\n'),
      ...nonce,
    ]),
    secretKey: _sign.secretKey,
  );

  /// A secret that only the owner of this ID and the owner of [peer] can work
  /// out. It proves both of them to each other, and to nobody else.
  Uint8List between(String peer) {
    final secret = _na.crypto.scalarmult(
      n: _box.secretKey,
      p: _na.crypto.sign.pkToCurve25519(keyFromId(peer)!),
    );
    final bytes = secret.extractBytes();
    secret.dispose();
    return Uint8List.fromList(
      sha256.convert([...utf8.encode('nudge-between-v2'), ...bytes]).bytes,
    );
  }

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

  /// Whether anything can be encrypted for [id]. Some strings have a good
  /// checksum and are no key, and some keys can sign and not receive.
  bool reaches(String id) {
    final key = keyFromId(id);
    return key != null && _receives(key);
  }

  bool _receives(Uint8List key) {
    try {
      _na.crypto.sign.pkToCurve25519(key);
      return true;
    } on SodiumException {
      return false;
    }
  }

  /// An envelope that only [friendId] can open. What is in it proves itself.
  Uint8List sealFor(String friendId, Uint8List packet) => _na.crypto.box.seal(
    message: packet,
    publicKey: _na.crypto.sign.pkToCurve25519(keyFromId(friendId)!),
  );

  /// Null when it was not meant for this phone.
  Uint8List? unseal(Uint8List cipher) {
    try {
      return _na.crypto.box.sealOpen(
        cipherText: cipher,
        publicKey: _box.publicKey,
        secretKey: _box.secretKey,
      );
    } on SodiumException {
      return null;
    } on RangeError {
      return null;
    }
  }

  /// A key from the hidden pattern. There are few patterns, so each guess is
  /// made slow, and needs a secret from this phone's secure storage as well.
  Future<Uint8List> fromPattern(
    String dots,
    Uint8List salt, {
    required int ops,
    required int mem,
  }) async {
    final slow = mem < 1 << 20
        ? _argon(_na, dots, salt, ops, mem)
        : await Isolate.run(
            () async =>
                _argon(await SodiumSumoInit.init(), dots, salt, ops, mem),
          );
    final half = _hidden.extractBytes();
    final key = Hmac(
      sha256,
      half,
    ).convert([...utf8.encode('nudge-pattern-v1'), ...slow]).bytes;
    half.fillRange(0, half.length, 0);
    slow.fillRange(0, slow.length, 0);
    return Uint8List.fromList(key);
  }

  static Uint8List _argon(
    SodiumSumo na,
    String dots,
    Uint8List salt,
    int ops,
    int mem,
  ) {
    final key = na.crypto.pwhash.callRaw(
      outLen: 32,
      password: Int8List.fromList(utf8.encode(dots)),
      salt: salt,
      opsLimit: ops,
      memLimit: mem,
      alg: CryptoPwhashAlgorithm.argon2id13,
    );
    final bytes = key.extractBytes();
    key.dispose();
    return bytes;
  }

  // Keys that a quantum computer cannot work out: X-Wing, from libsodium.
  static const kemPublicBytes = 1216, kemAnswerBytes = 1120;

  ({Uint8List public, Uint8List secret}) kemPair() {
    final pair = _na.crypto.kem.keyPair();
    final secret = pair.secretKey.extractBytes();
    pair.secretKey.dispose();
    return (public: pair.publicKey, secret: secret);
  }

  /// A fresh secret that only the owner of [public] can work out from the
  /// answer.
  ({Uint8List answer, Uint8List shared}) kemAnswer(Uint8List public) {
    final made = _na.crypto.kem.enc(publicKey: public);
    final shared = made.sharedSecret.extractBytes();
    made.sharedSecret.dispose();
    return (answer: made.ciphertext, shared: shared);
  }

  Uint8List kemOpen(Uint8List answer, Uint8List secret) {
    final key = _na.secureCopy(secret);
    try {
      final shared = _na.crypto.kem.dec(
        ciphertext: Uint8List.fromList(answer),
        secretKey: key,
      );
      final bytes = shared.extractBytes();
      shared.dispose();
      return bytes;
    } finally {
      key.dispose();
    }
  }

  Uint8List lock(Uint8List plain, Uint8List key) {
    final box = _na.crypto.secretBox, k = _na.secureCopy(key);
    final nonce = _na.randombytes.buf(box.nonceBytes);
    try {
      return Uint8List.fromList([
        ...nonce,
        ...box.easy(message: plain, nonce: nonce, key: k),
      ]);
    } finally {
      k.dispose();
    }
  }

  /// Throws when it does not fit.
  Uint8List unlock(Uint8List locked, Uint8List key) {
    final box = _na.crypto.secretBox, k = _na.secureCopy(key);
    final n = box.nonceBytes;
    try {
      return box.openEasy(
        cipherText: Uint8List.fromList(locked.sublist(n)),
        nonce: Uint8List.fromList(locked.sublist(0, n)),
        key: k,
      );
    } finally {
      k.dispose();
    }
  }

  /// For keys that lock one thing only, so the nonce can stay the same.
  /// [about] is not hidden, and cannot be changed either.
  Uint8List lockOnce(Uint8List plain, Uint8List key, Uint8List about) {
    final box = _na.crypto.aeadXChaCha20Poly1305IETF, k = _na.secureCopy(key);
    try {
      return box.encrypt(
        message: plain,
        nonce: Uint8List(box.nonceBytes),
        key: k,
        additionalData: about,
      );
    } finally {
      k.dispose();
    }
  }

  /// Throws when it does not fit.
  Uint8List unlockOnce(Uint8List locked, Uint8List key, Uint8List about) {
    final box = _na.crypto.aeadXChaCha20Poly1305IETF, k = _na.secureCopy(key);
    try {
      return box.decrypt(
        cipherText: Uint8List.fromList(locked),
        nonce: Uint8List(box.nonceBytes),
        key: k,
        additionalData: about,
      );
    } finally {
      k.dispose();
    }
  }

  /// The same for files, kept as bytes.
  Uint8List sealBytes(Uint8List plain) {
    final box = _na.crypto.secretBox;
    final nonce = _na.randombytes.buf(box.nonceBytes);
    return Uint8List.fromList([
      ...nonce,
      ...box.easy(message: plain, nonce: nonce, key: _media),
    ]);
  }

  Uint8List openBytes(Uint8List sealed, {bool legacy = false}) {
    final n = _na.crypto.secretBox.nonceBytes;
    return _na.crypto.secretBox.openEasy(
      cipherText: sealed.sublist(n),
      nonce: sealed.sublist(0, n),
      key: legacy ? _local : _media,
    );
  }

  /// For the chat log, see chat_log.dart.
  Uint8List sealRecord(Uint8List plain, {bool hidden = false}) {
    final box = _na.crypto.secretBox;
    final nonce = _na.randombytes.buf(box.nonceBytes);
    final sealed = box.easy(
      message: plain,
      nonce: nonce,
      key: hidden ? _hidden : _local,
    );
    return (BytesBuilder(copy: false)
          ..add(nonce)
          ..add(sealed))
        .takeBytes();
  }

  Uint8List openRecord(Uint8List sealed, {bool hidden = false}) {
    final n = _na.crypto.secretBox.nonceBytes;
    return _na.crypto.secretBox.openEasy(
      cipherText: Uint8List.fromList(Uint8List.sublistView(sealed, n)),
      nonce: Uint8List.fromList(Uint8List.sublistView(sealed, 0, n)),
      key: hidden ? _hidden : _local,
    );
  }

  /// The same as text, for the preferences.
  String sealLocal(String text) =>
      base64Encode(sealRecord(Uint8List.fromList(utf8.encode(text))));

  /// [hidden] is for chats from 1.3.7 and before.
  String openLocal(String sealed, {bool hidden = false}) =>
      utf8.decode(openRecord(base64Decode(sealed), hidden: hidden));
}
