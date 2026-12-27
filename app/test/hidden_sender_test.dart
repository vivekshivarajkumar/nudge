// Who writes to whom stays off the signed-in connection. Real server, port 5298.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/chat_server.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/transport.dart';
import 'package:nudge/core/xmpp.dart';
import 'package:sodium/sodium_sumo.dart';
import 'package:vodozemac/vodozemac.dart' as olm;

import 'store_kit.dart';

final na = SodiumSumoInit.init() as SodiumSumo;
const port = 5298;

Future<void> until(bool Function() ok, String what) async {
  final end = DateTime.now().add(const Duration(seconds: 12));
  while (!ok()) {
    if (DateTime.now().isAfter(end)) fail('never happened: $what');
    await Future.delayed(const Duration(milliseconds: 15));
  }
}

/// Sits between one phone and the server and sees what the server sees.
class Wire {
  late HttpServer _http;
  final _open = <WebSocket>{};

  /// Mail on the signed-in connection, and mail that names no sender.
  final signed = <String>[], unsigned = <HttpHeaders>[];

  /// Plays an older server, or a proxy that does not know the address.
  final bool old;
  int? answer;

  /// A hostile server says it has these, and throws them away.
  bool Function(int size)? swallow;
  Duration? delay;
  var down = false;
  Wire({this.old = false});

  Future<void> start() async {
    _http = await HttpServer.bind('127.0.0.1', 0);
    _http.listen((r) async {
      if (down) {
        r.response.statusCode = 503;
        return r.response.close();
      }
      if (!WebSocketTransformer.isUpgradeRequest(r)) return _post(r);
      final up = await WebSocket.connect(
        'ws://127.0.0.1:$port/ws',
        protocols: ['xmpp'],
        headers: {'x-nudge-id': r.headers.value('x-nudge-id')!},
      );
      final phone = await WebSocketTransformer.upgrade(
        r,
        protocolSelector: (_) => 'xmpp',
      );
      _open.add(phone);
      phone.listen((d) {
        if ('$d'.startsWith('<message')) signed.add('$d');
        pass(up, d);
      }, onDone: up.close);
      up.listen((d) {
        pass(phone, old ? '$d'.replaceAll(RegExp('<unsigned[^>]*/>'), '') : d);
      }, onDone: phone.close);
    });
  }

  /// What was on its way when a line was cut is lost, as on a real one.
  static void pass(WebSocket to, dynamic d) {
    if (to.readyState != WebSocket.open) return;
    try {
      to.add(d);
    } on StateError {
      // Closed already, though it does not say so yet.
    }
  }

  Future<void> _post(HttpRequest r) async {
    unsigned.add(r.headers);
    final body = [for (final part in await r.toList()) ...part];
    if (delay case final d?) await Future.delayed(d);
    var status = swallow?.call(body.length) == true ? 204 : answer;
    if (status == null) {
      final http = HttpClient();
      final on = await http.postUrl(Uri.parse('http://127.0.0.1:$port/send'));
      for (final name in ['to', 'door', 'mid', 'live']) {
        final v = r.headers.value('x-nudge-$name');
        if (v != null) on.headers.set('x-nudge-$name', v);
      }
      on
        ..contentLength = body.length
        ..add(body);
      status = (await on.close()).statusCode;
      http.close();
    }
    r.response.statusCode = status;
    await r.response.close();
  }

  Future<void> cut() async {
    down = true;
    for (final s in _open.toList()) {
      await s.close();
    }
    _open.clear();
  }

  Future<void> stop() => _http.close(force: true);
}

class Person {
  late final Account account;
  final Wire wire;
  late final Store store;
  Person({bool old = false, Person? above}) : wire = Wire(old: old) {
    Account next;
    do {
      next = Account.fromSeed(na, na.randombytes.buf(32));
    } while (above != null && next.id.compareTo(above.id) < 0);
    account = next;
  }
  String get id => account.id;
  XmppTransport get line => store.transport as XmppTransport;
  Chat? chat(Person other) =>
      store.visibleChats.where((c) => c.id == other.id).firstOrNull;

  Future<void> start(String name) async {
    await wire.start();
    store = await startStore(
      account,
      line: (prefs) => XmppTransport(
        account,
        Uri.parse('ws://127.0.0.1:${wire._http.port}/ws'),
        'localhost',
        prefs,
      ),
    );
    store.saveProfile(
      (p) => p
        ..name = name
        ..shareSeen = true
        ..sounds = false,
    );
    await until(() => store.online, '$name online');
  }

  /// A new transport remembers only what was saved.
  Future<void> restart() async {
    store.connect(ChatServer.main!);
    await until(() => store.online, 'online again');
  }

  /// The link as it really travels.
  Invite get invite =>
      Invite.parse(Invite(id, 'chat.example.com', line.door).link)!;
}

void main() {
  late Process server;
  late Directory dir;
  final people = <Person>[];

  setUpAll(
    () => olm.init(
      libraryPath: '${Directory.current.path}/build/olm-host/debug/',
    ),
  );
  setUp(() async {
    XmppTransport.grace = const Duration(milliseconds: 600);
    XmppTransport.spread = const Duration(milliseconds: 100);
    dir = Directory.systemTemp.createTempSync('nudge-door');
    server = await Process.start(
      'node',
      ['src/index.js'],
      workingDirectory: '../server',
      environment: {'PORT': '$port', 'DB_FILE': '${dir.path}/q.db'},
    );
    final up = Completer<void>();
    server.stdout.transform(utf8.decoder).listen((_) {
      if (!up.isCompleted) up.complete();
    });
    server.stderr.listen(stderr.add);
    await up.future.timeout(const Duration(seconds: 10));
  });
  tearDown(() async {
    for (final p in people) {
      p.store.transport?.dispose();
      await p.wire.stop();
    }
    people.clear();
    server.kill();
    await server.exitCode;
    dir.deleteSync(recursive: true);
  });

  Future<Person> person(String name, {bool old = false, Person? above}) async {
    final p = Person(old: old, above: above);
    people.add(p);
    await p.start(name);
    return p;
  }

  /// [b] opens the invite of [a], who says yes.
  Future<void> befriend(Person a, Person b, {Invite? invite}) async {
    b.store.addFriend(invite ?? a.invite);
    await until(() => a.chat(b) != null, 'request');
    a.store.accept(a.chat(b)!);
    await until(() => b.chat(a)!.name != newFriend, 'accepted');
  }

  Future<void> talk(Person from, Person to, String text) async {
    from.store.send(from.chat(to)!, MsgKind.text, text);
    await until(() => to.chat(from)!.messages.any((m) => m.body == text), text);
    await until(
      () => from.chat(to)!.messages.any((m) => m.body == text && m.sent),
      '$text is marked sent',
    );
  }

  test('from the first word, the server is never told who writes', () async {
    // Whoever has the lower ID starts the encryption, so try a few pairs.
    for (var i = 0; i < 3; i++) {
      final a = await person('Asha'), b = await person('Ravi');
      await befriend(a, b);
      await talk(a, b, 'hello');
      await talk(b, a, 'hi');
      a.store.react(a.chat(b)!, a.chat(b)!.last!, '❤️');
      await until(() => b.chat(a)!.last!.theirReaction == '❤️', 'reaction');
      for (final (me, other) in [(a, b), (b, a)]) {
        expect(me.wire.signed, isEmpty);
        expect(me.wire.unsigned, isNotEmpty);
        for (final h in me.wire.unsigned) {
          expect('$h', isNot(contains(me.id)));
          expect(h.value('x-nudge-to'), other.id);
          expect(h.value('user-agent'), isNull);
        }
        expect(me.line.lock(other.id), SecondLock.on);
      }
    }
  });

  test('accepted after a restart, the server is still not told', () async {
    final a = await person('Asha'), b = await person('Ravi');
    b.store.addFriend(a.invite);
    await until(() => a.chat(b) != null, 'request');
    await a.restart();
    a.store.accept(a.chat(b)!);
    await until(() => b.chat(a)!.name != newFriend, 'accepted');
    await talk(a, b, 'hello');
    expect(a.wire.signed, isEmpty);
    expect(b.wire.signed, isEmpty);
  });

  test('an invite without a key works, and turns unsigned by itself', () async {
    final a = await person('Asha'), b = await person('Ravi');
    await befriend(a, b, invite: Invite(a.id));
    await until(
      () =>
          a.line.doors.theirs(b.id) == b.line.doors.mine &&
          b.line.doors.theirs(a.id) == a.line.doors.mine,
      'both keys',
    );
    await Future.delayed(const Duration(milliseconds: 500));
    final before = a.wire.signed.length + b.wire.signed.length;
    await talk(a, b, 'hello');
    await talk(b, a, 'hi');
    expect(a.wire.signed.length + b.wire.signed.length, before);
  });

  test('strangers do not get the key', () async {
    final a = await person('Asha'), b = await person('Ravi');
    b.store.addFriend(Invite(a.id));
    await until(() => a.chat(b) != null, 'request');
    await Future.delayed(const Duration(milliseconds: 300));
    expect(b.line.doors.theirs(a.id), isNull);
    a.store.accept(a.chat(b)!);
    await until(
      () => b.line.doors.theirs(a.id) == a.line.doors.mine,
      'the key',
    );
  });

  test('blocking changes the key, and friends who were away get it', () async {
    final a = await person('Asha');
    final bad = await person('Eve'), b = await person('Ravi');
    await befriend(a, bad);
    await befriend(a, b);
    await talk(b, a, 'before');
    await until(() => bad.chat(a)!.gotNote == null, 'quiet');
    final was = a.line.door, link = a.invite;
    await b.wire.cut();
    await until(() => !b.store.online, 'away');
    final signed = b.wire.signed.length;
    a.store.block(a.chat(bad)!);
    await until(() => a.line.door != was, 'a new key');
    // Written while away, so it goes out with the old key at first.
    b.store.send(b.chat(a)!, MsgKind.text, 'after');
    b.wire.down = false;
    await until(() => a.chat(b)!.last!.body == 'after', 'still arrives');
    expect(b.line.doors.theirs(a.id), a.line.doors.mine);
    expect(b.wire.signed.length, signed, reason: 'never had to sign');
    // The blocked one is not told anything, and cannot tell.
    bad.store.send(bad.chat(a)!, MsgKind.text, 'hello?');
    await until(() => bad.chat(a)!.last!.sent, 'sent as before');
    expect(bad.line.doors.theirs(a.id), isNull);
    expect(a.chat(bad), isNull);
    // An invite from before still works.
    final c = await person('Meena');
    await befriend(a, c, invite: link);
    await until(() => c.line.doors.theirs(a.id) == a.line.doors.mine, 'key');
  });

  test('blocking while offline changes the key as well', () async {
    final a = await person('Asha');
    final bad = await person('Eve'), b = await person('Ravi');
    await befriend(a, bad);
    await befriend(a, b);
    await talk(a, b, 'before');
    await a.wire.cut();
    await until(() => !a.store.online, 'away');
    a.store.block(a.chat(bad)!);
    a.wire.down = false;
    await until(
      () => b.line.doors.theirs(a.id) == a.line.doors.mine,
      'told later',
    );
    await talk(b, a, 'after');
  });

  test('servers and proxies without it still deliver', () async {
    final a = await person('Asha', old: true), b = await person('Ravi');
    await befriend(a, b);
    await talk(a, b, 'an older server');
    expect(a.wire.unsigned, isEmpty);
    b.wire.answer = 404;
    await talk(b, a, 'a proxy that does not pass it on');
  });

  test('trouble on the way is tried again, in order and once', () async {
    final a = await person('Asha'), b = await person('Ravi');
    await befriend(a, b);
    await talk(a, b, 'start');
    final signed = a.wire.signed.length;
    a.wire.answer = 503;
    for (var i = 0; i < 5; i++) {
      a.store.send(a.chat(b)!, MsgKind.text, 'n$i');
    }
    await Future.delayed(const Duration(milliseconds: 700));
    a.wire.answer = 408; // a slow upload
    await Future.delayed(const Duration(milliseconds: 700));
    expect(a.chat(b)!.last!.sent, isFalse);
    a.wire.answer = null;
    await until(() => a.chat(b)!.last!.sent, 'sent');
    await until(() => b.chat(a)!.last!.body == 'n4', 'arrive');
    expect(
      b.chat(a)!.messages.map((m) => m.body).where((t) => t.startsWith('n')),
      ['n0', 'n1', 'n2', 'n3', 'n4'],
    );
    expect(a.wire.signed.length, signed, reason: 'trouble never signs');
  });

  test('a server that hides the lock cannot go unnoticed', () async {
    // The lower ID waits for the key. It can be on either side.
    for (final lowInvites in [true, false]) {
      final low = await person('Asha'), high = await person('Ravi', above: low);
      final (a, b) = lowInvites ? (low, high) : (high, low);
      // Public keys are the only packets of this size.
      a.wire.swallow = b.wire.swallow = (n) => n > 1300 && n < 1500;
      b.store.addFriend(a.invite);
      await until(() => a.chat(b) != null, 'request');
      a.store.accept(a.chat(b)!);
      await until(
        () => low.line.lock(high.id) == SecondLock.waiting,
        'low knows',
      );
      if (low == b) await until(() => b.chat(a)!.name != newFriend, 'yes');
      low.store.send(low.chat(high)!, MsgKind.text, 'secret');
      await Future.delayed(const Duration(milliseconds: 700));
      expect(low.chat(high)!.last!.sent, isFalse, reason: 'held back');
      expect(high.chat(low)!.last!.body, isNot('secret'));
      // The server gives up: everything arrives, with the lock on.
      a.wire.swallow = b.wire.swallow = null;
      for (final p in [high, low]) {
        await p.wire.cut();
        p.wire.down = false;
      }
      await until(() => high.chat(low)!.last!.body == 'secret', 'secret');
      await talk(high, low, 'back');
      await until(() => low.line.lock(high.id) == SecondLock.on, 'low on');
      await until(() => high.line.lock(low.id) == SecondLock.on, 'high on');
    }
  });

  test('a signal waits for a message on its way, and still comes', () async {
    final a = await person('Asha'), b = await person('Ravi');
    await befriend(a, b);
    await talk(a, b, 'start');
    a.wire.delay = const Duration(milliseconds: 300);
    a.store.send(a.chat(b)!, MsgKind.text, 'slow');
    a.store.open(a.chat(b)!);
    b.store.open(b.chat(a)!);
    await until(() => b.store.isHere(b.chat(a)!), 'here');
  });

  test('typing never overtakes messages that are waiting', () async {
    final a = await person('Asha'), b = await person('Ravi');
    await befriend(a, b);
    await talk(a, b, 'start');
    a.wire.delay = const Duration(milliseconds: 25);
    for (var i = 0; i < 70; i++) {
      a.store.send(a.chat(b)!, MsgKind.text, 'n$i');
      if (i % 10 == 9) a.line.sendNote(b.id, Note(NoteKind.typing, newId()));
    }
    await until(() => a.chat(b)!.last!.sent, 'all sent');
    await until(() => b.chat(a)!.last!.body == 'n69', 'the last one');
    expect(b.chat(a)!.messages.where((m) => m.body.startsWith('n')).length, 70);
  });
}
