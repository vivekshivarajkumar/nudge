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

  /// Whether the chat card has dropped to show the app themes.
  final _dropped = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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

  void _go(int tab) {
    FocusScope.of(context).unfocus();
    StoreScope.read(context).openPacks(false);
    // Tapping Chats while on Chats drops the card.
    if (tab == 0 && _tab == 0) {
      _dropped.value = !_dropped.value;
    } else {
      _dropped.value = false;
      setState(() => _tab = tab);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final unread = store.visibleChats.where((c) => c.unread > 0).length;
    final skin = store.hiddenOpen ? Skin.hidden : store.skin;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.clear,
      child: HeartReveal(
        child: Theme(
          data: buildTheme(skin),
          child: Scaffold(
            body: IndexedStack(
              index: _tab,
              children: [
                ChatsScreen(dropped: _dropped),
                const PacksScreen(),
                ProfileScreen(
                  onUpdateAvailable: () {
                    if (_tab == 2) _go(0);
                  },
                ),
              ],
            ),
            bottomNavigationBar: Material(
              color: skin.page,
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.only(bottom: 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (store.updates case final updates? when _tab == 0)
                      UpdateBar(updates),
                    Container(
                      height: 64,
                      decoration: BoxDecoration(
                        color: skin.page,
                        border: Border(
                          top: BorderSide(
                            color: skin.ink.withValues(alpha: .08),
                          ),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _Tab(
                            Cute.chats,
                            'Chats',
                            on: _tab == 0,
                            badge: unread,
                            onTap: () => _go(0),
                          ),
                          _Tab(
                            Cute.sticker,
                            'Stickers',
                            on: _tab == 1,
                            onTap: () => _go(1),
                          ),
                          _Tab(
                            Cute.profile,
                            'Profile',
                            on: _tab == 2,
                            onTap: () => _go(2),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  final Cute icon;
  final String label;
  final bool on;
  final int badge;
  final VoidCallback onTap;
  const _Tab(
    this.icon,
    this.label, {
    required this.on,
    this.badge = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Badge.count(
                count: badge,
                isLabelVisible: badge > 0,
                backgroundColor: skin.strong,
                textColor: Colors.white,
                child: CuteIcon(
                  icon,
                  size: 25,
                  filled: on,
                  color: on ? skin.accent : skin.muted,
                  accent: on ? skin.accent : null,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  color: on ? skin.accent : skin.muted,
                  fontSize: 13,
                  fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
