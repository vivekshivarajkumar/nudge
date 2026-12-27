import '../stickers/added.dart';
import '../core/alerts.dart';
import '../faces/face.dart';

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../emoji/emoji_view.dart';
import '../widgets/cute_icons.dart';
import '../widgets/nudge_orb.dart';

import '../core/models.dart';
import '../widgets/verified_tick.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../widgets/wordmark.dart';
import '../core/transport.dart';
import '../stickers/sticker_data.dart';
import '../stickers/sticker_view.dart';
import '../widgets/common.dart';
import 'add_friend.dart';
import 'chat_screen.dart';
import 'look_picker.dart';
import 'open_locks.dart';
import 'friend_page.dart';
import '../widgets/heart_reveal.dart' show heartPath;
import 'kylo_invite.dart';
import 'pattern_lock.dart';
import 'set_up.dart';

class ChatsScreen extends StatefulWidget {
  /// True while the card is lowered to show the app themes.
  final ValueNotifier<bool> dropped;
  const ChatsScreen({super.key, required this.dropped});
  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> {
  final _middle = GlobalKey(); // of the theme picker
  var _locking = false;

  void _tapMascot() {
    final store = StoreScope.read(context);
    if (store.hiddenOpen) {
      store.lock();
      return;
    }
    FocusScope.of(context).unfocus();
    widget.dropped.value = false;
    setState(() => _locking = !_locking);
  }

  void _options(Chat c) {
    final store = StoreScope.read(context);
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (sheet) {
        Widget item(
          Cute icon,
          String title,
          VoidCallback onTap, {
          String? note,
        }) => ListTile(
          leading: CuteIcon(icon, color: sheet.skin.ink),
          title: Text(title),
          subtitle: note == null ? null : Text(note),
          onTap: () {
            Navigator.pop(sheet);
            onTap();
          },
        );
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              item(
                Cute.pin,
                c.pinned ? 'Unpin' : 'Pin to top',
                () => store.togglePin(c),
              ),
              item(
                c.hidden ? Cute.unlock : Cute.lock,
                c.hidden ? 'Unhide chat' : 'Hide chat',
                () async {
                  // Without a pattern there is nothing to hide it behind.
                  if (!c.hidden && !store.hasPattern) {
                    if (!await askWho(context)) return;
                  }
                  store.setHidden(c, !c.hidden);
                },
                note: c.hidden
                    ? 'Show it in the normal list again'
                    : 'Tap the face beside Nudge to see it later',
              ),
              if (!c.isDemo)
                item(
                  Cute.close,
                  'Block',
                  () => askBlock(context, c),
                  note: 'They can no longer reach you',
                ),
              item(Cute.trash, 'Delete chat', () async {
                if (await confirm(
                  context,
                  'Delete chat with ${c.title}?',
                  c.request
                      ? 'Its messages cannot be recovered.'
                      : 'Its messages cannot be recovered. ${c.title} stays '
                            'your friend: find them under + at the top.',
                  'Delete',
                )) {
                  store.deleteChat(c);
                }
              }),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final skin = context.skin;
    final chats = store.visibleChats;
    return ValueListenableBuilder(
      valueListenable: widget.dropped,
      builder: (_, down, child) => LookPage(
        colors: skin.backdrop,
        look: store.look,
        open: down && !store.hiddenOpen,
        planet: !down && !_locking,
        from: _middle,
        plain: store.hiddenOpen,
        child: child!,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _tapHeader,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    8,
                    skin.isDusk ? 10 : 4,
                    14,
                    skin.isDusk ? 12 : 8,
                  ),
                  child: ValueListenableBuilder(
                    valueListenable: widget.dropped,
                    builder: (_, down, bar) => AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      child: down && !store.hiddenOpen
                          ? const NightSwitch()
                          : bar!,
                    ),
                    child: Row(
                      children: [
                        MascotButton(
                          open: _locking || store.hiddenOpen,
                          waiting: store.secretWaiting,
                          onTap: _tapMascot,
                        ),
                        Expanded(
                          child: Row(
                            children: [
                              const Flexible(child: Wordmark(width: 92)),
                              if (!store.hiddenOpen && !_locking)
                                const Icon(
                                  Icons.expand_more_rounded,
                                  size: 20,
                                  color: Colors.white,
                                  semanticLabel: 'App themes',
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        RoundButton.onColor(
                          Cute.add,
                          tooltip: 'Add a friend',
                          onPressed: () => showAddFriend(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ValueListenableBuilder(
                  valueListenable: widget.dropped,
                  builder: (_, dropped, _) => LayoutBuilder(
                    builder: (_, box) => Stack(
                      children: [
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 260),
                            child: _locking
                                ? PatternLock(
                                    onClose: () =>
                                        setState(() => _locking = false),
                                  )
                                : dropped && !store.hiddenOpen
                                ? SizedBox(
                                    height: _lookHeight(box.maxHeight),
                                    child: LookPicker(middle: _middle),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ),
                        AnimatedPositioned(
                          // Behind the fade the card is already up.
                          duration: Duration(
                            milliseconds: store.hiddenOpen ? 0 : 460,
                          ),
                          curve: Curves.easeInOutCubicEmphasized,
                          top: _locking
                              ? PatternLock.height(store)
                              : dropped && !store.hiddenOpen
                              ? _lookHeight(box.maxHeight)
                              : 0,
                          left: dropped && !_locking ? 14 : 0,
                          right: dropped && !_locking ? 14 : 0,
                          height: box.maxHeight,
                          child: _card(store, skin, chats, dropped || _locking),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Tall, so the page itself shows what a theme looks like.
  static double _lookHeight(double room) => max(190, room * .54);

  /// Anywhere on the header but its buttons: show or put away the themes.
  void _tapHeader() {
    if (_locking) return _raise();
    if (StoreScope.read(context).hiddenOpen) return;
    widget.dropped.value = !widget.dropped.value;
  }

  void _raise() {
    widget.dropped.value = false;
    setState(() => _locking = false);
  }

  /// The white card with the chats. Pull it down, or tap Chats below, to
  /// lower it and pick an app theme.
  Widget _card(
    Store store,
    Skin skin,
    List<Chat> chats,
    bool dropped,
  ) => Material(
    color: skin.page,
    borderRadius: Brand.sheetCorners,
    clipBehavior: Clip.antiAlias,
    child: GestureDetector(
      onTap: dropped ? _raise : null,
      onVerticalDragEnd: !dropped
          ? null
          : (d) {
              if ((d.primaryVelocity ?? 0) < 0) _raise();
            },
      child: AbsorbPointer(
        absorbing: dropped,
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) {
            if (n.dragDetails != null &&
                n.metrics.pixels < -70 &&
                !store.hiddenOpen) {
              widget.dropped.value = true;
            }
            return false;
          },
          child: CustomPaint(
            painter: store.hiddenOpen
                ? OpenLocksPainter(Color.lerp(skin.page, skin.muted, .2)!)
                : null,
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              slivers: [
                if (store.hiddenOpen)
                  SliverToBoxAdapter(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: TextButton.icon(
                          onPressed: store.lock,
                          style: TextButton.styleFrom(
                            foregroundColor: skin.ink,
                            backgroundColor: skin.card,
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                          ),
                          icon: CuteIcon(
                            Cute.unlock,
                            size: 22,
                            color: skin.accent,
                          ),
                          label: const Text('Lock now'),
                        ),
                      ),
                    ),
                  ),
                if (chats.isEmpty && !store.hiddenOpen)
                  const SliverToBoxAdapter(child: SetUpCard()),
                if (chats.isEmpty)
                  SliverFillRemaining(hasScrollBody: false, child: _Empty())
                else ...[
                  const SliverToBoxAdapter(child: SizedBox(height: 8)),
                  SliverList.separated(
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      indent: 84,
                      endIndent: 16,
                      color: skin.ink.withValues(alpha: .07),
                    ),
                    itemCount: chats.length,
                    itemBuilder: (_, i) => _ChatRow(
                      chats[i],
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => ChatScreen(chats[i])),
                      ),
                      onLongPress: () => _options(chats[i]),
                    ),
                  ),
                  if (!store.hiddenOpen) ...const [
                    SliverToBoxAdapter(child: SetUpCard()),
                    SliverToBoxAdapter(child: _InviteRow()),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// The last row of the list, lined up with the chats above it.
class _InviteRow extends StatelessWidget {
  const _InviteRow();

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return InkWell(
      onTap: () => showAddFriend(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 27,
              backgroundColor: skin.accent.withValues(alpha: .09),
              child: Icon(
                Icons.person_add_alt_1_rounded,
                color: skin.accent,
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                'Invite your people',
                style: skin.rowTitle.copyWith(color: skin.accent),
              ),
            ),
            Builder(
              builder: (button) => IconButton(
                tooltip: 'Share my invite link',
                onPressed: () => shareInvite(button),
                style: IconButton.styleFrom(
                  fixedSize: const Size.square(44),
                  backgroundColor: skin.card,
                ),
                icon: CuteIcon(Cute.share, size: 22, color: skin.accent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The logo to everyone else, the door to hidden chats for you.
class MascotButton extends StatefulWidget {
  final bool open;

  /// Shakes with heart eyes and changing colors, again and again, until the
  /// hidden news is read.
  final bool waiting;
  final VoidCallback onTap;
  const MascotButton({
    super.key,
    required this.open,
    required this.waiting,
    required this.onTap,
  });
  @override
  State<MascotButton> createState() => _MascotButtonState();
}

class _MascotButtonState extends State<MascotButton>
    with TickerProviderStateMixin {
  late final _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );
  static const _colors = [
    Orb.rose,
    Orb.sunset,
    Orb.mint,
    Orb.blue,
    Orb.ember,
    Orb.aqua,
  ];
  Timer? _again;

  void _watch() {
    if (!widget.waiting) {
      _again?.cancel();
      _again = null;
      _shake.value = 0;
    } else if (_again == null) {
      void go() {
        if (!mounted || MediaQuery.disableAnimationsOf(context)) return;
        if (!_c.isAnimating) _shake.forward(from: 0);
      }

      _again = Timer.periodic(const Duration(milliseconds: 3800), (_) => go());
      WidgetsBinding.instance.addPostFrameCallback((_) => go());
    }
  }

  @override
  void didUpdateWidget(MascotButton old) {
    super.didUpdateWidget(old);
    _watch();
  }

  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1150),
  );
  late final ValueNotifier<int> _rings = StoreScope.read(context).bellRings;

  void _beat() => _c.forward(from: 0);

  @override
  void initState() {
    super.initState();
    _rings.addListener(_beat);
    _watch();
  }

  @override
  void dispose() {
    _rings.removeListener(_beat);
    _again?.cancel();
    _shake.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: Brand.name,
    padding: const EdgeInsets.all(5),
    onPressed: widget.onTap,
    icon: TweenAnimationBuilder(
      tween: Tween(end: widget.open ? 1.0 : 0.0),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOut,
      builder: (_, open, _) => AnimatedBuilder(
        animation: Listenable.merge([_c, _shake]),
        builder: (_, _) {
          final t = _c.value, fade = 1 - t;
          final s = _shake.value;
          // Three bursts, each one a quick left and right that dies down.
          final burst = s * 3 % 1;
          final calm = 1 - burst;
          final shake = sin(burst * pi * 8) * calm;
          final color = widget.waiting
              ? _colors[(s * 2 * _colors.length).floor() % _colors.length]
              : Orb.aqua;
          return CustomPaint(
            foregroundPainter: _c.isAnimating
                ? _FlyingDots(t)
                : _shake.isAnimating
                ? _FlyingDots(s, hearts: true)
                : null,
            child: Transform.translate(
              offset: Offset(3.5 * shake, 0),
              child: Transform.rotate(
                angle: sin(t * pi * 8) * .2 * fade + .3 * shake,
                child: Transform.scale(
                  // Two beats, the first one stronger.
                  scale:
                      1 +
                      .38 * sin(t * pi * 2).abs() * fade +
                      .16 * sin(burst * pi),
                  child: NudgeOrb(
                    size: 40,
                    orb: color,
                    mood: widget.waiting
                        ? OrbMood.love
                        : t > 0 && t < .8
                        ? OrbMood.happy
                        : OrbMood.calm,
                    blink: open,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

/// Small dots that float off the logo when somebody writes, or hearts.
class _FlyingDots extends CustomPainter {
  final double t;
  final bool hearts;
  _FlyingDots(this.t, {this.hearts = false});

  @override
  void paint(Canvas canvas, Size size) {
    final from = size.center(Offset.zero);
    for (final (i, (dx, dy)) in const [
      (-20.0, -34.0),
      (6.0, -44.0),
      (30.0, -30.0),
      (38.0, -4.0),
    ].indexed) {
      final k = Curves.easeOutCubic.transform(
        ((t - i * .07) / .72).clamp(0.0, 1.0),
      );
      if (k == 0 || k == 1) continue;
      final at = from + Offset(dx, dy) * (.45 + .75 * k);
      final paint = Paint()
        ..color = (hearts ? const Color(0xFFFF7FAF) : Colors.white).withValues(
          alpha: 1 - k * k,
        );
      hearts
          ? canvas.drawPath(heartPath(at, 6), paint)
          : canvas.drawCircle(at, 4 - 1.5 * k, paint);
    }
  }

  @override
  bool shouldRepaint(_FlyingDots old) => old.t != t;
}

class _ChatRow extends StatelessWidget {
  final Chat chat;
  final VoidCallback onTap, onLongPress;
  const _ChatRow(this.chat, {required this.onTap, required this.onLongPress});

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final m = chat.last;
    final unread = chat.unread > 0;
    final you = m != null && m.mine ? 'You: ' : '';
    final typing = StoreScope.of(context).isTyping(chat);
    final text = switch (m?.kind) {
      _ when typing => 'typing…',
      null => switch (chat.lastAt) {
        null => 'Say hi with a sticker',
        final at =>
          '${chat.lastMine! ? 'You texted last' : '${chat.title} texted you last'}'
              ' · ${agoText(at, DateTime.now())}',
      },
      MsgKind.text => '$you${m!.body}',
      MsgKind.sticker => '$you${stickerById(m!.body).caption}',
      MsgKind.words => '$you${wordsOf(m!.body)?.$2 ?? ''}',
      MsgKind.hello =>
        m!.mine
            ? 'You added ${chat.name}'
            : chat.request
            ? 'Wants to chat'
            : 'Opened your invite',
      MsgKind.nudge => '${m!.mine ? 'You nudged' : 'Nudged you'} 💗',
      MsgKind.nick => nickLine(m!, chat),
      MsgKind.theme => themeLine(m!, chat),
      MsgKind.named => '$you${namedOf(m!.body)?.$2 ?? ''}',
      MsgKind.voice || MsgKind.added => '$you${Alerts.describe(m!)}',
    };
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: [
            chat.hidden
                ? _HiddenPicture(chat)
                : ProfilePicture(chat.face, chat.title, size: 54),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FriendName(chat, style: skin.rowTitle),
                  const SizedBox(height: 4),
                  Text.rich(
                    TextSpan(children: emojiSpans(text, 20)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: typing
                        ? skin.rowNote.copyWith(color: skin.accent)
                        : skin.rowNote,
                  ),
                ],
              ),
            ),
            // Sticker first: the sticker itself is the preview.
            if (m?.kind == MsgKind.added) ...[
              const SizedBox(width: 8),
              AddedSticker(m!.body, size: 40),
            ],
            if (m?.kind == MsgKind.named) ...[
              const SizedBox(width: 8),
              StickerView(m!.body.split('|').first, size: 40, caption: false),
            ],
            if (m?.kind == MsgKind.sticker) ...[
              const SizedBox(width: 8),
              StickerView(m!.body, size: 40, caption: false),
            ],
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  m == null ? '' : when(m.at),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: unread ? skin.accent : skin.muted,
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 22,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (chat.pinned)
                        CuteIcon(Cute.pin, size: 16, color: skin.muted),
                      if (unread) ...[
                        const SizedBox(width: 6),
                        Badge.count(
                          count: chat.unread,
                          largeSize: 20,
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                          textStyle: Theme.of(context).textTheme.labelMedium!
                              .copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                          textColor: Colors.white,
                          backgroundColor: skin.strong,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Only seen while hidden mode is open: says at a glance which chats are gone
/// again once it is locked.
class _HiddenPicture extends StatelessWidget {
  final Chat chat;
  const _HiddenPicture(this.chat);

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ProfilePicture(chat.face, chat.title, size: 54),
        // Around the picture, so it stays as big as the others.
        Positioned.fill(
          left: -5,
          top: -5,
          right: -5,
          bottom: -5,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: skin.accent, width: 2.5),
              ),
            ),
          ),
        ),
        Positioned(
          right: -7,
          bottom: -6,
          child: IgnorePointer(
            child: Semantics(
              label: 'Hidden chat',
              child: Container(
                width: 25,
                height: 25,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: skin.accent,
                  shape: BoxShape.circle,
                  border: Border.all(color: skin.page, width: 2),
                ),
                child: CuteIcon(Cute.lock, size: 16, color: skin.page),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 10, 32, 16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const KyloInvite(),
          const SizedBox(height: 12),
          Text(
            'Invite your people',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: skin.ink,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 6),
          Text(
            'Send your link. They open it, you chat.',
            textAlign: TextAlign.center,
            style: TextStyle(color: skin.muted, fontSize: 16),
          ),
          const SizedBox(height: 14),
          Builder(
            builder: (button) => FilledButton.icon(
              onPressed: () => shareInvite(button),
              style: FilledButton.styleFrom(
                minimumSize: const Size(220, 54),
                textStyle: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              icon: const CuteIcon(Cute.share, size: 22, color: Colors.white),
              label: const Text('Share my link'),
            ),
          ),
        ],
      ),
    );
  }
}
