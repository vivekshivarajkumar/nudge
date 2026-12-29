import '../stickers/added.dart';
import '../core/phone.dart';
import '../core/files.dart';

import 'dart:math';

import 'package:flutter/material.dart';

import '../widgets/cute_icons.dart';

import 'package:flutter/services.dart';

import '../main.dart';

import '../core/models.dart';
import '../widgets/verified_tick.dart';
import '../core/road.dart';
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
import '../looks/bubble/bubble.dart';
import '../looks/look_kit.dart' show Person;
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
import 'group_page.dart';
import 'nudge_fight.dart';
import 'reactions.dart';
import 'lifetime.dart';
import 'reply.dart';
import 'tor_line.dart';
import 'typing_hearts.dart';

/// Keep the sender visible while the history scrolls and the keyboard opens.
class _ChatIdentity extends StatelessWidget {
  final Chat chat;
  const _ChatIdentity(this.chat);

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final store = StoreScope.of(context);
    final identity = store.displayedIdentity(chat);
    if (identity == null) return const SizedBox.shrink();
    final me = identity.person;
    final label = identity.alias ? 'Alias' : 'Profile';
    final group = chat.group != null;
    final compact =
        MediaQuery.textScalerOf(context).scale(12.5) > 17 ||
        MediaQuery.sizeOf(context).width < 350 ||
        chat.title.length + me.name.length > 40;
    final prefix = compact
        ? 'As '
        : group
        ? 'In ${chat.title} you’re '
        : '${chat.title} knows you as ';
    final text = skin.rowNote.copyWith(fontSize: 12.5, color: skin.ink);
    return Material(
      color: skin.card,
      child: InkWell(
        onTap: () async {
          final value = await askText(
            context,
            'Rename in all chats and groups using this identity?',
            initial: me.name,
            button: 'Rename',
          );
          if (!context.mounted ||
              value == null ||
              store.displayedIdentity(chat)?.person != me) {
            return;
          }
          try {
            if (await store.renameIdentity(me, value)) return;
          } on Exception {
            // Keep the current chat open if saving failed.
          }
          if (context.mounted) {
            toast(context, 'Couldn’t rename this identity. Try again.');
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(
            children: [
              if (group && (me.face.isEmpty || me.face.contains('|')))
                Icon(Icons.person_outline, size: 20, color: skin.accent)
              else
                skin.kit.picture(context, Person(me.face, me.name), 20),
              const SizedBox(width: 7),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: prefix,
                    children: [
                      TextSpan(
                        text: me.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  style: text,
                  maxLines: compact ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                  semanticsLabel: group
                      ? 'In ${chat.title} you’re ${me.name}, $label'
                      : '${chat.title} knows you as ${me.name}, $label',
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: skin.accent.withValues(alpha: .1),
                  borderRadius: skin.round(10),
                ),
                child: Text(
                  label,
                  style: text.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.edit_outlined, size: 15, color: skin.muted),
            ],
          ),
        ),
      ),
    );
  }
}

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
  int _jump = 0;

  /// Above what was read already, so nobody would see that they came.
  List<Message> _late() => [
    for (final m in chat.messages)
      if (m.late != Late.no) m,
  ];

  void _showLate(Message m) {
    if (!chat.messages.contains(m)) return;
    _focus.unfocus();
    // Nudges in a row are one, and found by the first of them.
    final run = messageRuns(
      chat.messages,
      merge: chat.mergeNudges,
    ).firstWhere((r) => r.contains(m));
    setState(() {
      _highlight = run.first.id;
      _jump++;
      _tray = false;
    });
    for (final m in run) {
      if (m.late != Late.no) _store.noticed(m);
    }
  }

  Future<void> _attach() async {
    _focus.unfocus();
    final file = await Phone.pickDocument();
    if (!mounted || file == null) return;
    if (file case [final String raw, final Uint8List bytes]) {
      final name = DocumentRef.clean(raw);
      if (!await confirm(
        context,
        'Send $name?',
        'Share this file with ${chat.title}? Copies saved outside Nudge will remain after messages expire.',
        'Send',
      )) {
        return;
      }
      if (!mounted) return;
      final sent = await _store.sendDocument(chat, name, bytes);
      if (!sent && mounted) toast(context, 'Could not send the file');
    } else {
      toast(context, 'Choose a non-empty file up to 600 KB');
    }
  }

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
      !m.blurred &&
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

  Future<void> _edit(Message m) async {
    final text = await askText(
      context,
      'Edit message',
      initial: m.body,
      max: 4000,
      lines: 6,
    );
    if (!mounted || text == null || text == m.body) return;
    final ok = await _store.editText(chat, m, text);
    if (mounted && !ok) toast(context, 'This message can no longer be edited.');
  }

  Future<void> _forward(Message m) async {
    final content = m.body;
    final destination = await showModalBottomSheet<Chat>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheet) {
        final store = StoreScope.of(sheet);
        final options = store.visibleChats
            .where((c) => c != chat && c.open && !c.isDemo && !c.sealed)
            .toList();
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Forward to', style: Theme.of(sheet).textTheme.titleLarge),
              if (options.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('No other chats available.'),
                ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: options.length,
                  itemBuilder: (_, i) {
                    final c = options[i];
                    return ListTile(
                      leading: IgnorePointer(child: ChatPicture(c, size: 44)),
                      title: Text(c.title),
                      subtitle: Text(
                        'As ${store.seenAs(c)?.name ?? store.profile.name}',
                      ),
                      onTap: () => Navigator.pop(sheet, c),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
    if (!mounted || destination == null) return;
    final identity = _store.seenAs(destination)?.name ?? _store.profile.name;
    if (!await confirm(
          context,
          'Forward to ${destination.title}?',
          'Send one copy as $identity. The new chat’s disappearing message setting will apply.',
          'Forward',
        ) ||
        !mounted) {
      return;
    }
    final ok =
        m.body == content &&
        identity == (_store.seenAs(destination)?.name ?? _store.profile.name) &&
        await _store.forwardMessage(chat, m, destination);
    if (mounted) {
      toast(
        context,
        ok
            ? 'Forwarded to ${destination.title}'
            : 'Could not forward this message.',
      );
    }
  }

  void _options(List<Message> run, Rect? Function() at) {
    final m = run.last;
    final talk = chat.open && !m.isLine;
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
        if (_store.canEdit(chat, m))
          MessageAction(Icons.edit_outlined, 'Edit', () => _edit(m)),
        if (_store.canForward(chat, m))
          MessageAction(Icons.forward_outlined, 'Forward', () => _forward(m)),
        if (m.kind == MsgKind.text && !m.blurred)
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
    if (chat.group != null) {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(builder: (_) => GroupPage(chat)),
      );
      return;
    }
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
          both && chat.group != null
              ? 'Copies that somebody already saved will remain.'
              : both
              ? 'Copies that they already saved will remain.'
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
                chat.group != null ? 'Delete for everyone' : 'Delete for both',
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
      shared: chat.direct,
    );
    if (i != null) _store.setTheme(chat, i);
  }

  @override
  Widget build(BuildContext context) {
    StoreScope.of(context); // rebuild when messages change
    final wallpaper = chatThemeFor(chat.theme, context.skin);
    final skin = wallpaper.skin ?? context.skin;
    final page = wallpaper.page ?? [skin.page, skin.page];
    final kit = skin.kit;
    final runs = messageRuns(chat.messages, merge: chat.mergeNudges);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: skin.bars.clear,
      child: Theme(
        data: buildTheme(skin),
        child: Builder(
          builder: (context) => Scaffold(
            backgroundColor: page.last,
            body: kit.chatPage(
              context,
              Column(
                children: [
                  kit.chatHeader(
                    context,
                    Row(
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
                        if (Phone.android && chat.open && !chat.isDemo)
                          IconButton(
                            tooltip: 'Send a file',
                            icon: Icon(
                              Icons.attach_file,
                              color: skin.onBackdrop,
                            ),
                            onPressed: _attach,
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
                  if (chat.open && !chat.isDemo) _ChatIdentity(chat),
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onDoubleTap: chat.open ? _nudge : null,
                          child: AnimatedBuilder(
                            animation: _shake,
                            builder: (_, child) => Transform.translate(
                              offset: Offset(
                                sin(_shake.value * pi * 4) *
                                    3 *
                                    (1 - _shake.value),
                                0,
                              ),
                              child: child,
                            ),
                            child: chatWall(
                              wall: page,
                              art: wallpaper.painter(skin),
                              child: chat.messages.isEmpty
                                  ? _NoMessages(chat)
                                  : _messages(runs, skin),
                            ),
                          ),
                        ),
                        const NudgeFightHearts(),
                        if (_late() case final late when late.isNotEmpty)
                          Positioned(
                            top: 8,
                            left: 12,
                            right: 12,
                            child: Center(
                              child: FilledButton.icon(
                                onPressed: () => _showLate(late.first),
                                icon: const Icon(Icons.arrow_upward_rounded),
                                label: Text(
                                  late.length == 1
                                      ? 'A message came late'
                                      : '${late.length} messages came late',
                                ),
                              ),
                            ),
                          ),
                        if (_highlight != null)
                          Positioned(
                            bottom: 8,
                            right: 12,
                            child: IconButton.filled(
                              tooltip: 'Latest messages',
                              onPressed: () =>
                                  setState(() => _highlight = null),
                              icon: const Icon(Icons.arrow_downward_rounded),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (_store.isTyping(chat)) const TypingHearts(),
                  if (_answering case final m? when chat.open)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 4, 0),
                      child: Row(
                        children: [
                          Icon(Icons.reply_rounded, color: skin.accent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Quote(m, chat, onTap: () => _showLate(m)),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Do not reply',
                            onPressed: () => setState(() => _answering = null),
                            icon: CuteIcon(
                              Cute.close,
                              size: 20,
                              color: skin.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (chat.broken && chat.direct && !chat.request)
                    _Broken(chat, tight: _tray),
                  if (chat.request)
                    _Request(chat)
                  else if (!chat.open)
                    NotInGroup(chat)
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
                  if (_tray && chat.open)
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
        ),
      ),
    );
  }

  /// Where your messages began to go through Tor, and where they stopped, by
  /// the place in [runs]. One past the end when it is for the next message.
  Map<int, bool> _ways(List<List<Message>> runs) {
    // The sample friends are only on this phone.
    final on = _store.profile.hideAddress && !chat.isDemo;
    final ways = <int, bool>{};
    var before = false;
    for (final (i, run) in runs.indexed) {
      final m = run.last;
      if (!m.mine || m.isLine) continue;
      // One that still waits goes the way that is chosen now.
      final tor = m.tor ?? (!m.sent && on);
      if (tor != before) ways[i] = before = tor;
    }
    if (on && !before && chat.open) ways[runs.length] = true;
    return ways;
  }

  Widget _messages(List<List<Message>> runs, Skin skin) {
    final ways = _ways(runs);
    Widget bubble(int index) {
      final run = runs[index];
      final m = run.last;
      final item = SwipeToReply(
        // Stays when the run grows.
        key: ValueKey(run.first.id),
        onReply: !chat.open || m.isLine ? null : () => _answer(m),
        child: _Bubble(
          m,
          chat,
          count: run.length,
          named:
              chat.group != null &&
              !m.mine &&
              !m.isLine &&
              switch (index) {
                0 => true,
                _ => switch (runs[index - 1].last) {
                  final before => before.from != m.from || before.isLine,
                },
              },
          onQuote: _showLate,
          onSticker: _canSave(m) ? () => _previewSticker(m) : null,
          onLongPress: (at) => _options(run, at),
          onLove: !chat.open || m.isLine
              ? null
              // Nudging on does not stop where
              // the last nudge landed.
              : m.kind == MsgKind.nudge
              ? _nudge
              : () => _love(m),
        ),
      );
      return switch (ways[index]) {
        final on? => Column(
          key: item.key,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TorLine(on: on),
            item,
          ],
        ),
        null => item,
      };
    }

    final next = ways[runs.length] == true ? 1 : 0;

    final hit = _highlight == null
        ? -1
        : runs.indexWhere((r) => r.first.id == _highlight);
    const padding = EdgeInsets.symmetric(horizontal: 14, vertical: 10);
    if (hit < 0) {
      return ListView.builder(
        reverse: true,
        padding: padding,
        itemCount: next + runs.length + (chat.life > 0 ? 1 : 0),
        itemBuilder: (_, i) => i < next
            ? const TorLine(on: true)
            : i == next + runs.length
            ? LifetimeNote(chat)
            : bubble(next + runs.length - 1 - i),
      );
    }
    // Anchor the match without estimating heights for stickers or long text.
    const center = ValueKey('match');
    return Padding(
      padding: padding,
      child: CustomScrollView(
        key: ValueKey((_highlight, _jump)),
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
    _ when m.blurred => '',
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
                      chat.author(m),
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
    final requests = chat.group?.requests.length ?? 0;
    return Semantics(
      button: onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Row(
          children: [
            Stack(
              children: [
                ChatPicture(chat, size: 44),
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
                    style: context.skin.rowTitle.copyWith(
                      color: context.skin.onBackdrop,
                      // Other lettering would be thickened by the phone.
                      fontWeight: context.skin.kit is BubbleKit
                          ? FontWeight.w700
                          : null,
                    ),
                  ),
                  Text(
                    chat.isDemo
                        ? 'Sample chat'
                        : requests > 0
                        ? requests == 1
                              ? '1 join request'
                              : '$requests join requests'
                        : chat.group != null &&
                              store.online &&
                              store.isTyping(chat)
                        ? 'Someone is typing…'
                        : chat.group != null && store.online
                        ? chat.open
                              ? peopleText(chat.group!.people.length)
                              : 'Group'
                        : chat.request
                        ? 'ID ${shortId(chat.id)}'
                        : chat.direct &&
                              store.transport?.settled(chat.id) == false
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
                        : Road.blocked || Road.stuck
                        ? 'Offline: Tor cannot get through'
                        : Road.hidden && !Road.up
                        ? 'Connecting through Tor…'
                        : 'Offline, sends when connected',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.skin.kit
                        .rowTime(context.skin)
                        .copyWith(
                          color: context.skin.onBackdrop.withValues(alpha: .9),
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
/// Things arrive that this chat cannot open.
class _Broken extends StatelessWidget {
  final Chat chat;
  final bool tight;
  const _Broken(this.chat, {required this.tight});

  @override
  Widget build(BuildContext context) => _Notice(
    title: 'This chat no longer fits',
    text:
        'Something came for this chat that could not be opened. Somebody may '
        'have a copy of your phone or theirs. Ask ${chat.title} in another '
        'way, and start again with a new link.',
    color: const Color(0xFFE5203B),
    tight: tight,
    actions: {
      'Keep this chat': () => StoreScope.read(context).trustAgain(chat),
      'New link': () => showAddFriend(context),
    },
  );
}

/// Something to decide, above the field to write in.
class _Notice extends StatelessWidget {
  final String title, text;
  final Color color;
  final Map<String, VoidCallback> actions;

  /// The tray is open below it.
  final bool tight;
  const _Notice({
    required this.title,
    required this.text,
    required this.color,
    required this.actions,
    required this.tight,
  });

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Material(
        color: skin.card,
        shape: RoundedRectangleBorder(
          borderRadius: skin.round(20),
          side: BorderSide(color: color, width: 1.5),
        ),
        child: ConstrainedBox(
          // With large letters or the keyboard open there is little room.
          constraints: BoxConstraints(
            maxHeight:
                (MediaQuery.sizeOf(context).height -
                    MediaQuery.viewInsetsOf(context).bottom) *
                (tight ? .24 : .36),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: skin.rowTitle),
                const SizedBox(height: 2),
                Text(text, style: skin.rowNote),
                Align(
                  alignment: Alignment.centerRight,
                  child: OverflowBar(
                    overflowAlignment: OverflowBarAlignment.end,
                    children: [
                      for (final MapEntry(:key, :value) in actions.entries)
                        TextButton(onPressed: value, child: Text(key)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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
        borderRadius: context.skin.round(18),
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
    final color = m.mine || skin.kit is! BubbleKit
        ? skin.accent
        : const Color(0xFFFF5C8A);
    // More nudges, a bigger one, up to a point.
    final size = 62 + 6.0 * min(4, log(count) / ln10 * 2);
    final mark = skin.kit.nudge(context, mine: m.mine, size: size);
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
                        color: skin.isLight ? color : skin.ink,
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
                            borderRadius: context.skin.round(16),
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
                      style: skin.kit.stickerButton(skin),
                      icon: CuteIcon(
                        trayOpen ? Cute.keyboard : Cute.sticker,
                        size: 28,
                        color: skin.kit.stickerInk(skin),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: skin.kit.field(
                        context,
                        Row(
                          children: [
                            if (store.profile.hideAddress) const TorShield(),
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
                                      // One emoji can be many letters.
                                      TextInputFormatter.withFunction(
                                        (old, now) =>
                                            fitsPacket(now.text) ? now : old,
                                      ),
                                    ],
                                    textCapitalization:
                                        TextCapitalization.sentences,
                                    style: skin.kit.message(skin, mine: false),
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

Future<void> _history(
  BuildContext context,
  Chat chat,
  Message m,
) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  useSafeArea: true,
  builder: (sheet) {
    StoreScope.of(sheet);
    if (chat.sealed || !chat.messages.contains(m) || m.blurred) {
      return const SafeArea(
        child: ListTile(title: Text('Message no longer available')),
      );
    }
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        children: [
          Text('Edit history', style: Theme.of(sheet).textTheme.titleLarge),
          for (final e in m.edits.reversed) ...[
            const Divider(),
            Text(
              '${e == m.edits.last ? "Current" : "Edit ${e.version}"} · ${clock(m.at.add(Duration(milliseconds: e.elapsed)))}',
              style: sheet.skin.rowNote,
            ),
            Text(e.text),
          ],
          const Divider(),
          Text('Original · ${clock(m.at)}', style: sheet.skin.rowNote),
          Text(m.original),
        ],
      ),
    );
  },
);

class _Bubble extends StatelessWidget {
  final Message m;
  final Chat chat;

  /// How many nudges this one stands for.
  final int count;

  /// Where the message is on the screen.
  final ValueChanged<Rect? Function()> onLongPress;
  final VoidCallback? onLove, onSticker;
  final ValueChanged<Message> onQuote;

  /// Says who wrote it: the first of several from somebody in a group.
  final bool named;
  const _Bubble(
    this.m,
    this.chat, {
    this.count = 1,
    this.named = false,
    required this.onLongPress,
    required this.onLove,
    required this.onQuote,
    required this.onSticker,
  });

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final text = m.kind == MsgKind.text;
    final gif = text ? GiphyLink.find(m.body) : null;
    final video = text ? VideoLink.find(m.body) : null;
    final big = text && isBigEmoji(m.body);
    final visual = switch (m.kind) {
      MsgKind.sticker ||
      MsgKind.named ||
      MsgKind.added ||
      MsgKind.words => true,
      MsgKind.text => big || gif != null || video != null,
      _ => false,
    };
    final voice = m.kind == MsgKind.voice ? Voice.parse(m.body) : null;
    final bubble =
        m.kind == MsgKind.document ||
        voice != null ||
        text && video == null && gif == null && !big;
    final parent = m.reply == null ? null : chat.message(m.reply!);
    final quote = m.reply == null
        ? null
        : Quote(
            parent,
            chat,
            onTap: parent == null ? null : () => onQuote(parent),
            onColor: bubble && m.mine,
          );
    // A bubble may have other colours than the page around it.
    Widget time(Skin skin) {
      final faint = m.mine && bubble
          ? skin.onStrong.withValues(alpha: .9)
          : skin.muted;
      // Another colour once it is seen: easy to tell apart on every theme.
      final seen = bubble ? skin.seen : skin.accent;
      final small = skin.kit.rowTime(skin);
      final style = small.copyWith(
        color: faint,
        fontSize: small.fontSize! * .96,
      );
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (m.doubt != null)
            Flexible(child: Text('Not confirmed yet · ', style: style)),
          if (m.tor ?? false) ...[
            CuteIcon(
              Cute.shield,
              size: 13,
              color: faint,
              filled: true,
              semanticLabel: 'Sent through Tor',
            ),
            const SizedBox(width: 3),
          ],
          if (m.edits.isNotEmpty && !m.blurred)
            Semantics(
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _history(context, chat, m),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(2, 4, 6, 4),
                  child: Text(
                    'Edited',
                    style: style.copyWith(
                      decoration: TextDecoration.underline,
                      decorationColor: faint,
                    ),
                  ),
                ),
              ),
            ),
          Text(clock(m.at), style: style),
          if (m.mine && !chat.isDemo) ...[
            const SizedBox(width: 4),
            if (identical(m, chat.lastRead)) ...[
              Flexible(
                child: Text(
                  chat.group == null ? 'Seen' : 'Seen by someone',
                  style: style.copyWith(
                    color: seen,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 3),
            ] else if (!m.read && identical(m, chat.lastDelivered)) ...[
              Flexible(
                child: Text(
                  chat.group == null ? 'Delivered' : 'Delivered to someone',
                  style: style,
                ),
              ),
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
    }

    if (m.kind == MsgKind.event) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 20),
        child: Text(
          m.body,
          textAlign: TextAlign.center,
          style: TextStyle(color: skin.muted, fontSize: 14),
        ),
      );
    }
    if (m.kind == MsgKind.hello) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(
          m.mine
              ? 'You added ${chat.name}'
              : '${chat.name} opened your invite'
                    ' · ${agoText(m.at, DateTime.now())}',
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
                borderRadius: skin.round(26),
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
                      themeChange
                          ? themeLine(
                              m,
                              chat,
                              name: localThemeName(m.body, skin),
                            )
                          : nickLine(m, chat),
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
    Widget words(Skin skin) => Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 10,
      children: [
        if (m.kind == MsgKind.document)
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: m.mine ? skin.onStrong : skin.ink,
            ),
            icon: const Icon(Icons.save_alt),
            label: Text(
              DocumentRef.parse(m.body)!.name,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            onPressed: () async {
              final ref = DocumentRef.parse(m.body)!;
              final bytes = await StoreScope.read(context).files
                  ?.read(m.id, ref.parts);
              if (!context.mounted) return;
              if (bytes == null || !ref.matches(bytes)) {
                return toast(context, 'File incomplete or unavailable');
              }
              final saved = await Phone.saveDocument(ref.name, bytes);
              if (context.mounted && saved != null) {
                toast(context, saved ? 'File saved' : 'Could not save file');
              }
            },
          )
        else if (voice != null)
          VoiceTile(m.id, voice, mine: m.mine)
        else
          LinkText(m.body, style: skin.kit.message(skin, mine: m.mine)),
        time(skin),
      ],
    );
    final Widget body = switch (m.kind) {
      // Stickers stand on the wallpaper by themselves, big and bubble-free.
      MsgKind.sticker => StickerView(m.body, size: 150, play: true),
      MsgKind.added => AddedSticker(m.body, size: 160, play: true),
      MsgKind.invited => GroupCard(m, chat),
      MsgKind.event => const SizedBox.shrink(),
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
      MsgKind.document || MsgKind.text || MsgKind.voice => ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * .76,
        ),
        child: skin.kit.bubble(
          context,
          mine: m.mine,
          child: Builder(
            builder: (inside) => quote == null
                ? words(inside.skin)
                : IntrinsicWidth(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        quote,
                        const SizedBox(height: 6),
                        words(inside.skin),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    };
    final reacted =
        m.myReaction != null ||
        m.theirReaction != null ||
        m.reactions.isNotEmpty;
    final name = Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 2),
      child: Text(
        chat.author(m),
        style: skin.kit
            .rowTime(skin)
            .copyWith(color: skin.accent, fontWeight: FontWeight.w700),
      ),
    );
    Widget withName(Widget body) => named
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [name, body],
          )
        : body;
    // On the corner that has no time on it.
    final chipLeft = bubble || m.mine;
    final message = Builder(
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
                ? withName(body)
                : Column(
                    crossAxisAlignment: m.mine
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    children: [
                      if (named) name,
                      if (quote != null) quote,
                      if (visual && m.blurred) _blurred(skin, body) else body,
                      if (!visual) time(skin),
                    ],
                  ),
            Positioned.fill(child: HeartBurst(m.id)),
            if (reacted)
              Positioned(
                bottom: bubble ? -17 : -6,
                left: chipLeft ? 10 : null,
                right: chipLeft ? null : 4,
                child: ReactionChip(
                  m.myReaction,
                  m.theirReaction,
                  all: m.reactions.values,
                ),
              ),
          ],
        ),
      ),
    );
    final side = m.mine ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    return Padding(
      padding: EdgeInsets.only(top: 4, bottom: reacted ? 20 : 4),
      child: Align(
        alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
        child: !visual
            ? message
            : Column(
                crossAxisAlignment: side,
                mainAxisSize: MainAxisSize.min,
                children: [
                  message,
                  // Keep the control outside the sticker's tap and reaction gestures.
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (m.mine) _blurButton(context),
                      Flexible(child: time(skin)),
                      if (!m.mine) _blurButton(context),
                    ],
                  ),
                ],
              ),
      ),
    );
  }

  Widget _blurButton(BuildContext context) {
    void toggle() => StoreScope.read(context).toggleBlur(m);
    return SizedBox.square(
      dimension: 44,
      // A quick second tap here must never send a nudge to the chat.
      child: GestureDetector(
        excludeFromSemantics: true,
        onDoubleTap: toggle,
        child: IconButton(
          tooltip: m.blurred ? 'Unblur this message' : 'Blur this message',
          iconSize: 17,
          color: m.blurred ? context.skin.accent : context.skin.muted,
          icon: Icon(
            m.blurred ? Icons.visibility_outlined : Icons.grid_view_rounded,
          ),
          onPressed: toggle,
        ),
      ),
    );
  }

  Widget _blurred(Skin skin, Widget body) => Semantics(
    label: 'Blurred message',
    excludeSemantics: true,
    child: IgnorePointer(
      child: TickerMode(
        enabled: false,
        child: ClipRRect(
          borderRadius: skin.round(16),
          child: CustomPaint(
            painter: chatThemeFor(chat.theme, skin).cover(skin, m.id),
            // Preserve the exact size without painting the original underneath.
            child: Opacity(opacity: 0, child: body),
          ),
        ),
      ),
    ),
  );
}
