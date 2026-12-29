import 'dart:async';
import 'dart:io';

import 'core/phone.dart';
import 'core/files.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/alerts.dart';
import 'core/battery.dart';
import 'core/chat_log.dart';
import 'core/crypto.dart';
import 'core/road.dart';
import 'core/store.dart';
import 'core/theme.dart';
import 'core/updates.dart';
import 'core/xmpp.dart';
import 'splash/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Road.lay();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await _begin();
}

Future<void> _begin() async {
  final prefs = await SharedPreferences.getInstance();
  final account = await Account.load();
  final folder = await Phone.filesDir;
  final log = await ChatLog.open(Directory('$folder/chats'), account);
  final store = Store(prefs, account, log: log)
    ..dial = ((server) => XmppTransport.to(server, account, prefs))
    ..restart = _begin;
  await store.moveToLog();
  store.files = Files(Directory(folder), account);
  store.tidyFiles();
  store.updates = Updates.fromBuild(account);
  store.alerts = Alerts()..start();
  store.battery = BatteryLog(File('$folder/power/log'), account);
  await store.startAgeing();
  store.torFolder = '$folder/tor';
  // Nobody is contacted before you have chosen a server. With Tor it takes a
  // moment, and the app does not wait for it.
  if (store.profile.hideAddress || Road.hidden) {
    unawaited(store.takeRoad());
  } else {
    store.goOnline();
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

class ChatApp extends StatefulWidget {
  final Store store;
  const ChatApp(this.store, {super.key});

  @override
  State<ChatApp> createState() => _ChatAppState();
}

class _ChatAppState extends State<ChatApp> with WidgetsBindingObserver {
  Store get store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The phone went dark or light, which Profile may follow.
  @override
  void didChangePlatformBrightness() => store.phoneShadeChanged();

  @override
  Widget build(BuildContext context) => StoreScope(
    store: store,
    child: Builder(
      builder: (context) => MaterialApp(
        title: Brand.name,
        debugShowCheckedModeBanner: false,
        themeAnimationDuration: Duration.zero,
        theme: buildTheme(StoreScope.of(context).skin),
        builder: (_, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.dark.clear,
          child: child!,
        ),
        home: const SplashScreen(),
      ),
    ),
  );
}
