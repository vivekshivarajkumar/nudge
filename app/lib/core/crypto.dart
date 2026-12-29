import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show Hmac, sha256;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sodium/sodium_sumo.dart';

import 'dsa.dart';

Uint8List hashOf(List<int> bytes) =>
    Uint8List.fromList(sha256.convert(bytes).bytes);

/// Behind every ID are three public keys: Ed25519 and ML-DSA-65 for signing,
/// and X-Wing for the check at the start of a conversation. The card has the
/// first one, which is also what mail is sealed for, and the hashes of the
/// other two, as they are long and hardly ever needed.
class IdCard {
  static const length = 96;
  final Uint8List bytes;
  IdCard._(this.bytes);

  /// Null when it cannot be one.
  static IdCard? of(List<int> bytes) =>
      bytes.length == length ? IdCard._(Uint8List.fromList(bytes)) : null;

  /// The card behind [id], or null when it is another one.
  static IdCard? behind(String id, List<int> bytes) {
    final card = of(bytes);
    return card?.id == id ? card : null;
  }

  /// As text, in a list of members. Null when it is damaged.
  static IdCard? read(Object? text) {
    if (text is! String || text.length != 128) return null;
    try {
      return of(base64Decode(text));
    } on FormatException {
      return null;
    }
  }

  Uint8List get ed => Uint8List.sublistView(bytes, 0, 32);
  Uint8List get ml => Uint8List.sublistView(bytes, 32, 64);
  Uint8List get xw => Uint8List.sublistView(bytes, 64, 96);
  late final Uint8List hash = hashOf(bytes);
  late final String id = idOfHash(hash);

  @override
  String toString() => base64Encode(bytes);
}

/// An ID is the hash of a card plus a 4 byte checksum, in lowercase hex.
String idOfHash(List<int> hash) => [
  ...hash,
  ...sha256.convert(hash).bytes.take(4),
].map((b) => b.toRadixString(16).padLeft(2, '0')).join();

final _idShape = RegExp(r'^[0-9a-f]{72}$');

/// The hash inside an ID, or null when it is damaged.
Uint8List? hashInId(String id) {
  if (!_idShape.hasMatch(id)) return null;
  final hash = Uint8List.fromList([
    for (var i = 0; i < 64; i += 2)
      int.parse(id.substring(i, i + 2), radix: 16),
  ]);
  return idOfHash(hash) == id ? hash : null;
}

bool isId(String id) => hashInId(id) != null;

/// Whether two hashes are the same, in a time that does not tell where not.
bool sameHash(List<int> a, List<int> b) {
  if (a.length != 32 || b.length != 32) return false;
  var other = 0;
  for (var i = 0; i < 32; i++) {
    other |= a[i] ^ b[i];
  }
  return other == 0;
}

/// What a code says about a friend.
enum Seen { wrong, waiting, right }

/// The platform's secure storage holds a seed and independent storage keys.
/// Everything saved on this phone is locked with them. For every chat there is
/// [another] one with an ID of its own.
class Account {
  static const _vaultKey = 'identity_seed_v2';

  final SodiumSumo _na;
  final KeyPair _sign;
  final KeyPair _box;
  final SecureKey _ml;
  final KeyPair _xw;
  final SecureKey _local;
  late SecureKey _hidden;
  late SecureKey _media;
  late Uint8List sessionKey;

  final Uint8List _mlPublic;
  final IdCard card;
  String get id => card.id;

  Account._(
    this._na,
    this._sign,
    this._box,
    this._ml,
    this._mlPublic,
    this._xw,
    this._local,
  ) : card = IdCard.of([
        ..._sign.publicKey,
        ...hashOf(_mlPublic),
        ...hashOf(_xw.publicKey),
      ])!;

  /// All keys come from one seed, each in its own way.
  static Account _from(SodiumSumo na, Uint8List seed, SecureKey local) {
    // HKDF, with a name for each.
    final base = Hmac(
      sha256,
      utf8.encode('nudge-identity-v3'),
    ).convert(seed).bytes;
    SecureKey one(String name) => na.secureCopy(
      Uint8List.fromList(
        Hmac(sha256, base).convert([...utf8.encode(name), 1]).bytes,
      ),
    );

    final ed = one('ed25519'), ml = one('ml-dsa-65'), xw = one('x-wing');
    final sign = na.crypto.sign.seedKeyPair(ed);
    ed.dispose();
    final pair = na.crypto.kem.seedKeyPair(xw);
    xw.dispose();
    return Account._(
      na,
      sign,
      KeyPair(
        publicKey: na.crypto.sign.pkToCurve25519(sign.publicKey),
        secretKey: na.crypto.sign.skToCurve25519(sign.secretKey),
      ),
      ml,
      _with(ml, Dsa.public),
      pair,
      local,
    );
  }

  /// Leaves no copy of [key] behind.
  static T _with<T>(SecureKey key, T Function(Uint8List bytes) use) {
    final bytes = key.extractBytes();
    try {
      return use(bytes);
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  factory Account.fromSeed(
    SodiumSumo na,
    Uint8List seedBytes, {
    Uint8List? hidden,
    Uint8List? media,
    Uint8List? sessions,
  }) {
    // A separate key, derived from the seed, for chats stored on this phone.
    final local = na.secureCopy(
      Uint8List.fromList(
        sha256.convert([...utf8.encode('nudge-local-v1'), ...seedBytes]).bytes,
      ),
    );
    return _from(na, seedBytes, local)
      .._hidden = na.secureCopy(hidden ?? na.randombytes.buf(32))
      .._media = na.secureCopy(media ?? na.randombytes.buf(32))
      ..sessionKey = sessions ?? na.randombytes.buf(32);
  }

  /// Another ID on this phone. What is stored here is locked as before.
  Account another(Uint8List seedBytes) => _from(_na, seedBytes, _local)
    .._hidden = _hidden
    .._media = _media
    ..sessionKey = sessionKey;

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

  /// Signs with both keys. Whoever wants to forge it has to break both.
  (Uint8List ed, Uint8List ml) _signed(Uint8List message, Uint8List random) => (
    _na.crypto.sign.detached(message: message, secretKey: _sign.secretKey),
    _with(_ml, (seed) => Dsa.sign(seed, random, message)),
  );

  // Only group governance is transferable. Chat content remains unsigned.
  static Uint8List _decision(String id, int revision, String next) =>
      utf8.encode('turning-keys-1.5/pair-group\n$id\n$revision\n$next');

  String groupDecision(int revision, String next) {
    final (ed, ml) = _signed(_decision(id, revision, next), fresh(32));
    return base64Encode([...ed, ..._mlPublic, ...ml]);
  }

  bool validDecision(IdCard signer, int revision, String next, String proof) {
    const end = 64 + Dsa.publicBytes;
    final bytes = base64Decode(proof);
    if (bytes.length != end + Dsa.signatureBytes) return false;
    final message = _decision(signer.id, revision, next);
    final pk = bytes.sublist(64, end);
    return sameHash(hashOf(pk), signer.ml) &&
        _signedBy(signer.ed, bytes.sublist(0, 64), message) &&
        Dsa.good(pk, message, bytes.sublist(end));
  }

  // Direction matters. Scanning one's own code cannot verify the peer.
  static Uint8List _qrBody(String sender, String recipient) =>
      utf8.encode('nudge-contact-v2\n$sender\n$recipient');

  /// Always the same for one friend, as the code is about the proof.
  late final _contacts = <String, (Uint8List, Uint8List)>{};
  (Uint8List, Uint8List) _contact(String peer) =>
      _contacts[peer] ??= _signed(_qrBody(id, peer), Uint8List(32));

  static const _code = 'nudge-verify-v2:';
  static bool isCode(String text) =>
      text.startsWith(_code) && text.length == _code.length + 128;

  /// For [peer] to scan. The other half is too long for that, so the code only
  /// has its hash, and [contactProof] goes there as a message.
  String contactCode(String peer) {
    final (ed, ml) = _contact(peer);
    return '$_code${base64UrlEncode([...ed, ...hashOf(ml)])}';
  }

  Uint8List contactProof(String peer) =>
      Uint8List.fromList([..._mlPublic, ..._contact(peer).$2]);

  /// What a good [proof] by the owner of [card] is known by, or null.
  Uint8List? checkProof(IdCard card, Uint8List proof) {
    const at = Dsa.publicBytes;
    if (proof.length != at + Dsa.signatureBytes || card.id == id) return null;
    final ml = Uint8List.sublistView(proof, 0, at);
    final signature = Uint8List.sublistView(proof, at);
    return sameHash(hashOf(ml), card.ml) &&
            Dsa.good(ml, _qrBody(card.id, id), signature)
        ? hashOf(signature)
        : null;
  }

  /// [proof] is from [checkProof]. Without it nothing is certain yet.
  Seen matchesContact(IdCard card, String code, Uint8List? proof) {
    if (card.id == id || !isCode(code)) return Seen.wrong;
    final Uint8List all;
    try {
      all = base64Url.decode(code.substring(_code.length));
    } on FormatException {
      return Seen.wrong;
    }
    if (!_signedBy(card.ed, all.sublist(0, 64), _qrBody(card.id, id))) {
      return Seen.wrong;
    }
    if (proof == null) return Seen.waiting;
    return sameHash(proof, all.sublist(64)) ? Seen.right : Seen.wrong;
  }

  /// Proves to the server that this phone holds the keys behind [id]: the
  /// public ones, and a signature with both.
  Uint8List signIn(String domain, List<int> nonce) {
    final (ed, ml) = _signed(
      Uint8List.fromList([
        ...utf8.encode('nudge-auth-v15\n$domain\n$id\n'),
        ...nonce,
      ]),
      _na.randombytes.buf(32),
    );
    return Uint8List.fromList([
      ..._sign.publicKey,
      ..._mlPublic,
      ...card.xw,
      ...ed,
      ...ml,
    ]);
  }

  /// A secret that only the owner of this ID and the owner of [peer] can work
  /// out, unless they have a quantum computer. It only keeps strangers from
  /// being a nuisance. Who somebody is, the check in [Ratchet] settles.
  Uint8List between(IdCard peer) {
    final secret = _na.crypto.scalarmult(
      n: _box.secretKey,
      p: _na.crypto.sign.pkToCurve25519(peer.ed),
    );
    final bytes = secret.extractBytes();
    secret.dispose();
    return hashOf([...utf8.encode('nudge-between-v2'), ...bytes]);
  }

  /// The public key that others check this phone with.
  Uint8List get checkKey => _xw.publicKey;

  /// Only this phone can work this out from the [answer] to [checkKey].
  Uint8List openCheck(Uint8List answer) =>
      _with(_xw.secretKey, (secret) => kemOpen(answer, secret));

  bool _signedBy(Uint8List key, Uint8List signature, Uint8List message) {
    try {
      return _na.crypto.sign.verifyDetached(
        message: message,
        signature: signature,
        publicKey: key,
      );
    } on SodiumException {
      return false;
    }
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

  /// Whether anything can be encrypted for them. Some cards have an ID and no
  /// key, and some keys can sign and not receive.
  bool reaches(IdCard card) {
    try {
      _na.crypto.sign.pkToCurve25519(card.ed);
      return true;
    } on SodiumException {
      return false;
    }
  }

  /// An envelope that only [friend] can open. What is in it proves itself.
  Uint8List sealFor(IdCard friend, Uint8List packet) => _na.crypto.box.seal(
    message: packet,
    publicKey: _na.crypto.sign.pkToCurve25519(friend.ed),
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
