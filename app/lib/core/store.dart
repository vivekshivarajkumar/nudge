import 'protocol.dart';
import '../stickers/pack_tab.dart' show PackTab;
import '../stickers/tray_history.dart';

import 'dart:io' show Directory, IOException;

import '../stickers/sticker_data.dart'
    show Sticker, StickerPack, packs, friendsPack, builtInPacks;
import '../stickers/classic_edit.dart';
import 'phone.dart';
import '../text/cute_names.dart';
import '../stickers/added.dart';
import '../stickers/catalog.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data' show BytesBuilder;

import 'package:flutter/foundation.dart';
import 'package:crypto/crypto.dart' show Hmac, sha256;
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart'
    show ClearParameters, PreferencesFilter;

import '../emoji/emoji_art.dart';
import '../stickers/emoji_page.dart' show isOnlyEmoji;
import 'ageing.dart';
import 'alerts.dart';
import 'chat_server.dart';
import 'crypto.dart';
import 'updates.dart';
import '../chats/nudge_fight.dart';
import '../chats/chat_themes.dart' show chatThemes;
import '../looks/all_looks.dart';
import '../looks/look_kit.dart';
import '../stickers/sticker_voice.dart';
import '../voice/voice.dart';
import '../voice/voice_player.dart';
import '../faces/face.dart';
import '../text/fun_names.dart';
import '../faces/photo.dart';
import 'files.dart';
import 'groups.dart';
import 'haptics.dart';
import 'identity.dart';
import 'battery.dart';
import 'chat_log.dart';
import 'models.dart';
import 'road.dart';
import 'sound.dart';
import 'theme.dart';
import 'tor.dart';
import 'transport.dart';
import 'vault.dart';

part 'store_groups.dart';
part 'store_activity.dart';
part 'store_messages.dart';

enum FreshStep { artwork, keys, chats, files, finishing }

class Store extends ChangeNotifier {
  final SharedPreferences _prefs;
  final Account account;

  /// Null when this build has no server.
  /// Null until you have signed in.
  ChatTransport? transport;

  /// Makes the connection to a server. Null in tests without one.
  ChatTransport Function(ChatServer server)? dial;
  ChatServer? server;
  late final DemoReplies _demo = DemoReplies(_deliver);
  final Sounds sounds = Sounds();

  Profile profile = Profile();
  List<Chat> _chats = [];
  final _blocked = <String>{};

  /// What the blocked people were called, for the list in Profile.
  final _blockedNames = <String, String>{};

  /// Blocked in a hidden chat, so the list has them only while that is open.
  final _blockedHidden = <String>{};
  List<(String id, String name)> get blockedPeople => [
    for (final id in _blocked)
      if (hiddenOpen || !_blockedHidden.contains(id))
        (id, _blockedNames[id] ?? newFriend),
  ];
  bool hiddenOpen = false;
  String? openChatId;

  /// Null when the build has no release key.
  Updates? updates;

  /// Voice messages. Null in tests that have no folder.
  Files? get files => _files;
  Files? _files;
  set files(Files? to) => _files = to?..vault = () => _vault;
  final player = VoicePlayer();

  /// Set on a real phone; tests run without notifications.
  Alerts? alerts;

  /// Deletes what has had its time. Before anything is shown, and then every
  /// minute.
  Future<void> startAgeing() async {
    await expire();
    _minutes?.cancel();
    if (!_over) {
      _minutes = Timer.periodic(const Duration(minutes: 1), (_) => expire());
    }
  }

  Timer? _minutes;
  late final _ageing = Ageing(_prefs);
  int? _saved;

  /// What the app costs, for whoever wants to share that.
  BatteryLog? battery;

  Future<void> expire() async {
    final now = await _ageing.tick();
    if (_over) return;
    // It goes on from the last time it was saved, so once an hour will do.
    if ((now - (_saved ?? 0)).abs() >= 3600000) {
      _saved = now;
      await _ageing.save();
    }
    if (transport case final t?) {
      // Android may have started the app without anybody looking.
      if (_away) t.rest();
      battery?.front(!_away);
      unawaited(battery?.tick(t.effort));
    }
    if (_emptying) return; // looks again when it is done
    unawaited(_renewKeys());
    final gaps = _sayMissing();
    if (_dropOld(now) || gaps) await _commit();
  }

  /// Whether anything went. Hidden chats have to be open for it.
  bool _dropOld(int now) {
    var any = false;
    for (final c in _chats) {
      // What never left stays, with its clock, until it does.
      final old = c.messages
          .where((m) => (m.ends ?? now + 1) <= now && (!m.mine || m.sent))
          .toSet();
      if (old.isEmpty) continue;
      any = true;
      final theirs = c.messages.reversed.where(
        (m) => !m.mine && !m.kind.localOnly,
      );
      if (old.contains(theirs.firstOrNull)) alerts?.clear(c.id);
      c.unread -= c.news.where(old.contains).length;
      final last = c.messages.where((m) => !m.isLine).lastOrNull;
      if (last != null) {
        c
          ..lastMine = last.mine
          ..lastAt = last.at;
      }
      c.messages.removeWhere(old.contains);
      c.group?.outbox.removeWhere(
        (o) => o.words == null && old.any((m) => m.id == o.id),
      );
      for (final m in old) {
        _forgetFile(m);
      }
    }
    if (any) {
      // Not only out of the list, but out of the file.
      log.tidyNext();
      _secret?.tidyNext();
      if (!_chats.any((c) => c.hidden && c.unread > 0)) alerts?.clearSecret();
    }
    return any;
  }

  /// Goes up when the mascot should bounce.
  final bellRings = ValueNotifier(0);

  /// Goes up when a nudge arrives in the open chat.
  final nudges = ValueNotifier(0);

  /// Goes up when a nudge fight ends in the open chat.
  final nudgeFights = ValueNotifier(0);

  /// The message hearts should fly out of, and since when.
  final hearts = ValueNotifier<(String, DateTime)?>(null);
  void heart(Message m) => hearts.value = (m.id, DateTime.now());

  /// Every friend and every group knows this phone by another ID.
  bool isMine(String id) => transport?.isMine(id) ?? false;

  /// The identity that a friend knows this phone by.
  Account mine(Chat c) => transport?.mine(c.id) ?? account;

  /// Where everything is kept.
  final ChatLog log;

  /// [samples] adds made-up friends, for tests only.
  Store(
    this._prefs,
    this.account, {
    this.transport,
    required this.log,
    bool samples = false,
  }) {
    _vault = Vault.load(account, _prefs, log.dir);
    final j = log.saved ?? _fromOldApp();
    if (j == null) {
      if (samples) _chats = _samples();
    } else {
      _old = j['system'] != _system;
      profile = Profile.fromJson(j['profile']);
      _chats = [
        for (final c in j['chats'])
          if (samples || !'${c['id']}'.startsWith('demo-')) Chat.fromJson(c),
      ];
      if (j['hiddenVault'] case final String sealed) {
        final records =
            jsonDecode(account.openLocal(sealed, hidden: true)) as List;
        _chats.addAll(records.map((c) => Chat.fromJson(c)..hidden = true));
      }
      for (final s in j['secret'] ?? const []) {
        // Hiding it was cut short: the whole one is still the right one.
        if (_chats.any((c) => c.id == s['id'])) continue;
        _chats.add(Chat.outside(s)..sealed = _vault != null);
      }
      _secretFiles = Set<String>.from(j['secretFiles'] ?? []);
      trayHistory.restore(j['trayHistory'], profile.emojis);
      profile.emojis = [];
      _identityOrder = List<String>.from(j['identityOrder'] ?? []);
      packOrder = List<String>.from(j['packOrder'] ?? []);
      favorites = Set<String>.from(j['favoritePacks'] ?? []);
      unpinned = Set<String>.from(j['unpinned'] ?? []);
      hiddenPacks = Set<String>.from(j['hiddenPacks'] ?? []);
      for (final MapEntry(:key, :value) in Map<String, dynamic>.from(
        j['classicEdits'] ?? {},
      ).entries) {
        classicEdits[key] = ClassicEdit.fromJson(value);
      }
      myStickers = [
        for (final p in j['mine'] ?? const []) AddedPack.fromJson(p),
      ];
      _blocked.addAll([...?(j['blocked'] as List?)?.cast<String>()]);
      _blockedNames.addAll(
        Map<String, String>.from(j['blockedNames'] ?? const {}),
      );
      _blockedHidden.addAll([...?(j['blockedHidden'] as List?)?.cast()]);
    }
    sounds.enabled = profile.sounds;
    Haptics.enabled = profile.vibration;
    _listen();
  }

  void _listen() {
    transport
      ?..onMessage = _receive
      ..onNote = _noted
      ..onPart = _parted
      ..canSendPart = _canSendPart
      ..onStored = _stored
      ..onWay = _went
      ..onReady = _sendWaiting
      ..retryPeer = _sendWaiting
      ..isBlocked = _blocked.contains
      ..isFriend = _isFriend
      ..onKnock = _knocks
      ..onDead = _deadLink
      ..onLive = (me, note) {
        final c = _groupAs(me);
        if (c != null) _activity(c, note);
      }
      ..onGroup = _grouped
      ..onCertain = _certain
      ..onAnswered = _groupAnswered
      ..onSetupChanged = notifyListeners
      ..onUnfit = _unfit
      ..onStale = _askKey
      ..online.addListener(_onlineChanged)
      ..onlyGroups({for (final c in _groups) c.id})
      ..start();
  }

  bool _isFriend(String id) =>
      _chats.any((c) => c.id == id && !c.request) || _fellows.contains(id);

  /// Since when a member sees another group than this phone.
  final _differ = <String, DateTime>{};

  /// When the owner was last asked which key waits for a member.
  final _askedKey = <String, DateTime>{};

  /// What was last said about it, and when.
  final _told = <String, (String, DateTime)>{};

  /// How long two phones may see different groups. Mostly it is only news that
  /// has not come to one of them yet.
  @visibleForTesting
  static var agreeWithin = const Duration(minutes: 1);

  void _hangUp() {
    transport?.online.removeListener(_onlineChanged);
    transport?.dispose();
    transport = null;
  }

  void connect(ChatServer to) {
    _hangUp();
    server = to;
    transport = dial?.call(to);
    _listen();
    // Only now can file cleanup see photos referenced by saved aliases.
    if (transport != null && !_tidied) {
      _tidied = true;
      tidyFiles();
    }
    // The phone died before the mailbox of a new friend was saved. Without
    // this the chat would wait for them for ever.
    for (final c in _chats.where((c) => c.direct && !c.request).toList()) {
      if (transport?.reaches(c.id) != false) continue;
      if (!c.messages.any((m) => m.body == GroupStore._dead)) {
        _deadLink('', c.id);
      }
    }
    notifyListeners();
  }

  /// Goes up when chats from before can no longer be used.
  static const _system = 5;
  var _old = false;

  /// This phone has chats of a system that nobody speaks any more. They wait
  /// for [beginAgain], and nobody is contacted until then.
  bool get mustBeginAgain => _old && onboarded;

  /// Settings that stay. All else in there were keys of the old chats.
  static const _staying = {'server', 'ageing', 'pattern', 'tries', Vault.saved};

  /// Deletes the chats and friends from before. When the phone dies halfway,
  /// [mustBeginAgain] is still true and it can be done once more.
  Future<void> beginAgain({ValueChanged<FreshStep>? onStep}) => _move(() async {
    if (!_old) return;
    onStep?.call(FreshStep.artwork);
    final gone = {
      ..._secretFiles,
      for (final c in _chats) ...[
        ?PhotoRef.parse(c.face)?.file,
        for (final m in c.messages) ?m.file?.$1,
      ],
    };
    await _keepPersonalArt(gone);
    onStep?.call(FreshStep.keys);
    await _forgetOldKeys();
    onStep?.call(FreshStep.chats);
    await _vault?.clear();
    await log.dropUnreadable();
    // For everybody, whatever was there before. They read it on that screen.
    profile.activity.clear();
    profile.defaultHours = 24;
    if (Tor.here) profile.hideAddress = true;
    _chats.clear();
    _recentNames.clear();
    _blocked.clear();
    _blockedNames.clear();
    _blockedHidden.clear();
    _secretFiles = {};
    // Only now, and together with the empty list: this is what counts.
    _old = false;
    log.tidyNext();
    try {
      await _commit();
    } catch (_) {
      _old = true;
      rethrow;
    }
    onStep?.call(FreshStep.files);
    await files?.removeMany(gone.difference(_filesInUse));
    onStep?.call(FreshStep.finishing);
    // The chat log has already committed. A slow notification service must
    // not leave the confirmation button disabled forever.
    try {
      await alerts?.clearAll().timeout(const Duration(seconds: 3));
    } on Exception {
      // A notification failure cannot undo a completed reset.
    }
  });

  // Each individual remove on Android rewrites the preferences file. The
  // legacy Flutter store can remove just these keys in one transaction.
  Future<void> _forgetOldKeys() async {
    final obsolete = _prefs.getKeys().difference(_staying);
    if (obsolete.isEmpty) return;
    const prefix = 'flutter.';
    final filter = PreferencesFilter(
      prefix: prefix,
      allowList: {for (final key in obsolete) '$prefix$key'},
    );
    try {
      final ok = await SharedPreferencesStorePlatform.instance
          .clearWithParameters(ClearParameters(filter: filter));
      if (!ok) throw StateError('Could not remove old keys');
      await _prefs.reload();
    } on UnimplementedError {
      for (final key in obsolete) {
        if (!await _prefs.remove(key)) {
          throw StateError('Could not remove old key');
        }
      }
    }
    if (_prefs.getKeys().any(obsolete.contains)) {
      throw StateError('Old keys remain');
    }
  }

  // The reset keeps the user's own art. Save it in fresh files when the
  // packet size changes. Retire originals only after the new profile commits.
  Future<void> _keepPersonalArt(Set<String> gone) async {
    final storage = files;
    if (storage == null) return;
    Future<(String, int)?> save(String id, int count, int limit) async {
      if (!Files.isId(id) || count < 2 || count > 20) return null;
      final bytes = BytesBuilder(copy: false);
      for (var i = 0; i < count; i++) {
        final part = await storage.part(id, i);
        if (part == null ||
            part.isEmpty ||
            bytes.length + part.length > limit) {
          return null;
        }
        if (i == 0 && part.length == partSize) return null;
        bytes.add(part);
      }
      final fresh = newId();
      final n = await storage.save(fresh, bytes.takeBytes());
      gone.add(id);
      return (fresh, n);
    }

    final photo = PhotoRef.parse(profile.face);
    if (photo != null) {
      final kept = await save(photo.file, photo.parts, photoLimit);
      if (kept != null) profile.face = '${PhotoRef(kept.$1, kept.$2)}';
    }
    for (final pack in myStickers) {
      final items = pack.stickers;
      for (var i = 0; i < items.length; i++) {
        final fields = items[i].split('|');
        if (fields.length != 2) continue;
        final kept = await save(
          fields.first,
          int.tryParse(fields.last) ?? 0,
          mediaLimit,
        );
        if (kept != null) items[i] = '${AddedRef(kept.$1, kept.$2)}';
      }
    }
  }

  /// Where Tor keeps its files. Null in tests that have no folder.
  String? torFolder;
  Future<void> _road = Future.value();

  /// Goes through Tor from now on, or directly again. What is open is cut off
  /// first, and nothing goes out until the new way is there.
  Future<void> hideAddress(bool on) {
    _hangUp();
    saveProfile((p) => p.hideAddress = on);
    return takeRoad();
  }

  /// Goes online the way that was chosen.
  Future<void> takeRoad() {
    final hide = profile.hideAddress, folder = torFolder;
    if (folder == null) return Future.value();
    final ready = Road.hide(hide, folder);
    return _road = _road.then((_) async {
      await ready;
      if (_over || hide != profile.hideAddress) return;
      if (transport == null) goOnline();
      notifyListeners();
      if (hide) {
        unawaited(
          Road.arrive(
            slow: () {
              if (!_over) notifyListeners();
            },
          ).then((there) {
            if (there && !_over) notifyListeners();
          }),
        );
      }
    });
  }

  /// Connects to the server that was chosen, if there was one.
  void goOnline() {
    final saved = _prefs.getString('server');
    final to = saved == null ? ChatServer.main : ChatServer.parse(saved);
    if (!onboarded || mustBeginAgain || to == null) return;
    // It comes back here once nothing can go another way.
    if (profile.hideAddress && !Road.hidden) return unawaited(takeRoad());
    connect(to);
    syncPacks();
  }

  /// Remembers [to] and connects. One of your own has to answer first, so
  /// that a typing mistake does not leave you with an app that never connects.
  Future<bool> signIn(ChatServer to) async {
    connect(to);
    final line = transport;
    if (!to.isMain && line != null) {
      // The first time, Tor needs a moment to find its way.
      if (Road.hidden) {
        await Road.arrive().timeout(_torTime, onTimeout: () => false);
      }
      // Makes the first invite there, which only works with the right server.
      final ok = await line.freshInvite(toShow: true) != null;
      if (transport != line) return false;
      if (!ok) {
        _hangUp();
        server = null;
        return false;
      }
    }
    // Nudge's own is remembered as nothing, in case its address ever changes.
    await (to.isMain
        ? _prefs.remove('server')
        : _prefs.setString('server', to.host));
    return true;
  }

  static const _torTime = Duration(seconds: 90);

  var _over = false;

  /// Starts the app again after [logOut].
  Future<void> Function()? restart;

  /// Deletes this account and everything it has on this phone.
  Future<void> logOut() async {
    classics?.closed = true;
    _over = true;
    _minutes?.cancel();
    wentAway();
    _hangUp();
    await alerts?.clearAll();
    await Phone.stayConnected(false);
    await Account.forget(); // first: without it the rest cannot be read
    await _prefs.clear();
    await _secret?.close();
    await log.destroy();
    await files?.removeAll();
    await battery?.destroy();
    await restart?.call();
  }

  bool get online => transport?.online.value ?? false;

  /// What versions up to 1.3.7 saved, see [moveToLog].
  Map<String, dynamic>? _fromOldApp() {
    final sealed = _prefs.getString('state2');
    if (sealed == null) return jsonDecode(_prefs.getString('state') ?? 'null');
    try {
      return jsonDecode(account.openLocal(sealed));
    } catch (_) {
      // Another phone's backup. Keep the data, but start fresh.
      _prefs.setString('state_unreadable', sealed);
      return null;
    }
  }

  Skin get skin => kit.skin(look);

  /// The look in use.
  LookKit get kit => lookOf(profile.style, dark: dark);

  bool get dark => profile.darkMode;

  Look get look => looks[profile.look % looks.length];

  bool get onboarded => profile.name.isNotEmpty;

  List<Chat> get visibleChats => friends.where((c) => c.listed).toList();

  /// Also the ones whose chat was deleted. Hidden ones only in hidden mode.
  List<Chat> get friends {
    // What has disappeared still counts for the order.
    int t(Chat c) => max(
      max(
        c.last?.at.millisecondsSinceEpoch ?? 0,
        c.lastPlaced?.at.millisecondsSinceEpoch ?? 0,
      ),
      c.gone ? 0 : c.lastAt?.millisecondsSinceEpoch ?? 0,
    );
    return _chats.where((c) => hiddenOpen || !c.hidden).toList()..sort(
      (a, b) =>
          a.pinned != b.pinned ? (a.pinned ? -1 : 1) : t(b).compareTo(t(a)),
    );
  }

  void saveProfile(void Function(Profile p) edit) {
    final face = profile.face, previousName = profile.name;
    final shared = {
      for (final c in _chats)
        if (c.shares(Activity.lastSeen, profile)) c,
    };
    edit(profile);
    if (previousName.isNotEmpty &&
        (previousName != profile.name || face != profile.face)) {
      _identityChanged((
        localId: '',
        name: previousName,
        face: face,
      ), _profileIdentity);
    }
    for (final c in _chats) {
      _respectChoices(c, shared.contains(c));
    }
    if (profile.face != face) _forgetPhoto(face);
    sounds.enabled = profile.sounds;
    Haptics.enabled = profile.vibration;
    _commit();
  }

  /// Whether an invite can be used. One from a friend who is hidden right now
  /// counts as broken too, so that it cannot tell on them.
  bool takes(Invite invite) =>
      Invite.isValidId(invite.id) &&
      (hiddenOpen ||
          !_chats.any(
            (c) =>
                (c.id == invite.id || _cameBy(c, invite)) &&
                c.hidden &&
                !c.unhide,
          ));

  /// Somebody you know with the name of [c], who only asks to chat. Never a
  /// hidden friend while they are hidden.
  Chat? namesake(Chat c) => !c.request
      ? null
      : friends
            .where(
              (f) =>
                  !f.request &&
                  (looksLike(f.name, c.name) || looksLike(f.title, c.name)),
            )
            .firstOrNull;

  /// Adds a friend from an invite, or returns the chat they already have.
  /// Null when [takes] says no.
  Chat? addFriend(Invite invite, {SeenAs? as}) {
    if (!takes(invite)) return null;
    transport?.meet(invite, as: as);
    for (final c in _chats) {
      if (c.id != invite.id) continue;
      if (c.request) accept(c);
      _relist(c);
      _commit();
      return c;
    }
    _blocked.remove(invite.id);
    _blockedNames.remove(invite.id);
    _blockedHidden.remove(invite.id);
    transport?.locksChanged(invite.id);
    final c = _newChat(invite.id, newFriend);
    // Tells them who opened their invite, so they get you as well.
    final hello = Message(MsgKind.hello, '${c.life}', mine: true);
    _put(c, hello);
    _sendMessage(c, hello);
    _commit();
    return c;
  }

  /// For a link that works for one friend. Null when there is no connection to
  /// make one with.
  Future<Invite?> newInvite({
    bool toShow = false,
    SeenAs? as,
    bool Function()? cancelled,
  }) async {
    final hidden = profile.hideAddress;
    if (hidden) {
      // First use after setup can precede both the transport and Tor. Don't
      // spend the invite's relay timeout waiting for the tunnel to start.
      final clock = Stopwatch()..start();
      var route = _road;
      bool stale() =>
          _over ||
          _road != route ||
          !profile.hideAddress ||
          cancelled?.call() == true;
      try {
        await route.timeout(_torTime);
        if (!stale() && Road.blocked) {
          route = takeRoad();
          await route.timeout(_torTime - clock.elapsed);
        }
      } on TimeoutException {
        return null;
      }
      while (!Road.up) {
        if (stale() ||
            !Road.hidden ||
            Road.blocked ||
            clock.elapsed >= _torTime) {
          return null;
        }
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      if (stale() || !Road.hidden) return null;
    }
    final line = transport;
    if (line == null || cancelled?.call() == true) return null;
    final made = await line.freshInvite(toShow: toShow, as: as);
    if (line != transport || hidden != profile.hideAddress) return null;
    return made?.on(server?.host);
  }

  /// The name and picture you chose for this chat. Null when they get those in
  /// Profile.
  SeenAs? seenAs(Chat c) => transport?.seenAs(c.id);
  SeenAs get _profileIdentity =>
      (localId: '', name: profile.name, face: profile.face);

  /// Local presentation only. Keep the profile distinct from an explicit
  /// alias, even if someone chose the same name and picture.
  ({SeenAs person, bool alias})? displayedIdentity(Chat c) {
    final line = transport;
    if (line == null ||
        c.request ||
        c.isDemo ||
        c.sealed ||
        c.hidden && !hiddenOpen ||
        c.group?.isIn == false ||
        c.direct && !line.reaches(c.id)) {
      return null;
    }
    final alias = seenAs(c);
    return (person: alias ?? _profileIdentity, alias: alias != null);
  }

  /// Only an explicit selection reuses an alias. Never infer this from a
  /// name, picture, or another person's mailbox.
  Map<SeenAs, List<Chat>> get identityChats {
    final result = <SeenAs, List<Chat>>{};
    for (final chat in friends) {
      // An invite can be claimed before we review the request. Keep the
      // local choice available without listing the unaccepted contact.
      if (chat.request && chat.direct && !chat.sealed) {
        final alias = seenAs(chat);
        if (alias != null) result[alias] ??= [];
        continue;
      }
      final identity = displayedIdentity(chat);
      if (identity != null) (result[identity.person] ??= []).add(chat);
    }
    for (final pending in transport?.pendingIdentities ?? const <SeenAs>[]) {
      result[pending] ??= [];
    }
    return result;
  }

  // Local display order only. Never use this list to discover identities.
  List<String> _identityOrder = [];

  List<SeenAs> orderedIdentities(Iterable<SeenAs> visible) {
    final rank = {for (final (i, id) in _identityOrder.indexed) id: i};
    return visible.toList()..sort((a, b) {
      final order = (rank[a.localId] ?? rank.length).compareTo(
        rank[b.localId] ?? rank.length,
      );
      if (order != 0) return order;
      final name = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return name != 0 ? name : a.localId.compareTo(b.localId);
    });
  }

  void arrangeIdentities(List<String> ids) {
    _identityOrder = {...ids, ..._identityOrder}.toList();
    _commit();
  }

  final _recentNames = <String>{};
  final _recentFaces = <String>[];

  /// A roll always starts a new identity. Reserve hidden names without listing
  /// them in the picker, and avoid repeats while trying different suggestions.
  SeenAs randomIdentity(Random random, {SeenAs? current}) {
    final name = funName(
      random,
      excluding: {
        profile.name,
        ?current?.name,
        for (final c in _chats) ?seenAs(c)?.name,
        for (final pending in transport?.pendingIdentities ?? const <SeenAs>[])
          pending.name,
        ..._recentNames,
      },
    );
    _recentNames.add(name);
    if (_recentNames.length > 1024) _recentNames.remove(_recentNames.first);
    final face = randomFace(
      random,
      recent: [
        ?current?.face,
        ..._recentFaces,
        profile.face,
        ...?transport?.savedFaces,
      ],
    );
    _recentFaces.insert(0, face);
    if (_recentFaces.length == 10) _recentFaces.removeRange(1, 10);
    return (localId: newId(), name: name, face: face);
  }

  Future<bool> renameIdentity(SeenAs current, String raw) =>
      editIdentity(current, raw, current.face);

  Future<bool> editIdentity(SeenAs current, String raw, String face) async {
    final name = cleanName(raw);
    if (raw.trim().isEmpty || !isFace(face)) return false;
    final profileEdit = current.localId.isEmpty;
    if (profileEdit
        ? current != _profileIdentity
        : !identityChats.containsKey(current)) {
      return false;
    }
    final updated = (localId: current.localId, name: name, face: face);
    if (updated == current) return true;
    if (profileEdit) {
      saveProfile(
        (p) => p
          ..name = name
          ..face = face,
      );
      return true;
    }
    final line = transport;
    if (line == null ||
        !await line.updateAlias(current, updated) ||
        line != transport) {
      return false;
    }
    await _identityChanged(current, updated);
    if (face != current.face) _forgetPhoto(current.face);
    return true;
  }

  /// A cropped photo may have been replaced or cancelled before Save.
  void discardUnusedPhoto(String face) => _forgetPhoto(face);

  /// Deletes one of your identities with all that goes with it: its chats,
  /// requests, invites and blocked people, and it leaves its groups. The
  /// profile stays. So do chats that are hidden right now, as anything else
  /// would have to say that they are there.
  Future<bool> deleteIdentity(SeenAs me) => _alone(() async {
    final line = transport;
    if (line == null || me.localId.isEmpty || !identityChats.containsKey(me)) {
      return false;
    }
    for (final c in _chats.toList()) {
      if (c.isDemo ||
          c.hidden && !hiddenOpen ||
          seenAs(c)?.localId != me.localId) {
        continue;
      }
      if (openChatId == c.id) closeChat();
      if (c.group case final g?) {
        leaveGroup(c);
        // Only the goodbye still goes out, and then the group is gone as well.
        g.outbox.removeWhere((o) => !o.isFarewell);
        deleteChat(c);
      } else {
        alerts?.clear(c.id);
        _remove(c);
      }
    }
    _identityOrder.remove(me.localId);
    for (final id in line.endIdentity(me.localId, {
      for (final c in _chats) c.id,
    })) {
      _blocked.remove(id);
      _blockedNames.remove(id);
      _blockedHidden.remove(id);
    }
    _forgetPhoto(me.face);
    // Nothing of it stays readable in the files.
    log.tidyNext();
    _secret?.tidyNext();
    await _commit();
    return true;
  });

  Future<void> _identityChanged(SeenAs before, SeenAs identity) async {
    if (transport == null) return;
    final changed = <Chat>[];
    for (final c in _chats) {
      if (c.isDemo ||
          c.request ||
          _blocked.contains(c.id) ||
          _me(c).localId != identity.localId) {
        continue;
      }
      final g = c.group;
      if (g != null && !g.isIn && g.joining == null) continue;
      if (g == null && before.face != identity.face) _tellFace(c);
      if (before.name == identity.name &&
          (g == null || GroupStore._drawnOnly(before.face) == _drawn(c))) {
        continue;
      }
      c.myNameVersion++;
      c.nameChange = newId();
      if (g == null) {
        c.namePending.add(c.id);
      } else {
        g.myself?.name = identity.name;
        g.myself?.face = _drawn(c);
        g.myself?.faceUpdated = true;
        c.namePending.addAll(g.others.map((m) => m.id));
      }
      changed.add(c);
    }
    await _commit();
    for (final c in changed) {
      _sendNames(c);
    }
  }

  void _sendNames(Chat c, [String? only]) {
    if (!c.open ||
        c.sealed ||
        c.namePending.isEmpty ||
        !_chats.contains(c) ||
        _blocked.contains(c.id)) {
      return;
    }
    for (final peer in c.namePending.toList()) {
      if (only != null && only != peer) continue;
      if (c.group == null) {
        if (peer == c.id) _tellName(c);
      } else if (c.group!.members[peer]?.isIn == true && peer != c.group!.me) {
        _groupNameNote(c, peer, c.myNameVersion, _me(c).name);
      }
    }
  }

  Future<void> _nameApplied(Chat c, String peer, int version) async {
    if (version == c.myNameVersion && c.namePending.remove(peer)) {
      await _commit(notify: false);
    }
  }

  // Derive notices on receipt. Retries do not generate new messages or
  // reveal the other chats that use the same identity.
  void _identityNotice(
    Chat c,
    String previous,
    String name, {
    bool picture = false,
  }) {
    if (previous == newFriend ||
        c.request ||
        !c.listed ||
        _blocked.contains(c.id)) {
      return;
    }
    final renamed = previous != name;
    if (!renamed && !picture) return;
    final line = renamed
        ? '$previous changed their name to $name${picture ? ' and updated their picture' : ''}'
        : '$name changed their profile picture';
    final event = Message(
      MsgKind.event,
      line,
      mine: true,
      sent: true,
      life: c.life > 0 ? c.life : null,
    )..lives(_ageing.now);
    _put(c, event);
  }

  /// The same for an invite nobody has used.
  SeenAs? invitedAs(Invite invite) => transport?.seenAs(invite.id);
  Future<void> inviteAs(Invite invite, SeenAs? as) async =>
      transport?.inviteAs(invite.id, as);

  /// What the people in a chat are told. The only way to a name or a picture
  /// of yours that leaves this phone.
  SeenAs _me(Chat c) => seenAs(c) ?? _profileIdentity;

  /// Whether nobody has used [invite] yet.
  bool waits(Invite invite) => transport?.isUnused(invite.id) ?? false;

  Chat _newChat(String id, String name, {bool request = false}) {
    final c = Chat(id, name, friendFace(id), request: request);
    if (!request) c.lifetime.hours = profile.defaultHours;
    _chats.add(c);
    return c;
  }

  void accept(Chat c) {
    c.request = false;
    if (c.themePending) {
      _sendTheme(c);
    } else if (c.themeChange != null) {
      _confirmTheme(c);
    }
    if (c.lifetime.pending) {
      _sendLife(c);
    } else if (c.lifetime.change case final id?) {
      transport?.sendNote(c.id, Note(NoteKind.lifeApplied, newId(), id));
    }
    _tellName(c);
    _tellFace(c);
    // What they sent while they waited was not kept.
    _askFace(c, '');
    _tellDelivered(c);
    if (openChatId == c.id) _tellSeen(c);
    transport?.greet(c.id);
    _commit();
  }

  void block(Chat c) {
    _blocked.add(c.id);
    _blockedNames[c.id] = c.title;
    if (c.hidden) _blockedHidden.add(c.id);
    if (openChatId == c.id) closeChat();
    alerts?.clear(c.id);
    _remove(c);
    _commit();
    // Their key stops working. Nobody else has the same one.
    transport?.locksChanged(c.id);
  }

  /// They are strangers again: whoever writes first has to be accepted.
  void unblock(String id) {
    _blocked.remove(id);
    _blockedNames.remove(id);
    _blockedHidden.remove(id);
    transport?.locksChanged(id);
    _commit();
  }

  /// Takes the chat and its messages away. A friend stays a friend, and
  /// search still finds them.
  void deleteChat(Chat c) {
    c.unhide = c.hidden;
    _drop(c);
    // Left already: nothing brings it back.
    if (c.group != null && !c.group!.isIn && c.group!.joining == null) {
      _settleGroup(c);
      if (c.group!.outbox.isEmpty) _remove(c);
    }
    _commit();
  }

  void _drop(Chat c) {
    if (c.request) {
      transport?.endChat(c.id);
      return _remove(c);
    }
    final last = c.messages.where((m) => !m.isLine).lastOrNull;
    if (last != null) {
      c
        ..lastMine = last.mine
        ..lastAt = last.at;
    }
    c.messages.forEach(_forgetFile);
    c.messages.clear();
    c
      ..gone = true
      ..pinned = false
      ..burst = false
      ..unread = 0;
    alerts?.clear(c.id);
  }

  /// One of you wrote, or the invite was opened again.
  void _relist(Chat c) {
    if (c.unhide) c.hidden = false;
    c
      ..unhide = false
      ..gone = false;
  }

  void _remove(Chat c) {
    _chats.remove(c);
    if (c.direct) {
      // A deleted or blocked conversation cannot redeem a pending invitation.
      for (final chat in _groups) {
        final g = chat.group!;
        if (g.invitees.isEmpty) continue;
        g.requests.removeWhere(
          (_, m) => g.invitees[m.admission?['ticket']] == c.id,
        );
        g.invitees.removeWhere((_, peer) => peer == c.id);
      }
    }
    _forgetPhoto(c.face);
    c.messages.forEach(_forgetFile);
  }

  /// Compares with what the phone of a friend shows. [Seen.waiting] when the
  /// long half of it has not arrived here yet.
  Future<Seen> verifyContact(Chat c, String code) async {
    final card = transport?.card(c.id);
    if (!_chats.contains(c)) return Seen.wrong;
    // Nothing was heard of them since the link was opened.
    if (card == null) return Account.isCode(code) ? Seen.waiting : Seen.wrong;
    final proof = c.proof;
    final seen = mine(c)
        .matchesContact(card, code, proof == null ? null : base64Decode(proof));
    if (seen != Seen.right) return seen;
    final (before, at) = (c.verified, c.verifiedAt);
    c
      ..verified = true
      ..verifiedAt = DateTime.now()
      ..toldVerified = false
      ..verifyNote = newId();
    try {
      await _commit();
    } catch (_) {
      c
        ..verified = before
        ..verifiedAt = at;
      rethrow;
    }
    _sendVerified(c);
    return Seen.right;
  }

  /// The code of this phone is on the screen, so [c] will scan it. The half that
  /// does not fit into it goes there now.
  void showsCode(Chat c) {
    if (c.toldProof || c.proofNote != null || c.request) return;
    c.proofNote = newId();
    _sendProof(c);
    _commit(notify: false);
  }

  void _sendProof(Chat c) => transport?.sendNote(
    c.id,
    Note(
      NoteKind.proof,
      c.proofNote!,
      base64Encode(mine(c).contactProof(c.id)),
    ),
  );

  // Lets their phone say that both of you are done.
  void _sendVerified(Chat c) => transport?.sendNote(
    c.id,
    Note(NoteKind.verified, c.verifyNote ??= newId()),
  );

  void setHidden(Chat c, bool hidden) {
    c.hidden = hidden;
    c.unhide = false;
    if (hidden) alerts?.clear(c.id); // it would still show the name
    if (_vault == null) {
      _commit();
    } else if (_secret == null) {
      notifyListeners();
      _putAway(c);
    } else {
      // Nothing of it may stay readable in the ordinary file.
      if (hidden) log.tidyNext();
      final saved = _commit();
      _move(() async {
        await saved;
        await _settleVoices(); // before the vault can be shut
      }).ignore();
    }
  }

  void togglePin(Chat c) {
    c.pinned = !c.pinned;
    _commit();
  }

  bool canDeleteForBoth(Chat c, Message m) =>
      _chats.contains(c) &&
      !c.isDemo &&
      !c.request &&
      m.mine &&
      !m.isLine &&
      c.messages.contains(m) &&
      Files.isId(m.id);

  Future<void> deleteForBoth(Chat c, List<Message> messages) async {
    final selected = messages.toSet();
    if (selected.isEmpty || !selected.every((m) => canDeleteForBoth(c, m))) {
      return;
    }
    final ids = selected.map((m) => m.id).toSet();
    if (c.group != null) {
      _dropInGroup(c, ids);
      c.messages.removeWhere(selected.contains);
      selected.forEach(_forgetFile);
      return _commit();
    }
    final previous = [...c.messages];
    c.pendingDeletes.addAll(ids);
    c.messages.removeWhere(selected.contains);
    try {
      await _commit(notify: false);
    } catch (_) {
      c.pendingDeletes.removeAll(ids);
      for (final m in selected) {
        c.messages.insert(min(previous.indexOf(m), c.messages.length), m);
      }
      rethrow;
    }
    if (_over) return;
    for (final m in selected) {
      _forgetFile(m);
      _requestDelete(c, m.id);
    }
    notifyListeners();
  }

  void _requestDelete(Chat c, String id) {
    if (c.pendingDeletes.contains(id) && _chats.contains(c)) {
      transport?.sendNote(c.id, Note(NoteKind.retract, newId(), id));
    }
  }

  // A peer can withdraw only its own messages in this conversation.
  // Remember early requests in the same replay window as received messages.
  Future<void> _retract(Chat c, String id) async {
    if (!Files.isId(id)) return;
    final m = c.message(id);
    if (m != null && (m.mine || m.isLine)) return;
    final unseen = !c.seen.contains(id);
    if (unseen) {
      c.seen.add(id);
      if (c.seen.length > 2000) c.seen.removeAt(0);
      _found(c, id);
    }
    if (m != null) {
      final recent = c.messages.reversed.where(
        (item) => !item.mine && !item.kind.localOnly,
      );
      if (c.news.contains(m)) c.unread--;
      if (recent.firstOrNull == m) alerts?.clear(c.id);
      c.messages.remove(m);
      if (c.got == id) {
        c.got = null;
        c.gotNote = null;
      }
      if (c.told == id) {
        c.told = null;
        c.telling = null;
      }
      if (c.hidden && !_chats.any((item) => item.hidden && item.unread > 0)) {
        alerts?.clearSecret();
      }
    }
    if (m != null || unseen) await _commit();
    if (m != null) _forgetFile(m);
    if (!c.request && !_over) {
      transport?.sendNote(c.id, Note(NoteKind.retracted, newId(), id));
    }
  }

  void deleteMessage(Chat c, Message m) {
    c.messages.remove(m);
    c.gone = false; // an emptied chat is not a deleted one
    _forgetFile(m);
    _commit();
  }

  /// Empties the chat on this phone. The friend and the nickname stay.
  void clearChat(Chat c) {
    c.messages.forEach(_forgetFile);
    c.messages.clear();
    c.gone = false;
    c.unread = 0;
    alerts?.clear(c.id);
    _commit();
  }

  /// The same sticker may be in other messages or among your own.
  void _forgetFile(Message m) {
    final file = m.file?.$1;
    if (file == null) return;
    scheduleMicrotask(() {
      if (!_filesInUse.contains(file)) files?.remove(file);
    });
  }

  void _forgetPhoto(String face) {
    final file = PhotoRef.parse(face)?.file;
    if (file == null) return;
    scheduleMicrotask(() {
      if (!_filesInUse.contains(file)) files?.remove(file);
    });
  }

  /// Keeps a cut out photo and returns the picture it makes, or null.
  Future<String?> savePhoto(Uint8List jpeg) async {
    final into = files;
    if (into == null ||
        jpeg.isEmpty ||
        jpeg.length > photoLimit ||
        Files.partsOf(jpeg.length) > PhotoRef.most) {
      return null;
    }
    final id = newId();
    return '${PhotoRef(id, await into.save(id, jpeg))}';
  }

  Set<String> get _filesInUse => {
    ?PhotoRef.parse(profile.face)?.file,
    for (final face in transport?.savedFaces ?? const <String>[])
      ?PhotoRef.parse(face)?.file,
    for (final c in _chats) ?PhotoRef.parse(c.face)?.file,
    for (final c in _chats)
      for (final m in c.messages) ?m.file?.$1,
    for (final p in myStickers)
      for (final s in p.stickers) ?AddedRef.parse(s)?.file,
    if (_chats.any((c) => c.sealed)) ..._secretFiles,
  };

  bool _tidied = false;

  /// Throws out files of messages that are long gone.
  void tidyFiles() => files?.tidy(_filesInUse);

  // Your own stickers -------------------------------------------------------

  /// Newest pack first.
  List<AddedPack> myStickers = [];
  // Only a picker launched from the current hidden conversation may
  // consume one trip out of the app. Reading the ZIP can outlast resume.
  Object? _pickerToken;
  String? _pickerChat;

  Future<List<(String, List<Uint8List>)>?> chooseStickers() =>
      _externalPicker(Phone.pickStickers);

  Future<Object?> pickChatFile() => _externalPicker(Phone.pickDocument);
  Future<Object?> takeChatPhoto() => _externalPicker(Phone.chatCamera);
  Future<Uint8List?> pickIdentityPhoto() => _externalPicker(Phone.pickPhoto);

  Future<T?> _externalPicker<T>(Future<T?> Function() pick) async {
    final chat = chatById(openChatId ?? '');
    if (chat?.hidden != true) return pick();
    if (_pickerToken != null) return null;
    final token = _pickerToken = Object();
    _pickerChat = chat!.id;
    try {
      return await pick();
    } finally {
      if (identical(token, _pickerToken)) _pickerToken = null;
    }
  }

  bool consumeExternalPicker() {
    final picking = _pickerToken != null && _pickerChat == openChatId;
    _pickerToken = null;
    _pickerChat = null;
    return picking;
  }

  ClassicCache? classics;
  Future<void> syncPacks() async {
    if (updates == null || files == null || _over) return;
    classics ??= ClassicCache(
      Directory('${files!.dir.path}/classic-art'),
      StickerCatalog(updates!),
      () {
        if (!_over) notifyListeners();
      },
    );
    await classics!.refresh();
  }

  List<StickerPack> get availablePacks {
    if (updates == null) return builtInPacks;
    final cache = classics;
    if (cache == null) return [friendsPack];
    final byId = {
      for (final p in packs) p.stickers.first.id.split('_').first: p,
    };
    return [
      friendsPack,
      for (final entry in cache.entries)
        if (entry.classic &&
            !entry.hidden &&
            cache.images.containsKey('${entry.id}_0') &&
            byId.containsKey(entry.id))
          StickerPack(
            entry.name,
            byId[entry.id]!.shelf,
            byId[entry.id]!.stickers,
            tags: [...byId[entry.id]!.tags, ...entry.tags],
          ),
    ];
  }

  final trayHistory = TrayHistory();
  void rememberEmoji(Chat chat, String emoji) {
    if (chat.hidden) return;
    trayHistory.remember(RecentKind.emoji, emoji);
    _commit(notify: false);
  }

  void clearRecents() {
    trayHistory.items.clear();
    _commit();
  }

  List<String> packOrder = [];
  Set<String> favorites = {};

  /// Packs that stay out of the chat tray. All others are pinned to it.
  var unpinned = <String>{};

  /// Packs the Stickers tab shows only after the pattern or a finger. In the
  /// chat tray they behave like any other pack.
  var hiddenPacks = <String>{};

  /// Whether they are showing now, until you leave the tab or the app.
  bool packsOpen = false;
  void openPacks(bool open) {
    if (packsOpen == open) return;
    packsOpen = open;
    notifyListeners();
  }

  void pinPack(String id, bool pinned) {
    if (pinned ? unpinned.remove(id) : unpinned.add(id)) _commit();
  }

  void hidePack(String id, bool hidden) {
    if (hidden ? hiddenPacks.add(id) : hiddenPacks.remove(id)) _commit();
  }

  /// Stickers of packs that are hidden and not in the tray either. They must
  /// not turn up in Recents or as ideas while typing.
  Set<String> get tuckedAway {
    final ids = hiddenPacks.intersection(unpinned);
    if (ids.isEmpty) return const {};
    return {
      for (final p in myStickers)
        if (ids.contains(p.key)) ...p.stickers,
      for (final p in builtInPacks)
        if (ids.contains(p.stickers.first.id))
          for (final s in p.stickers) s.id,
    };
  }

  /// [ids] may be some of the packs. The others keep their order after them.
  void arrangePacks(List<String> ids, Set<String> stars) {
    packOrder = [...ids, ...packOrder.where((id) => !ids.contains(id))];
    favorites = Set.of(stars);
    _commit();
  }

  static const _loose = 'Yours';

  final stickerImport = ValueNotifier<StickerProgress?>(null);

  /// Pack files that are added from one choice. The same in StickerImport.kt.
  static const mostPacks = 5;

  /// Voices that did not fit with their stickers in this import.
  var _mute = 0;

  Future<String?> importStickers(StickerSource source) async {
    if (_over || stickerImport.value != null) return null;
    stickerImport.value = (label: 'Reading sticker files…', fraction: null);
    var saved = 0;
    _mute = 0;
    try {
      final all = await source();
      if (all == null || _over) return null;
      // Many packs at once are more than a phone can hold in memory.
      var packs = 0;
      final selected = [
        for (final p in all)
          if (p.$1.isEmpty || ++packs <= mostPacks) p,
      ];
      final leftOut = all.length - selected.length;
      final total = selected.fold<int>(0, (n, p) => n + p.$2.length);
      if (total == 0) {
        return 'No stickers found. Choose a picture or a sticker pack.';
      }
      if (files == null) throw StateError('Sticker storage unavailable');
      var done = 0;
      for (final (name, pictures) in selected) {
        if (_over) return null;
        saved += await _addStickers(name, pictures, () {
          if (_over) throw StateError('Signed out');
          stickerImport.value = (
            label: 'Adding sticker ${done + 1} of $total',
            fraction: done == 0 ? null : done / total,
          );
          done++;
        });
      }
      if (saved == 0) return 'Couldn’t read these stickers. Try another file.';
      final message =
          'Added $saved ${saved == 1 ? "sticker" : "stickers"} to your tray';
      return [
        message,
        if (leftOut > 0) 'Only $mostPacks packs at once: $leftOut left out',
        if (saved < total) '${total - saved} skipped',
        if (_mute > 0)
          '$_mute ${_mute == 1 ? "voice" : "voices"} too big to keep',
      ].join(' · ');
    } catch (_) {
      if (_over) return null;
      return saved == 0
          ? 'Couldn’t add stickers. Please try again.'
          : 'Added $saved. Couldn’t save the rest.';
    } finally {
      if (!_over) stickerImport.value = null;
    }
  }

  /// Only single, unnamed imports go into the loose sticker collection.
  Future<int> _addStickers(
    String name,
    List<Uint8List> pictures,
    VoidCallback onStart,
  ) async {
    final into = files!;
    final made = <String>[];
    try {
      for (final p in pictures) {
        onStart();
        final small = await shrinkSticker(p);
        if (_over) throw StateError('Signed out');
        if (small == null) continue;
        if (hasVoice(p) && !hasVoice(small)) _mute++;
        final id = newId();
        made.add('${AddedRef(id, await into.save(id, small))}');
      }
      if (_over) throw StateError('Signed out');
    } catch (_) {
      for (final body in made) {
        _forgetFile(Message(MsgKind.added, body, mine: true));
      }
      rethrow;
    }
    if (made.isEmpty) return 0;
    final title = String.fromCharCodes(name.trim().runes.take(40));
    if (title.isEmpty && made.length == 1) {
      _addLoose(made);
    } else {
      myStickers.insert(
        0,
        AddedPack(title.isEmpty ? 'My pack' : title, made, localId: newId()),
      );
    }
    await _commit();
    return made.length;
  }

  AddedPack? installedPack(String id) =>
      myStickers.where((p) => p.catalogId == id).firstOrNull;

  final _installing = <String>{};

  /// Switch versions only after every sticker has been downloaded and saved.
  Future<void> installPack(
    CatalogPack pack, {
    List<Uint8List>? pictures, // when they were already downloaded
    ValueChanged<StickerProgress>? onProgress,
  }) async {
    final into = files;
    if (into == null || updates == null || !_installing.add(pack.id)) {
      throw StateError('Sticker storage unavailable');
    }
    final made = <String>[];
    final prints = <String, String>{}; // of new and old stickers
    try {
      pictures ??= await StickerCatalog(updates!).download(
        pack,
        onDownload: (percent) {
          onProgress?.call((
            label: percent == 100 ? 'Checking pack…' : 'Downloading $percent%',
            fraction: percent == 100 ? null : percent / 100,
          ));
        },
      );
      for (final picture in pictures) {
        onProgress?.call((
          label: 'Adding ${made.length + 1} of ${pictures.length}',
          fraction: made.isEmpty ? null : made.length / pictures.length,
        ));
        if (_over || await shrinkSticker(picture) == null) {
          throw const FormatException('Unreadable sticker');
        }
        final id = newId();
        final body = '${AddedRef(id, await into.save(id, picture))}';
        made.add(body);
        prints[body] = _printOf(picture);
      }
      for (final body in [...?installedPack(pack.id)?.stickers]) {
        prints[body] = await _fingerprint(body) ?? '';
      }
      if (_over) throw StateError('Signed out');
      final old = installedPack(pack.id);
      // Restoring brings everything back. An update respects what was taken
      // out. Both keep your order, with new stickers last.
      final removed = old == null || old.hash == pack.hash
          ? <String>{}
          : {...old.removed};
      final order = [for (final s in old?.stickers ?? <String>[]) prints[s]];
      int place(String body) {
        final i = order.indexOf(prints[body]);
        return i < 0 ? order.length : i;
      }

      final kept = [
        for (final (i, body) in made.indexed)
          if (!removed.contains(prints[body])) (place(body), i, body),
      ]..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
      final replacement = AddedPack(
        old?.renamed == true ? old!.name : pack.name,
        kept.isEmpty ? [...made] : [for (final (_, _, body) in kept) body],
        catalogId: pack.id,
        hash: pack.hash,
        renamed: old?.renamed ?? false,
        removed: kept.isEmpty ? null : removed,
      );
      final index = old == null ? 0 : myStickers.indexOf(old);
      if (old != null) myStickers.remove(old);
      myStickers.insert(index, replacement);
      final priorItems = [...trayHistory.items];
      if (old != null) trayHistory.forget(old.stickers);
      try {
        await _commit(notify: false);
      } catch (_) {
        myStickers.remove(replacement);
        trayHistory.items
          ..clear()
          ..addAll(priorItems);
        if (old != null) myStickers.insert(index, old);
        rethrow;
      }
      if (!_over) notifyListeners();
      for (final body in [...made, ...?old?.stickers]) {
        _forgetFile(Message(MsgKind.added, body, mine: true));
      }
    } catch (_) {
      for (final body in made) {
        _forgetFile(Message(MsgKind.added, body, mine: true));
      }
      rethrow;
    } finally {
      _installing.remove(pack.id);
    }
  }

  void _addLoose(List<String> made) {
    final loose = myStickers.where((p) => p.loose).firstOrNull;
    if (loose != null) myStickers.remove(loose);
    myStickers.insert(0, AddedPack(_loose, [...made, ...?loose?.stickers]));
  }

  bool hasSticker(String body) =>
      myStickers.any((p) => p.stickers.contains(body));

  /// Keeps one that a friend sent.
  Future<void> keepSticker(String body) async {
    if (hasSticker(body)) return;
    _addLoose([body]);
    try {
      await _commit();
    } catch (_) {
      final loose = myStickers.where((p) => p.loose).firstOrNull;
      loose?.stickers.remove(body);
      if (loose != null && loose.stickers.isEmpty) myStickers.remove(loose);
      if (!_over) notifyListeners();
      rethrow;
    }
  }

  /// Of the picture alone, so it is still the same one with another voice.
  static String _printOf(Uint8List file) =>
      '${sha256.convert(splitVoice(file).$1)}';

  Future<String?> _fingerprint(String body) async {
    final ref = AddedRef.parse(body);
    final bytes = ref == null ? null : await files?.read(ref.file, ref.parts);
    return bytes == null ? null : _printOf(bytes);
  }

  /// Takes out [some], or the whole pack. The files go only once that is saved.
  Future<void> removeStickers(AddedPack pack, [Iterable<String>? some]) async {
    final gone = {...(some ?? pack.stickers)};
    final prints = <String>{};
    if (pack.catalogId != null && !gone.containsAll(pack.stickers)) {
      for (final body in gone) {
        if (await _fingerprint(body) case final print?) prints.add(print);
      }
    }
    final index = myStickers.indexOf(pack);
    if (_over || index < 0) return;
    final before = [...pack.stickers], recent = [...trayHistory.items];
    final order = [...packOrder], stars = {...favorites};
    final out = {...unpinned}, secret = {...hiddenPacks};
    final known = {...pack.removed};
    pack.stickers.removeWhere(gone.contains);
    pack.removed.addAll(prints);
    trayHistory.forget(gone);
    if (pack.stickers.isEmpty) {
      myStickers.removeAt(index);
      _forgetTab(pack.key);
    }
    try {
      await _commit();
    } catch (_) {
      pack.stickers
        ..clear()
        ..addAll(before);
      pack.removed
        ..clear()
        ..addAll(known);
      if (!myStickers.contains(pack)) {
        myStickers.insert(min(index, myStickers.length), pack);
      }
      trayHistory.items
        ..clear()
        ..addAll(recent);
      packOrder = order;
      favorites = stars;
      unpinned = out;
      hiddenPacks = secret;
      if (!_over) notifyListeners();
      rethrow;
    }
    for (final s in gone) {
      _forgetFile(Message(MsgKind.added, s, mine: true));
    }
  }

  void _forgetTab(String key) {
    trayHistory.forgetPack(key);
    favorites.remove(key);
    packOrder.remove(key);
    unpinned.remove(key);
    hiddenPacks.remove(key);
  }

  void renameStickers(AddedPack pack, String name) {
    if (pack.loose) return;
    pack
      ..name = name
      ..renamed = true;
    _commit();
  }

  /// The first one is the pack's picture.
  void arrangeStickers(AddedPack pack, List<String> bodies) {
    final now = {...bodies.where(pack.stickers.contains), ...pack.stickers};
    pack.stickers
      ..clear()
      ..addAll(now);
    _commit();
  }

  /// They become one in the place of the first, with its cover, star and pin.
  /// The stickers are the same ones, so chats and Recents keep theirs. It is
  /// your own pack from then on: updates of a downloaded one no longer reach it.
  void mergePacks(List<PackTab> packs, String name) {
    final first = packs.first, ids = {for (final p in packs) p.id};
    final order = PackTab.ordered(this).map((p) => p.id).toList();
    final made = AddedPack(name, [
      ...{for (final p in packs) ...p.bodies},
    ], localId: newId());
    myStickers.insert(0, made);
    packOrder = [
      for (final id in order)
        if (id == first.id) made.key else if (!ids.contains(id)) id,
    ];
    if (favorites.contains(first.id)) favorites.add(made.key);
    if (unpinned.contains(first.id)) unpinned.add(made.key);
    if (hiddenPacks.contains(first.id)) hiddenPacks.add(made.key);
    trayHistory.mergePacks(ids, made.key);
    for (final p in packs) {
      switch (p.classic) {
        case final classic?:
          _edit(classic).removed.addAll(p.bodies);
        case null:
          myStickers.remove(p.added);
      }
      _forgetTab(p.id);
    }
    _commit();
  }

  // Built-in packs, by the ID of their first original sticker.
  final classicEdits = <String, ClassicEdit>{};
  ClassicEdit _edit(StickerPack p) =>
      classicEdits.putIfAbsent(p.stickers.first.id, ClassicEdit.new);

  List<Sticker> stickersIn(StickerPack p) =>
      classicEdits[p.stickers.first.id]?.of(p) ?? p.stickers;

  void removeClassics(StickerPack pack, Iterable<String> ids) {
    _edit(pack).removed.addAll(ids);
    trayHistory.forget(ids);
    if (stickersIn(pack).isEmpty) _forgetTab(pack.stickers.first.id);
    _commit();
  }

  void restoreClassics(StickerPack pack) {
    _edit(pack).removed.clear();
    _commit();
  }

  void renameClassic(StickerPack pack, String name) {
    _edit(pack).name = name;
    _commit();
  }

  void arrangeClassics(StickerPack pack, List<String> ids) {
    _edit(pack).order = List.of(ids);
    _commit();
  }

  void setTheme(Chat c, int theme) {
    if (!_chats.contains(c) || theme < 0 || theme >= chatThemes.length) return;
    if (theme == c.theme) return;
    _applyTheme(c, theme, mine: true);
    if (c.direct) {
      c.themeRevision++;
      c.themeChange = newId();
      c.themePending = true;
      _sendTheme(c);
    }
    _commit();
  }

  void _applyTheme(Chat c, int theme, {required bool mine}) {
    if (c.theme == theme) return;
    c.theme = theme;
    // Keep the last choice when one person tries several themes in a row.
    if (c.last case final m? when m.kind == MsgKind.theme && m.mine == mine) {
      c.messages.removeLast();
    }
    _put(
      c,
      Message(MsgKind.theme, chatThemes[theme].name, mine: mine, sent: true),
    );
  }

  /// For the messages from now on. In groups only the owner can.
  void setLife(Chat c, int hours) {
    if (!_chats.contains(c) || !lifetimes.contains(hours)) return;
    if (hours == c.life || c.isDemo) return;
    if (c.group case final g?) {
      if (!g.isOwner) return;
      g
        ..life = hours
        ..lifeRev += 1;
      _line(c, _lifeLine('You', hours));
      _sendList(c);
      return;
    }
    c.lifetime
      ..hours = hours
      ..revision += 1
      ..change = newId()
      ..pending = true;
    _line(c, _lifeLine('You', hours));
    _sendLife(c);
    _commit();
  }

  static String _lifeLine(String who, int hours) => hours == 0
      ? '$who turned off disappearing messages'
      : '$who set messages to disappear '
            '${lifetimeName(hours).toLowerCase()}';

  void _sendLife(Chat c) {
    final l = c.lifetime;
    if (!l.pending || c.request) return;
    transport?.sendNote(
      c.id,
      Note(NoteKind.life, l.change!, '${l.revision}|${l.hours}'),
    );
  }

  Future<void> _lifeChanged(Chat c, Note note) async {
    final l = c.lifetime;
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(note.id)) return;
    final [revision, hours] = switch (note.body.split('|')) {
      [final a, final b] => [int.tryParse(a) ?? 0, int.tryParse(b) ?? -1],
      _ => [0, -1],
    };
    if (revision < 1 || revision > 1 << 40 || !lifetimes.contains(hours)) {
      return;
    }
    if (!l.isOlderThan(revision, note.id)) return _sendLife(c);
    if (note.id != l.change) {
      if (hours != l.hours) _line(c, _lifeLine(c.title, hours));
      l
        ..hours = hours
        ..revision = revision
        ..change = note.id
        ..pending = false;
      await _commit();
    }
    if (c.request) return;
    transport?.sendNote(c.id, Note(NoteKind.lifeApplied, newId(), note.id));
  }

  // Wait for the friend's phone to apply the theme. The server may expire
  // an offline message before delivery, so a storage receipt isn't enough.
  void _sendTheme(Chat c) {
    if (!c.themePending || c.request) return;
    transport?.sendNote(
      c.id,
      Note(NoteKind.theme, c.themeChange!, '${c.themeRevision}|${c.theme}'),
    );
  }

  void _confirmTheme(Chat c) {
    if (c.request) return;
    transport?.sendNote(
      c.id,
      Note(NoteKind.themeApplied, newId(), c.themeChange!),
    );
  }

  Future<void> _themeChanged(Chat c, Note note) async {
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(note.id)) return;
    final fields = note.body.split('|');
    if (fields.length != 2) return;
    final revision = int.tryParse(fields.first, radix: 10);
    final theme = int.tryParse(fields.last, radix: 10);
    if (revision == null ||
        revision < 1 ||
        revision > 9007199254740991 ||
        theme == null ||
        theme < 0 ||
        theme >= chatThemes.length) {
      return;
    }
    if (revision < c.themeRevision ||
        (revision == c.themeRevision &&
            note.id.compareTo(c.themeChange ?? '') < 0)) {
      _sendTheme(c);
      return;
    }
    if (note.id != c.themeChange) {
      _applyTheme(c, theme, mine: false);
      c
        ..themeRevision = revision
        ..themeChange = note.id
        ..themePending = false;
      await _commit();
    }
    _confirmTheme(c);
  }

  void open(Chat c) {
    openChatId = c.id;
    _sendTheme(c);
    for (final m in c.news.where((m) => m.late == Late.news).toList()) {
      m.late = Late.shown;
    }
    c.unread = 0;
    alerts?.clear(c.id);
    _tellSeen(c);
    _ask(c);
    if (c.burst) {
      c.burst = false;
      nudgeFights.value++;
    }
    _commit();
  }

  void closeChat() {
    player.stop();
    openChatId = null;
    _asking?.cancel();
  }

  bool get _away => _outside || alerts != null && Alerts.away;
  bool _outside = false;
  void _activityChanged() => notifyListeners();
  final _here = <String, Timer>{};
  final _typing = <String, Timer>{};
  final _typedAt = <String, DateTime>{};
  final _answered = <String, DateTime>{};
  Timer? _asking;
  static const _askEvery = Duration(seconds: 15);

  void setMerge(Chat c, bool on) {
    c.mergeNudges = on;
    _commit();
  }

  /// Left the app: friends who were just told you are here learn it at once.
  void wentAway() {
    _outside = true;
    transport?.rest();
    battery?.front(false);
    _exits++;
    if (log.untidy && !_over) {
      log.tidyNext();
      _commit(notify: false).ignore();
    }
    _awayActivity();
  }

  void _onlineChanged() {
    if (!online) {
      for (final t in _here.values) {
        t.cancel();
      }
      _here.clear();
    }
    notifyListeners();
  }

  /// Back in the app: whatever arrived in the chat on screen is now read.
  void cameBack() {
    _outside = false;
    battery?.front(true);
    if (_minutes != null) expire();
    transport?.wake();
    if (Road.blocked) unawaited(takeRoad());
    alerts?.clearSecret();
    final c = chatById(openChatId ?? '');
    if (c == null) return;
    c.unread > 0 ? open(c) : _ask(c);
  }

  /// Null for a hidden chat while hidden mode is locked.
  Chat? chatById(String id) =>
      _chats.where((c) => c.id == id && (hiddenOpen || !c.hidden)).firstOrNull;

  Future<bool> sendDocument(
    Chat c,
    String name,
    Uint8List bytes, {
    int views = 0,
    int seconds = 0,
  }) async {
    final storage = files;
    if (storage == null ||
        bytes.isEmpty ||
        bytes.length > DocumentRef.limit ||
        !DocumentRef.validLimit(views, seconds) ||
        !c.open ||
        c.sealed ||
        c.isDemo ||
        !_chats.contains(c)) {
      return false;
    }
    final id = _idFor(c);
    try {
      await storage.save(id, bytes, secret: _inVault(c));
      if (c.open && !c.sealed && _chats.contains(c)) {
        _send(
          c,
          Message(
            MsgKind.document,
            DocumentRef.of(
              name,
              bytes,
              views: views,
              seconds: seconds,
            ).toString(),
            mine: true,
            id: id,
          ),
        );
        return true;
      }
    } on IOException {
      // Remove any partial write.
    }
    await storage.remove(id);
    return false;
  }

  /// [bytes] is the sound as it was recorded.
  Future<void> sendVoice(
    Chat c,
    List<int> bytes,
    Duration length,
    List<int> wave, {
    Message? reply,
  }) async {
    if (bytes.isEmpty || bytes.length > mediaLimit || !c.open) return;
    final id = _idFor(c);
    final parts = await files!.save(
      id,
      Uint8List.fromList(bytes),
      secret: _inVault(c),
    );
    if (!_chats.contains(c)) return files!.remove(id);
    final body = '${Voice(length, wave, parts)}';
    _send(
      c,
      Message(MsgKind.voice, body, mine: true, id: id, reply: reply?.id),
    );
  }

  bool _canSendPart(String me, String peer, String message) {
    final c = _groupAs(me) ?? chatById(peer);
    if (c == null || !c.open || c.sealed) return false;
    if (_photos[message] case final photo?) {
      return c.direct && photo.to == c && _me(c).face == photo.face;
    }
    final m = c.message(message);
    if (m == null ||
        !m.mine ||
        m.file == null ||
        m.sent ||
        m.ends != null && m.ends! <= _ageing.now) {
      return false;
    }
    if (c.group case final g?) {
      return g.members[peer]?.isIn == true &&
          g.outbox.any((o) => o.id == message && o.to.contains(peer));
    }
    return c.direct && c.id == peer;
  }

  Future<void> _sendMessage(Chat c, Message m) async {
    final to = transport;
    if (to == null) return;
    final file = m.file;
    final me = _me(c);
    _placing(c, m);
    final i = to.nextPart(null, c.id, m.id);
    if (file == null || i == file.$2) {
      return to.send(c.id, m, me.name, me.face, before: _before(c, m));
    }
    if (i >= file.$2) return;
    final bytes = await files?.part(file.$1, i);
    if (bytes == null || to != transport || !_canSendPart('', c.id, m.id)) {
      return;
    }
    to.sendPart(c.id, Part(m.id, file.$1, i, bytes));
  }

  void _pieceStored(String message, int i) {
    if (_photos[message] case final photo?) {
      if (photo.left.isEmpty || photo.left.first != i) return;
      photo.left.remove(i);
      if (photo.left.isNotEmpty) {
        _nextPhoto(message);
        return;
      }
      _photos.remove(message);
      return _sayFace(photo.to, photo.face, message);
    }
    for (final c in _chats.where((c) => c.direct)) {
      final m = c.message(message);
      if (m == null || !_canSendPart('', c.id, message)) continue;
      if (transport?.nextPart(null, c.id, message) == i + 1) _sendMessage(c, m);
      return;
    }
  }

  Future<void> _parted(Part p) => _alone(() => _keepPart(p));

  /// The name a friend's file has on this phone. Everybody who got a sticker
  /// or a photo knows what its owner calls it, so without this one friend could
  /// send something else under that name first.
  String _fileOf(String from, String file) => Hmac(sha256, account.sessionKey)
      .convert(utf8.encode('nudge-file-v1\n$from\n$file'))
      .toString()
      .substring(0, 32);

  String _faceOf(String from, String face) => switch (PhotoRef.parse(face)) {
    final p? => '${PhotoRef(_fileOf(from, p.file), p.parts)}',
    null => face,
  };

  Envelope _named(Envelope e) {
    final m = e.message;
    final ref = m.kind == MsgKind.added ? AddedRef.parse(m.body) : null;
    return Envelope(
      e.from,
      e.name,
      ref == null
          ? m
          : Message(
              m.kind,
              '${AddedRef(_fileOf(e.from, ref.file), ref.parts)}',
              mine: false,
              id: m.id,
              reply: m.reply,
              at: m.at,
              place: m.place,
              life: m.life,
              ends: m.ends,
              doubt: m.doubt,
            ),
      e.face == null ? null : _faceOf(e.from, e.face!),
      e.stamp,
      e.to,
      e.before,
      e.print,
      e.heard,
    );
  }

  Future<void> _keepPart(Part p) async {
    final group = _groupAs(p.to);
    final c = group ?? _chats.where((c) => c.id == p.from).firstOrNull;
    if (c == null || c.request) return;
    if (group != null) {
      if (!group.open || group.group!.members[p.from]?.isIn != true) return;
      if (p.isMessageFile && !wroteIt(p.from, p.file)) return;
    }
    // A voice message is named after its message, which only the two of you know.
    final file = p.isMessageFile ? p.file : _fileOf(p.from, p.file);
    if (p.isMessageFile && c.message(file)?.exhausted == true) return;
    if (c.sealed) _secretFiles.add(file);
    await files?.savePart(
      file,
      p.index,
      p.bytes,
      secret: p.isMessageFile && _inVault(c),
    );
  }

  void send(Chat c, MsgKind kind, String body, {Message? reply}) {
    // Group cards can only be created by the explicit link-sharing action.
    if (kind == MsgKind.invited) return;
    _send(c, Message(kind, body, mine: true, reply: reply?.id, id: _idFor(c)));
  }

  String _idFor(Chat c) =>
      c.group == null ? newId() : groupMessageId(c.group!.me);

  void _send(Chat c, Message m) {
    final kind = m.kind;
    if (c.group != null && (!c.group!.isIn || c.group!.paused)) return;
    // Its time runs once the server has it.
    if (c.life > 0) m.life = c.life;
    if (!c.hidden) trayHistory.sent(m, myStickers);
    _relist(c);
    if (c.isDemo) m.place = c.nextPlace(_now);
    c.put(m);
    if (endsNudgeFight(c)) nudgeFights.value++;
    _typedAt.remove(c.id);
    if (_isSweet(c, m)) heart(m);
    sounds.play(kind == MsgKind.nudge ? Tone.nudge : Tone.sent);
    Haptics.play(kind == MsgKind.nudge ? Haptic.nudge : Haptic.tick);
    if (c.isDemo) {
      _demo.send(c.id, m);
    } else if (c.group != null) {
      _sendGroup(c, m);
    } else {
      _sendMessage(c, m);
    }
    _commit();
  }

  // Order --------------------------------------------------------------------

  DateTime get _now => transport?.time ?? DateTime.now();

  /// [m] gets its place when it leaves this phone, see [Message.leave].
  void _placing(Chat c, Message m) => m.toPlace = () => c.nextPlace(_now, m);

  /// Something that happens in the chat right now.
  void _put(Chat c, Message m) => c.put(m..place = c.nextPlace(_now));

  /// The late message was looked at.
  void noticed(Message m) {
    m.late = Late.no;
    _commit();
  }

  // What should be here and is not --------------------------------------------

  /// What comes before [m], for whoever gets it ([peer] in a group): what is
  /// still going out ahead of it, or the newest that the server has.
  String? _before(Chat c, Message m, [String? peer]) {
    final g = c.group;
    final waiting = {
      if (g != null)
        for (final o in g.outbox)
          if (o.words == null && o.to.contains(peer)) o.id,
    };
    String? last;
    for (final o in c.messages) {
      if (o == m) break;
      if (!o.mine || o.sent || o.kind.localOnly || o.file != null) continue;
      if (g == null || waiting.contains(o.id)) last = o.id;
    }
    last ??= g == null ? c.sentLast : g.sentLast[peer];
    return last == m.id ? null : last;
  }

  /// [id] should be here. [by] is the message that says so. It gets a moment to
  /// arrive, because things can overtake each other.
  void _missing(Chat c, String id, {String by = '', Duration? after}) {
    if (c.seen.contains(id) || c.missing.containsKey(id)) return;
    c.missing[id] = (
      DateTime.now().add(after ?? missingAfter).millisecondsSinceEpoch,
      by,
    );
    if (c.missing.length > Chat.mostMissing) {
      c.missing.remove(c.missing.keys.first);
    }
    if (after != null) return; // the clock of [expire] will do
    Timer(missingAfter + const Duration(milliseconds: 50), () {
      if (!_over && _sayMissing()) _commit();
    });
  }

  static var missingAfter = const Duration(seconds: 5);

  /// It came after all.
  void _found(Chat c, String id) {
    if (c.missing.remove(id) == null) return;
    c.messages.removeWhere((m) => m.id == 'gap.$id');
  }

  /// Whether anything had to be said.
  bool _sayMissing() {
    final now = DateTime.now().millisecondsSinceEpoch;
    var any = false;
    for (final c in _chats.where((c) => !c.sealed && !c.gone)) {
      for (final MapEntry(key: id, value: (at, by)) in [...c.missing.entries]) {
        if (at == 0 || at > now) continue;
        any = true;
        c.missing[id] = (0, by);
        final g = c.group;
        final who = g == null
            ? c.title
            : g.members.values
                  .where((m) => wroteIt(m.id, id))
                  .firstOrNull
                  ?.name;
        _note(
          c,
          'gap.$id',
          by.isEmpty
              ? 'Others got a message from $who that has not reached you'
              : 'A message from $who may be missing here',
          before: by,
        );
      }
    }
    return any;
  }

  /// A line about the chat itself. It goes when the messages around it go.
  void _note(Chat c, String id, String text, {String before = ''}) {
    final next = c.message(before);
    final m = Message(
      MsgKind.event,
      text,
      mine: true,
      sent: true,
      id: id,
      life: c.life > 0 ? c.life : null,
    )..lives(_ageing.now);
    if (next == null) return _put(c, m);
    m.place = (next.place ?? next.at.millisecondsSinceEpoch) - 1;
    c.put(m);
  }

  void _unfit(String peer) {
    final c = _chats.where((c) => c.id == peer && c.direct).firstOrNull;
    if (c == null || c.request) return;
    c.unfit++;
    _commit();
  }

  /// They know, and go on with this chat.
  void trustAgain(Chat c) {
    c.unfit = 0;
    _commit();
  }

  void toggleBlur(Message message) {
    message.blurred = !message.blurred;
    _commit();
  }

  /// Puts an emoji on a message, or takes it off when [emoji] is empty.
  void react(Chat c, Message m, String emoji) {
    m.myReaction = emoji.isEmpty ? null : emoji;
    if (c.group != null) {
      _reactGroup(c, m);
    } else if (!c.isDemo) {
      m.reactNote = newId();
      _sendReaction(c, m);
    }
    _commit();
  }

  void _sendReaction(Chat c, Message m) => transport?.sendNote(
    c.id,
    Note(NoteKind.react, m.reactNote!, '${m.id}|${m.myReaction ?? ''}'),
  );

  void _reacted(Chat c, String body) {
    final cut = body.indexOf('|');
    final m = cut < 0 ? null : c.message(body.substring(0, cut));
    final emoji = body.substring(cut + 1);
    final one = isOnlyEmoji(emoji) && emoji.characters.length == 1;
    if (m == null || !(emoji.isEmpty || one)) return;
    m.theirReaction = emoji.isEmpty ? null : emoji;
    if (one && openChatId == c.id && !_away) {
      if (NudgeEmoji.of(emoji) == NudgeEmoji.love) heart(m);
      Haptics.play(Haptic.tick);
    }
  }

  /// Gives a friend a nickname both of you see, or takes it away when empty.
  void setNick(Chat c, String text) {
    final nick = text.trim().isEmpty ? null : cleanName(text);
    if (nick == c.nick) return;
    c.nick = nick;
    _nickLine(c, nick, mine: true);
    if (c.direct) {
      c.nickNote = newId();
      _sendNick(c);
    }
    _commit();
  }

  void _sendNick(Chat c) =>
      transport?.sendNote(c.id, Note(NoteKind.nick, c.nickNote!, c.nick ?? ''));

  void _nicked(Chat c, String body) {
    final nick = body.trim().isEmpty ? null : cleanName(body);
    if (nick == c.myNick) return;
    c.myNick = nick;
    _nickLine(c, nick, mine: false);
    if (openChatId == c.id && !_away) Haptics.play(Haptic.tap);
  }

  void _nickLine(Chat c, String? nick, {required bool mine}) {
    // Trying out a few names leaves one line, not a pile.
    if (c.last case final m? when m.kind == MsgKind.nick && m.mine == mine) {
      c.messages.remove(m);
    }
    final m = Message(MsgKind.nick, nick ?? '', mine: mine, sent: true);
    _put(c, m);
    if (nick != null && openChatId == c.id) heart(m);
  }

  /// Just a sweet name and nothing else deserves hearts.
  bool _isSweet(Chat c, Message m) =>
      m.kind == MsgKind.named ||
      m.kind == MsgKind.text && cuteName(m.body, c.nickIn(m)) != null;

  final _telling = <String, Timer>{};

  /// Invites carry no name. It arrives over the established chat.
  void _learnName(Chat c, String name) {
    if (c.theirNameVersion == 0 && c.name == newFriend) c.name = name;
  }

  /// Photos on their way, until the server has every piece.
  final _photos = <String, ({Chat to, String face, Set<int> left})>{};

  /// Words about a new picture, until the server has them.
  final _faceNotes = <String, (Chat, String)>{};

  /// A photo goes first and the word that it is there after it. What does not
  /// make it is sent again on the next connection.
  Future<void> _tellFace(Chat c) async {
    c.toldFace = null;
    final face = _me(c).face, photo = PhotoRef.parse(face);
    if (photo == null) return _sayFace(c, face);
    final id = _fileOf(c.id, photo.file);
    final start = transport?.nextPart(null, c.id, id) ?? 0;
    if (start == photo.parts) return _sayFace(c, face, id);
    _photos[id] = (
      to: c,
      face: face,
      left: {for (var i = start; i < photo.parts; i++) i},
    );
    await _nextPhoto(id);
  }

  Future<void> _nextPhoto(String id) async {
    final state = _photos[id];
    if (state == null || state.left.isEmpty) return;
    final ref = PhotoRef.parse(state.face)!, i = state.left.first;
    final bytes = await files?.part(ref.file, i);
    if (bytes == null ||
        _photos[id] != state ||
        _me(state.to).face != state.face) {
      return;
    }
    transport?.sendPart(state.to.id, Part(id, ref.file, i, bytes));
  }

  void _sayFace(Chat c, String face, [String? transfer]) {
    if (!_chats.contains(c) || _blocked.contains(c.id) || _me(c).face != face) {
      return;
    }
    final id = transfer ?? newId();
    _faceNotes[id] = (c, face);
    transport?.sendNote(c.id, Note(NoteKind.face, id, face));
  }

  final _askedFace = <String>{};

  /// Their photo is not here. Asked once for each picture.
  void _askFace(Chat c, String face) {
    if (!_askedFace.add('${c.id}$face')) return;
    transport?.sendNote(c.id, Note(NoteKind.face, newId(), 'ask'));
  }

  final _answeredFace = <String, int>{};

  Future<void> _faced(Chat c, String face) async {
    if (face == 'ask') {
      final n = _answeredFace.update(c.id, (n) => n + 1, ifAbsent: () => 1);
      if (n > 20 || _photos.values.any((p) => p.to == c)) return;
      return _tellFace(c);
    }
    if (!isFace(face) || face == c.face) return;
    final photo = PhotoRef.parse(face);
    final picture = photo == null
        ? null
        : await files?.read(photo.file, photo.parts);
    if (picture != null && picture.length > photoLimit) return;
    if (photo != null && picture == null) {
      return _askFace(c, face);
    }
    final old = c.face;
    if (old != friendFace(c.id)) {
      _identityNotice(c, c.name, c.name, picture: true);
    }
    c.face = face;
    _forgetPhoto(old);
  }

  void _tellName(Chat c) {
    final name = _me(c).name;
    final change = c.nameChange;
    final note = change == null
        ? Note(NoteKind.name, newId(), name)
        : Note(NoteKind.rename, change, '${c.myNameVersion}|$name');
    transport?.sendNote(c.id, note);
  }

  Future<void> _noted(Note n) => _alone(
    () => _heed(
      n.kind == NoteKind.face
          ? Note(n.kind, n.id, _faceOf(n.from, n.body), n.from)
          : n,
    ),
  );

  /// [at] is when it came, by the clock that messages age by.
  Future<void> _heed(Note n, {int? at}) async {
    final c = _chats.where((c) => c.id == n.from).firstOrNull;
    if (c == null) return;
    if (c.sealed &&
        !n.kind.live &&
        n.kind != NoteKind.retracted &&
        !(n.kind == NoteKind.face && n.body == 'ask')) {
      return _vault!.put({
        'p': c.id,
        'k': n.kind.name,
        'i': n.id,
        'b': n.body,
        'a': await _ageing.tick(),
      });
    }
    if (n.kind == NoteKind.retract) return _retract(c, n.body);
    if (n.kind == NoteKind.retracted) {
      if (c.pendingDeletes.remove(n.body)) await _commit(notify: false);
      return;
    }
    if (n.kind == NoteKind.theme) return _themeChanged(c, n);
    if (n.kind == NoteKind.themeApplied) {
      if (c.themePending && c.themeChange == n.body) {
        c.themePending = false;
        await _commit();
      }
      return;
    }
    if (n.kind == NoteKind.life) return _lifeChanged(c, n);
    if (n.kind == NoteKind.lifeApplied) {
      if (c.lifetime.pending && c.lifetime.change == n.body) {
        c.lifetime.pending = false;
        await _commit();
      }
      return;
    }
    if (n.kind == NoteKind.nameApplied) {
      return _nameApplied(c, c.id, int.tryParse(n.body) ?? -1);
    }
    if (n.kind == NoteKind.name) {
      _learnName(c, cleanName(n.body));
      return _commit();
    }
    if (n.kind == NoteKind.rename) {
      final split = n.body.indexOf('|');
      if (split < 1 ||
          split > 10 ||
          !RegExp(r'^[0-9a-f]{32}$').hasMatch(n.id)) {
        return;
      }
      final version = int.tryParse(n.body.substring(0, split), radix: 10) ?? 0;
      final name = n.body.substring(split + 1);
      if (version < 1 || name != cleanName(name)) return;
      if (version > c.theirNameVersion) {
        _identityNotice(c, c.name, name);
        c.theirNameVersion = version;
        c.name = name;
        await _commit();
      }
      transport?.sendNote(
        c.id,
        Note(NoteKind.nameApplied, newId(), '$version'),
      );
      return;
    }
    if (n.kind == NoteKind.proof) {
      final card = transport?.card(c.id);
      final proof = card == null || c.proof != null
          ? null
          : mine(c).checkProof(card, base64Decode(n.body));
      if (proof == null) return;
      c.proof = base64Encode(proof);
      return _commit();
    }
    if (c.request) {
      // Kept for when they are accepted: it is only sent once.
      if (n.kind != NoteKind.nick) return;
      c.myNick = n.body.trim().isEmpty ? null : cleanName(n.body);
      return _commit();
    }
    if (n.kind == NoteKind.edit || n.kind == NoteKind.edited) {
      return _receiveEdit(c, n.from, n.kind, n.body);
    }
    if (n.kind == NoteKind.react) {
      _reacted(c, n.body);
      return _commit();
    }
    if (n.kind == NoteKind.face) {
      await _faced(c, n.body);
      return _commit();
    }
    if (n.kind == NoteKind.verified) {
      if (openChatId == c.id && !_away) Haptics.play(Haptic.tap);
      c.verifiedMe = true;
      return _commit();
    }
    if (n.kind == NoteKind.nick) {
      _nicked(c, n.body);
      return _commit();
    }
    if (n.kind.live) return _activity(c, n);
    if (n.kind != NoteKind.delivered && n.kind != NoteKind.seen) return;
    final it = c.messages.reversed
        .where((m) => m.mine && m.id == n.body)
        .firstOrNull;
    if (it == null) return;
    c.isOut(it, _now);
    it.sent = true;
    final upTo = c.messages.indexOf(it);
    final now = at ?? await _ageing.tick();
    // One the server never took cannot have arrived with the others.
    for (final m in c.messages.take(upTo + 1).where((m) => m.mine && m.sent)) {
      if (!m.delivered) m.lives(now);
      m.delivered = true;
      if (n.kind == NoteKind.seen) m.read = true;
    }
    await _commit();
  }

  void _sendWaiting([String? peer]) {
    _sendGroupWaiting(peer);
    for (final c in _chats) {
      if (!c.open || c.sealed || c.isDemo) continue;
      for (final m in c.messages) {
        if (!m.mine || m.edits.isEmpty) continue;
        for (final edit in m.edits) {
          _sendEdit(c, m, edit, only: peer);
        }
      }
    }
    if (peer == null) {
      final c = chatById(openChatId ?? '');
      if (c?.group != null) _ask(c!);
    }
    _photos.removeWhere((_, entry) => peer == null || entry.to.id == peer);
    _faceNotes.removeWhere((_, entry) => peer == null || entry.$1.id == peer);
    for (final c in _chats.where((c) => c.direct && !c.request)) {
      if (peer != null && peer != c.id) continue;
      for (final id in c.pendingDeletes) {
        _requestDelete(c, id);
      }
      // Not sure they have your name until you have written.
      if (!c.sealed &&
          (c.namePending.isNotEmpty ||
              !c.messages.any((m) => m.mine) && c.myNameVersion == 0)) {
        _tellName(c);
      }
      _sendDelivered(c);
      if (c.toldFace != _me(c).face) _tellFace(c);
      if (c.nickNote != null) _sendNick(c);
      if (c.verified && !c.toldVerified) _sendVerified(c);
      if (c.proofNote != null) _sendProof(c);
      if (c.id == openChatId) _ask(c);
      if (c.telling case final id? when c.shares(Activity.read, profile)) {
        transport?.sendNote(c.id, Note(NoteKind.seen, id, c.told!));
      }
      for (final m in c.messages.where((m) => m.mine && !m.sent)) {
        _sendMessage(c, m);
      }
      _sendTheme(c);
      _sendLife(c);
      for (final m in c.messages.where((m) => m.reactNote != null)) {
        _sendReaction(c, m);
      }
    }
  }

  void _stored(String id) {
    if (_moves > 0) {
      _turn.then((_) => _stored(id));
      return;
    }
    if (id.contains('@')) return _groupStored(id);
    if (Part.readId(id) case (final message, final i)) {
      return _pieceStored(message, i);
    }
    if (_faceNotes.remove(id) case (final c, final face)) {
      c.toldFace = face;
      _commit();
      return;
    }
    for (final c in _chats.where((c) => c.gotNote == id)) {
      c.gotNote = null;
      _commit();
      return;
    }
    for (final c in _chats.where((c) => c.telling == id)) {
      c.telling = null;
      _commit();
      return;
    }
    for (final c in _chats.where((c) => c.verifyNote == id)) {
      c
        ..verifyNote = null
        ..toldVerified = true;
      _commit();
      return;
    }
    for (final c in _chats.where((c) => c.proofNote == id)) {
      c
        ..proofNote = null
        ..toldProof = true;
      _commit(notify: false);
      return;
    }
    for (final c in _chats.where((c) => c.nickNote == id)) {
      c.nickNote = null;
      _commit();
      return;
    }
    for (final (c, m) in [
      for (final c in _chats)
        for (final m in c.messages) (c, m),
    ]) {
      if (m.reactNote == id) {
        m.reactNote = null;
        _commit();
        return;
      }
      if (m.id != id || !m.mine) continue;
      c.isOut(m, _now);
      m
        ..sent = true
        ..lives(_ageing.now);
      if (c.direct) c.sentLast = id;
      if (c.sealed) {
        c.messages.remove(m);
        _vault!.put({
          'p': c.id,
          's': id,
          'a': _ageing.now,
          'w': ?m.place,
          't': m.at.millisecondsSinceEpoch,
          'r': ?m.tor,
        }).ignore();
      }
      _commit();
      return;
    }
  }

  /// In a group every copy has to take Tor before it counts.
  void _went(String id, {required bool tor}) {
    for (final c in _chats) {
      if (c.messages.reversed.where((m) => m.mine && m.id == id).firstOrNull
          case final m?) {
        m.tor = tor && m.tor != false;
        return;
      }
    }
  }

  Future<void> _receive(Envelope e) => _alone(() => _take(_named(e)));

  /// IDs cost nothing, so one person can pretend to be hundreds.
  static const _mostRequests = 100, _ringingRequests = 5;
  int get _requests => _chats.where((c) => c.request).length;

  Future<void> _take(Envelope e) async {
    final group = _groupAs(e.to);
    // Another identity of this phone may be in the same group.
    final self = group == null ? isMine(e.from) : e.from == group.group!.me;
    if (_blocked.contains(e.from) || self) return;
    final m = e.message;
    // Not when it comes out of the vault: its time runs since it arrived.
    if (m.life != null && m.ends == null) m.lives(await _ageing.tick());
    if (group != null) return _takeGroup(group, e);
    final known = _chats.where((c) => c.id == e.from).firstOrNull;
    if (known == null && _requests >= _mostRequests) return;
    // It came while the identity it was for was deleted.
    if (known == null && transport?.reaches(e.from) == false) return;
    final c = known ?? _newChat(e.from, e.name, request: true);
    if (known == null && m.kind == MsgKind.hello) {
      final hours = int.tryParse(m.body);
      if (hours != null && lifetimes.contains(hours)) c.lifetime.hours = hours;
    }
    if (c.sealed) return _slip(c, e);
    if (c.seen.contains(e.message.id)) return;
    c.seen.add(e.message.id);
    if (c.seen.length > 2000) c.seen.removeAt(0);
    _found(c, m.id);
    if (e.before case final id?) _missing(c, id, by: m.id);
    // Strangers get a little room, not an endless amount.
    if (c.request && c.messages.length >= 20) return;
    _learnName(c, e.name);
    if (e.face case final face? when !c.request || !face.contains('|')) {
      await _faced(c, face);
    }
    await _deliver(c.id, e.message);
  }

  Future<void> _deliver(String chatId, Message m) async {
    final i = _chats.indexWhere((c) => c.id == chatId);
    if (i < 0) return;
    final c = _chats[i];
    final onScreen = openChatId == chatId && !_away;
    _relist(c);
    m.place ??= c.nextPlace(_emptying ? m.at : _now);
    c.put(m);
    if (c.cameLate(m)) m.late = onScreen ? Late.shown : Late.news;
    if (!c.request && c.lastPlaced == m && endsNudgeFight(c)) {
      onScreen ? nudgeFights.value++ : c.burst = true;
    }
    if (onScreen && _isSweet(c, m)) heart(m);
    _stopTyping(m.from ?? c.id);
    if (!(onScreen && c.shares(Activity.read, profile))) {
      _tellDelivered(c, m.id);
    }
    onScreen ? _tellSeen(c) : c.unread++;
    // Somebody new rings once. After that they wait for a yes.
    if (!c.request || c.messages.length == 1 && _requests <= _ringingRequests) {
      // You wrote it yourself, as somebody else in the same group. A hidden
      // chat must not be known by its silence.
      final self = m.from == null ? null : _groupAs(m.from!);
      if (self == null || self.hidden) _ring(c, m, onScreen: onScreen);
    }
    await _commit();
  }

  /// A message for a hidden chat while it is locked: this phone can put it in,
  /// and not read it again.
  Future<void> _slip(Chat c, Envelope e) async {
    final m = e.message;
    if (c.seen.contains(m.id) || c.request && c.unread >= 20) return;
    c.seen.add(m.id);
    if (c.seen.length > 2000) c.seen.removeAt(0);
    _secretFiles.addAll([?m.file?.$1, ?PhotoRef.parse(e.face ?? '')?.file]);
    c.unread++;
    _stopTyping(m.from ?? c.id);
    try {
      await _vault!.put({
        'p': c.id,
        'm': m.toJson(),
        'n': e.name,
        'f': ?e.face,
        'l': ?e.before,
      });
    } catch (_) {
      c.seen.remove(m.id); // it comes again
      c.unread--;
      rethrow;
    }
    // The vault may have opened meanwhile, with this one in it.
    final now = _chats.where((o) => o.id == c.id).firstOrNull ?? c;
    _tellDelivered(now, now.sealed ? m.id : null);
    if (!c.request || c.unread == 1) _ring(now, m);
    await _commit();
  }

  void _ring(Chat c, Message m, {bool onScreen = false}) {
    if (_emptying) return; // it rang when it came
    final secret = c.hidden && !hiddenOpen;
    final quiet = secret && !profile.ringForHidden;
    final nudge = onScreen && m.kind == MsgKind.nudge;
    if (!quiet && alerts != null && Alerts.away) {
      // Never who or what for a hidden chat, even if hidden mode is open.
      alerts!.show(
        c,
        m,
        secret: c.hidden,
        nameless: profile.hideNames,
        sound: profile.sounds,
        vibrate: profile.vibration,
      );
    } else if (!quiet) {
      sounds.play(nudge ? Tone.nudge : Tone.bell);
      Haptics.play(nudge ? Haptic.nudge : Haptic.tap);
    }
    // The mascot bounces for hidden chats too, without saying whose they are.
    nudge ? nudges.value++ : bellRings.value++;
  }

  /// A hidden chat has news while hidden mode is locked.
  bool get secretWaiting =>
      !hiddenOpen && _chats.any((c) => c.hidden && !c.request && c.unread > 0);

  // Hidden mode -------------------------------------------------------------

  Vault? _vault;

  /// The hidden chats, while the vault is open.
  ChatLog? _secret;

  /// Files of hidden chats, so that tidying up leaves them alone.
  Set<String> _secretFiles = {};

  /// Reading what came through the slot, which rang already.
  var _emptying = false;

  /// What arrives and what moves chats in or out of the vault take turns. In
  /// between, a message could end up in a copy that is about to go.
  Future<void> _turn = Future.value();
  var _moves = 0;

  Future<T> _alone<T>(Future<T> Function() job) {
    final run = _turn.then((_) => job());
    _turn = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<void> _move(Future<void> Function() job) {
    _moves++;
    return _alone(job).whenComplete(() => _moves--);
  }

  /// Everything so far is on disk and in its place.
  @visibleForTesting
  Future<void> settled() async {
    for (Future<void>? last; last != _turn;) {
      await (last = _turn);
      await _vault?.settled;
      await _commit(notify: false);
    }
  }

  /// Whole chats that came through the slot and are in the vault now, in case
  /// the slot could not be emptied after that.
  var _placed = <String>{};

  /// A deleted chat is empty, and comes back as an ordinary one.
  bool _inVault(Chat c) => c.sealed || _secret != null && c.hidden && !c.unhide;

  bool get hasPattern => _vault != null || _oldPattern != null;

  /// From 1.3.10 and before. It only guarded the screen. The next time it is
  /// drawn, the hidden chats move into a vault.
  String? get _oldPattern => _prefs.getString('pattern');

  static String _oldHash(String salt, List<int> dots) {
    List<int> h = utf8.encode('$salt:${dots.join('-')}');
    for (var i = 0; i < 20000; i++) {
      h = sha256.convert(h).bytes;
    }
    return base64Encode(h);
  }

  late final tries = Tries(_prefs);

  /// The key to the vault, or null when it is the wrong pattern or too soon.
  Future<Uint8List?> checkPattern(List<int> dots) async {
    final key = await _tryPattern(dots);
    if (key != null && !hiddenOpen) await _shutVault();
    return key;
  }

  Future<Uint8List?> _tryPattern(List<int> dots) async {
    if (!hasPattern || await tries.left() > 0) return null;
    await tries.add();
    Uint8List? key;
    if (_vault case final vault?) {
      key = await vault.keyOf(dots);
    } else if (_oldPattern?.split('|') case [final salt, final hash]) {
      if (hash == _oldHash(salt, dots)) key = await _makeVault(dots);
    }
    if (key != null) await tries.clear();
    return key;
  }

  Future<Uint8List> _makeVault(List<int> dots) async {
    late Uint8List key;
    await _move(() async {
      final (vault, made) = await Vault.make(account, _prefs, log.dir, dots);
      key = made;
      final secret = await vault.open(key);
      try {
        await secret.save(const {}, [
          for (final c in _chats)
            if (c.hidden && !c.unhide) c,
        ]);
        await vault.remember();
      } catch (_) {
        await secret.close();
        await vault.destroy();
        rethrow;
      }
      _vault = vault;
      _secret = secret..tidyNext();
      log.tidyNext();
      await _commit(notify: false);
      await _settleVoices();
      await _prefs.remove('pattern');
      // A finger could only say yes until now. It has to be given the key.
      if (profile.fingerprint) {
        profile.fingerprint = false;
        fingerAsleep = true;
        await _commit(notify: false);
      }
    });
    return key;
  }

  /// The fingerprint was on before the update and has to be switched on again.
  var fingerAsleep = false;

  /// Goes up when you lock it or leave the app. Checking a pattern takes a
  /// moment, and it must not open after that.
  var _exits = 0;

  /// [open] goes on into hidden mode.
  Future<void> setPattern(List<int> dots, {bool open = true}) async {
    final before = _exits;
    Vault.wipe(await _makeVault(dots));
    await tries.clear();
    hiddenOpen = open && before == _exits;
    notifyListeners();
    if (!hiddenOpen) await _shutVault();
  }

  Future<bool> unlock(List<int> dots) async {
    final before = _exits;
    final key = await _tryPattern(dots);
    if (key == null) return false;
    await _enter(key, before);
    return true;
  }

  Future<void> _enter(Uint8List key, int before) async {
    await _move(() => _openVault(key));
    Vault.wipe(key);
    if (before != _exits) return _shutVault();
    hiddenOpen = true;
    notifyListeners();
    if (online) {
      // What was written and not sent before it was locked.
      for (final c in _chats.where(_inVault).toList()) {
        _sendWaiting(c.id);
      }
    }
  }

  Future<void> _openVault(Uint8List key) async {
    final vault = _vault;
    if (vault == null || _secret != null) return;
    await vault.settled;
    final secret = await vault.open(key);
    final waiting = await vault.waiting();
    // Still in the ordinary file, because putting it away was cut short.
    final strays = _chats.any((c) => c.hidden && !c.unhide && !c.sealed);
    _placed = Set<String>.from(secret.saved?['placed'] ?? const []);
    final mine = <Chat>{}; // from the vault, not from the ordinary file
    void place(Chat c) {
      final i = _chats.indexWhere((o) => o.id == c.id);
      if (i < 0) {
        _chats.add(c);
      } else if (_chats[i].sealed || mine.remove(_chats[i])) {
        _chats[i] = c..takeOver(_chats[i]);
      } else {
        return;
      }
      mine.add(c);
    }

    for (final j in secret.saved?['chats'] ?? const []) {
      place(Chat.fromJson(j)..hidden = true);
    }
    _blockedNames.addAll(
      Map<String, String>.from(secret.saved?['blockedNames'] ?? const {}),
    );
    _secret = secret;
    _emptying = true;
    for (final what in waiting) {
      try {
        if (what['c'] case final Map<String, dynamic> chat) {
          // It was an ordinary chat until then, so an older one from before
          // that is out of date.
          if (_placed.add(what['i'])) {
            place(Chat.fromJson(chat)..hidden = true);
          }
          continue;
        }
        final c = _chats.where((c) => c.id == what['p']).firstOrNull;
        if (c == null) continue;
        // Its own record is gone. What still arrives makes it whole again.
        c.sealed = false;
        if (what['m'] case final Map<String, dynamic> m) {
          await _take(
            Envelope(
              c.id,
              what['n'],
              Message.fromJson(m),
              what['f'],
              null,
              '',
              what['l'],
            ),
          );
        } else if (what['s'] case final String id) {
          if (c.message(id) case final m?) {
            m
              ..leftAt(what['t'] as int?, what['w'] as int?)
              ..tor = what['r'] as bool?;
            c.isOut(m, _now);
            m
              ..sent = true
              ..lives(what['a'] as int? ?? _ageing.now);
          }
        } else {
          final kind = NoteKind.values.byName(what['k']);
          await _heed(Note(kind, what['i'], what['b'], c.id), at: what['a']);
        }
      } catch (_) {
        // Not something this version knows.
      }
    }
    _emptying = false;
    for (final c in _chats) {
      c.sealed = false;
    }
    _dropOld(await _ageing.tick());
    if (strays) log.tidyNext();
    try {
      await _commit(notify: false);
      await vault.emptySlot();
      _placed.clear();
    } catch (_) {
      // No room on the phone. The slot is kept and read again next time.
    }
    await _settleVoices();
  }

  /// Saves the hidden chats, forgets them and the key.
  Future<void> _shutVault() => _secret == null
      ? Future.value()
      : _move(() async {
          final secret = _secret;
          if (secret == null || hiddenOpen || _over) return;
          if (secret.untidy) secret.tidyNext();
          try {
            await _commit(notify: false);
          } catch (_) {
            return; // nothing may be lost: tried again next time
          }
          _secretFiles = _filesOfSecrets;
          for (var i = 0; i < _chats.length; i++) {
            if (_inVault(_chats[i])) _chats[i] = _stub(_chats[i]);
          }
          _secret = null;
          _blockedNames.removeWhere((id, _) => _blockedHidden.contains(id));
          _vault!.shut();
          await secret.close();
        });

  Chat _stub(Chat c) {
    final stub = Chat.outside(c.outside())
      ..messages.addAll(c.messages.where((m) => m.mine && !m.sent));
    if (stub.gotNote != null) scheduleMicrotask(() => _sendDelivered(stub));
    return stub;
  }

  Set<String> get _filesOfSecrets => {
    for (final c in _chats.where(_inVault)) ...[
      ?PhotoRef.parse(c.face)?.file,
      for (final m in c.messages) ?m.file?.$1,
    ],
  };

  /// Hidden while the vault is shut: the whole chat goes through the slot.
  Future<void> _putAway(Chat c) => _move(() async {
    try {
      await _vault!.put({'c': c.toJson(), 'i': newId()});
    } catch (_) {
      return; // it stays where it is until the vault opens
    }
    for (final m in c.messages.where(
      (m) =>
          m.kind == MsgKind.voice || m.kind == MsgKind.document && !m.exhausted,
    )) {
      final (id, parts) = m.file!;
      await files?.settle(id, parts, secret: true);
    }
    _secretFiles.addAll([
      ?PhotoRef.parse(c.face)?.file,
      for (final m in c.messages) ?m.file?.$1,
    ]);
    final i = _chats.indexOf(c);
    if (i >= 0) _chats[i] = _stub(c);
    log.tidyNext();
    await _commit(notify: false);
  });

  /// Voice messages are locked where their chat is.
  Future<void> _settleVoices() async {
    for (final c in [..._chats.where((c) => !c.sealed)]) {
      for (final m in [
        ...c.messages.where(
          (m) =>
              m.kind == MsgKind.voice ||
              m.kind == MsgKind.document && !m.exhausted,
        ),
      ]) {
        final (id, parts) = m.file!;
        await files?.settle(id, parts, secret: _inVault(c));
      }
    }
  }

  /// Opens hidden mode with a finger. Null when it did, otherwise what to say.
  Future<String?> unlockByFinger() async {
    final (problem, key) = await _fingerKey();
    if (key != null) await _enter(key, _exits);
    return problem;
  }

  /// Null when it is a known finger, otherwise what to say, which is nothing
  /// when the user changed their mind.
  Future<String?> checkFinger() async {
    final (problem, key) = await _fingerKey();
    if (key != null) Vault.wipe(key);
    return problem;
  }

  bool get fingerReady => profile.fingerprint && _vault?.finger != null;

  Future<(String?, Uint8List?)> _fingerKey() async {
    final locked = _vault?.finger;
    if (!fingerReady || locked == null) return ('', null);
    switch (await Phone.askFingerprint(open: locked)) {
      case ('ok', final Uint8List key) when fingerReady:
        await tries.clear();
        return (null, key);
      case ('locked', _):
        return ('Too many tries, draw your pattern', null);
      case ('changed', _):
        // Somebody added a finger to this phone. Only the pattern counts now.
        await forgetFinger();
        return ('Fingerprints changed, draw your pattern', null);
      default:
        return ('', null);
    }
  }

  /// Gives a finger the [key], which is wiped. Answers like [Phone.askFingerprint].
  Future<String> learnFinger(Uint8List key) async {
    final (answer, locked) = await Phone.askFingerprint(seal: key);
    Vault.wipe(key);
    if (answer != 'ok' || locked == null) return answer;
    await _vault!.setFinger(locked);
    fingerAsleep = false;
    saveProfile((p) => p.fingerprint = true);
    return 'ok';
  }

  Future<void> forgetFinger() async {
    await _vault?.setFinger(null);
    saveProfile((p) => p.fingerprint = false);
  }

  Future<void> lock() {
    consumeExternalPicker();
    _exits++;
    if (hiddenOpen) {
      hiddenOpen = packsOpen = false;
      notifyListeners();
    }
    return _shutVault();
  }

  /// Forgetting the pattern costs you the hidden messages. The friends stay,
  /// still hidden, for the next pattern. Your own hidden packs go as well, or
  /// anybody could reset their way in.
  Future<void> resetHidden() => _move(() async {
    for (final p
        in myStickers.where((p) => hiddenPacks.contains(p.key)).toList()) {
      myStickers.remove(p);
      trayHistory.forget(p.stickers);
      _forgetTab(p.key);
      for (final s in p.stickers) {
        _forgetFile(Message(MsgKind.added, s, mine: true));
      }
    }
    hiddenPacks.clear();
    packsOpen = false;
    final files = _secret == null ? _secretFiles : _filesOfSecrets;
    for (final c in _chats.where((c) => c.hidden).toList()) {
      c.sealed = false;
      _drop(c);
    }
    final (vault, secret) = (_vault, _secret);
    _vault = _secret = null;
    _secretFiles = {};
    _blockedNames.removeWhere((id, _) => _blockedHidden.contains(id));
    profile.fingerprint = fingerAsleep = false;
    hiddenOpen = false;
    await _prefs.remove('pattern');
    await tries.clear();
    await secret?.close();
    await vault?.destroy();
    for (final file in files) {
      if (!_filesInUse.contains(file)) await this.files?.remove(file);
    }
    log.tidyNext();
    await _commit();
  });

  Map<String, Object?> get _rest => {
    'system': _old ? null : _system,
    'profile': profile.toJson(),
    'blocked': _blocked.toList(),
    'blockedNames': {
      for (final MapEntry(:key, :value) in _blockedNames.entries)
        if (_vault == null || !_blockedHidden.contains(key)) key: value,
    },
    if (_vault != null) ...{
      'secret': [
        for (final c in _chats)
          if (_inVault(c)) c.outside(),
      ],
      'secretFiles': [...(_secret == null ? _secretFiles : _filesOfSecrets)],
    },
    'blockedHidden': _blockedHidden.toList(),
    'trayHistory': trayHistory.toJson(),
    if (_identityOrder.isNotEmpty) 'identityOrder': _identityOrder,
    'packOrder': packOrder,
    'favoritePacks': favorites.toList(),
    'unpinned': unpinned.toList(),
    'hiddenPacks': hiddenPacks.toList(),
    'classicEdits': classicEdits,
    'mine': [for (final p in myStickers) p.toJson()],
  };

  Future<void> _commit({bool notify = true}) async {
    if (_over || _emptying) return;
    final saving = _save();
    if (notify) notifyListeners();
    await saving;
  }

  /// A chat is written where it goes before it leaves where it was.
  Future<void> _save() async {
    final secret = _secret;
    if (secret == null) {
      return log.save(_rest, [
        for (final c in _chats)
          if (!c.sealed) c,
      ]);
    }
    bool shown(Chat c) => !_inVault(c);
    Map<String, Object?> names() => {
      'placed': [..._placed],
      'blockedNames': {for (final id in _blockedHidden) id: ?_blockedNames[id]},
    };
    final leaving = _chats.any((c) => shown(c) && secret.has(c.id));
    await secret.save(names(), [
      for (final c in _chats)
        if (!shown(c) || secret.has(c.id)) c,
    ]);
    await log.save(_rest, [
      for (final c in _chats)
        if (shown(c) && !c.sealed) c,
    ]);
    if (leaving && _secret == secret) {
      secret.tidyNext();
      await secret.save(names(), _chats.where(_inVault).toList());
    }
  }

  /// Moves everything saved by versions up to 1.3.7 into the log. The old copy
  /// goes only after the new one was read back.
  Future<void> moveToLog() async {
    final old = ['state2', 'state'].where(_prefs.containsKey).toList();
    if (old.isEmpty) return;
    if (log.saved == null) {
      await _commit(notify: false);
      if (!await log.holds(_chats)) return; // tried again next time
    }
    for (final key in old) {
      await _prefs.remove(key);
    }
  }

  /// One more made-up friend, for tests only.
  @visibleForTesting
  void addSample(Chat c) {
    _chats.add(c);
    notifyListeners();
  }

  static List<Chat> _samples() {
    DateTime ago(int min) => DateTime.now().subtract(Duration(minutes: min));
    Message s(String id, int min, {bool mine = false}) =>
        Message(MsgKind.sticker, id, mine: mine, at: ago(min));
    Message t(String text, int min, {bool mine = false}) =>
        Message(MsgKind.text, text, mine: mine, at: ago(min));
    return [
      Chat(
        'demo-meera',
        'Shalini',
        'mochi_0',
        unread: 2,
        pinned: true,
        messages: [
          t('Reached home?', 34),
          t('Just now. The rain was mad', 31, mine: true),
          s('tiny_0', 30, mine: true),
          t('Filter coffee tomorrow?', 6),
          s('pals_0', 5),
        ],
      ),
      Chat(
        'demo-arjun',
        'Lini',
        'mochi_8',
        messages: [
          t('Match at 7, turf is booked', 95),
          s('tiny_2', 92, mine: true),
        ],
      ),
      Chat(
        'demo-divya',
        'Shals',
        'pals_1',
        unread: 1,
        messages: [t('That photo of yours', 190), s('mochi_1', 188)],
      ),
    ];
  }

  @override
  void dispose() {
    classics?.closed = true;
    stickerImport.dispose();
    _over = true;
    for (final t in _typing.values) {
      t.cancel();
    }
    _demo.dispose();
    _asking?.cancel();
    for (final t in _here.values) {
      t.cancel();
    }
    _hangUp();
    super.dispose();
  }
}

class StoreScope extends InheritedNotifier<Store> {
  const StoreScope({super.key, required Store store, required super.child})
    : super(notifier: store);
  static Store of(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;
  static Store read(BuildContext c) =>
      c.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
