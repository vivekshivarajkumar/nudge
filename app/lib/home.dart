import 'stickers/added.dart';
import 'stickers/packs_screen.dart';

import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'main.dart';

import 'chats/add_friend.dart';
import 'chats/chat_screen.dart';
import 'chats/chats_screen.dart';
import 'core/store.dart';
import 'core/theme.dart';
import 'links/receive_share.dart';
import 'looks/bubble/bubble.dart';
import 'looks/colours.dart';
import 'looks/look_chooser.dart';
import 'looks/look_kit.dart';
import 'core/alerts.dart';
import 'core/phone.dart';
import 'profile/profile_screen.dart';
import 'widgets/cute_icons.dart';
import 'widgets/heart_reveal.dart';
import 'widgets/update_bar.dart';

/// Chats, sticker packs and Profile. Also catches invites and shares.
class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  var _tab = 0;
  StreamSubscription? _links;
  Alerts? _alerts;

  /// True while the looks are shown.
  final _dropped = ValueNotifier(false);
  final _locking = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _dropped.addListener(_showLooks);
    WidgetsBinding.instance.addPostFrameCallback((_) => _setUpAlerts());
    // Includes the link that launched the app, even if it arrived at sign-up.
    _links = AppLinks().uriLinkStream.listen((uri) {
      if (!mounted) return;
      if (uri.host == 'stickers') {
        addStickers(context, Phone.takeStickers);
        return;
      }
      Navigator.of(context).popUntil((r) => r.isFirst);
      if (uri.host == 'share') {
        receiveShare(context, uri.queryParameters['u'] ?? '');
      } else {
        openInvite(context, uri.toString());
      }
    }, onError: (_) {});
  }

  /// Asks for what nudges need, then stays connected behind the closed app.
  Future<void> _setUpAlerts() async {
    if (!mounted) return;
    final store = StoreScope.read(context), alerts = store.alerts;
    // Update checks must not wait for Android notification permissions.
    unawaited(store.updates?.lookSometimes());
    if (store.classics == null) store.syncPacks();
    if (alerts == null) return;
    _alerts = alerts..tapped.addListener(_openTapped);
    _openTapped();
    await alerts.askPermission();
    await Phone.stayConnected(true);
  }

  void _openTapped() {
    final id = _alerts?.tapped.value;
    if (id == null || !mounted) return;
    _alerts!.tapped.value = null;
    Navigator.of(context).popUntil((r) => r.isFirst);
    final chat = StoreScope.read(context).chatById(id);
    if (chat == null) return;
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => ChatScreen(chat)));
  }

  @override
  void dispose() {
    _links?.cancel();
    _alerts?.tapped.removeListener(_openTapped);
    WidgetsBinding.instance.removeObserver(this);
    _dropped.dispose();
    _locking.dispose();
    super.dispose();
  }

  String? _pickerTrip;

  /// A screenshot toolbar can take focus while the chat is still visible.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final store = StoreScope.read(context);
    if (state == AppLifecycleState.resumed) {
      _pickerTrip = null;
      store.consumeStickerPicker();
      store.cameBack();
      if (store.classics?.failed == true) store.syncPacks();
      store.updates?.cameBack();
    }
    if (state == AppLifecycleState.paused) store.wentAway();
    if (store.packsOpen &&
        !store.hiddenOpen &&
        (state == AppLifecycleState.hidden ||
            state == AppLifecycleState.paused)) {
      Navigator.of(context).popUntil((r) => r.isFirst);
      store.openPacks(false);
    }
    if (!store.hiddenOpen ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.resumed) {
      return;
    }
    // Android may deliver the result before or after paused → hidden →
    // inactive → resumed. Only exempt the picker round trip, never detach.
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      if (store.consumeStickerPicker()) _pickerTrip = store.openChatId;
      if (_pickerTrip != null && _pickerTrip == store.openChatId) return;
    }
    _pickerTrip = null;
    Navigator.of(context).popUntil((r) => r.isFirst);
    store.lock();
  }

  Future<void> _showLooks() async {
    if (!_dropped.value) return;
    if (!StoreScope.read(context).hiddenOpen) {
      FocusScope.of(context).unfocus();
      await showLooks(context);
    }
    if (mounted) _dropped.value = false;
  }

  void _go(int tab) {
    FocusScope.of(context).unfocus();
    final store = StoreScope.read(context);
    store.openPacks(false);
    // Re-selecting Chats opens themes, without intercepting chat row taps.
    if (tab == 0 && _tab == 0 && !_locking.value && !store.hiddenOpen) {
      _dropped.value = true;
    } else if (tab != _tab) {
      setState(() => _tab = tab);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final unread = store.visibleChats.where((c) => c.unread > 0).length;
    // Hidden mode keeps your look. Bubble turns dark, the others show it by
    // "Lock now" and by their mark.
    final skin = store.hiddenOpen && store.kit.id == 'bubble'
        ? Skin.hidden
        : store.skin;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: skin.bars.clear,
      child: HeartReveal(
        child: ColourSpread(
          child: Theme(
            data: buildTheme(skin),
            child: ValueListenableBuilder(
              valueListenable: _locking,
              builder: (_, busy, child) => HomeFrame(
                on: _tab,
                busy: busy,
                unread: unread,
                onTab: _go,
                above: store.updates == null || _tab != 0
                    ? null
                    : UpdateBar(store.updates!),
                body: child!,
              ),
              child: IndexedStack(
                index: _tab,
                children: [
                  ChatsScreen(dropped: _dropped, locking: _locking),
                  const PacksScreen(),
                  ProfileScreen(
                    onUpdateAvailable: () {
                      if (_tab == 2) _go(0);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The page and the tabs around a screen, drawn by the look in use. The looks
/// chooser shows the same thing, small.
class HomeFrame extends StatelessWidget {
  final int on, unread;
  final bool busy;
  final ValueChanged<int> onTab;

  /// The update notice, over the tabs.
  final Widget? above;
  final Widget body;
  const HomeFrame({
    super.key,
    required this.on,
    this.unread = 0,
    this.busy = false,
    required this.onTab,
    this.above,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    final kit = context.skin.kit;
    return kit.page(
      context,
      place: LookPlace.values[on],
      busy: busy,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: body,
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (above case final above?)
              Material(
                color: kit is BubbleKit
                    ? context.skin.page
                    : Colors.transparent,
                child: above,
              ),
            kit.tabBar(
              context,
              on: on,
              onTap: onTab,
              tabs: [
                HomeTab(Cute.chats, 'Chats', badge: unread),
                const HomeTab(Cute.sticker, 'Stickers'),
                const HomeTab(Cute.profile, 'Profile'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
