// The pack editor, verifying, reactions and the shop: OUT=/folder flutter test tool/render_edits_test.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/chats/chat_screen.dart';
import 'package:nudge/chats/chats_screen.dart';
import 'package:nudge/chats/friend_page.dart';
import 'package:nudge/chats/verify_contact.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/theme.dart';
import 'package:nudge/emoji/emoji_art.dart';
import 'package:nudge/stickers/added.dart';
import 'package:nudge/stickers/packs_screen.dart';
import 'package:nudge/stickers/sticker_data.dart';
import 'package:nudge/stickers/sticker_shop.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium_sumo.dart';

void main() {
  testWidgets('screens', (t) async {
    t.view.physicalSize = const Size(412, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      Future<void> font(String name, String path) =>
          (FontLoader(name)..addFont(
                File(path).readAsBytes().then((b) => ByteData.sublistView(b)),
              ))
              .load();
      await font('Roboto', '/System/Library/Fonts/SFNSRounded.ttf');
      final root = File(Platform.resolvedExecutable).path.split('/bin/').first;
      final icons = File(
        '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      );
      if (icons.existsSync()) await font('MaterialIcons', icons.path);
    });
    SharedPreferences.setMockInitialValues({});
    final na = SodiumSumoInit.init() as SodiumSumo;
    final s = Store(
      await SharedPreferences.getInstance(),
      Account.fromSeed(na, Uint8List(32)),
      samples: true,
    );
    s.sounds.enabled = false;
    s.saveProfile((p) => p..sounds = false);
    final peer = Account.fromSeed(na, Uint8List(32)..fillRange(0, 32, 5));
    final c = s.visibleChats.first;
    final friend = Chat(peer.id, 'Shalini', 'tamil_0', verified: true);
    final key = GlobalKey();
    final shots = <ui.Image>[];
    Future<void> wait(int ms) async {
      for (var i = 0; i < ms ~/ 100; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> shoot([int ms = 800]) async {
      await wait(ms);
      shots.add(
        (key.currentContext!.findRenderObject()! as RenderRepaintBoundary)
            .toImageSync(),
      );
    }

    Future<void> show(Widget w) => t.pumpWidget(
      StoreScope(
        store: s,
        child: RepaintBoundary(
          key: key,
          child: MaterialApp(
            key: UniqueKey(),
            debugShowCheckedModeBanner: false,
            theme: buildTheme(s.skin),
            home: w,
          ),
        ),
      ),
    );

    c.verified = true;
    await show(Scaffold(body: ChatsScreen(dropped: ValueNotifier(false))));
    await shoot();
    c.messages.last.theirReaction = NudgeEmoji.laugh.text;
    await show(ChatScreen(c));
    await wait(600);
    await t.longPress(find.text('Filter coffee tomorrow?'));
    await shoot(1200);
    await show(const PacksScreen());
    await wait(300);
    await t.tap(find.text(friendsPack.name));
    await wait(700);
    final tiles = find.byType(TraySticker);
    await t.tap(tiles.at(1));
    await t.tap(tiles.at(4));
    await shoot(400);
    final g = await t.startGesture(t.getCenter(tiles.at(5)));
    await wait(700);
    await g.moveTo(t.getCenter(tiles.at(1)));
    await shoot(300);
    await g.up();
    await show(const StickerShop());
    await shoot();
    await show(VerifyContact(friend));
    await shoot(1200);
    friend.verifiedMe = true;
    await show(FriendPage(friend));
    await shoot();
    s.saveProfile((p) => p..dark = true);
    await show(VerifyContact(friend));
    await shoot(1200);
    await t.runAsync(() async {
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      for (final (i, im) in shots.indexed) {
        canvas.drawImage(im, Offset((i % 4) * 416, (i ~/ 4) * 904), Paint());
      }
      final png = await (await rec.endRecording().toImage(
        416 * 4,
        904 * 2,
      )).toByteData(format: ui.ImageByteFormat.png);
      File('${Platform.environment['OUT'] ?? 'build'}/edits.png')
          .writeAsBytesSync(png!.buffer.asUint8List());
    });
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  });
}
