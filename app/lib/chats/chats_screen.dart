import '../stickers/added.dart';
import '../core/alerts.dart';

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoSliverRefreshControl;

import '../emoji/emoji_view.dart';
import '../widgets/cute_icons.dart';

import '../core/models.dart';
import '../core/identity.dart' show SeenAs;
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
import 'chat_themes.dart';
import 'group_page.dart';
import '../looks/bubble/bubble.dart';
import '../looks/colours.dart';
import '../looks/look_kit.dart';
import 'open_locks.dart';
import 'friend_page.dart';
import 'pattern_lock.dart';
import 'set_up.dart';

class ChatsScreen extends StatefulWidget {
  /// Set to true to show the looks. Home opens the chooser then.
  final ValueNotifier<bool> dropped;

  /// True while a drawer is open above the chats.
  final ValueNotifier<bool>? locking;
  const ChatsScreen({super.key, required this.dropped, this.locking});
  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

enum _Panel { lock, colours, identities }

class _ChatsScreenState extends State<ChatsScreen> {
  _Panel? _panel;
  bool get _locking => _panel == _Panel.lock;
  double _drag = 0;
  final _scroll = ScrollController();
  String? _filter;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _show(_Panel? panel) {
    setState(() => _panel = panel);
    widget.locking?.value = panel != null;
  }

  void _toggle(_Panel panel) {
    FocusScope.of(context).unfocus();
    _show(_panel == panel ? null : panel);
  }

  void _select(String? id) {
    _filter = id;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _show(null);
  }

  void _finishDrag(DragEndDetails details) {
    if (_drag <= -56 || (details.primaryVelocity ?? 0) < -550) _show(null);
  }

  void _tapMascot() {
    final store = StoreScope.read(context);
    if (store.hiddenOpen) {
      store.lock();
      return;
    }
    _toggle(_Panel.lock);
  }

  void _options(Chat c) {
    final store = StoreScope.read(context);
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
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
          child: ListView(
            shrinkWrap: true,
            children: [
              item(
                Cute.pin,
                c.pinned ? 'Unpin' : 'Pin to top',
                () => store.togglePin(c),
              ),
              if (c.group == null)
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
                      : 'Tap the logo beside Nudge to see it later',
                ),
              if (c.direct)
                item(
                  Cute.close,
                  'Block',
                  () => askBlock(context, c),
                  note: 'They can no longer reach you',
                ),
              item(Cute.trash, 'Delete chat', () async {
                if (await confirm(
                  context,
                  c.group != null
                      ? 'Delete ${c.title}?'
                      : 'Delete chat with ${c.title}?',
                  c.group != null
                      ? c.group!.isIn
                            ? 'Its messages cannot be recovered. You stay in '
                                  'the group until you leave it.'
                            : 'Its messages cannot be recovered.'
                      : c.request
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
    final visible = store.visibleChats;
    final identities = <String, (SeenAs, List<Chat>)>{};
    if (!store.hiddenOpen) {
      for (final c in visible) {
        final me = store.displayedIdentity(c)?.person;
        if (me == null) continue;
        (identities[me.localId] ??= (me, <Chat>[])).$2.add(c);
      }
    }
    final multiple = identities.length > 1;
    if (!multiple || !identities.containsKey(_filter)) _filter = null;
    final ordered = multiple
        ? store.orderedIdentities(identities.values.map((e) => e.$1))
        : const <SeenAs>[];
    final selected = identities[_filter];
    final chats = selected?.$2 ?? visible;
    final colours =
        skin.kit.colours.isNotEmpty && !store.hiddenOpen && !_locking;
    final canFilter = multiple && !_locking;
    if ((_panel == _Panel.colours && !colours) ||
        (_panel == _Panel.identities && !canFilter)) {
      _panel = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.locking?.value = _panel != null;
      });
    }
    final choosing = _panel == _Panel.identities;
    final colouring = _panel == _Panel.colours;
    final open = choosing || colouring;
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _locking ? _raise : null,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  8,
                  skin.isDusk ? 10 : 4,
                  14,
                  skin.isDusk ? 12 : 8,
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
                          if (!store.hiddenOpen && _panel == null)
                            IconButton(
                              tooltip: 'Choose theme',
                              onPressed: () => widget.dropped.value = true,
                              icon: Icon(
                                Icons.expand_more_rounded,
                                size: 20,
                                color: skin.onBackdrop,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (colours) ...[
                      ColourButton(
                        skin.kit.colours,
                        open: colouring,
                        onTap: () => _toggle(_Panel.colours),
                      ),
                    ],
                    if (canFilter)
                      IconButton(
                        tooltip: choosing
                            ? 'Close identities'
                            : 'Filter by identity',
                        style: skin.kit.headerButton(skin),
                        padding: EdgeInsets.zero,
                        onPressed: () => _toggle(_Panel.identities),
                        icon: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 210),
                          child: Container(
                            key: ValueKey(_filter),
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                width: 1.5,
                                color: selected == null
                                    ? Colors.transparent
                                    : skin.kit.headerInk(skin),
                              ),
                            ),
                            child: selected == null
                                ? _IdentityStack(ordered, size: 30)
                                : ChatIdentityPicture(
                                    selected.$1,
                                    group: false,
                                    size: 30,
                                  ),
                          ),
                        ),
                      ),
                    const SizedBox(width: 4),
                    RoundButton.onColor(
                      Cute.group,
                      tooltip: 'New group',
                      onPressed: () {
                        if (open) _show(null);
                        newGroupSheet(context, identity: selected?.$1);
                      },
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              // Swipe up over the drawer or the lowered chats.
              // Horizontal drags stay with the swatches or avatars.
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onVerticalDragStart: open ? (_) => _drag = 0 : null,
                onVerticalDragUpdate: open ? (d) => _drag += d.delta.dy : null,
                onVerticalDragEnd: open ? _finishDrag : null,
                child: Stack(
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: AnimatedSwitcher(
                        key: ValueKey(store.hiddenOpen),
                        duration: const Duration(milliseconds: 260),
                        child: _locking
                            ? PatternLock(onClose: _raise)
                            : colouring
                            ? ColourDrop(skin.kit.colours)
                            : choosing
                            ? _IdentityDrawer(
                                ordered,
                                identities,
                                _filter,
                                _select,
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
                          : colouring
                          ? ColourDrop.height
                          : choosing
                          ? _IdentityDrawer.height(context)
                          : 0,
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: _card(
                        store,
                        skin,
                        chats,
                        canFilter ? _PullIdentity(ordered, selected?.$1) : null,
                        _panel != null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _raise() {
    _show(null);
  }

  /// The chat list lowers to reveal the selected drawer.
  /// The pattern grid handles drawing, so its dismissal stays on this card.
  Widget _card(
    Store store,
    Skin skin,
    List<Chat> chats,
    _PullIdentity? pullIdentity,
    bool dropped,
  ) => skin.kit.sheet(
    context,
    title: chats.length == 1 ? '1 friend' : '${chats.length} friends',
    child: GestureDetector(
      onTap: _locking ? _raise : null,
      onVerticalDragEnd: !_locking
          ? null
          : (d) {
              if ((d.primaryVelocity ?? 0) < 0) _raise();
            },
      child: AbsorbPointer(
        absorbing: dropped,
        child: CustomPaint(
          // Only Bubble draws behind its text.
          painter: store.hiddenOpen && skin.kit is BubbleKit
              ? OpenLocksPainter(Color.lerp(skin.page, skin.muted, .2)!)
              : null,
          child: CustomScrollView(
            controller: _scroll,
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            slivers: [
              if (!dropped && pullIdentity != null) pullIdentity,
              if (store.hiddenOpen)
                SliverToBoxAdapter(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 10),
                      // In the colours of the sheet, not of the page.
                      child: Builder(
                        builder: (context) {
                          final skin = context.skin;
                          return TextButton.icon(
                            onPressed: store.lock,
                            style: TextButton.styleFrom(
                              foregroundColor: skin.ink,
                              backgroundColor: skin.card,
                              shape: skin.pill(40),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                              ),
                            ),
                            icon: CuteIcon(
                              Cute.unlock,
                              size: 22,
                              color: skin.accent,
                            ),
                            label: const Text('Lock now'),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              if (chats.isEmpty && !store.hiddenOpen)
                const SliverToBoxAdapter(
                  child: Column(children: [SetUpCard(), AddressRow()]),
                ),
              if (chats.isEmpty)
                SliverFillRemaining(hasScrollBody: false, child: _Empty())
              else ...[
                const SliverToBoxAdapter(child: SizedBox(height: 8)),
                SliverList.builder(
                  itemCount: chats.length,
                  itemBuilder: (context, i) => skin.kit.row(
                    context,
                    index: i,
                    last: i == chats.length - 1,
                    child: _ChatRow(
                      chats[i],
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => ChatScreen(chats[i])),
                      ),
                      onLongPress: () => _options(chats[i]),
                    ),
                  ),
                ),
                if (!store.hiddenOpen) ...[
                  const SliverToBoxAdapter(child: SetUpCard()),
                  const SliverToBoxAdapter(child: UnderLine()),
                  const SliverToBoxAdapter(child: AddressRow()),
                  const SliverToBoxAdapter(child: _InviteRow()),
                ],
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

/// Follows the pull and disappears with the overscroll. No network refresh.
class _PullIdentity extends StatelessWidget {
  final List<SeenAs> identities;
  final SeenAs? selected;
  const _PullIdentity(this.identities, this.selected);

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final still = MediaQuery.disableAnimationsOf(context);
    final me = selected;
    final icon = me == null
        ? _IdentityStack(identities, size: 32)
        : ClipOval(child: ChatIdentityPicture(me, group: false, size: 32));
    final label = Text.rich(
      TextSpan(
        children: [
          TextSpan(text: me == null ? 'Showing ' : 'Showing only chats as '),
          TextSpan(
            text: me?.name ?? 'all identities',
            style: TextStyle(color: skin.accent, fontWeight: FontWeight.w700),
          ),
        ],
      ),
      style: skin.rowNote.copyWith(fontWeight: FontWeight.w500),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
    return CupertinoSliverRefreshControl(
      refreshIndicatorExtent: 0,
      builder: (context, _, distance, _, _) {
        final pull = ((distance - 10) / 78).clamp(0.0, 1.0);
        final reveal = Curves.easeOutCubic.transform(pull);
        final pop = still ? 1.0 : Curves.easeOutBack.transform(pull);
        final hint = Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsetsDirectional.fromSTEB(6, 5, 16, 5),
          decoration: BoxDecoration(
            color: skin.accent.withValues(alpha: .075),
            borderRadius: skin.round(28),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Transform.rotate(
                angle: (pop - 1) * .55,
                child: Transform.scale(scale: .4 + .6 * pop, child: icon),
              ),
              const SizedBox(width: 9),
              Flexible(child: label),
            ],
          ),
        );
        return ClipRect(
          child: OverflowBox(
            minWidth: 0,
            minHeight: 0,
            maxHeight: double.infinity,
            child: Opacity(
              opacity: reveal,
              child: Transform.scale(
                scale: still ? 1 : .87 + .13 * reveal,
                child: hint,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _IdentityStack extends StatelessWidget {
  final List<SeenAs> people;
  final double size;
  const _IdentityStack(this.people, {required this.size});

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    Widget face(SeenAs me, double diameter) =>
        skin.kit.picture(context, Person(me.face, me.name), diameter);
    if (people.length == 1) return face(people.first, size);
    final positions = switch (people.length) {
      2 => [Alignment.topRight, Alignment.bottomLeft],
      3 => [Alignment.topCenter, Alignment.bottomRight, Alignment.bottomLeft],
      _ => [
        Alignment.topLeft,
        Alignment.topRight,
        Alignment.bottomLeft,
        Alignment.bottomRight,
      ],
    };
    final diameter =
        size *
        (people.length == 2
            ? .68
            : people.length == 3
            ? .57
            : .5);
    final rim = size * .023;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          children: [
            for (final (i, position) in positions.indexed)
              Align(
                alignment: position,
                child: Container(
                  width: diameter,
                  height: diameter,
                  padding: EdgeInsets.all(rim),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: skin.onBackdrop,
                  ),
                  child: ClipOval(
                    child: i == 3 && people.length > 4
                        ? ColoredBox(
                            color: skin.strong,
                            child: Padding(
                              padding: EdgeInsets.all(rim * 2),
                              child: FittedBox(
                                child: Text(
                                  '+${people.length - 3}',
                                  style: TextStyle(
                                    color: skin.onStrong,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          )
                        : face(people[i], diameter - 2 * rim),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _IdentityDrawer extends StatelessWidget {
  final List<SeenAs> entries;
  final Map<String, (SeenAs, List<Chat>)> identities;
  final String? selected;
  final ValueChanged<String?> select;
  const _IdentityDrawer(
    this.entries,
    this.identities,
    this.selected,
    this.select,
  );

  static double height(BuildContext context) =>
      112 + MediaQuery.textScalerOf(context).scale(50);

  @override
  Widget build(BuildContext context) {
    final skin = context.skin, ink = skin.onBackdrop;
    return SizedBox(
      height: height(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = ((constraints.maxWidth - 16) / min(entries.length + 1, 3))
              .clamp(98.0, 132.0);
          Widget choice(SeenAs? me) {
            final count = identities[me?.localId]?.$2.length ?? 0;
            final on = selected == me?.localId;
            final title = me?.name ?? 'All';
            final detail = count == 1 ? '1 chat' : '$count chats';
            return Semantics(
              selected: on,
              button: true,
              label: me == null ? title : '$title, $detail',
              excludeSemantics: true,
              child: InkWell(
                borderRadius: skin.round(20),
                onTap: () => select(me?.localId),
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: on ? ink : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: me == null
                          ? _IdentityStack(entries, size: 60)
                          : ChatIdentityPicture(me, group: false, size: 60),
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: ink,
                          fontSize: 14,
                          height: 1.15,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (me != null)
                      Text(
                        detail,
                        style: TextStyle(
                          color: ink.withValues(alpha: .85),
                          fontSize: 12,
                          height: 1.4,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
            );
          }

          return ReorderableListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            header: SizedBox(width: w, child: choice(null)),
            itemExtent: w,
            itemCount: entries.length,
            buildDefaultDragHandles: false,
            proxyDecorator: (child, _, animation) => Material(
              type: MaterialType.transparency,
              child: ScaleTransition(
                scale: Tween(begin: 1.0, end: 1.08).animate(animation),
                child: child,
              ),
            ),
            onReorderItem: (from, to) {
              if (from == to) return;
              final ids = entries.map((me) => me.localId).toList();
              ids.insert(to, ids.removeAt(from));
              StoreScope.read(context).arrangeIdentities(ids);
            },
            itemBuilder: (context, i) => ReorderableDelayedDragStartListener(
              key: ValueKey(entries[i].localId),
              index: i,
              enabled: entries.length > 1,
              child: choice(entries[i]),
            ),
          );
        },
      ),
    );
  }
}

/// Invite friends, lined up with the rows above it.
class _InviteRow extends StatelessWidget {
  const _InviteRow();

  @override
  Widget build(BuildContext context) {
    return context.skin.kit.row(
      context,
      index: -1,
      last: false,
      // In the colours of the row, which may differ from the page's.
      child: Builder(
        builder: (row) {
          final skin = row.skin;
          return UnderRow(
            onTap: () => showAddFriend(context),
            title: Text(
              'Invite your people',
              style: skin.rowTitle.copyWith(color: skin.accent),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            end: Builder(
              builder: (button) => IconButton(
                tooltip: 'Share my invite link',
                onPressed: () => shareInvite(button),
                style: skin.kit.sideButton(skin),
                icon: CuteIcon(Cute.share, size: 22, color: skin.accent),
              ),
            ),
          );
        },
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
          return CustomPaint(
            foregroundPainter: _c.isAnimating
                ? _FlyingDots(t, context.skin)
                : _shake.isAnimating
                ? _FlyingDots(s, context.skin, hearts: true)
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
                  child: context.skin.kit.mark(
                    context,
                    MarkMood(
                      waiting: widget.waiting,
                      step: (s * 12).floor(),
                      happy: t > 0 && t < .8,
                      open: open,
                    ),
                    40,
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
  final Skin skin;
  _FlyingDots(this.t, this.skin, {this.hearts = false});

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
      final color =
          (hearts && skin.kit is BubbleKit
                  ? const Color(0xFFFF7FAF)
                  : skin.onBackdrop)
              .withValues(alpha: 1 - k * k);
      hearts
          ? skin.kit.heart(canvas, at, 6, color)
          : canvas.drawCircle(at, 4 - 1.5 * k, Paint()..color = color);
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
    final unread = chat.unread > 0;
    // Yours that wait to leave are at the end. News goes first.
    final m = unread ? chat.lastPlaced ?? chat.last : chat.last;
    final you = m == null
        ? ''
        : m.mine
        ? 'You: '
        : chat.group != null && !m.isLine
        ? '${chat.author(m)}: '
        : '';
    final store = StoreScope.of(context);
    final typing = store.isTyping(chat);
    final preview = m?.blurred == true ? null : m;
    final text = switch (m?.kind) {
      _ when typing => 'typing…',
      _ when m?.blurred == true => '${you}Blurred message',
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
      MsgKind.nudge when chat.group != null =>
        '${chat.author(m!)} nudged everybody 💗',
      MsgKind.nudge => '${m!.mine ? 'You nudged' : 'Nudged you'} 💗',
      MsgKind.nick => nickLine(m!, chat),
      MsgKind.theme => themeLine(m!, chat, name: localThemeName(m.body, skin)),
      MsgKind.invited => '$you${Alerts.describe(m!)}',
      MsgKind.event => m!.body,
      MsgKind.named => '$you${namedOf(m!.body)?.$2 ?? ''}',
      MsgKind.document ||
      MsgKind.voice ||
      MsgKind.added => '$you${Alerts.describe(m!)}',
    };
    final picture = ExcludeSemantics(
      child: ChatPicture(chat, size: 54, fresh: unread && !chat.hidden),
    );
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: [
            // Every picture belongs to the same tap and long press as the row.
            IgnorePointer(
              child: chat.hidden ? _HiddenPicture(picture) : picture,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FriendName(
                    chat,
                    name: skin.kit.rowName(chat.title),
                    style: skin.rowTitle,
                  ),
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
            if (preview?.kind == MsgKind.added) ...[
              const SizedBox(width: 8),
              AddedSticker(preview!.body, size: 40),
            ],
            if (preview?.kind == MsgKind.named) ...[
              const SizedBox(width: 8),
              StickerView(
                preview!.body.split('|').first,
                size: 40,
                caption: false,
              ),
            ],
            if (preview?.kind == MsgKind.sticker) ...[
              const SizedBox(width: 8),
              StickerView(preview!.body, size: 40, caption: false),
            ],
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  m == null ? '' : when(m.at),
                  style: skin.kit
                      .rowTime(skin)
                      .copyWith(color: unread ? skin.accent : null),
                ),
                const SizedBox(height: 3),
                SizedBox(
                  height: 28,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (chat.pinned)
                        CuteIcon(Cute.pin, size: 16, color: skin.muted),
                      if (unread) ...[
                        const SizedBox(width: 6),
                        skin.kit.badge(context, chat.unread),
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
  final Widget picture;
  const _HiddenPicture(this.picture);

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        picture,
        // Around the picture, so it stays as big as the others.
        Positioned.fill(
          left: -5,
          top: -5,
          right: -5,
          bottom: -5,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: skin
                    .pill(64)
                    .copyWith(side: BorderSide(color: skin.accent, width: 2.5)),
              ),
            ),
          ),
        ),
        Positioned(
          left: -7,
          top: -6,
          child: IgnorePointer(
            child: Semantics(
              label: 'Hidden chat',
              child: Container(
                width: 25,
                height: 25,
                alignment: Alignment.center,
                decoration: ShapeDecoration(
                  color: skin.accent,
                  shape: skin
                      .pill(25)
                      .copyWith(side: BorderSide(color: skin.page, width: 2)),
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
          const LookFigure(size: 104),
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
                textStyle: Theme.of(context).textTheme.titleMedium!
                    .copyWith(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              icon: CuteIcon(Cute.share, size: 22, color: skin.onStrong),
              label: const Text('Share my link'),
            ),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => showAddFriend(context),
            child: const Text('Scan a code or paste a link'),
          ),
        ],
      ),
    );
  }
}
