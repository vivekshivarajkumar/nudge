// "Hide my IP address": whatever happens, nothing may reach the server on
// another way than through Tor. Tor is played by a tunnel in here.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/chats/set_up.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/only_tcp.dart';
import 'package:nudge/core/phone.dart';
import 'package:nudge/core/road.dart';
import 'package:nudge/core/tor.dart';

import 'people.dart';

/// Where Tor would be. Notes who goes where, and on which port it comes out.
class Tunnel {
  late ServerSocket _server;
  final asked = <({String who, String to})>[];
  final out = <int>{};
  final _all = <Socket>{};
  String password = '';

  Future<int> start(String password) async {
    this.password = password;
    _server = await ServerSocket.bind('127.0.0.1', 0);
    _server.listen(_serve);
    return _server.port;
  }

  Future<void> _serve(Socket app) async {
    _all.add(app);
    final head = <int>[];
    Socket? on;
    app.done.catchError((_) {});
    app.listen(
      (d) async {
        if (on != null) return on!.add(d);
        head.addAll(d);
        final text = latin1.decode(head);
        if (!text.endsWith('\r\n\r\n')) return;
        final to = RegExp(r'^CONNECT (\S+) ').firstMatch(text)!.group(1)!;
        final who = utf8.decode(
          base64Decode(
            RegExp(
              r'proxy-authorization: Basic (\S+)',
              caseSensitive: false,
            ).firstMatch(text)!.group(1)!,
          ),
        );
        expect(who.split(':').last, password);
        asked.add((who: who.split(':').first, to: to));
        final s = await Socket.connect(
          '127.0.0.1',
          int.parse(to.split(':')[1]),
        );
        out.add(s.port);
        _all.add(s);
        s.done.catchError((_) {});
        s.listen(app.add, onDone: app.destroy, onError: (_) => app.destroy());
        on = s;
        app.write('HTTP/1.1 200 OK\r\n\r\n');
      },
      onDone: () => on?.destroy(),
      onError: (_) => on?.destroy(),
    );
  }

  Future<void> stop() async {
    await _server.close();
    for (final s in _all) {
      s.destroy();
    }
    _all.clear();
  }
}

void main() {
  late Process server;
  late Directory dir;
  late SecurityContext ours;
  final came = <int>[]; // the ports that connections came from
  var tunnel = Tunnel(), there = true;

  setUpAll(() async {
    dir = Directory.systemTemp.createTempSync('nudgeRoad');
    final made = await Process.run('openssl', [
      ...'req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=localhost'.split(
        ' ',
      ),
      ...['-addext', 'subjectAltName=DNS:localhost'],
      ...['-addext', 'extendedKeyUsage=serverAuth'],
      ...['-keyout', '${dir.path}/key', '-out', '${dir.path}/cert'],
    ]);
    expect(made.exitCode, 0, reason: '${made.stderr}');
    ours = SecurityContext()
      ..useCertificateChain('${dir.path}/cert')
      ..usePrivateKey('${dir.path}/key');
    Road.trust = SecurityContext()..setTrustedCertificates('${dir.path}/cert');
    Person.port = 5329;
    server = await Process.start(
      'node',
      ['src/index.js'],
      workingDirectory: '../server',
      environment: {'PORT': '${Person.port}', 'DB_FILE': '${dir.path}/q.db'},
    );
    final up = Completer<void>();
    server.stdout
        .transform(utf8.decoder)
        .listen((l) => up.isCompleted ? null : up.complete());
    server.stderr.drain<void>();
    await up.future.timeout(const Duration(seconds: 10));
  });
  tearDownAll(() async {
    server.kill();
    Road.trust = null;
    dir.deleteSync(recursive: true);
  });

  setUp(() {
    came.clear();
    there = true;
    tunnel = Tunnel();
    Road.begin = (folder, password) async {
      return there ? tunnel.start(password) : 0;
    };
    Road.end = (_) => tunnel.stop();
    Road.far = () => 100;
  });
  tearDown(() => Road.hide(false, dir.path));

  /// Real encryption in front of the server, as outside.
  Future<Uri> front(int port) async {
    final f = await SecureServerSocket.bind('127.0.0.1', 0, ours);
    addTearDown(f.close);
    f.listen((s) async {
      came.add(s.remotePort);
      s.done.catchError((_) {});
      final on = await Socket.connect('127.0.0.1', port);
      on.done.catchError((_) {});
      s.listen(on.add, onDone: on.destroy, onError: (_) => on.destroy());
      on.listen(s.add, onDone: s.destroy, onError: (_) => s.destroy());
    }, onError: (_) {});
    return Uri.parse('wss://localhost:${f.port}/ws');
  }

  Future<Person> person(String name) async {
    final p = Person()..front = front;
    await p.start(name);
    p.store.torFolder = '${dir.path}/tor';
    addTearDown(() async {
      p.store.dispose();
      await p.wire.stop();
    });
    return p;
  }

  Future<void> befriend(Person a, Person b) async {
    final link = await a.link();
    await b.store.addFriend(link);
    await until(() => a.chat(b) != null, 'the request');
    a.store.accept(a.chat(b)!);
  }

  Iterable<String> texts(Person p, Person other) => [
    for (final m in p.chat(other)?.messages ?? const <Message>[])
      if (m.kind == MsgKind.text) m.body,
  ];

  test('everything goes through it, and each mailbox on its own', () async {
    final a = await person('Asha'), b = await person('Ravi');
    final c = await person('Meena');
    await befriend(a, b);
    expect(came, isNotEmpty);
    expect(tunnel.asked, isEmpty, reason: 'it is off until somebody asks');

    // All three are in one test, so all go through it from here.
    await Future.wait([
      for (final p in [a, b, c]) p.store.hideAddress(true),
    ]);
    came.clear();
    await until(
      () => [a, b, c].every((p) => p.store.online),
      'online through Tor',
    );
    a.store.send(a.chat(b)!, MsgKind.text, 'hidden');
    await until(() => texts(b, a).contains('hidden'), 'it arrives');
    Message said(String text) =>
        a.chat(b)!.messages.firstWhere((m) => m.body == text);
    await until(() => said('hidden').sent, 'the server has it');
    expect(said('hidden').tor, isTrue);
    expect(Message.fromJson(said('hidden').toJson()).tor, isTrue);
    // Only the phone that sent it knows.
    expect(
      b.chat(a)!.messages.firstWhere((m) => m.body == 'hidden').tor,
      isNull,
    );
    await befriend(a, c);
    c.store.send(c.chat(a)!, MsgKind.text, 'me too');
    await until(() => texts(a, c).contains('me too'), 'a new friend writes');
    expect(came, isNotEmpty);
    expect(came.toSet().difference(tunnel.out), isEmpty);
    expect(
      {for (final x in tunnel.asked) x.to.split(':').first},
      {'localhost'},
    );

    // Every mailbox, and everybody who is written to, has another path.
    final who = {for (final x in tunnel.asked) x.who};
    for (final p in [a, b, c]) {
      for (final box in p.boxes) {
        expect(who, contains('box-${box.id}'));
      }
    }
    expect(who, contains('to-${a.chat(b)!.id}'));
    expect(who.every((w) => w.startsWith(RegExp('box-|to-'))), isTrue);

    // Off again: the tunnel is closed, and the chat goes on.
    await Future.wait([
      for (final p in [a, b, c]) p.store.hideAddress(false),
    ]);
    final before = tunnel.asked.length;
    b.store.send(b.chat(a)!, MsgKind.text, 'seen again');
    await until(() => texts(a, b).contains('seen again'), 'directly again');
    expect(tunnel.asked, hasLength(before));
    a.store.send(a.chat(b)!, MsgKind.text, 'open');
    await until(() => said('open').sent, 'the server has it');
    expect(said('open').tor, isFalse);
  });

  test('without Tor nothing leaves, and it is made up for later', () async {
    final a = await person('Asha'), b = await person('Ravi');
    await befriend(a, b);
    a.store.send(a.chat(b)!, MsgKind.text, 'one');
    await until(() => texts(b, a).contains('one'), 'one');
    there = false;
    await Future.wait([a.store.hideAddress(true), b.store.hideAddress(true)]);
    expect(Road.blocked, isTrue);
    await Future.delayed(const Duration(milliseconds: 300));
    came.clear();
    a.store.send(a.chat(b)!, MsgKind.text, 'two');
    a.store.cameBack(); // tries again, in vain
    unawaited(a.store.newInvite());
    for (final uri in ['/send', '/update/latest', '/stickers/x']) {
      final c = Road.client('try');
      await expectLater(
        c.getUrl(Uri.parse('https://localhost:5329$uri')),
        throwsA(isA<HttpException>()),
      );
      Road.done(c);
    }
    await Future.delayed(const Duration(seconds: 3));
    expect(came, isEmpty);
    expect(a.store.online, isFalse);
    expect(texts(b, a), isNot(contains('two')));

    there = true;
    a.store.cameBack(); // the app is opened again
    await until(() => a.store.online, 'Tor is there');
    b.store.transport?.wake();
    await until(() => texts(b, a).contains('two'), 'it still arrives');
    expect(came.toSet().difference(tunnel.out), isEmpty);
    await Future.wait([a.store.hideAddress(false), b.store.hideAddress(false)]);
  });

  test('with the switch on, nothing ever starts by going directly', () async {
    // As after a clean start, which turns it on for everybody.
    final a = await person('Asha');
    await a.link();
    a.store.profile.hideAddress = true;
    a.store.transport?.dispose();
    a.store.transport = null;
    await Future.delayed(const Duration(milliseconds: 300));
    came.clear();
    expect(Road.hidden, isFalse);
    a.store.goOnline();
    expect(Road.hidden, isTrue, reason: 'at once');
    await until(() => a.store.online, 'online');
    expect(came, isNotEmpty);
    expect(came.toSet().difference(tunnel.out), isEmpty);
    await a.store.hideAddress(false);
  });

  test('invites wait for Tor and cancellation creates no mailbox', () async {
    final a = await person('Asha');
    var percent = 30, cancelled = false;
    Road.far = () => percent;
    final route = a.store.hideAddress(true);
    final invite = a.store.newInvite();
    final abandoned = a.store.newInvite(cancelled: () => cancelled);
    await route;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(a.boxes, isEmpty);
    expect(came, isEmpty);
    cancelled = true;
    expect(await abandoned, isNull);
    percent = 100;
    expect(await invite, isNotNull);
    expect(a.boxes, hasLength(1));
    expect(came, isNotEmpty);
    expect(came.toSet().difference(tunnel.out), isEmpty);
    await a.store.hideAddress(false);
  });

  test('Tor that cannot get through is said once, and it goes on', () async {
    final (far, enough) = (Road.far, Road.enough);
    addTearDown(() => (Road.far = far, Road.enough = enough));
    Road.enough = const Duration(milliseconds: 100);
    var percent = 20, told = 0;
    Road.far = () => percent;
    final a = await person('Asha');
    unawaited(a.store.hideAddress(true));
    await until(() => Road.stuck, 'stuck');
    expect(addressNote(a.store), contains('Turn this off'));
    final there = Road.arrive(slow: () => told++);
    await Future.delayed(const Duration(milliseconds: 1200));
    expect(told, 1);
    percent = 100;
    expect(await there, isTrue);
    expect(Road.stuck, isFalse);
    await a.store.hideAddress(false);
  });

  test('switching quickly ends where the switch is', () async {
    final a = await person('Asha');
    await a.link(); // without a mailbox there is nothing to connect
    for (final on in [true, false, true, false, true]) {
      unawaited(a.store.hideAddress(on));
    }
    came.clear();
    await until(() => a.store.online && Road.hidden, 'online through Tor');
    expect(came.toSet().difference(tunnel.out), isEmpty);
    for (final on in [false, true, false]) {
      unawaited(a.store.hideAddress(on));
    }
    await until(() => a.store.online && !Road.hidden, 'online directly');
    expect(a.store.profile.hideAddress, isFalse);
  });

  test('pictures take the same way', () async {
    await HttpOverrides.runZoned(() async {
      final before = HttpOverrides.current;
      Road.lay();
      addTearDown(() => HttpOverrides.global = before);
    });
    there = false;
    await Road.hide(true, dir.path);
    final plain = HttpClient();
    await expectLater(
      plain.getUrl(Uri.parse('https://media.giphy.com/x.gif')),
      throwsA(isA<HttpException>()),
    );
    plain.close();
    await Road.hide(false, dir.path);
  });

  test('web pages take it too, by a door that only they can open', () async {
    int? door;
    PageRoad.lead = (port) async {
      door = port;
      return true;
    };
    PageRoad.quiet = () => true;
    addTearDown(() {
      PageRoad.lead = Phone.pagesThrough;
      PageRoad.quiet = () => OnlyTcp.on;
    });
    expect(await PageRoad.lay(), isTrue);
    expect(door, isNull, reason: 'directly, as it is off');

    final site = await ServerSocket.bind('127.0.0.1', 0);
    addTearDown(site.close);
    final from = <int>[];
    site.listen((s) {
      from.add(s.remotePort);
      s.listen((d) => s.add([...utf8.encode('echo '), ...d]));
    });
    Future<(Socket, StreamIterator<String>)> ask(String head) async {
      final s = await Socket.connect('127.0.0.1', door!);
      addTearDown(s.destroy);
      s.write('$head\r\n\r\n');
      return (s, StreamIterator(utf8.decoder.bind(s)));
    }

    await Road.hide(true, dir.path);
    expect(await PageRoad.lay(), isTrue);
    final to = 'CONNECT localhost:${site.port} HTTP/1.1';
    final (_, no) = await ask(to);
    expect(await no.moveNext(), isTrue);
    expect(no.current, startsWith('HTTP/1.1 407'));
    final realm = RegExp('realm="(.+?)"').firstMatch(no.current)!.group(1)!;
    expect(from, isEmpty);

    // A website that asks for a password does not get this one.
    expect(PageRoad.answer('127.0.0.1', 'Members'), isNull);
    expect(PageRoad.answer('example.com', realm), isNull);
    final (user, password) = PageRoad.answer('127.0.0.1', realm)!;
    final right =
        'Proxy-Authorization: Basic ${base64Encode(utf8.encode('$user:$password'))}';

    final (s, yes) = await ask('$to\r\n$right');
    expect(await yes.moveNext(), isTrue);
    expect(yes.current, startsWith('HTTP/1.1 200'));
    s.write('hello');
    expect(await yes.moveNext(), isTrue);
    expect(yes.current, 'echo hello');
    expect(from.toSet().difference(tunnel.out), isEmpty);
    expect(tunnel.asked.last.who, startsWith('page-'));

    // Pages without encryption are refused, as Tor could read them.
    final (_, plain) = await ask('GET http://localhost/ HTTP/1.1\r\n$right');
    expect(await plain.moveNext(), isTrue);
    expect(plain.current, startsWith('HTTP/1.1 502'));

    // The next page has another path, and none is left without Tor.
    await PageRoad.lay();
    final (_, next) = await ask('$to\r\n$right');
    await next.moveNext();
    expect({for (final x in tunnel.asked) x.who}, hasLength(2));
    final seen = from.length;
    await Road.hide(false, dir.path);
    expect(await yes.moveNext(), isFalse, reason: 'cut off');
    final (_, late) = await ask('$to\r\n$right');
    expect(await late.moveNext(), isTrue);
    expect(late.current, startsWith('HTTP/1.1 502'));
    expect(from, hasLength(seen));
    expect(await PageRoad.lay(), isTrue);
    expect(door, isNull);
  });

  test('a phone that cannot lead pages through Tor asks first', () async {
    addTearDown(() {
      PageRoad.lead = Phone.pagesThrough;
      PageRoad.quiet = () => OnlyTcp.on;
    });
    await Road.hide(true, dir.path);
    for (final (led, quiet) in [(false, true), (true, false)]) {
      PageRoad.lead = (_) async => led;
      PageRoad.quiet = () => quiet;
      expect(await PageRoad.lay(), isFalse);
    }
    expect(PageRoad.laid, isFalse);
  });

  test('nothing else in the app opens a connection', () {
    final own = RegExp(
      r'HttpClient\(|WebSocket\.connect\(|Socket\.(connect|startConnect)\('
      r'|RawDatagramSocket|InternetAddress\.lookup',
    );
    final found = <String>{};
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (own.hasMatch(f.readAsStringSync())) found.add(f.path);
    }
    // The line gives its connection the client that road.dart made.
    expect(found, {'lib/core/road.dart', 'lib/core/line.dart'});
    expect(
      File('lib/core/line.dart').readAsStringSync(),
      contains('customClient: way'),
    );
    // What Android shows by itself is led there first, see [PageRoad].
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final s = f.readAsStringSync();
      if (RegExp(r'\b(BrowserPage|VideoPage)\((uri|link|$)').hasMatch(s)) {
        expect(s, contains('maySeeAddress('), reason: f.path);
      }
    }
  });

  // Built with tool/build-tor.sh mac. It does not go online here.
  const library =
      'build/tor/target/aarch64-apple-darwin/release/libnudge_tor.dylib';
  test('the real one starts and stops, and wants its password', () async {
    Tor.library = File(library).absolute.path;
    final folder = '${dir.path}/arti';
    Future<String> ask(int port, String head) async {
      final s = await Socket.connect('127.0.0.1', port);
      s.write(head);
      final answer = await utf8.decodeStream(s);
      s.destroy();
      return answer;
    }

    for (var i = 0; i < 2; i++) {
      final port = await Tor.start(folder, 'right');
      expect(port, greaterThan(0));
      expect(Tor.ready, inInclusiveRange(0, 100));
      final wrong = base64Encode(utf8.encode('a:wrong'));
      for (final head in [
        'CONNECT example.com:443 HTTP/1.1\r\n\r\n',
        'CONNECT example.com:443 HTTP/1.1\r\n'
            'Proxy-Authorization: Basic $wrong\r\n\r\n',
        'GET http://example.com/ HTTP/1.1\r\n\r\n',
      ]) {
        expect(await ask(port, head), startsWith('HTTP/1.1 407'));
      }
    }
    await Tor.stop(folder);
    expect(Tor.ready, -1);
    expect(Directory(folder).existsSync(), isFalse);
  }, skip: File(library).existsSync() ? false : 'needs tool/build-tor.sh mac');
}
