import '../widgets/dusk_sky.dart';
import '../stickers/added.dart';
import '../core/phone.dart';
import '../faces/face.dart';

import 'dart:math';

import 'package:flutter/material.dart';

import '../widgets/cute_icons.dart';

import 'package:flutter/services.dart';

import '../main.dart';

import '../core/models.dart';
import '../widgets/verified_tick.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/haptics.dart';
import '../emoji/emoji_art.dart';
import '../emoji/emoji_view.dart';
import '../emoji/heart_burst.dart';
import '../stickers/sticker_data.dart';
import '../stickers/emoji_page.dart';
import '../stickers/sticker_tray.dart';
import '../stickers/sticker_view.dart';
import '../text/mood.dart';
import '../text/word_art.dart';
import '../core/transport.dart';
import '../links/link_text.dart';
import '../links/video_card.dart';
import '../links/giphy.dart';
import '../links/gif_card.dart';
import '../links/video_link.dart';
import '../widgets/common.dart';
import 'add_friend.dart';
import 'scan_friend.dart' show IdBlocks;
import 'chat_themes.dart';
import '../voice/recorder.dart';
import '../voice/voice.dart';
import '../voice/voice_widgets.dart';
import 'friend_page.dart';
import 'nudge_fight.dart';
import 'reactions.dart';
import 'reply.dart';
import 'typing_hearts.dart';

class ChatScreen extends StatefulWidget {
  final Chat chat;
  const ChatScreen(this.chat, {super.key});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen>
    with SingleTickerProviderStateMixin {
  final _text = EmojiTextController();
  final _focus = FocusNode();
  late final Store _store = StoreScope.read(context);
  late final _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );
  var _tray = true; // sticker first: the tray is open when you arrive

  Chat get chat => widget.chat;

  @override
  void initState() {
    super.initState();
    _store.nudges.addListener(_onNudge);
    _store.nudgeFights.addListener(_onFightEnd);
    _text.addListener(_onTyping);
    _focus.addListener(() {
      if (_focus.hasFocus && _tray) setState(() => _tray = false);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _store.open(chat);
    });
  }

  @override
  void dispose() {
    _store.closeChat();
    _store.nudges.removeListener(_onNudge);
    _store.nudgeFights.removeListener(_onFightEnd);
    _recorder.dispose();
    _shake.dispose();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  late final _recorder = Recorder(
    onDone: (bytes, length, wave) {
      if (_store.files == null) return;
      _highlight = null;
      _store.sendVoice(chat, bytes, length, wave, reply: _answering);
      if (_answering != null) setState(() => _answering = null);
    },
    onProblem: (text) {
      if (mounted) toast(context, text);
    },
  );

  void _onFightEnd() => Haptics.play(Haptic.nudge);

  String? _replyId;
  Message? get _answering => _replyId == null ? null : chat.message(_replyId!);
  set _answering(Message? m) => _replyId = m?.id;

  void _answer(Message m) {
    setState(() => _answering = m);
    if (!_tray) _focus.requestFocus();
  }

  void _send(MsgKind kind, String body) {
    _highlight = null;
    _store.send(chat, kind, body, reply: _answering);
    if (_answering != null) setState(() => _answering = null);
  }

  var _before = '';
  void _onTyping() {
    final t = _text.text;
    if (t != _before && t.trim().isNotEmpty) _store.typing(chat);
    _before = t;
  }

  void _onNudge() => _shake.forward(from: 0);

  String? _highlight;

  Future<void> _search() async {
    _focus.unfocus();
    final id = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => _MessageSearch(chat)),
    );
    if (!mounted || id == null) return;
    setState(() {
      _highlight = id;
      _tray = false;
    });
  }

  void _nudge() {
    _highlight = null;
    _store.send(chat, MsgKind.nudge, '');
    _onNudge();
  }

  void _sendText() {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    _send(MsgKind.text, t);
    _text.clear();
  }

  void _write(String t, int caret) => _text.value = TextEditingValue(
    text: t,
    selection: TextSelection.collapsed(offset: caret),
  );

  /// Where the cursor is, or the end before anything was typed.
  (String, String) get _around {
    final t = _text.text, s = _text.selection;
    return s.isValid ? (s.textBefore(t), s.textAfter(t)) : (t, '');
  }

  void _addEmoji(String e) {
    final (before, after) = _around;
    if (before.length + after.length + e.length > 4000) return;
    _write('$before$e$after', before.length + e.length);
    _store.rememberEmoji(chat, e);
  }

  void _sendSaved(String body) {
    final kind = isSticker(body)
        ? MsgKind.sticker
        : namedOf(body) != null
        ? MsgKind.named
        : MsgKind.added;
    _send(kind, body);
  }

  bool _canSave(Message m) =>
      !chat.request &&
      !m.mine &&
      (m.kind == MsgKind.sticker ||
          m.kind == MsgKind.added ||
          m.kind == MsgKind.named);

  Future<void> _previewSticker(Message m) async {
    final save = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheet) {
        final saved = StoreScope.of(sheet).hasSticker(m.body);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TraySticker(m.body, size: 180, play: true),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    icon: Icon(
                      saved ? Icons.check_rounded : Icons.bookmark_add_outlined,
                    ),
                    label: Text(
                      saved ? 'Already in your stickers' : 'Save sticker',
                    ),
                    onPressed: saved ? null : () => Navigator.pop(sheet, true),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (save == true && mounted && chat.messages.contains(m)) _saveSticker(m);
  }

  Future<void> _saveSticker(Message m) async {
    if (!_canSave(m) || !chat.messages.contains(m)) return;
    try {
      await _store.keepSticker(m.body);
      if (mounted) toast(context, 'Saved to Your stickers');
    } catch (_) {
      if (mounted) toast(context, 'Couldn’t save this sticker. Try again.');
    }
  }

  void _erase() {
    final (before, after) = _around;
    final selected = _text.selection.isValid && !_text.selection.isCollapsed;
    final left = selected ? before : before.characters.skipLast(1).toString();
    _write('$left$after', left.length);
  }

  void _toggleTray() {
    setState(() => _tray = !_tray);
    _tray ? _focus.unfocus() : _focus.requestFocus();
  }

  void _options(List<Message> run, Rect? Function() at) {
    final m = run.last;
    final talk = !chat.request && !m.isLine;
    // Or the keyboard would come back when this closes.
    if (MediaQuery.viewInsetsOf(context).bottom == 0) _focus.unfocus();
    showReactions(
      context,
      message: at,
      right: m.mine,
      mine: m.myReaction,
      onReact: talk ? (e) => _store.react(chat, m, e) : null,
      actions: [
        if (talk) MessageAction(Icons.reply_rounded, 'Reply', () => _answer(m)),
        if (m.kind == MsgKind.text)
          MessageAction(Icons.copy_rounded, 'Copy', () {
            chat.hidden
                ? Phone.copySecret(m.body)
                : Clipboard.setData(ClipboardData(text: m.body));
          }),
        if (_canSave(m) && !_store.hasSticker(m.body))
          MessageAction(
            Icons.bookmark_add_outlined,
            'Save sticker',
            () => _saveSticker(m),
          ),
        MessageAction(
          Icons.delete_outline_rounded,
          'Delete',
          () => _delete(run),
        ),
      ],
    );
  }

  /// Two taps are a heart, straight away.
  void _love(Message m) {
    Haptics.play(Haptic.tap);
    _store.heart(m);
    if (m.myReaction != NudgeEmoji.love.text) {
      _store.react(chat, m, NudgeEmoji.love.text);
    }
  }

  Future<void> _openFriend() async {
    _focus.unfocus();
    final action = await Navigator.push<ContactAction>(
      context,
      MaterialPageRoute(builder: (_) => FriendPage(chat)),
    );
    if (!mounted || action == null || chat.request) return;
    if (action == ContactAction.message) {
      _focus.requestFocus();
    } else {
      _nudge();
    }
  }

  Future<void> _delete(List<Message> run) async {
    final one = run.length == 1;
    final both = run.every((m) => _store.canDeleteForBoth(chat, m));
    final choice = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(one ? 'Delete message?' : 'Delete ${run.length} nudges?'),
        content: Text(
          both
              ? 'Deleting for both requires an updated Nudge on both phones. Copies already saved will remain.'
              : 'This removes ${one ? "the message" : "these nudges"} from your phone only.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Delete for me'),
          ),
          if (both)
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(
                'Delete for both',
                style: TextStyle(color: Theme.of(dialog).colorScheme.error),
              ),
            ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice) {
      try {
        await _store.deleteForBoth(chat, run);
        if (mounted && run.any((m) => chat.pendingDeletes.contains(m.id))) {
          toast(context, 'Deletion requested for both phones');
        }
      } catch (_) {
        if (mounted) toast(context, 'Couldn’t delete. Try again.');
      }
    } else {
      for (final m in run) {
        _store.deleteMessage(chat, m);
      }
    }
  }

  Future<void> _pickTheme() async {
    final i = await pickChatTheme(
      context,
      chat.theme,
      context.skin,
      shared: !chat.isDemo,
    );
    if (i != null) _store.setTheme(chat, i);
  }

  @override
  Widget build(BuildContext context) {
    StoreScope.of(context); // rebuild when messages change
    final wallpaper = chatThemes[chat.theme % chatThemes.length];
    final skin = wallpaper.skin ?? context.skin;
    final page = wallpaper.page ?? [skin.page, skin.page];
    final runs = messageRuns(chat.messages, merge: chat.mergeNudges);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.clear,
      child: Theme(
        data: buildTheme(skin),
        child: Scaffold(
          backgroundColor: page.last,
          body: Column(
            children: [
              CustomPaint(
                painter: skin.isDusk ? const DuskSky(planet: false) : null,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: skin.isDusk
                        ? null
                        : LinearGradient(colors: skin.backdrop),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                      child: Row(
                        children: [
                          RoundButton.onColor(
                            Cute.back,
                            tooltip: 'Back',
                            onPressed: () => Navigator.pop(context),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _Friend(
                              chat,
                              onTap: chat.request ? null : _openFriend,
                            ),
                          ),
                          if (!chat.request) ...[
                            RoundButton.onColor(
                              Cute.search,
                              tooltip: 'Search messages',
                              onPressed: _search,
                            ),
                            const SizedBox(width: 8),
                          ],
                          RoundButton.onColor(
                            Cute.palette,
                            tooltip: 'Chat theme',
                            onPressed: _pickTheme,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onDoubleTap: chat.request ? null : _nudge,
                      child: AnimatedBuilder(
                        animation: _shake,
                        builder: (_, child) => Transform.translate(
                          offset: Offset(
                            sin(_shake.value * pi * 4) * 3 * (1 - _shake.value),
                            0,
                          ),
                          child: child,
                        ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: page,
                            ),
                          ),
                          child: CustomPaint(
                            painter: wallpaper.painter(skin),
                            child: chat.messages.isEmpty
                                ? _NoMessages(chat)
                                : _messages(runs, skin),
                          ),
                        ),
                      ),
                    ),
                    const NudgeFightHearts(),
                    if (_highlight != null)
                      Positioned(
                        bottom: 8,
                        right: 12,
                        child: IconButton.filled(
                          tooltip: 'Latest messages',
                          onPressed: () => setState(() => _highlight = null),
                          icon: const Icon(Icons.arrow_downward_rounded),
                        ),
                      ),
                  ],
                ),
              ),
              if (_store.isTyping(chat)) const TypingHearts(),
              if (_answering case final m? when !chat.request)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 4, 0),
                  child: Row(
                    children: [
                      Icon(Icons.reply_rounded, color: skin.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Quote(m, chat),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Do not reply',
                        onPressed: () => setState(() => _answering = null),
                        icon: CuteIcon(Cute.close, size: 20, color: skin.muted),
                      ),
                    ],
                  ),
                ),
              if (chat.request)
                _Request(chat)
              else
                _Composer(
                  text: _text,
                  secret: chat.hidden,
                  recorder: _recorder,
                  focus: _focus,
                  trayOpen: _tray,
                  onToggleTray: _toggleTray,
                  onSend: _sendText,
                  onWords: (style) {
                    _send(
                      MsgKind.words,
                      '${style.name}|${withoutEmojis(_text.text)}',
                    );
                    _text.clear();
                  },
                  onEmoji: (e) {
                    _store.rememberEmoji(chat, e);
                    final t = withFeeling(_text.text, e);
                    _write(t, t.length);
                  },
                  onSuggestion: (id) {
                    _send(MsgKind.sticker, id);
                    _text.clear();
                  },
                ),
              if (_tray && !chat.request)
                StickerTray(
                  onPick: (id) => _send(MsgKind.sticker, id),
                  onAdded: _sendSaved,
                  onLink: (url) => _send(MsgKind.text, url),
                  onEmoji: _addEmoji,
                  onErase: _erase,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _messages(List<List<Message>> runs, Skin skin) {
    Widget bubble(int index) {
      final run = runs[index];
      final m = run.last;
      return SwipeToReply(
        // Stays when the run grows.
        key: ValueKey(run.first.id),
        onReply: chat.request || m.isLine ? null : () => _answer(m),
        child: _Bubble(
          m,
          chat,
          count: run.length,
          onSticker: _canSave(m) ? () => _previewSticker(m) : null,
          onLongPress: (at) => _options(run, at),
          onLove: chat.request || m.isLine
              ? null
              // Nudging on does not stop where
              // the last nudge landed.
              : m.kind == MsgKind.nudge
              ? _nudge
              : () => _love(m),
        ),
      );
    }

    final hit = _highlight == null
        ? -1
        : runs.indexWhere((r) => r.first.id == _highlight);
    const padding = EdgeInsets.symmetric(horizontal: 14, vertical: 10);
    if (hit < 0) {
      return ListView.builder(
        reverse: true,
        padding: padding,
        itemCount: runs.length,
        itemBuilder: (_, i) => bubble(runs.length - 1 - i),
      );
    }
    // Anchor the match without estimating heights for stickers or long text.
    const center = ValueKey('match');
    return Padding(
      padding: padding,
      child: CustomScrollView(
        key: ValueKey(_highlight),
        center: center,
        anchor: .25,
        slivers: [
          SliverList.builder(
            itemCount: hit,
            itemBuilder: (_, i) => bubble(hit - i - 1),
          ),
          SliverToBoxAdapter(
            key: center,
            child: ColoredBox(
              color: skin.accent.withValues(alpha: .16),
              child: bubble(hit),
            ),
          ),
          SliverList.builder(
            itemCount: runs.length - hit - 1,
            itemBuilder: (_, i) => bubble(hit + i + 1),
          ),
        ],
      ),
    );
  }
}

class _MessageSearch extends StatefulWidget {
  final Chat chat;
  const _MessageSearch(this.chat);

  @override
  State<_MessageSearch> createState() => _MessageSearchState();
}

class _MessageSearchState extends State<_MessageSearch> {
  String query = '';

  String content(Message m) => switch (m.kind) {
    MsgKind.text => m.body,
    MsgKind.words => wordsOf(m.body)?.$2 ?? '',
    _ => '',
  };

  @override
  Widget build(BuildContext context) {
    StoreScope.of(context);
    final chat = widget.chat;
    final matches = query.isEmpty
        ? <Message>[]
        : chat.messages.reversed
              .where((m) => content(m).toLowerCase().contains(query))
              .toList();
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: !chat.hidden,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: 'Search messages',
            border: InputBorder.none,
          ),
          onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
        ),
      ),
      body: SafeArea(
        child: matches.isEmpty
            ? Center(
                child: Text(
                  query.isEmpty
                      ? 'Search this conversation'
                      : 'No matching messages',
                ),
              )
            : ListView.builder(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                itemCount: matches.length,
                itemBuilder: (context, i) {
                  final m = matches[i];
                  final date = MaterialLocalizations.of(context)
                      .formatShortDate(m.at);
                  final text = content(m);
                  final offset = text.toLowerCase().indexOf(query);
                  final start = max(0, offset - 30);
                  final preview = start == 0
                      ? text
                      : '…${text.substring(start)}';
                  return ListTile(
                    title: Text(
                      m.mine ? 'You' : chat.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      preview.replaceAll(RegExp(r'\s+'), ' '),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Text(
                      '$date · ${clock(m.at)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    onTap: () => Navigator.pop(context, m.id),
                  );
                },
              ),
      ),
    );
  }
}

/// Who you are talking to. A tap opens their page.
class _Friend extends StatelessWidget {
  final Chat chat;
  final VoidCallback? onTap;
  const _Friend(this.chat, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final here = store.isHere(chat);
    return Semantics(
      button: onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Row(
          children: [
            Stack(
              children: [
                ProfilePicture(chat.face, chat.title, size: 44),
                if (here)
                  const Positioned(
                    right: 0,
                    bottom: 0,
                    child: OnlineDot(size: 14),
                  ),
              ],
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FriendName(
                    chat,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    chat.isDemo
                        ? 'Sample chat'
                        : chat.request
                        ? 'ID ${shortId(chat.id)}'
                        : store.transport?.settingUp(chat.id) == true
                        ? chat.messages.any(
                                (m) => m.mine && m.kind == MsgKind.hello,
                              )
                              ? 'Waiting for them to accept'
                              : 'Waiting for them to come online'
                        : store.isTyping(chat)
                        ? 'typing…'
                        : here
                        ? 'Online'
                        : store.online
                        ? store.lastSeen(chat) ?? 'End-to-end encrypted'
                        : 'Offline, sends when connected',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xE6FFFFFF),
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// New people wait for a yes. Until then this phone does not answer theirs, so
/// they cannot tell whether it is on.
class _Request extends StatelessWidget {
  final Chat chat;
  const _Request(this.chat);

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final known = store.namesake(chat)?.title;
    return Material(
      color: context.skin.card,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (known != null) ...[
                Text(
                  'This may not be the $known you know',
                  textAlign: TextAlign.center,
                  style: context.skin.rowTitle,
                ),
                const SizedBox(height: 4),
              ],
              Text(
                known == null
                    ? '${chat.name} wants to chat. Accept only if you know them.'
                    : 'The ID is different. If $known has a new phone, call and '
                          'ask before you accept.',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.skin.ink, fontSize: 15.5),
              ),
              const SizedBox(height: 10),
              IdBlocks(chat.id),
              const SizedBox(height: 12),
              BigButton('Accept', onPressed: () => store.accept(chat)),
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  store.block(chat);
                },
                child: const Text('Block and delete'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoMessages extends StatelessWidget {
  final Chat chat;
  const _NoMessages(this.chat);

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      margin: const EdgeInsets.all(28),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.skin.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'No messages yet',
            style: TextStyle(
              color: context.skin.ink,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Send a sticker, or double tap here to nudge ${chat.title}.',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.skin.muted, fontSize: 15),
          ),
        ],
      ),
    ),
  );
}

/// A heart and the number of nudges it represents.
class NudgeMark extends StatelessWidget {
  final Message m;
  final int count;
  const NudgeMark(this.m, this.count, {super.key});

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final color = m.mine ? skin.strong : const Color(0xFFFF5C8A);
    // More nudges, a bigger one, up to a point.
    final size = 62 + 6.0 * min(4, log(count) / ln10 * 2);
    final mark = HeartMark(size: size, color: color, face: Colors.white);
    return Semantics(
      label: 'Heart nudge${count > 1 ? ', $count' : ''}',
      child: count == 1
          ? mark
          : TweenAnimationBuilder(
              key: ValueKey(count), // jumps with every new one
              tween: Tween(begin: .82, end: 1.0),
              duration: const Duration(milliseconds: 420),
              curve: const ElasticOutCurve(.6),
              builder: (_, t, child) => Transform.scale(scale: t, child: child),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  mark,
                  const SizedBox(width: 6),
                  ExcludeSemantics(
                    child: Text(
                      '×$count',
                      style: TextStyle(
                        color: skin.isLight ? color : Colors.white,
                        fontSize: 27,
                        letterSpacing: -.6,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _Composer extends StatelessWidget {
  final TextEditingController text;
  final Recorder recorder;
  final FocusNode focus;
  final bool trayOpen;

  /// Asks the keyboard to learn nothing from what is written here.
  final bool secret;
  final VoidCallback onToggleTray, onSend;
  final ValueChanged<String> onSuggestion, onEmoji;
  final ValueChanged<WordStyle> onWords;
  const _Composer({
    required this.text,
    required this.secret,
    required this.recorder,
    required this.focus,
    required this.trayOpen,
    required this.onToggleTray,
    required this.onSend,
    required this.onSuggestion,
    required this.onEmoji,
    required this.onWords,
  });

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return SafeArea(
      top: false,
      bottom: !trayOpen,
      child: ListenableBuilder(
        listenable: Listenable.merge([text, recorder]),
        builder: (_, _) {
          final store = StoreScope.of(context);
          final suggestions = suggestStickers(text.text);
          final tucked = store.tuckedAway;
          final ideas = suggestions.isEmpty
              ? suggestions
              : suggestions
                    .where(
                      {
                        for (final p in store.availablePacks)
                          ...store.stickersIn(p),
                      }.contains,
                    )
                    .where((s) => !tucked.contains(s.id))
                    .toList();
          final moods = suggestEmojis(text.text);
          final plain = withoutEmojis(text.text);
          final words = isOnlyEmoji(text.text)
              ? const <WordStyle>[]
              : suggestWordStyles(plain);
          Widget wordTile(WordStyle w) => GestureDetector(
            onTap: () => onWords(w),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Center(
                child: WordArt(
                  plain,
                  w,
                  height: 36,
                  maxWidth: 122,
                  play: false,
                ),
              ),
            ),
          );
          Widget stickerTile(Sticker s) => GestureDetector(
            onTap: () => onSuggestion(s.id),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: StickerView(s.id, size: 58),
            ),
          );
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (ideas.isNotEmpty || words.isNotEmpty || moods.isNotEmpty)
                SizedBox(
                  height: 66,
                  child: ListView(
                    key: ValueKey((
                      ideas.firstOrNull?.id,
                      moods.firstOrNull,
                      words.firstOrNull,
                    )),

                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      for (final s in ideas.take(2)) stickerTile(s),
                      for (final e in moods.take(2))
                        Semantics(
                          button: true,
                          label: 'Add $e',
                          excludeSemantics: true,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => onEmoji(e),
                            child: SizedBox(
                              width: 48,
                              child: Center(child: EmojiView(e, size: 36)),
                            ),
                          ),
                        ),
                      for (final w in words.take(1)) wordTile(w),
                      for (final s in ideas.skip(2).take(2)) stickerTile(s),
                      for (final w in words.skip(1).take(1)) wordTile(w),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: trayOpen ? 'Keyboard' : 'Stickers and emojis',
                      onPressed: onToggleTray,
                      style: IconButton.styleFrom(
                        fixedSize: const Size.square(48),
                        backgroundColor: skin.strong,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      icon: CuteIcon(
                        trayOpen ? Cute.keyboard : Cute.sticker,
                        size: 28,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.only(left: 18, right: 4),
                        decoration: BoxDecoration(
                          color: skin.card,
                          borderRadius: BorderRadius.circular(25),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Stack(
                                children: [
                                  TextField(
                                    controller: text,
                                    focusNode: focus,
                                    enableIMEPersonalizedLearning: !secret,
                                    minLines: 1,
                                    maxLines: 4,
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(4000),
                                    ],
                                    textCapitalization:
                                        TextCapitalization.sentences,
                                    style: TextStyle(
                                      color: skin.ink,
                                      fontSize: 16.5,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: 'Message',
                                      hintStyle: TextStyle(color: skin.muted),
                                      border: InputBorder.none,
                                    ),
                                  ),
                                  if (recorder.on)
                                    Positioned.fill(child: RecordBar(recorder)),
                                ],
                              ),
                            ),
                            if (Phone.android &&
                                (recorder.on || text.text.trim().isEmpty))
                              MicButton(recorder)
                            else
                              IconButton(
                                tooltip: 'Send',
                                onPressed: text.text.trim().isEmpty
                                    ? null
                                    : onSend,
                                color: skin.accent,
                                disabledColor: skin.muted.withValues(alpha: .5),
                                icon: CuteIcon(
                                  Cute.send,
                                  size: 26,
                                  color: text.text.trim().isEmpty
                                      ? skin.muted.withValues(alpha: .5)
                                      : skin.accent,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final Message m;
  final Chat chat;

  /// How many nudges this one stands for.
  final int count;

  /// Where the message is on the screen.
  final ValueChanged<Rect? Function()> onLongPress;
  final VoidCallback? onLove, onSticker;
  const _Bubble(
    this.m,
    this.chat, {
    this.count = 1,
    required this.onLongPress,
    required this.onLove,
    required this.onSticker,
  });

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final text = m.kind == MsgKind.text;
    final gif = text ? GiphyLink.find(m.body) : null;
    final video = text ? VideoLink.find(m.body) : null;
    final big = text && isBigEmoji(m.body);
    final voice = m.kind == MsgKind.voice ? Voice.parse(m.body) : null;
    final bubble =
        voice != null || text && video == null && gif == null && !big;
    final faint = m.mine && bubble ? const Color(0xE6FFFFFF) : skin.muted;
    // White until it is seen, then gold: easy to tell apart on every theme.
    final seen = bubble ? const Color(0xFFFFD84D) : skin.accent;
    final quote = m.reply == null
        ? null
        : Quote(chat.message(m.reply!), chat, onColor: bubble && m.mine);
    final time = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(clock(m.at), style: TextStyle(fontSize: 12, color: faint)),
        if (m.mine && !chat.isDemo) ...[
          const SizedBox(width: 4),
          if (identical(m, chat.lastRead)) ...[
            Text(
              'Seen',
              style: TextStyle(
                fontSize: 12,
                color: seen,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 3),
          ] else if (!m.read && identical(m, chat.lastDelivered)) ...[
            Text('Delivered', style: TextStyle(fontSize: 12, color: faint)),
            const SizedBox(width: 3),
          ],
          CuteIcon(
            m.delivered
                ? Cute.seen
                : m.sent
                ? Cute.check
                : Cute.waiting,
            size: m.delivered ? 16 : 14,
            color: m.read ? seen : faint,
            semanticLabel: m.read
                ? 'Seen'
                : m.delivered
                ? 'Delivered'
                : m.sent
                ? 'Sent'
                : 'Waiting to send',
          ),
        ],
      ],
    );
    if (m.kind == MsgKind.hello) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(
          m.mine ? 'You added ${chat.name}' : '${chat.name} opened your invite',
          textAlign: TextAlign.center,
          style: TextStyle(color: skin.muted, fontSize: 14),
        ),
      );
    }
    if (m.kind.localOnly) {
      final themeChange = m.kind == MsgKind.theme;
      return Center(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              margin: const EdgeInsets.symmetric(vertical: 10),
              padding: const EdgeInsets.fromLTRB(8, 5, 18, 5),
              decoration: BoxDecoration(
                color: skin.card,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (themeChange)
                    Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(
                        Icons.palette_rounded,
                        color: skin.accent,
                        size: 24,
                      ),
                    )
                  else
                    EmojiView.ours(
                      m.body.isEmpty ? '😊' : '🥰',
                      size: 40,
                      play: true,
                    ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      themeChange ? themeLine(m, chat) : nickLine(m, chat),
                      style: TextStyle(
                        color: skin.ink,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (!themeChange) Positioned.fill(child: HeartBurst(m.id)),
          ],
        ),
      );
    }
    final words = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 10,
      children: [
        if (voice != null)
          VoiceTile(m.id, voice, mine: m.mine)
        else
          LinkText(
            m.body,
            style: TextStyle(
              color: m.mine ? Colors.white : skin.ink,
              fontSize: 16.5,
            ),
          ),
        time,
      ],
    );
    final Widget body = switch (m.kind) {
      // Stickers stand on the wallpaper by themselves, big and bubble-free.
      MsgKind.sticker => StickerView(m.body, size: 150, play: true),
      MsgKind.added => AddedSticker(m.body, size: 160, play: true),
      MsgKind.named => switch (namedOf(m.body)) {
        (final id, final name) => StickerView(
          id,
          size: 170,
          name: name,
          play: true,
        ),
        null => const SizedBox.shrink(),
      },
      MsgKind.nudge => NudgeMark(m, count),
      MsgKind.hello || MsgKind.nick || MsgKind.theme => const SizedBox.shrink(),
      MsgKind.words => switch (wordsOf(m.body)) {
        (final style, final words) => WordArt(words, style, play: true),
        null => const SizedBox.shrink(),
      },
      MsgKind.text when gif != null => GifCard(gif, key: ValueKey(m.id)),
      MsgKind.text when video != null => VideoCard(video),
      MsgKind.text when big => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final e in m.body.replaceAll(RegExp(r'\s'), '').characters)
            EmojiView(e, size: 84, play: true),
        ],
      ),
      MsgKind.text || MsgKind.voice => Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * .76,
        ),
        padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
        decoration: BoxDecoration(
          color: m.mine ? skin.strong : skin.card,
          gradient: m.mine ? skin.actionGradient : null,
          borderRadius: BorderRadius.circular(18).copyWith(
            bottomRight: m.mine ? const Radius.circular(4) : null,
            bottomLeft: m.mine ? null : const Radius.circular(4),
          ),
        ),
        child: quote == null
            ? words
            : IntrinsicWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [quote, const SizedBox(height: 6), words],
                ),
              ),
      ),
    };
    final reacted = m.myReaction != null || m.theirReaction != null;
    // On the corner that has no time on it.
    final chipLeft = bubble || m.mine;
    return Padding(
      padding: EdgeInsets.only(top: 4, bottom: reacted ? 20 : 4),
      child: Align(
        alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Builder(
          builder: (here) => GestureDetector(
            onTap: onSticker,
            onDoubleTap: onLove,
            onLongPress: () => onLongPress(() {
              if (!here.mounted) return null;
              final box = here.findRenderObject();
              if (box is! RenderBox || !box.attached || !box.hasSize) {
                return null;
              }
              return box.localToGlobal(Offset.zero) & box.size;
            }),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                bubble
                    ? body
                    : Column(
                        crossAxisAlignment: m.mine
                            ? CrossAxisAlignment.end
                            : CrossAxisAlignment.start,
                        children: [if (quote != null) quote, body, time],
                      ),
                Positioned.fill(child: HeartBurst(m.id)),
                if (reacted)
                  Positioned(
                    bottom: bubble ? -17 : -6,
                    left: chipLeft ? 10 : null,
                    right: chipLeft ? null : 4,
                    child: ReactionChip(m.myReaction, m.theirReaction),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
