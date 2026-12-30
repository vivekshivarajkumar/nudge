import 'protocol.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'battery.dart' show Effort;
import 'chat_server.dart';
import 'crypto.dart';
import 'files.dart';
import 'groups.dart';
import 'identity.dart';
import 'letterbox.dart';
import 'line.dart';
import 'mailbox.dart';
import 'models.dart';
import 'ratchet.dart';
import 'ratchets.dart';
import 'road.dart';
import 'transport.dart';

/// Ties mailboxes, ratchets and the server together. Mail comes in over one
/// connection for each mailbox, and goes out without saying who it is from.
/// There is no other way: a phone never signs in to send.
class XmppTransport extends ChatTransport {
  /// Only locks what is saved here. The server never hears of it.
  final Account account;
  final Uri server;
  final String domain;
  final SharedPreferences prefs;
  XmppTransport(this.account, this.server, this.domain, this.prefs);

  factory XmppTransport.to(
    ChatServer s,
    Account account,
    SharedPreferences prefs,
  ) => XmppTransport(account, s.socket, s.domain, prefs);

  late final boxes = Mailboxes(account, prefs);
  late final ratchets = Ratchets(account, prefs);
  late final _letterbox = Letterbox(server)..onTime = _time;

  /// What this phone takes for the time.
  @visibleForTesting
  DateTime Function() clock = DateTime.now;

  /// How far that is from the time of the server, in seconds. Only the order of
  /// messages goes by it, and only when it is really wrong.
  late int _off = prefs.getInt('clock_off') ?? 0;
  static const _wrong = 120;

  void _time(DateTime at) {
    final off = at.difference(clock()).inSeconds;
    final now = off.abs() < _wrong ? 0 : off;
    if ((now - _off).abs() < 5) return;
    _off = now;
    prefs.setInt('clock_off', now);
  }

  @override
  DateTime get time => clock().add(Duration(seconds: _off));
  final _lines = <String, Line>{};
  var _closed = false;

  /// How long to wait for the server.
  static var patience = const Duration(seconds: 10);
  Duration get _wait => Road.patience(patience);

  @override
  Account? mine(String peer) => boxes.of(peer)?.account;
  @override
  Account? groupIdentity(String chat) => boxes.inGroup(chat)?.account;
  @override
  bool reaches(String peer) => boxes.of(peer) != null;
  @override
  bool isMine(String id) => boxes.isMine(id);
  @override
  bool isUnused(String id) => boxes[id]?.unused ?? false;

  /// Whether [id] is this phone and no peer in [chat]. Another identity of this
  /// phone can be in the same group. It has a mailbox for each member there,
  /// and is written to like anybody else.
  bool _noPeer(String chat, String id) => switch (boxes[id]) {
    null => false,
    final b => b.member == null || b.request || b.link || b.group == chat,
  };

  @override
  bool settled(String peer) {
    final box = boxes.of(peer);
    return box != null && ratchets.of(box, peer).now != null;
  }

  @override
  IdCard? card(String peer) => boxes.of(peer)?.people[peer]?.card;

  String _local(Mailbox box) =>
      box.member == null ? box.id : boxes.inGroup(box.group!)?.id ?? '';
  String _remote(Mailbox box, String wire) => box.member ?? wire;
  (Mailbox?, String) _route(String me, String slot) {
    final root = boxes[me];
    if (root == null || !root.local) return (root, slot);
    final box = boxes.pair(root.group!, slot);
    final peer = box?.people.keys.singleOrNull;
    return peer == null ? (null, slot) : (box, peer);
  }

  // Connections --------------------------------------------------------------

  @override
  void start() {
    boxes.all.where((b) => !b.local).forEach(_listen);
    _expiry = Timer.periodic(expiryCheck, (_) => _endExpired());
    // Without a single chat there is nothing to wait for.
    scheduleMicrotask(_count);
  }

  Line _listen(Mailbox box) => _lines[box.id] ??= Line(
    box,
    server,
    domain,
    shut: isBlocked,
    changed: _changed,
    mail: (line, cipher, seq, hour) => _serial(() async {
      try {
        await _message(line, cipher, seq, hour);
      } catch (_) {
        // Not confirmed, so it comes again with the next connection.
        debugPrint('Mail could not be handled');
        line.drop();
      }
    }),
    told: (line) => _save(line.box),
  )..connect();

  Future<void> _save(Mailbox box) => boxes.save(box);

  Timer? _check;

  /// Since when each line is signed in. Mail that waited comes right after.
  final _readySince = <String, DateTime>{};

  /// How often links that nobody used in time are ended.
  static var expiryCheck = const Duration(minutes: 10);

  /// How long a line must be up before its link is ended, so that a first
  /// packet that came in time is read first.
  static var readFirst = const Duration(minutes: 1);
  Timer? _expiry;

  void _endExpired() {
    if (_closed) return;
    final now = Mailboxes.clock();
    for (final b in boxes.expiredAt(now)) {
      final since = _readySince[b.id];
      if (since != null && now.difference(since) >= readFirst) _end(b);
    }
  }

  void _changed(Line line) {
    if (_closed) return;
    if (line.ready) {
      _readySince.putIfAbsent(line.box.id, Mailboxes.clock);
    } else {
      _readySince.remove(line.box.id);
    }
    final up = _lines.values.where((l) => l.ready).toList();
    if (line.ready) {
      if (line.box.over) unawaited(_end(line.box));
    } else if (line.dropped) {
      _breaks++;
      // Did only this one break, or all of them?
      for (final l in up) {
        l.ping = Road.patience(const Duration(seconds: 5));
      }
      _check?.cancel();
      _check = Timer(Road.patience(const Duration(seconds: 15)), _calm);
    }
    if (_check?.isActive != true) _calm();
    _count();
  }

  /// One of them is checked often, for all the others.
  void _calm() {
    final up = _lines.values.where((l) => l.ready);
    for (final (i, l) in up.indexed) {
      l.ping = i > 0
          ? Line.seldom
          : _resting
          ? Line.resting
          : Line.often;
    }
  }

  void _count() {
    if (_closed) return;
    final open = _lines.values.where((l) => !l.box.over);
    final now = open.isEmpty || open.any((l) => l.ready);
    if (now == online.value) return;
    online.value = now;
    if (!now) return;
    for (final lane in _lanes.values) {
      lane.kick();
    }
    // The store re-authorizes normal sends (including expiration and
    // removal checks). Empty responses and link answers have no chat row.
    for (final b in boxes.all.toList()) {
      if (b.over || b.local) continue;
      for (final peer in b.people.keys) {
        if (!b.link && !isFriend(_remote(b, peer))) continue;
        for (final p
            in ratchets
                .pending(b, peer, setup: true)
                .where((p) => p.id.startsWith('setup.'))) {
          _enqueue(b, peer, _Letter.restore(p));
        }
      }
    }
    onReady();
    for (final box in boxes.all.toList()) {
      if (box.link || box.over) continue;
      for (final peer in box.people.keys.toList()) {
        _greet(box, peer);
      }
    }
  }

  var _resting = false, _breaks = 0, _sent = 0, _got = 0;
  @override
  Effort get effort => (
    open: _lines.values.where((l) => l.ready).length,
    all: _lines.length,
    breaks: _breaks,
    sent: _sent,
    got: _got,
  );

  @override
  void rest() {
    _resting = true;
    if (_check?.isActive != true) _calm();
  }

  @override
  void wake() {
    _resting = false;
    if (_check?.isActive != true) _calm();
    for (final l in _lines.values) {
      l.wake();
    }
  }

  /// Whether the server knows which keys open the mailbox [id].
  @visibleForTesting
  bool isSettled(String id) {
    final b = boxes[id];
    if (b != null && b.local) {
      return boxes.pairs(b.group!).every((p) => _lines[p.id]?.settled == true);
    }
    return _lines[id]?.settled ?? false;
  }

  var _work = Future<void>.value();

  /// One thing after the other, as every step moves a ratchet on.
  void _serial(Future<void> Function() job) {
    _work = _work
        .then((_) async {
          if (!_closed) await job();
        })
        .catchError((Object _) {
          debugPrint('Secure delivery interrupted');
          // Everything that was not sent is said again.
          for (final l in _lines.values) {
            l.drop();
          }
        });
  }

  // Friends ------------------------------------------------------------------

  Future<Invite?>? _showing;

  @override
  Future<Invite?> freshInvite({bool toShow = false, SeenAs? as}) async {
    if (toShow) {
      // Asked for again while it is being made.
      return await (_showing ??= _shown().whenComplete(() => _showing = null));
    }
    final box = await boxes.make(as: as);
    boxes.stale.forEach(_end);
    return _ready(box);
  }

  Future<Invite?> _shown() async {
    var box = boxes.all.where((b) => b.unused && b.shown).firstOrNull;
    if (box == null) {
      box = await boxes.make()
        ..shown = true;
      await boxes.save(box);
    }
    return _ready(box);
  }

  /// A link only works once the server knows its key.
  Future<Invite?> _ready(Mailbox box) async {
    if (await _listen(box).settle(_wait) && box.offer != null) {
      return Invite(
        box.id,
        box.openKey,
        Ratchet.fingerprint(box.offer!.public),
        box.secret!,
        group: box.link,
      );
    }
    if (!box.shown) await _end(box);
    return null;
  }

  @override
  Iterable<SeenAs> get pendingIdentities sync* {
    final now = Mailboxes.clock().millisecondsSinceEpoch;
    for (final box in boxes.all) {
      if (box.unused && box.as != null && !Mailboxes.late(box, now)) {
        yield box.as!;
      }
    }
  }

  @override
  SeenAs? seenAs(String chat) {
    Mailbox? found;
    for (final b in boxes.all) {
      final fits = b.group == null
          ? b.id == chat || b.people.containsKey(chat)
          : b.group == chat && b.local;
      // One on its way out still says who this phone was.
      if (fits && (found == null || found.over)) found = b;
    }
    return found?.as;
  }

  @override
  Iterable<String> get savedFaces sync* {
    for (final box in boxes.all) {
      if (!box.over && box.as != null) yield box.as!.face;
    }
  }

  @override
  Future<bool> updateAlias(SeenAs current, SeenAs updated) async {
    if (current.localId.isEmpty || current.localId != updated.localId) {
      return false;
    }
    final matching = boxes.all
        .where((b) => !b.over && b.as?.localId == current.localId)
        .toList();
    if (matching.isEmpty || matching.any((b) => b.as != current)) return false;
    for (final box in matching) {
      box.as = updated;
    }
    await Future.wait(matching.map(boxes.save));
    return true;
  }

  @override
  Future<void> inviteAs(String invite, SeenAs? as) async {
    final box = boxes[invite];
    if (box == null || !box.unused) return;
    box.as = as;
    await boxes.save(box);
  }

  @override
  void meet(Invite invite, {SeenAs? as}) {
    if (boxes.of(invite.id) != null) return;
    boxes.make(peer: invite.id, contact: invite.contact, as: as).then((box) {
      _listen(box);
      _greet(box, invite.id);
    }, onError: (_) {});
  }

  @override
  void locksChanged(String peer) {
    final box = boxes.of(peer);
    if (box == null) return;
    unawaited(_lines[box.id]?.settle(_wait));
    _lanes[_pair(box, peer)]?.kick();
  }

  @override
  void endChat(String peer) {
    final box = boxes.of(peer);
    if (box != null && box.group == null) unawaited(_end(box));
  }

  @override
  Set<String> endIdentity(String localId, Set<String> keep) {
    final gone = <String>{};
    for (final box in boxes.all.toList()) {
      if (box.group != null || box.over || box.as?.localId != localId) continue;
      if (box.people.keys.any(keep.contains)) continue;
      gone.addAll(box.people.keys);
      unawaited(_end(box));
    }
    return gone;
  }

  /// The mailbox goes, here and on the server.
  Future<void> _end(Mailbox box) async {
    if (!box.over) {
      box.over = true;
      _early.remove(box.id);
      for (final lane in _lanes.values.where((l) => l.box == box)) {
        lane.kick();
      }
      await boxes.save(box);
      await ratchets.forget(box);
    }
    final line = _lines[box.id];
    // Nothing was ever told about it when it has no line.
    if (line != null && !await line.end(_wait)) return; // later
    if (_closed) return;
    _lines.remove(box.id)?.close();
    await boxes.forget(box);
    _count();
  }

  // Starting a ratchet -------------------------------------------------------

  static String _pair(Mailbox box, String peer) => '${box.id}>$peer';
  final _starting = <String>{};
  final _tries = <String, int>{};
  final _timers = <Timer>{};

  void _in(Duration wait, void Function() job) {
    late final Timer t;
    t = Timer(wait, () {
      _timers.remove(t);
      if (!_closed) job();
    });
    _timers.add(t);
  }

  /// Lets [peer] know that there is somebody here, if they wait for that.
  @override
  void greet(String peer) {
    if (boxes.of(peer) case final box?) _greet(box, peer);
  }

  void _greet(Mailbox box, String peer, {bool now = false}) {
    if (!online.value) return;
    _serial(() async {
      if (!_lives(box, peer) ||
          !isFriend(_remote(box, peer)) ||
          isBlocked(peer)) {
        return;
      }
      final talk = ratchets.of(box, peer);
      if (talk.all.isNotEmpty) {
        await _answer(box, talk);
        return _quiet(box, talk);
      }
      // In a group both could start now, and with nothing to say one of them is
      // enough. Whoever is asked to come in has a card.
      if (!now &&
          box.group != null &&
          box.people[peer]!.card != null &&
          box.id.compareTo(peer) > 0) {
        return _once('greet', box, peer, manners, () {
          _greet(box, peer, now: true);
        });
      }
      return _begin(box, peer);
    });
  }

  /// How long the bigger ID waits for the other one to start.
  static var manners = const Duration(seconds: 4);

  /// How long somebody has to answer a check, before this phone starts as well.
  static var checkTime = const Duration(minutes: 1);

  /// How long a check waits before it is sent once more.
  static var checkAgain = const Duration(hours: 1);
  final _checkedAt = <String, DateTime>{};

  /// The empty packets that others wait for. Every start gets a check of its
  /// own, whoever made it. Only the owner of the ID can go on from there. It
  /// may have been lost with this app, so with a new connection it goes again.
  ///
  /// [asked] is a start that was checked just now, perhaps not for the first
  /// time.
  Future<void> _answer(Mailbox box, Talk talk, {Ratchet? asked}) async {
    final waiting = _lanes[_pair(box, talk.peer)]?.letters ?? const [];
    for (final r in talk.all.toList()) {
      if (r.doubt) {
        if (talk.now != null) continue;
        final start = base64Encode(r.start), last = _checkedAt[start];
        if (!r.owes &&
            (waiting.any((l) => l.id.startsWith('setup.')) ||
                last != null && DateTime.now().difference(last) < checkAgain)) {
          continue;
        }
        _checkedAt[start] = DateTime.now();
      } else if (!r.owes && r != asked) {
        continue;
      }
      await _seal(box, talk, 'setup.${newId()}', r, const []);
    }
  }

  void _answered(Mailbox box, String peer) {
    if (box.group == null || box.link || !_lives(box, peer)) return;
    final talk = ratchets.of(box, peer);
    if (talk.now == null || _owes(talk)) return;
    // They never went on from what this phone started. So nobody can say
    // whether they could read what was in there.
    onAnswered(_local(box), _remote(box, peer), again: talk.mine != null);
  }

  static bool _owes(Talk talk) => talk.all.any((r) => !r.doubt && r.owes);

  @override
  bool unanswered(String me, String peer) {
    final (box, wire) = _route(me, peer);
    peer = wire;
    if (box == null) return false;
    final talk = ratchets.of(box, peer);
    return talk.all.isNotEmpty &&
        (talk.now == null ||
            _owes(talk) ||
            (_lanes[_pair(box, peer)]?.letters.any(
                  (l) => l.id.startsWith('setup.'),
                ) ??
                false));
  }

  /// Whoever only reads never turns the ratchet, and then the keys that a thief
  /// has copied would go on for ever. So an empty answer goes out after a while,
  /// at a time that says little about when this phone was used.
  static var quietAfter = const Duration(minutes: 30);
  void _quiet(Mailbox box, Talk talk) {
    final due = talk.now?.due;
    if (due == null) return;
    final left = Duration(milliseconds: max(0, due - _now));
    _once('quiet', box, talk.peer, left, () {
      _serial(() async {
        final peer = talk.peer;
        if (!_lives(box, peer) ||
            !isFriend(_remote(box, peer)) ||
            isBlocked(peer)) {
          return;
        }
        final t = ratchets.of(box, peer), r = t.now;
        if (r == null || r.due == null) return;
        if (r.due! > _now) return _quiet(box, t);
        await _seal(box, t, 'setup.${newId()}', r, const []);
      });
    });
  }

  /// One timer of a kind for each person.
  final _waiting = <String>{};
  void _once(
    String kind,
    Mailbox box,
    String peer,
    Duration wait,
    void Function() job,
  ) {
    final name = '$kind ${_pair(box, peer)}';
    if (!_waiting.add(name)) return;
    _in(wait, () {
      _waiting.remove(name);
      job();
    });
  }

  bool _lives(Mailbox box, String peer) =>
      !_closed && !box.over && box.people.containsKey(peer);

  static int get _now => DateTime.now().millisecondsSinceEpoch;

  /// Fetches the public key that waits for whoever starts, and does. Nothing
  /// happens when it is up to them.
  Future<void> _begin(Mailbox box, String peer) async {
    final c = box.people[peer]!, pair = _pair(box, peer);
    final (door, print, secret) = (c.door, c.print, c.secret);
    if (door == null || print == null || secret == null) return;
    if (!_starting.add(pair)) return;
    unawaited(() async {
      final opening = secret,
          got = await _letterbox.offer(peer, door, patience: _wait);
      _starting.remove(pair);
      if (!_lives(box, peer)) return;
      if (got.code == 403 || got.code == 400) return _dead(box, peer);
      final offer = got.key;
      if (offer == null) {
        final n = _tries.update(pair, (n) => n + 1, ifAbsent: () => 0);
        return _in(
          Duration(seconds: 2 << min(n, 8)),
          () => _greet(box, peer, now: true),
        );
      }
      _tries.remove(pair);
      _serial(() async {
        if (!_lives(box, peer) || box.people[peer] != c) return;
        final talk = ratchets.of(box, peer);
        if (talk.out != null) return;
        // Pair offers pin the card. A direct link supplies its fingerprint.
        final card =
            c.card ?? Ratchet.cardIn(box.account, peer, offer, opening);
        final r = card == null
            ? null
            : Ratchet.answer(
                box.account,
                card,
                offer,
                print: print,
                secret: opening,
              );
        // Not the key that the link is about: somebody swapped it.
        if (r == null) {
          if (box.group != null) onStale(_local(box), _remote(box, peer));
          return _dead(box, peer);
        }
        if (c.card == null) {
          c.card = card;
          await boxes.save(box);
        }
        talk.add(r, _now);
        if (!await _keep(box, talk)) return;
        if (box.group != null) {
          await _seal(box, talk, 'setup.${newId()}', r, const []);
        }
        _dying.remove(pair);
        retryPeer(_remote(box, peer));
        onSetupChanged();
      });
    }());
  }

  final _dying = <String, int>{};

  /// Their mailbox does not open. In a group it may only be that one of the two
  /// has not heard of the newest secret yet.
  void _dead(Mailbox box, String peer) {
    onDead(_local(box), _remote(box, peer));
    if (box.group == null || !_lives(box, peer)) return;
    final n = _dying.update(_pair(box, peer), (n) => n + 1, ifAbsent: () => 0);
    _in(grace * (1 << min(n, 8)), () => _greet(box, peer, now: true));
  }

  /// Saves it, unless they parted in the meantime.
  Future<bool> _keep(
    Mailbox box,
    Talk talk, {
    Uint8List? opened,
    PendingPacket? packet,
  }) async {
    final peer = talk.peer;
    if (!_lives(box, peer)) return false;
    await ratchets.save(box, talk, opened: opened, packet: packet);
    // Disconnected is not parted: the next connection goes on with it.
    if (_closed || _lives(box, peer)) return !_closed;
    await ratchets.forget(box, peer);
    return false;
  }

  // Mail coming in -----------------------------------------------------------

  Future<void> _message(
    Line line,
    Uint8List cipher,
    int? seq,
    int? hour,
  ) async {
    _got++;
    final box = line.box;
    void done() {
      if (seq != null) line.confirm(seq);
    }

    final inside = box.over ? null : box.account.unseal(cipher);
    if (inside == null) return done();
    final Mail mail = (line: line, seq: seq, hour: hour);
    if (ratchets.find(box, inside) case (final talk, final r)) {
      final was = r.certain;
      final plain = isBlocked(talk.peer) ? null : r.open(inside);
      if (plain != null) {
        return _opened(mail, talk, r, plain, inside, proved: !was && r.certain);
      }
      if (!Ratchet.isNameless(inside)) return done(); // one more time the same
    }
    if (Ratchet.isNameless(inside)) {
      if (box.group == null && seq != null) {
        // Only the friend knows this ID, so it is from them, or from somebody
        // who took their place. See the takeover in docs/ratchet.md.
        for (final peer in box.people.keys.toList()) {
          if (!isBlocked(peer) &&
              ratchets.of(box, peer).all.isNotEmpty &&
              !ratchets.had(box, peer, inside)) {
            onUnfit(peer);
          }
        }
      }
      return done();
    }
    // Somebody starts.
    if (seq == null) return done();
    if (box.offer != null &&
        Mailboxes.late(
          box,
          // Whole hours: the server rounds down, which favours the friend.
          hour == null
              ? Mailboxes.clock().millisecondsSinceEpoch
              : hour * Duration.millisecondsPerHour,
        )) {
      // The link was opened after it had ended. They are told it does not work.
      unawaited(_end(box));
      return done();
    }
    for (final offer in box.offers) {
      for (final secret in [?box.secret]) {
        final got = Ratchet.accept(box.account, offer, inside, secret: secret);
        if (got == null) continue;
        final from = got.card.id;
        final self = box.member == null
            ? isMine(from)
            : _noPeer(box.group!, from);
        if (self || isBlocked(from)) return done();
        if (!_takes(box, from)) continue;
        final talk = ratchets.of(box, from);
        // It is an old packet, or both started and this is no longer needed.
        if (talk.now != null) return done();
        talk.add(got.ratchet, _now);
        return _opened(
          mail,
          talk,
          got.ratchet,
          got.plain,
          inside,
          card: got.card,
        );
      }
    }
    if (box.group != null && !box.link) {
      // A sealed introduction may still be in transit. Replay it on attachment.
      final early = _early[box.id] ??= [];
      early.add((cipher, mail));
      if (early.length > _mostEarly) {
        final (_, old) = early.removeAt(0);
        old.line.confirm(old.seq!);
      }
      return;
    }
    done();
  }

  final _early = <String, List<(Uint8List, Mail)>>{};
  static const _mostEarly = 20;

  /// Whether [from] may start with this mailbox. The first one to use an
  /// invite link keeps it.
  static bool _takes(Mailbox box, String from) =>
      box.offer != null &&
      box.secret != null &&
      (box.group == null || box.link && box.once
          ? box.people.isEmpty || box.people.containsKey(from)
          : box.link || box.people.containsKey(from));

  /// [proved] when this packet made it certain who they are. [card] is there
  /// with the first packet of a start.
  Future<void> _opened(
    Mail mail,
    Talk talk,
    Ratchet r,
    Uint8List plain,
    Uint8List packet, {
    bool proved = false,
    IdCard? card,
  }) async {
    final box = mail.line.box, seq = mail.seq, peer = talk.peer;
    void done() {
      if (seq != null) mail.line.confirm(seq);
    }

    if (plain.length < 16) return done();
    final wasOn = talk.now != null, first = card != null;
    if (r.certain) talk.settle(r, _now);
    // Every packet starts with the key to their mailbox.
    final door = keyText(Uint8List.sublistView(plain, 0, 16));
    final body = Uint8List.sublistView(plain, 16);
    final c = box.people[peer] ??= Contact();
    final sure = r.certain || box.group == null || c.door == null;
    final news = sure ? c.door != door : c.hinted != door;
    sure ? c.door = door : c.hinted = door;
    c.card ??= card;
    final start = base64Encode(r.start), held = c.held.length;
    Map<String, dynamic>? answer;
    Future<void> heed(Uint8List body) async {
      final words = groupWords(body);
      if (!box.link) return onGroup(_local(box), _remote(box, peer), words!);
      if (words != null) {
        answer = await onKnock(box.group!, peer, {
          ...words,
          'link': box.id,
          'once': box.once,
        });
      }
    }

    if (proved) {
      // So all that came with this start was from them.
      await onCertain(_local(box), _remote(box, peer), start);
      for (final (from, words) in c.held.toList()) {
        if (from == start) await heed(words);
      }
      c.held.removeWhere((h) => h.$1 == start);
      if (_closed) return;
    }
    if (body.isEmpty) {
      // It was only for the ratchet.
    } else if (r.doubt && (box.link || groupWords(body) != null)) {
      c.held.add((start, body));
      if (c.held.length > Contact.mostHeld) c.held.removeAt(0);
    } else if (box.link) {
      await heed(body);
    } else {
      await _deliver(
        box,
        peer,
        body,
        seq == null,
        mail.hour,
        // Whoever has a link was given it, and with it goes the secret.
        doubt: r.doubt && box.group != null ? start : null,
      );
    }
    if (_closed) return;
    // That may have been the end of it.
    if (r.heard != null && r.due == null) {
      r.schedule(quietAfter * (1 + Random.secure().nextDouble() * 3));
    }
    if (!await _keep(box, talk, opened: packet)) return done();
    // They have their own key now, and the link is of no use to anybody.
    final close = box.group == null && box.open && talk.now != null;
    final spent = box.group == null && box.offer != null;
    if (spent) {
      box
        ..offer = null
        ..secret = null;
    }
    if (c.print != null && talk.now != null) {
      if (box.group == null) c.print = null;
      c.secret = null;
    }
    if (close) box.open = false;
    if (news || first || spent || close || held != c.held.length) {
      await boxes.save(box);
    }
    if (first || close) unawaited(mail.line.settle(_wait));
    if (news) _lanes[_pair(box, peer)]?.kick();
    if (box.group case final chat? when !box.link && r.certain) {
      // They are in, so what let them in is done.
      for (final link in boxes.links(chat)) {
        final requester = box.applicant;
        if (requester == null || !link.people.containsKey(requester)) continue;
        if (link.once) {
          unawaited(_end(link));
        } else {
          link.people.remove(requester);
          await boxes.save(link);
          await ratchets.forget(link, requester);
        }
      }
    }
    if (answer != null) {
      await _seal(
        box,
        talk,
        'setup.${newId()}',
        r,
        utf8.encode(jsonEncode({'v': wireVersion, 'k': 'pairs', ...answer!})),
      );
    }
    if (box.link || isFriend(_remote(box, peer))) {
      final now = ratchets.of(box, peer);
      await _answer(
        box,
        now,
        asked: answer == null && Ratchet.isCheck(packet)
            ? now.startedWith(r.start)
            : null,
      );
      if (!box.link) {
        if (_lanes[_pair(box, peer)] == null) _answered(box, peer);
        _quiet(box, now);
        if (!wasOn && now.now != null) {
          retryPeer(_remote(box, peer));
          onSetupChanged();
        }
      }
    }
    done();
  }

  Future<void> _deliver(
    Mailbox box,
    String peer,
    Uint8List plain,
    bool live,
    int? hour, {
    String? doubt,
  }) async {
    peer = _remote(box, peer);
    final to = _local(box);
    final note = Note.decode(peer, plain);
    if (note != null) {
      if (box.group != null) {
        if (live && note.kind.live && doubt == null) onLive(to, note);
      } else if (note.kind.live == live) {
        await onNote(note);
      }
      return;
    }
    if (live) return;
    if (groupWords(plain) case final words?) {
      return box.group == null
          ? null
          : onGroup(_local(box), _remote(box, peer), words);
    }
    final part = Part.decode(peer, plain, to);
    if (part != null) return onPart(part);
    final message = Envelope.decode(
      peer,
      plain,
      hour: hour,
      to: to,
      clock: time,
    );
    if (message == null) return;
    message.message.doubt = doubt;
    await onMessage(message);
  }

  // Mail going out -----------------------------------------------------------

  @override
  void send(
    String friendId,
    Message m,
    String myName,
    String myFace, {
    String? before,
  }) => _out(
    friendId,
    m.id,
    () => Envelope.encode(m, myName, myFace, before: before),
    again: true,
  );

  @override
  int room(String me, String peer) {
    final (box, wire) = _route(me, peer);
    peer = wire;
    return box != null && ratchets.of(box, peer).now == null
        ? Ratchet.roomAtFirst
        : Ratchet.room;
  }

  @override
  int nextPart(String? me, String peer, String message) {
    final (box, wire) = me == null ? (boxes.of(peer), peer) : _route(me, peer);
    return box == null ? 0 : ratchets.nextPart(box, wire, message);
  }

  @override
  void sendPart(String friendId, Part p) => _out(friendId, p.id, p.encode);

  @override
  void sendNote(String friendId, Note n) =>
      _out(friendId, n.id, n.encode, live: n.kind.live);

  void _out(
    String friend,
    String tag,
    Uint8List Function() plain, {
    bool live = false,
    bool again = false,
  }) => _give(boxes.of(friend), friend, tag, plain, live: live, again: again);

  @override
  void sendLive(String me, String peer, Note note) {
    if (note.kind.live) {
      final (box, wire) = _route(me, peer);
      _give(box, wire, note.id, note.encode, live: true);
    }
  }

  @override
  void sendRaw(
    String as,
    String peer,
    String tag,
    Uint8List Function() plain, {
    Message? message,
  }) {
    final (box, wire) = _route(as, peer);
    _give(box, wire, tag, plain, again: message != null, message: message);
  }

  void _give(
    Mailbox? box,
    String peer,
    String tag,
    Uint8List Function() plain, {
    bool live = false,
    bool again = false,
    Message? message,
  }) {
    if (box == null || !online.value) return;
    final data = plain();
    final anew = again ? _Retry(plain, message) : null;
    _serial(() => _send(box, peer, tag, data, live, anew));
  }

  Future<void> _send(
    Mailbox box,
    String peer,
    String id,
    Uint8List plain,
    bool live, [
    _Retry? anew,
  ]) async {
    if (!_lives(box, peer) ||
        isBlocked(peer) ||
        !isFriend(_remote(box, peer))) {
      return;
    }
    final lane = _lanes[_pair(box, peer)];
    if (lane?.letters.any((l) => l.id == id) ?? false) return;
    final talk = ratchets.of(box, peer);
    if (Part.tagged(id) case (final message, final index)) {
      if (!canSendPart(_local(box), _remote(box, peer), message) ||
          ratchets.nextPart(box, peer, message) != index) {
        return;
      }
      if (talk.now == null) {
        if (talk.out == null) _greet(box, peer, now: true);
        return;
      }
    }
    if (!live) {
      final saved = ratchets
          .pending(box, peer, id: id)
          .where((p) => p.id == id)
          .firstOrNull;
      if (saved != null) return _enqueue(box, peer, _Letter.restore(saved));
    }
    if (live) {
      if (talk.now == null) return;
      // Sent now, it would overtake what is still waiting.
      if (lane != null) return lane.later(id, plain);
    }
    if (talk.out case final r?) {
      return _seal(box, talk, id, r, plain, live: live, anew: anew);
    }
    // This is asked for again once there is a start.
    if (talk.checkingSince case final since?) {
      await _answer(box, talk);
      // Whoever made a link cannot start. In a group it may never be certain.
      if (box.group == null) return;
      final left = since + checkTime.inMilliseconds - _now;
      if (left > 0) {
        return _once('check', box, peer, Duration(milliseconds: left), () {
          retryPeer(_remote(box, peer));
        });
      }
    }
    await _begin(box, peer);
  }

  Future<void> _seal(
    Mailbox box,
    Talk talk,
    String id,
    Ratchet r,
    List<int> plain, {
    bool live = false,
    _Retry? anew,
  }) async {
    final peer = talk.peer;
    final letter = await _pack(box, talk, id, r, plain, anew, live: live);
    if (letter == null) return;
    if (live) {
      final door = box.people[peer]!.door;
      if (door == null) return;
      unawaited(
        _letterbox.post(
          peer,
          door,
          letter.wire,
          letter.sealed,
          live: true,
          patience: _wait,
        ),
      );
      return;
    }
    _enqueue(box, peer, letter);
  }

  void _enqueue(Mailbox box, String peer, _Letter letter) {
    final pair = _pair(box, peer);
    if (_lanes[pair] case final lane?) {
      if (!lane.letters.any((l) => l.id == letter.id)) lane.letters.add(letter);
      return;
    }
    unawaited(_carry(_lanes[pair] = _Lane(box, peer)..letters.add(letter)));
  }

  Future<_Letter?> _pack(
    Mailbox box,
    Talk talk,
    String id,
    Ratchet r,
    List<int> plain,
    _Retry? anew, {
    bool live = false,
  }) async {
    final peer = talk.peer, card = box.people[peer]?.card;
    if (card == null) return null;
    final packet = r.close([...keyBytes(box.keyFor(peer)), ...plain]);
    final letter = _Letter(
      id,
      // The same when it is sent again, and it says nothing to the server. In
      // another start it is another one, as they may only read one of the two.
      '${Hmac(sha256, account.sessionKey).convert(utf8.encode('${box.id}:$peer:$id:${base64Encode(r.start)}'))}',
      box.account.sealFor(card, packet),
      anew,
      anew == null ? const [] : plain,
    );
    if (!await _keep(box, talk, packet: live ? null : letter.pending)) {
      return null;
    }
    sentAs?.call(peer, box.id);
    said?.call(peer, plain);
    return letter;
  }

  /// A message that was stuck says where it belongs from now, so it is packed
  /// again. The server takes one of the two at most, as both have one name.
  Future<void> _freshen(_Lane lane) {
    final done = Completer<void>();
    _serial(() async {
      try {
        final _Lane(:box, :peer, :letters) = lane;
        final old = letters.firstOrNull, words = old?.anew;
        final talk = ratchets.of(box, peer), r = talk.out;
        if (words == null || r == null || !_lives(box, peer)) return;
        final plain = words.encode();
        if (listEquals(plain, old!.plain)) return;
        final letter = await _pack(
          box,
          talk,
          old.id,
          r,
          plain,
          _Retry(words.encode, words.message),
        );
        if (letter != null && letters.firstOrNull == old) letters[0] = letter;
      } finally {
        done.complete();
      }
    });
    return done.future;
  }

  /// Who hears from which ID of this phone.
  @visibleForTesting
  void Function(String peer, String as)? sentAs;

  /// Everything they are told, before it is locked.
  @visibleForTesting
  void Function(String peer, List<int> plain)? said;

  /// Waiting to go out, in order. One at a time for each person.
  final _lanes = <String, _Lane>{};

  /// What a refused key costs at first. A new one may be on its way.
  static var grace = const Duration(seconds: 4);

  Future<void> _carry(_Lane lane) async {
    final _Lane(:box, :peer, :letters) = lane;
    var tries = 0, refused = 0;
    Future<void> rest(Duration wait) => lane.rest(wait);
    while (letters.isNotEmpty && _lives(box, peer) && !isBlocked(peer)) {
      if (DateTime.now().difference(letters.first.at).abs() >=
          Ratchets.retryLife) {
        final expired = letters.removeAt(0);
        _serial(() => ratchets.finish(box, peer, expired.id, expired.wire));
        continue;
      }
      final c = box.people[peer]!;
      var door = refused.isOdd ? c.hinted ?? c.door : c.door;
      // Their answer comes to a key that the server has to know first.
      if (!await (_lines[box.id]?.settle(_wait) ?? Future.value(false)) ||
          door == null) {
        await rest(Duration(seconds: 1 << min(tries++, 5)));
        continue;
      }
      if (!_lives(box, peer)) break;
      if (Part.tagged(letters.first.id) case (final message, final index)) {
        if (!canSendPart(_local(box), _remote(box, peer), message) ||
            ratchets.nextPart(box, peer, message) != index) {
          final cancelled = letters.removeAt(0);
          _serial(
            () => ratchets.finish(box, peer, cancelled.id, cancelled.wire),
          );
          continue;
        }
      }
      final retry = letters.first.anew;
      final message = retry?.message;
      message?.beginPost();
      late final _Letter letter;
      late final bool tor;
      var code = 0;
      try {
        if (message == null
            ? letters.first.isStale
            : retry!.place != message.place) {
          await _freshen(lane);
          if (_closed) return;
          if (letters.isEmpty || !_lives(box, peer)) break;
          if (message != null && letters.first.anew?.place != message.place) {
            break;
          }
        }
        letter = letters.first;
        // Switching cuts what is open, so an answer came the same way.
        tor = Road.hidden;
        code = await _letterbox.post(
          peer,
          door,
          letter.wire,
          letter.sealed,
          patience: _wait * (1 + letter.sealed.length / 12000),
        );
      } finally {
        message?.endPost(accepted: code == 204);
      }
      if (_closed) return;
      if (code == 204) {
        final part = Part.tagged(letter.id);
        _serial(() async {
          await ratchets.finish(
            box,
            peer,
            letter.id,
            letter.wire,
            accepted: true,
          );
          if (part != null && _lives(box, peer)) {
            onWay?.call(letter.id, tor: tor);
            onStored(letter.id);
          }
        });
        _sent++;
        tries = refused = 0;
        letters.removeAt(0);
        if (part == null && !letter.id.startsWith('setup.')) {
          onWay?.call(letter.id, tor: tor);
          onStored(letter.id);
        }
        if (letters.isEmpty) _answered(box, peer);
      } else if (code == 400 || code == 413) {
        _serial(() => ratchets.finish(box, peer, letter.id, letter.wire));
        letters.removeAt(0); // it can only be tried again as something else
      } else if (code == 403 || code == 507) {
        // Their mailbox is full, or the key is an old one. The new one comes
        // with their next word. Nothing is ever sent in another way.

        if (code == 403 && ratchets.of(box, peer).out?.opening == true) {
          onDead(_local(box), _remote(box, peer));
        }
        await rest(grace * min(900, 1 << min(refused++, 10)));
      } else {
        await rest(Duration(seconds: 1 << min(tries++, 5)));
      }
    }
    if (_lanes[_pair(box, peer)] == lane) _lanes.remove(_pair(box, peer));
    if (!_lives(box, peer)) return;
    for (final (id, plain, at) in lane.signals) {
      if (DateTime.now().difference(at) > const Duration(seconds: 8)) continue;
      _serial(() => _send(box, peer, id, plain, true));
    }
  }

  // Groups -------------------------------------------------------------------

  @override
  Future<GroupSelf> enterGroup(String chat, {SeenAs? as}) async =>
      (boxes.inGroup(chat) ?? await boxes.make(group: chat, as: as))
          .account
          .card;

  @override
  Future<void> requestEntry(String chat, Invite invite) async {
    final box = await boxes.make(
      group: chat,
      member: invite.id,
      request: true,
      peer: invite.id,
      contact: invite.contact,
    );
    _listen(box);
    _greet(box, invite.id);
  }

  @override
  String? applicant(String chat, String link) => boxes.pair(chat, link)?.id;

  @override
  Account? pairIdentity(String chat, String slot) =>
      boxes.pair(chat, slot)?.account;
  @override
  IdCard? pairCard(String chat, String slot) =>
      boxes.pair(chat, slot)?.people.values.singleOrNull?.card;
  @override
  bool paired(String chat, String slot) =>
      boxes.pair(chat, slot)?.people.isNotEmpty == true;

  // The applicant does not yet know the owner's slot. Reserve one endpoint
  // until the authenticated answer binds it to that owner.
  Future<Mailbox> _endpoint(String chat, String slot) async {
    final box =
        boxes.pair(chat, slot) ?? await boxes.make(group: chat, member: slot);
    _listen(box);
    return box;
  }

  @override
  Future<Map<String, dynamic>?> offerPair(
    String chat,
    String slot, {
    String? link,
  }) async {
    if (boxes.inGroup(chat) == null) return null;
    final b = await _endpoint(chat, link == null ? slot : '');
    if (b.over || b.request) return null;
    return {
      'code': Invite(
        b.id,
        b.openKey,
        Ratchet.fingerprint(b.offer!.public),
        b.secret!,
      ).code,
      'card': '${b.account.card}',
      'epoch': b.offerAt ?? b.made,
    };
  }

  @override
  Future<bool> attachPair(
    String chat,
    String slot,
    Map<String, dynamic> offer, {
    String? link,
    String? applicant,
  }) async {
    final invite = Invite.parse("nudge://add/${offer['code']}"),
        card = IdCard.read(offer['card']),
        epoch = offer['epoch'];
    if (invite == null ||
        invite.code != offer['code'] ||
        card == null ||
        invite.id != card.id ||
        !account.reaches(card) ||
        _noPeer(chat, invite.id) ||
        invite.id == slot ||
        invite.id == applicant ||
        invite.id == link ||
        epoch is! int ||
        epoch <= 0 ||
        boxes.inGroup(chat) == null) {
      return false;
    }
    final existing = boxes.pair(chat, slot);
    if (applicant != null &&
        boxes
            .pairs(chat)
            .any((p) => p.applicant == applicant && p != existing)) {
      return false;
    }
    if (boxes.all.any(
      (b) => !b.over && b != existing && b.people.containsKey(invite.id),
    )) {
      return false;
    }
    final b =
        existing ??
        (link == null ? await _endpoint(chat, slot) : boxes.pair(chat, ''));
    if (b == null || b.over || b.request) return false;
    final old = b.people[invite.id];
    if (old == null && b.people.isNotEmpty) return false;
    if (old != null && b.remoteEpoch >= epoch) return true;
    b.member = slot;
    b.applicant ??= applicant;
    b.remoteEpoch = epoch;
    if (old == null) {
      b.people[invite.id] = invite.contact..card = card;
    } else {
      old.print = invite.print;
    }
    await boxes.save(b);
    unawaited(_listen(b).settle(_wait));
    for (final (cipher, m)
        in _early.remove(b.id) ?? const <(Uint8List, Mail)>[]) {
      _serial(() => _message(m.line, cipher, m.seq, m.hour));
    }
    _greet(b, invite.id);
    retryPeer(slot);
    return true;
  }

  @override
  Future<Map<String, Set<String>>> renewKeys() async {
    final changed = <String, Set<String>>{};
    final now = Mailboxes.clock().millisecondsSinceEpoch;
    for (final b in boxes.all.toList()) {
      if (b.member == null || b.member == '' || b.request || b.over) continue;
      final old = b.offerAt;
      if (!b.renew(now)) continue;
      await boxes.save(b);
      if (b.offerAt != old && await _listen(b).settle(_wait)) {
        (changed[b.group!] ??= {}).add(b.member!);
      }
    }
    return changed;
  }

  @override
  void onlyGroups(Set<String> chats) {
    for (final b in boxes.all.toList()) {
      if (b.group != null && !b.over && !chats.contains(b.group)) _end(b);
    }
  }

  @override
  Future<Invite?> groupLink(String chat, {required bool once}) async =>
      _ready(await boxes.make(group: chat, link: true, once: once));

  @override
  void answerRequest(String link, String peer, Map<String, dynamic> words) {
    final data = utf8.encode(
      jsonEncode({'v': wireVersion, 'k': 'pairs', ...words}),
    );
    _serial(() async {
      final box = boxes[link];
      if (box == null ||
          !box.link ||
          box.over ||
          !box.people.containsKey(peer)) {
        return;
      }
      final talk = ratchets.of(box, peer);
      final r = talk.now;
      if (r == null || !r.certain) return;
      await _seal(box, talk, 'setup.${newId()}', r, data);
    });
  }

  @override
  Future<void> dropLinks(String chat, {String? only}) async {
    for (final b in boxes.links(chat)) {
      if (only == null || b.id == only) await _end(b);
    }
  }

  @override
  Future<void> setMembers(String chat, Set<String> members) async {
    for (final b in boxes.pairs(chat).toList()) {
      if (b.request || !members.contains(b.member)) unawaited(_end(b));
    }
  }

  @override
  Future<void> leaveGroup(String chat) async {
    await dropLinks(chat);
    await setMembers(chat, {});
    if (boxes.inGroup(chat) case final box?) await _end(box);
  }

  @override
  void dispose() {
    _closed = true;
    ratchets.close();
    _check?.cancel();
    _expiry?.cancel();
    for (final t in _timers) {
      t.cancel();
    }
    for (final lane in _lanes.values) {
      lane.kick();
    }
    for (final l in _lines.values) {
      l.close();
    }
    _letterbox.close();
    online.dispose();
  }
}

typedef Mail = ({Line line, int? seq, int? hour});

class _Retry {
  final Uint8List Function() encode;
  final Message? message;
  final int? place;
  _Retry(this.encode, this.message) : place = message?.place;
}

class _Letter {
  final String id, wire;
  final Uint8List sealed;

  /// Says the same as it is by then. Null when that does not change.
  final _Retry? anew;
  final List<int> plain;
  final DateTime at;
  _Letter(this.id, this.wire, this.sealed, this.anew, this.plain)
    : at = DateTime.now();
  _Letter.restore(PendingPacket p)
    : at = DateTime.fromMillisecondsSinceEpoch(p.at),
      id = p.id,
      wire = p.wire,
      sealed = p.sealed,
      anew = null,
      plain = const [];
  PendingPacket get pending =>
      (id: id, wire: wire, sealed: sealed, at: at.millisecondsSinceEpoch);

  bool get isStale =>
      anew != null && DateTime.now().difference(at).abs() >= Message.fresh;
}

class _Lane {
  final Mailbox box;
  final String peer;
  final letters = <_Letter>[];
  _Lane(this.box, this.peer);

  /// Typing and presence that wait until the messages before them are out.
  final signals = <(String, Uint8List, DateTime)>[];
  void later(String id, Uint8List plain) {
    if (signals.length == 4) signals.removeAt(0);
    signals.add((id, plain, DateTime.now()));
  }

  Completer<void>? _resting;
  Future<void> rest(Duration wait) async {
    final c = _resting = Completer();
    final t = Timer(wait, kick);
    await c.future;
    t.cancel();
  }

  /// Something is different, so it is worth trying now.
  void kick() {
    if (_resting case final c? when !c.isCompleted) c.complete();
  }
}
