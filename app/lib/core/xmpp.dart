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
  bool reaches(String peer) => boxes.of(peer) != null;
  @override
  bool isMine(String id) => boxes.isMine(id);
  @override
  bool isUnused(String id) => boxes[id]?.unused ?? false;

  @override
  bool settled(String peer) {
    final box = boxes.of(peer), r = box == null ? null : ratchets.of(box, peer);
    return r != null && !r.opening;
  }

  // Connections --------------------------------------------------------------

  @override
  void start() {
    boxes.all.forEach(_listen);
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
  bool isSettled(String id) => _lines[id]?.settled ?? false;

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
  SeenAs? seenAs(String chat) {
    Mailbox? found;
    for (final b in boxes.all) {
      final fits = b.group == null
          ? b.id == chat || b.people.containsKey(chat)
          : b.group == chat && !b.link;
      // One on its way out still says who this phone was.
      if (fits && (found == null || found.over)) found = b;
    }
    return found?.as;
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

  void _greet(Mailbox box, String peer) {
    if (!online.value) return;
    _serial(() async {
      if (!_lives(box, peer) || !isFriend(peer) || isBlocked(peer)) return;
      final r = ratchets.of(box, peer);
      if (r == null) return _begin(box, peer);
      await _answer(box, peer, r);
    });
  }

  /// The word that the other side waits for. Whoever started in a group gets a
  /// check with it, and that needs their public key first.
  Future<void> _answer(Mailbox box, String peer, Ratchet r) async {
    if (!r.owes) return;
    if (r.wantsKey) return _verify(box, peer);
    await _seal(box, peer, 'setup.${newId()}', r, const []);
  }

  void _answered(Mailbox box, String peer) {
    if (box.group == null || box.link || !_lives(box, peer)) return;
    final r = ratchets.of(box, peer);
    if (r != null && !r.opening && !r.owes) onAnswered(box.id, peer);
  }

  @override
  bool unanswered(String me, String peer) {
    final box = boxes[me];
    if (box == null) return false;
    // If both started, this phone may have gone over to their start. Then what
    // it said before counts once its answer there is out, and not only made.
    final r = ratchets.of(box, peer);
    return r != null &&
        (r.opening ||
            r.owes ||
            (_lanes[_pair(box, peer)]?.letters.any(
                  (l) => l.id.startsWith('setup.'),
                ) ??
                false));
  }

  bool _lives(Mailbox box, String peer) =>
      !_closed && !box.over && box.people.containsKey(peer);

  /// Fetches the public key that waits for whoever starts, and does. Nothing
  /// happens when it is up to them.
  Future<void> _begin(Mailbox box, String peer) async {
    final c = box.people[peer]!, pair = _pair(box, peer);
    final (door, print, secret) = (c.door, c.print, c.secret);
    if (door == null || print == null || secret == null) return;
    _fetch(box, peer, {door}, (key) async {
      if (ratchets.of(box, peer) != null) return;
      final r = Ratchet.answer(
        box.account,
        peer,
        key,
        print: print,
        secret: secret,
      );
      // Not the key that the link is about: somebody swapped it.
      if (r == null) {
        if (box.group != null) onStale(box.id, peer);
        return _dead(box, peer);
      }
      if (!await _keep(box, peer, r)) return;
      if (box.group != null) {
        // With the key for their check, as this mailbox may open for others
        // only by the time they get to it.
        final key = [..._myKey, ...?box.offer?.public];
        await _seal(box, peer, 'setup.${newId()}', r, key);
      }
      _dying.remove(pair);
      retryPeer(peer);
      onSetupChanged();
    });
  }

  /// Comes before the public key in the first word of a start. Nothing else
  /// that is sent begins with it.
  static final _myKey = utf8.encode('key\n');

  /// They started, in a group. Fetches the public key that the list has for
  /// them, so that nobody else can go on.
  void _verify(Mailbox box, String peer) {
    final c = box.people[peer]!, print = c.print;
    if (print == null) return;
    // They may have said another key already, but that one is only for mail.
    // Whoever is out or was away only knows a secret from before.
    final doors = {
      for (final secret in [?box.secret, ?c.secret, ...box.older])
        groupDoor(secret, peer),
    };
    _fetch(box, peer, doors, (key) async {
      final r = ratchets.of(box, peer);
      if (r == null || !r.wantsKey) return;
      if (!r.check(key, print)) {
        onStale(box.id, peer);
        return _dead(box, peer);
      }
      _dying.remove(_pair(box, peer));
      await _answer(box, peer, r);
      retryPeer(peer);
      onSetupChanged();
    });
  }

  /// Gets the public key that waits in their mailbox, and tries again if need
  /// be.
  void _fetch(
    Mailbox box,
    String peer,
    Set<String> doors,
    Future<void> Function(Uint8List key) then,
  ) {
    final pair = _pair(box, peer);
    if (!_starting.add(pair)) return;
    unawaited(() async {
      var got = (code: 403, key: null as Uint8List?);
      for (final door in doors) {
        got = await _letterbox.offer(peer, door, patience: _wait);
        if (got.code != 403) break;
      }
      _starting.remove(pair);
      if (!_lives(box, peer)) return;
      if (got.code == 403 || got.code == 400) return _dead(box, peer);
      if (got.key == null) {
        final n = _tries.update(pair, (n) => n + 1, ifAbsent: () => 0);
        return _in(Duration(seconds: 2 << min(n, 8)), () => _greet(box, peer));
      }
      _tries.remove(pair);
      _serial(() async {
        if (_lives(box, peer)) await then(got.key!);
      });
    }());
  }

  final _dying = <String, int>{};

  /// Their mailbox does not open. In a group it may only be that one of the two
  /// has not heard of the newest secret yet.
  void _dead(Mailbox box, String peer) {
    onDead(box.id, peer);
    if (box.group == null || !_lives(box, peer)) return;
    final n = _dying.update(_pair(box, peer), (n) => n + 1, ifAbsent: () => 0);
    _in(grace * (1 << min(n, 8)), () => _greet(box, peer));
  }

  /// Saves it, unless they parted in the meantime.
  Future<bool> _keep(
    Mailbox box,
    String peer,
    Ratchet r, {
    Uint8List? opened,
  }) async {
    if (!_lives(box, peer)) return false;
    await ratchets.save(box, peer, r, opened: opened);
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
    if (Ratchet.isNameless(inside)) {
      if (ratchets.find(box, inside) case (final peer, final r)) {
        for (final mine in box.offers.isEmpty ? const [null] : box.offers) {
          final plain = isBlocked(peer) ? null : r.open(inside, mine: mine);
          if (plain != null) return _opened(mail, peer, r, plain, inside);
        }
      }
      if (box.group == null && seq != null) {
        // Only the friend knows this ID, so it is from them, or from somebody
        // who took their place. See the takeover in docs/ratchet.md.
        for (final peer in box.people.keys.toList()) {
          if (!isBlocked(peer) &&
              ratchets.of(box, peer) != null &&
              !ratchets.had(box, peer, inside)) {
            onUnfit(peer);
          }
        }
      }
      return done();
    }
    if (seq == null) return done();
    // One of the first packets. Perhaps from somebody who has started already.
    for (final peer in box.people.keys.toList()) {
      final r = isBlocked(peer) ? null : ratchets.of(box, peer);
      final plain = r?.open(inside);
      if (plain != null) return _opened(mail, peer, r!, plain, inside);
    }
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
      for (final secret in [?box.secret, ...box.older]) {
        final got = Ratchet.accept(
          box.account,
          offer,
          inside,
          secret: secret,
          among: box.group != null && !box.link,
        );
        if (got == null) continue;
        final from = got.peer;
        if (isMine(from) || isBlocked(from) || !account.reaches(from)) {
          return done();
        }
        if (!_takes(box, from)) continue;
        final mine = ratchets.of(box, from);
        if (mine?.opening == false) return done();
        // Both started. What the lower ID started counts on both phones, and
        // what the other one has sent until then is read all the same.
        final keep = mine != null && box.id.compareTo(from) < 0;
        final r = keep ? mine : got.ratchet;
        if (!keep && r.doubt != null) r.gaveUp = mine?.started;
        return _opened(
          mail,
          from,
          r,
          got.plain,
          inside,
          first: true,
          doubt: got.ratchet.doubt,
        );
      }
    }
    if (box.group != null && !box.link) {
      // Perhaps they are new, or the group's secret is, and that is still on
      // its way here. Not confirmed, so it is kept until then.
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

  Future<void> _opened(
    Mail mail,
    String peer,
    Ratchet r,
    Uint8List plain,
    Uint8List packet, {
    bool first = false,
    Uint8List? doubt,
  }) async {
    final box = mail.line.box, seq = mail.seq;
    void done() {
      if (seq != null) mail.line.confirm(seq);
    }

    if (plain.length < 16) return done();
    final before = ratchets.of(box, peer);
    final wasOn = before != null && !before.opening;
    // Every packet starts with the key to their mailbox.
    final door = keyText(Uint8List.sublistView(plain, 0, 16));
    final body = Uint8List.sublistView(plain, 16);
    final c = box.people[peer] ??= Contact();
    final news = c.door != door;
    c.door = door;
    doubt ??= r.doubt;
    final held = c.held.length;
    if (doubt == null && !r.opening) {
      // It is them. So was what came with the start they went on from, and
      // with the one they gave up for this.
      final certain = {
        for (final start in [?before?.doubt, ?r.theirOther])
          base64Encode(start),
      };
      for (final start in certain) {
        await onCertain(box.id, peer, start);
      }
      for (final (start, words) in c.held.toList()) {
        if (certain.contains(start)) {
          await onGroup(box.id, peer, groupWords(words)!);
        }
      }
      c.held.clear();
      if (_closed) return;
    }
    Map<String, dynamic>? answer;
    if (body.length > _myKey.length &&
        listEquals(body.sublist(0, _myKey.length), _myKey)) {
      // No need to fetch it. Another one than on the list is of no use.
      if (c.print case final print? when r.wantsKey) {
        r.check(body.sublist(_myKey.length), print);
      }
    } else if (box.link) {
      final words = groupWords(body);
      if (words != null) answer = await onKnock(box.group!, peer, words);
    } else if (doubt != null && groupWords(body) != null) {
      c.held.add((base64Encode(doubt), body));
      if (c.held.length > Contact.mostHeld) c.held.removeAt(0);
    } else if (body.isNotEmpty) {
      await _deliver(
        box,
        peer,
        body,
        seq == null,
        mail.hour,
        doubt: doubt == null ? null : base64Encode(doubt),
      );
    }
    if (_closed) return;
    // That may have been the end of it.
    if (!await _keep(box, peer, r, opened: packet)) return done();
    // They have their own key now, and the link is of no use to anybody.
    final close = box.group == null && box.open && !first && !r.opening;
    final spent = box.group == null && box.offer != null;
    if (spent) {
      box
        ..offer = null
        ..secret = null;
    }
    if (c.print != null && !r.opening && !r.wantsKey) {
      c
        ..print = null
        ..secret = null;
    }
    if (close) box.open = false;
    if (news || first || spent || close || held != c.held.length) {
      await boxes.save(box);
    }
    if (first || close) unawaited(mail.line.settle(_wait));
    if (news) _lanes[_pair(box, peer)]?.kick();
    if (box.group case final chat? when !box.link) {
      // They are in, so what let them in is done.
      for (final link in boxes.links(chat)) {
        if (!link.people.containsKey(peer)) continue;
        if (link.once) {
          unawaited(_end(link));
        } else {
          link.people.remove(peer);
          await boxes.save(link);
          await ratchets.forget(link, peer);
        }
      }
    }
    if (answer != null) {
      await _seal(
        box,
        peer,
        'setup.${newId()}',
        r,
        utf8.encode(jsonEncode({'v': 1, 'k': 'group', ...answer})),
      );
    } else if (!box.link && isFriend(peer)) {
      final now = ratchets.of(box, peer);
      if (now != null) await _answer(box, peer, now);
      if (_lanes[_pair(box, peer)] == null) _answered(box, peer);
      if (!wasOn) {
        retryPeer(peer);
        onSetupChanged();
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
    final note = Note.decode(peer, plain);
    if (note != null) {
      if (note.kind.live == live) await onNote(note);
      return;
    }
    if (live) return;
    if (groupWords(plain) case final words?) {
      return box.group == null ? null : onGroup(box.id, peer, words);
    }
    final part = Part.decode(peer, plain, box.id);
    if (part != null) return onPart(part);
    final message = Envelope.decode(
      peer,
      plain,
      hour: hour,
      to: box.id,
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
    final box = boxes[me];
    final r = box == null ? null : ratchets.of(box, peer);
    // The check of who started takes most of the room.
    return r != null && r.checking ? 440 : 1500;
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
  void sendRaw(
    String as,
    String peer,
    String tag,
    Uint8List Function() plain, {
    bool again = false,
  }) => _give(boxes[as], peer, tag, plain, again: again);

  void _give(
    Mailbox? box,
    String peer,
    String tag,
    Uint8List Function() plain, {
    bool live = false,
    bool again = false,
  }) {
    if (box == null || !online.value) return;
    final data = plain();
    final anew = again ? plain : null;
    _serial(() => _send(box, peer, tag, data, live, anew));
  }

  Future<void> _send(
    Mailbox box,
    String peer,
    String id,
    Uint8List plain,
    bool live, [
    Uint8List Function()? anew,
  ]) async {
    if (!_lives(box, peer) || isBlocked(peer) || !isFriend(peer)) return;
    final lane = _lanes[_pair(box, peer)];
    if (lane?.letters.any((l) => l.id == id) ?? false) return;
    final r = ratchets.of(box, peer);
    if (live) {
      if (r == null || r.opening || r.wantsKey) return;
      // Sent now, it would overtake what is still waiting.
      if (lane != null) return lane.later(id, plain);
    }
    if (r == null) return _begin(box, peer); // asks for this again
    if (r.wantsKey) return _verify(box, peer); // as well
    await _seal(box, peer, id, r, plain, live: live, anew: anew);
  }

  Future<void> _seal(
    Mailbox box,
    String peer,
    String id,
    Ratchet r,
    List<int> plain, {
    bool live = false,
    Uint8List Function()? anew,
  }) async {
    final letter = await _pack(box, peer, id, r, plain, anew);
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
    final pair = _pair(box, peer);
    if (_lanes[pair] case final lane?) return lane.letters.add(letter);
    unawaited(_carry(_lanes[pair] = _Lane(box, peer)..letters.add(letter)));
  }

  Future<_Letter?> _pack(
    Mailbox box,
    String peer,
    String id,
    Ratchet r,
    List<int> plain,
    Uint8List Function()? anew,
  ) async {
    final packet = r.close([...keyBytes(box.keyFor(peer)), ...plain]);
    // Save the next key before this one leaves.
    if (!await _keep(box, peer, r)) return null;
    sentAs?.call(peer, box.id);
    said?.call(peer, plain);
    return _Letter(
      id,
      // The same when it is sent again, and it says nothing to the server.
      '${Hmac(sha256, account.sessionKey).convert(utf8.encode('${box.id}:$peer:$id'))}',
      box.account.sealFor(peer, packet),
      anew,
      anew == null ? const [] : plain,
    );
  }

  /// A message that was stuck says where it belongs from now, so it is packed
  /// again. The server takes one of the two at most, as both have one name.
  Future<void> _freshen(_Lane lane) {
    final done = Completer<void>();
    _serial(() async {
      try {
        final _Lane(:box, :peer, :letters) = lane;
        final old = letters.firstOrNull, words = old?.anew;
        final r = ratchets.of(box, peer);
        if (words == null || r == null || r.wantsKey || !_lives(box, peer)) {
          return;
        }
        final plain = words();
        if (listEquals(plain, old!.plain)) return;
        final letter = await _pack(box, peer, old.id, r, plain, words);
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
      final door = box.people[peer]!.door;
      // Their answer comes to a key that the server has to know first.
      if (!await (_lines[box.id]?.settle(_wait) ?? Future.value(false)) ||
          door == null) {
        await rest(Duration(seconds: 1 << min(tries++, 5)));
        continue;
      }
      if (!_lives(box, peer)) break;
      if (letters.first.isStale) {
        await _freshen(lane);
        if (_closed) return;
        if (letters.isEmpty || !_lives(box, peer)) break;
      }
      final letter = letters.first;
      final code = await _letterbox.post(
        peer,
        door,
        letter.wire,
        letter.sealed,
        patience: _wait * (1 + letter.sealed.length / 12000),
      );
      if (_closed) return;
      if (code == 204) {
        _sent++;
        tries = refused = 0;
        letters.removeAt(0);
        if (!letter.id.startsWith('setup.')) onStored(letter.id);
        if (letters.isEmpty) _answered(box, peer);
      } else if (code == 400 || code == 413) {
        letters.removeAt(0); // it can only be tried again as something else
      } else if (code == 403 || code == 507) {
        // Their mailbox is full, or the key is an old one. The new one comes
        // with their next word. Nothing is ever sent in another way.
        if (code == 403 && (ratchets.of(box, peer)?.opening ?? false)) {
          onDead(box.id, peer);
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
  Future<GroupSelf> enterGroup(
    String chat, {
    Uint8List? key,
    SeenAs? as,
  }) async {
    final box =
        boxes.inGroup(chat) ??
        await boxes.make(group: chat, secret: key, as: as);
    _listen(box);
    return (id: box.id, print: Ratchet.fingerprint(box.offer!.public));
  }

  @override
  Future<Map<String, Uint8List>> renewKeys() async {
    final now = Mailboxes.clock().millisecondsSinceEpoch;
    final ours = [
      for (final b in boxes.all)
        if (b.group != null && !b.link && !b.over) b,
    ];
    for (final box in ours) {
      final done = Completer<void>();
      _serial(() async {
        try {
          if (box.renew(now)) await boxes.save(box);
        } finally {
          done.complete();
        }
      });
      await done.future;
      if (_closed) return const {};
    }
    return {
      for (final box in ours)
        // Nobody hears of it before it can be fetched.
        if (box.offer case final offer?
            when await (_lines[box.id]?.settle(_wait) ?? Future.value(false)))
          box.group!: Ratchet.fingerprint(offer.public),
    };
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
  Future<void> dropLinks(String chat, {String? only}) async {
    for (final b in boxes.links(chat)) {
      if (only == null || b.id == only) await _end(b);
    }
  }

  @override
  Future<void> setMembers(
    String chat,
    Map<String, Contact> members, {
    Uint8List? key,
  }) async {
    final box = boxes.inGroup(chat);
    if (box == null) return;
    final gone = box.people.keys.where((p) => !members.containsKey(p)).toList();
    final fresh = [
      for (final MapEntry(key: peer, value: c) in members.entries)
        if (!box.people.containsKey(peer) && account.reaches(peer)) (peer, c),
    ];
    final rekeyed = key != null && !listEquals(key, box.secret);
    // Another key waits for whoever starts with them. It only matters as long
    // as nobody has, or it is not certain that it was them.
    final renewed = [
      for (final MapEntry(key: peer, value: c) in members.entries)
        if (box.people[peer] case final had?)
          if (had.print != null &&
              c.print != null &&
              !listEquals(had.print, c.print))
            (peer, had, c.print!),
    ];
    if (gone.isEmpty && fresh.isEmpty && !rekeyed && renewed.isEmpty) return;
    for (final (_, had, print) in renewed) {
      had.print = print;
    }
    // All of this counts at once. The caller writes to them next.
    if (rekeyed) {
      box.older.insert(0, box.secret!);
      if (box.older.length > 3) box.older.removeLast();
      box.secret = key;
      for (final MapEntry(key: peer, value: c) in members.entries) {
        // They have not said a word yet, so only the newest key can open.
        if (ratchets.of(box, peer)?.opening ?? true) box.people[peer] = c;
      }
    }
    gone.forEach(box.people.remove);
    for (final (peer, c) in fresh) {
      box.people[peer] = c;
    }
    for (final peer in gone) {
      _lanes[_pair(box, peer)]?.kick();
    }
    final early = _early.remove(box.id) ?? const [];
    await boxes.save(box);
    for (final peer in gone) {
      await ratchets.forget(box, peer);
    }
    unawaited(_lines[box.id]?.settle(_wait));
    for (final (cipher, m) in early) {
      _serial(() => _message(m.line, cipher, m.seq, m.hour));
    }
    for (final peer
        in rekeyed
            ? [...members.keys]
            : [for (final f in fresh) f.$1, for (final f in renewed) f.$1]) {
      _lanes[_pair(box, peer)]?.kick();
      _greet(box, peer);
    }
  }

  @override
  Future<void> leaveGroup(String chat) async {
    await dropLinks(chat);
    if (boxes.inGroup(chat) case final box?) await _end(box);
  }

  @override
  void dispose() {
    _closed = true;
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

class _Letter {
  final String id, wire;
  final Uint8List sealed;

  /// Says the same as it is by then. Null when that does not change.
  final Uint8List Function()? anew;
  final List<int> plain;
  final at = DateTime.now();
  _Letter(this.id, this.wire, this.sealed, this.anew, this.plain);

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
