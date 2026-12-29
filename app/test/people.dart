// Two or more phones on a real server, each with a wire that sees what the
// server sees.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/chat_server.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/mailbox.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/xmpp.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:sodium/sodium_sumo.dart';

import 'store_kit.dart';

final na = SodiumSumoInit.init() as SodiumSumo;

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

  /// Everything a phone says on each connection that signed in, by the ID it
  /// signed in as, and what came without one.
  final signed = <(String, String)>[], unsigned = <HttpHeaders>[];
  int? answer;

  /// How long everything was that any phone handed in.
  static final sizes = <int>[];

  /// Every byte phones gave to the server, with addresses and headers.
  static final all = <List<int>>[];

  /// Another public key than the one that waits there.
  List<int>? swap;

  /// Mail the phone was given, by the mailbox it was for.
  final got = <(String, String)>[];
  final _lines = <String, WebSocket>{};

  /// A hostile server hands over old mail again. False when the phone no
  /// longer listens for that mailbox.
  bool again((String, String) mail) {
    final phone = _lines[mail.$1];
    if (phone == null || phone.readyState != WebSocket.open) return false;
    phone.add(mail.$2);
    return true;
  }

  /// A hostile server says it has these, and throws them away.
  bool Function(int size)? swallow;
  Duration? delay;

  /// So many answers get lost, though the server has the mail.
  var lose = 0;

  /// Whose mail does not get through.
  bool Function(String to)? stuck;
  var down = false;

  Future<void> start() async {
    _http = await HttpServer.bind('127.0.0.1', 0);
    _http.listen((r) async {
      if (down) {
        r.response.statusCode = 503;
        return r.response.close();
      }
      if (!WebSocketTransformer.isUpgradeRequest(r)) return _pass(r);
      final id = r.headers.value('x-nudge-id')!;
      final up = await WebSocket.connect(
        'ws://127.0.0.1:${Person.port}/ws',
        protocols: ['xmpp'],
        headers: {'x-nudge-id': id},
      );
      final WebSocket phone;
      try {
        phone = await WebSocketTransformer.upgrade(
          r,
          protocolSelector: (_) => 'xmpp',
        );
      } catch (_) {
        return up.close(); // the phone hung up meanwhile
      }
      _open.add(phone);
      _lines[id] = phone;
      phone.listen((d) {
        signed.add((id, '$d'));
        all.add(utf8.encode('$d'));
        pass(up, d);
      }, onDone: up.close);
      up.listen((d) {
        if ('$d'.contains(' seq=')) got.add((id, '$d'));
        pass(phone, d);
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

  Future<void> _pass(HttpRequest r) async {
    try {
      await _forward(r);
    } on IOException {
      // The server or the phone is gone, as at the end of a test.
      try {
        r.response.statusCode = 503;
        await r.response.close();
      } catch (_) {}
    }
  }

  Future<void> _forward(HttpRequest r) async {
    unsigned.add(r.headers);
    final body = [for (final part in await r.toList()) ...part];
    if (r.method == 'POST') sizes.add(body.length);
    all.add([...utf8.encode('${r.method} ${r.uri}\n${r.headers}\n'), ...body]);
    if (delay case final d?) await Future.delayed(d);
    var back = const <int>[];
    var status = swallow?.call(body.length) == true ? 204 : answer;
    if (r.method == 'POST' &&
        stuck?.call(r.headers.value('x-nudge-to')!) == true) {
      status = 503;
    }
    if (status == null) {
      final http = HttpClient();
      final on = await http.openUrl(
        r.method,
        Uri.parse('http://127.0.0.1:${Person.port}${r.uri.path}'),
      );
      for (final name in ['version', 'to', 'door', 'mid', 'live']) {
        final v = r.headers.value('x-nudge-$name');
        if (v != null) on.headers.set('x-nudge-$name', v);
      }
      if (body.isNotEmpty) {
        on
          ..contentLength = body.length
          ..add(body);
      }
      final answer = await on.close();
      status = answer.statusCode;
      back = [for (final part in await answer.toList()) ...part];
      if (r.method == 'GET' && status == 200) back = swap ?? back;
      http.close();
      if (r.method == 'POST' && lose > 0) {
        lose--;
        status = 502;
      }
    }
    r.response
      ..statusCode = status
      ..headers.date =
          DateTime.now() // as every server says
      ..add(back);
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

/// Saving takes a moment, as on a real phone. What was sent before it was
/// saved who somebody is went out under the wrong ID once.
class SlowSaving extends InMemorySharedPreferencesStore {
  SlowSaving(super.data) : super.withData();
  static const _moment = Duration(milliseconds: 12);
  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    await Future.delayed(_moment);
    return super.setValue(valueType, key, value);
  }

  @override
  Future<bool> remove(String key) async {
    await Future.delayed(_moment);
    return super.remove(key);
  }
}

class Person {
  final Account account;
  final wire = Wire();

  /// Another address in front of [wire], which is on the port it is given.
  Future<Uri> Function(int port)? front;
  late final Store store;
  static var port = 0;

  Person() : account = Account.fromSeed(na, na.randombytes.buf(32));
  XmppTransport get line => store.transport as XmppTransport;
  Chat? chat(Person other) =>
      store.visibleChats.where((c) => other.line.isMine(c.id)).firstOrNull;

  Future<void> start(String name) async {
    await wire.start();
    final port = wire._http.port;
    final to = await front?.call(port) ?? Uri.parse('ws://127.0.0.1:$port/ws');
    store = await startStore(
      account,
      line: (prefs) => XmppTransport(account, to, 'localhost', prefs),
    );
    final fast = SharedPreferencesStorePlatform.instance;
    SharedPreferencesStorePlatform.instance = SlowSaving(await fast.getAll());
    store.saveProfile(
      (p) => p
        ..name = name
        ..activity.addAll(Activity.values)
        ..sounds = false,
    );
    await until(() => store.online, '$name online');
  }

  /// A new transport remembers only what was saved.
  Future<void> restart() async {
    store.connect(ChatServer.main!);
    await until(() => store.online, 'online again');
  }

  Iterable<Mailbox> get boxes => line.boxes.all;

  /// A new link, as it really travels.
  Future<Invite> link() async {
    final made = (await store.newInvite())!;
    return Invite.parse(made.on('chat.example.com').link)!;
  }
}
