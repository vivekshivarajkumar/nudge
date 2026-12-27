import 'dart:io';

import 'package:flutter_vodozemac/flutter_vodozemac.dart' as olm;

import 'core/phone.dart';
import 'core/files.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/alerts.dart';
import 'core/chat_log.dart';
import 'core/chat_server.dart';
import 'core/crypto.dart';
import 'core/store.dart';
import 'core/theme.dart';
import 'core/updates.dart';
import 'core/xmpp.dart';
import 'splash/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await olm.init();
  await _begin();
}

Future<void> _begin() async {
  final prefs = await SharedPreferences.getInstance();
  final account = await Account.load();
  final folder = await Phone.filesDir;
  final log = folder == null
      ? null
      : await ChatLog.open(Directory('$folder/chats'), account);
  final store = Store(prefs, account, log: log)
    ..dial = ((server) => XmppTransport.to(server, account, prefs))
    ..restart = _begin;
  await store.moveToLog();
  if (folder != null) {
    store.files = Files(Directory(folder), account);
    store.tidyFiles();
  }
  store.updates = Updates.fromBuild(account);
  store.alerts = Alerts()..start();
  // Nobody is contacted before you have chosen a server.
  final saved = prefs.getString('server');
  final server = saved == null ? ChatServer.main : ChatServer.parse(saved);
  if (store.onboarded && server != null) {
    store.connect(server);
    store.syncPacks();
  }
  runApp(ChatApp(store, key: UniqueKey()));
}

extension ClearBars on SystemUiOverlayStyle {
  /// Lets the page show through Android's status and navigation bars.
  SystemUiOverlayStyle get clear => copyWith(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false,
  );
}

class ChatApp extends StatelessWidget {
  final Store store;
  const ChatApp(this.store, {super.key});

  @override
  Widget build(BuildContext context) => StoreScope(
    store: store,
    child: Builder(
      builder: (context) {
        final dark = StoreScope.of(context).isNight(DateTime.now());
        return MaterialApp(
          title: Brand.name,
          debugShowCheckedModeBanner: false,
          themeAnimationDuration: Duration.zero,
          theme: buildTheme(StoreScope.of(context).skin),
          builder: (_, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value:
                (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
                    .clear,
            child: child!,
          ),
          home: const SplashScreen(),
        );
      },
    ),
  );
}
