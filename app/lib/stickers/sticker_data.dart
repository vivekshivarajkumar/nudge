import 'package:flutter/material.dart';

import 'art/bunny_bear_art.dart';
import 'art/couple_art.dart';
import 'art/everyday_art.dart';
import 'art/lingo_art.dart';
import 'art/orb_replies.dart';

part 'illustrated_packs.dart';

/// How a sticker moves while it plays.
enum Motion { bounce, wiggle, pulse, shake, sway }

enum Eyes { open, happy, closed, hearts, sad, cool, wink, angry }

enum Mouth { smile, grin, small, sad, tongue, wavy }

enum Extra { none, hearts, tears, zzz, sparks, arms, cup, steam, bell }

/// Hand-drawn art on a 100 x 100 canvas. [t] runs 0 to 1 and loops, and t = 0
/// is the still picture. Leave y > 80 free when the sticker has a caption.
typedef StickerArt = void Function(Canvas canvas, double t);

class Sticker {
  final String id, caption;
  final bool illustrated;
  bool get isOrbReply => id.startsWith('orbs_');

  const Sticker.asset(this.id, this.caption, this.words)
    : illustrated = true,
      _art = null,
      body = _pink,
      eyes = Eyes.open,
      mouth = Mouth.smile,
      extra = Extra.none,
      motion = Motion.bounce,
      mate = null;

  /// Replaces the built-in blob character when set.
  final StickerArt? _art;
  StickerArt? get art => _art ?? everydayArt[id] ?? lingoArt[id];
  final Color body;
  final Eyes eyes;
  final Mouth mouth;
  final Extra extra;

  /// Typed words that suggest this sticker.
  final List<String> words;
  final Motion motion;

  /// Set for couple stickers: the colour of the second character.
  final Color? mate;
  const Sticker(
    this.id,
    this.caption,
    this.body,
    this.eyes,
    this.mouth,
    this.extra,
    this.words, {
    this.motion = Motion.bounce,
    this.mate,
  }) : illustrated = false,
       _art = null;

  /// A sticker with its own art. [body] tints its avatar and caption.
  const Sticker.drawn(
    this.id,
    this.caption,
    this.body,
    this.words,
    StickerArt art,
  ) : illustrated = false,
      _art = art,
      eyes = Eyes.open,
      mouth = Mouth.smile,
      extra = Extra.none,
      motion = Motion.bounce,
      mate = null;
}

class StickerPack {
  final String name;

  /// Heading this pack sits under in the sticker shop.
  final String shelf;
  final List<Sticker> stickers;

  /// Extra terms for browsing only. They never trigger typing suggestions.
  final List<String> tags;
  const StickerPack(
    this.name,
    this.shelf,
    this.stickers, {
    this.tags = const [],
  });
}

const _pink = Color(0xFFFF7FA5);
const _gold = Color(0xFFFFC23D);
const _mint = Color(0xFF5CCB9C);
const _sky = Color(0xFF6CB8F2);
const _plum = Color(0xFFA584E8);
const _red = Color(0xFFF4604E);

/// No longer offered, but messages that used them still show.
const _retired = [
  StickerPack('Lovey Dovey', 'Romance', [
    Sticker('love', 'LOVE YOU', _pink, Eyes.hearts, Mouth.grin, Extra.hearts, [
      'love',
      'ily',
      'kadhal',
      'pyaar',
    ], motion: Motion.pulse),
    Sticker('hug', 'BIG HUG', _pink, Eyes.closed, Mouth.smile, Extra.arms, [
      'hug',
      'hugs',
    ], motion: Motion.pulse),
    Sticker('missyou', 'MISS YOU', _sky, Eyes.sad, Mouth.small, Extra.hearts, [
      'miss',
      'missing',
    ], motion: Motion.sway),
    Sticker('shy', 'STOP IT', _pink, Eyes.closed, Mouth.wavy, Extra.hearts, [
      'shy',
      'cute',
      'beautiful',
    ], motion: Motion.wiggle),
    Sticker('kiss', 'MWAH', _red, Eyes.wink, Mouth.small, Extra.hearts, [
      'kiss',
      'mwah',
      'umma',
    ], motion: Motion.pulse),
    Sticker('callme', 'CALL ME', _gold, Eyes.open, Mouth.smile, Extra.bell, [
      'call',
      'phone',
      'ring',
    ], motion: Motion.wiggle),
  ]),
  StickerPack('Us Two', 'Romance', [
    Sticker(
      'together',
      'TOGETHER',
      _pink,
      Eyes.happy,
      Mouth.smile,
      Extra.hearts,
      ['together', 'forever', 'us'],
      motion: Motion.sway,
      mate: _sky,
    ),
    Sticker(
      'firstkiss',
      'KISS KISS',
      _pink,
      Eyes.closed,
      Mouth.small,
      Extra.hearts,
      ['kisses', 'muah'],
      motion: Motion.pulse,
      mate: _gold,
    ),
    Sticker(
      'crazy',
      'CRAZY 4 U',
      _red,
      Eyes.hearts,
      Mouth.grin,
      Extra.hearts,
      ['crazy', 'heart'],
      motion: Motion.bounce,
      mate: _plum,
    ),
    Sticker(
      'hmph',
      'NOT TALKING',
      _pink,
      Eyes.angry,
      Mouth.sad,
      Extra.steam,
      ['hmph', 'fight', 'whatever'],
      motion: Motion.shake,
      mate: _sky,
    ),
    Sticker(
      'makeup',
      'SORRY BABY',
      _pink,
      Eyes.sad,
      Mouth.wavy,
      Extra.hearts,
      ['baby', 'please'],
      motion: Motion.sway,
      mate: _mint,
    ),
    Sticker(
      'dreams',
      'DREAM OF ME',
      _plum,
      Eyes.closed,
      Mouth.smile,
      Extra.zzz,
      ['dreams', 'dream', 'goodnight'],
      motion: Motion.sway,
      mate: _pink,
    ),
    Sticker(
      'uyire',
      'என் உயிரே',
      _red,
      Eyes.hearts,
      Mouth.smile,
      Extra.hearts,
      ['uyire', 'chellam', 'உயிரே'],
      motion: Motion.pulse,
      mate: _gold,
    ),
    Sticker(
      'jaan',
      'मेरी जान',
      _pink,
      Eyes.hearts,
      Mouth.smile,
      Extra.hearts,
      ['jaan', 'जान'],
      motion: Motion.pulse,
      mate: _mint,
    ),
  ]),
];

/// Historical IDs for saved conversations and older clients only.
const _legacyPacks = [
  StickerPack('Everyday', 'Trending', [
    Sticker('hello', 'HELLO!', _gold, Eyes.open, Mouth.grin, Extra.arms, [
      'hi',
      'hello',
      'hey',
    ], motion: Motion.wiggle),
    Sticker('haha', 'HAHAHA', _gold, Eyes.happy, Mouth.grin, Extra.tears, [
      'haha',
      'lol',
      'funny',
      'hehe',
    ], motion: Motion.shake),
    Sticker('yay', 'YAY!', _mint, Eyes.happy, Mouth.grin, Extra.sparks, [
      'yay',
      'great',
      'super',
      'nice',
      'awesome',
    ]),
    Sticker('thanks', 'THANKS', _sky, Eyes.happy, Mouth.smile, Extra.sparks, [
      'thanks',
      'thank',
    ]),
    Sticker('cool', 'SEMMA!', _plum, Eyes.cool, Mouth.smile, Extra.none, [
      'cool',
    ], motion: Motion.sway),
    Sticker('ok', 'OK DONE', _mint, Eyes.wink, Mouth.smile, Extra.none, [
      'ok',
      'okay',
      'done',
      'sure',
    ], motion: Motion.sway),
    Sticker('coffee', 'COFFEE?', _gold, Eyes.happy, Mouth.smile, Extra.cup, [
      'coffee',
      'tea',
    ], motion: Motion.sway),
    Sticker('night', 'GOOD NIGHT', _plum, Eyes.closed, Mouth.small, Extra.zzz, [
      'night',
      'sleep',
      'gn',
      'tired',
    ], motion: Motion.sway),
  ]),
  StickerPack('Moods', 'Trending', [
    Sticker('sad', 'NOT OK', _sky, Eyes.sad, Mouth.sad, Extra.tears, [
      'sad',
      'cry',
      'upset',
    ], motion: Motion.sway),
    Sticker('angry', 'GRRR', _red, Eyes.angry, Mouth.wavy, Extra.steam, [
      'angry',
      'grr',
      'mad',
    ], motion: Motion.shake),
    Sticker('sorry', 'SORRY', _plum, Eyes.sad, Mouth.wavy, Extra.none, [
      'sorry',
      'forgive',
      'mannichidu',
    ], motion: Motion.sway),
    Sticker('hungry', 'HUNGRY', _mint, Eyes.open, Mouth.tongue, Extra.none, [
      'hungry',
      'food',
      'eat',
      'biryani',
      'lunch',
      'dinner',
    ], motion: Motion.wiggle),
    Sticker('late', 'ON MY WAY', _red, Eyes.open, Mouth.wavy, Extra.sparks, [
      'late',
      'coming',
      'way',
      'wait',
    ]),
    Sticker('bored', 'BORED', _sky, Eyes.closed, Mouth.wavy, Extra.zzz, [
      'bored',
      'boring',
      'bore',
    ], motion: Motion.sway),
  ]),
  StickerPack('Mana Telugu', 'Indian languages', [
    Sticker(
      'te_hello',
      'నమస్కారం',
      _gold,
      Eyes.happy,
      Mouth.smile,
      Extra.none,
      ['namaskaram', 'namaskaaram', 'నమస్కారం'],
    ),
    Sticker(
      'te_super',
      'అదిరింది!',
      _pink,
      Eyes.happy,
      Mouth.smile,
      Extra.none,
      ['adirindi', 'adhirindi', 'keka', 'అదిరింది'],
    ),
    Sticker('te_ate', 'తిన్నావా?', _mint, Eyes.happy, Mouth.smile, Extra.none, [
      'tinnava',
      'thinnava',
      'tinnavaa',
      'bhojanam',
      'తిన్నావా',
    ]),
    Sticker('te_ok', 'సరే', _sky, Eyes.happy, Mouth.smile, Extra.none, [
      'sare',
      'sarle',
      'సరే',
    ]),
    Sticker('te_ayyo', 'అయ్యో!', _red, Eyes.happy, Mouth.smile, Extra.none, [
      'ayyo',
      'ayyayyo',
      'అయ్యో',
    ]),
    Sticker(
      'te_thanks',
      'ధన్యవాదాలు',
      _pink,
      Eyes.happy,
      Mouth.smile,
      Extra.none,
      ['dhanyavadalu', 'dhanyavaadalu', 'ధన్యవాదాలు'],
    ),
    Sticker(
      'te_love',
      'నువ్వంటే ఇష్టం',
      _red,
      Eyes.happy,
      Mouth.smile,
      Extra.none,
      ['ishtam', 'istam', 'nuvvante', 'prema', 'ఇష్టం', 'ప్రేమ'],
    ),
    Sticker(
      'te_miss',
      'గుర్తొస్తున్నావ్',
      _plum,
      Eyes.happy,
      Mouth.smile,
      Extra.none,
      ['gurtostunnav', 'gurthostunnav', 'gurtostunnavu', 'గుర్తొస్తున్నావ్'],
    ),
    Sticker(
      'te_coming',
      'వస్తున్నా!',
      _red,
      Eyes.happy,
      Mouth.smile,
      Extra.none,
      ['vastunna', 'vasthunna', 'vachesta', 'వస్తున్నా'],
    ),
    Sticker(
      'te_where',
      'ఎక్కడున్నావ్?',
      _gold,
      Eyes.happy,
      Mouth.smile,
      Extra.none,
      ['ekkadunnav', 'ekkada', 'ekkadunnavu', 'ఎక్కడున్నావ్', 'ఎక్కడ'],
    ),
    Sticker(
      'te_night',
      'శుభరాత్రి',
      _plum,
      Eyes.happy,
      Mouth.smile,
      Extra.none,
      ['subharatri', 'shubharatri', 'శుభరాత్రి'],
    ),
    Sticker(
      'te_tea',
      'టీ తాగుదామా?',
      _gold,
      Eyes.happy,
      Mouth.smile,
      Extra.none,
      ['tagudama', 'thagudama', 'టీ'],
    ),
  ]),
  StickerPack('Namma Tamil', 'Indian languages', [
    Sticker('ta_hello', 'வணக்கம்', _gold, Eyes.open, Mouth.grin, Extra.arms, [
      'vanakkam',
      'வணக்கம்',
    ], motion: Motion.wiggle),
    Sticker('ta_semma', 'செம்ம!', _plum, Eyes.cool, Mouth.grin, Extra.sparks, [
      'semma',
      'mass',
      'செம்ம',
    ]),
    Sticker('ta_ate', 'சாப்டியா?', _mint, Eyes.open, Mouth.tongue, Extra.none, [
      'saptiya',
      'sapadu',
      'சாப்டியா',
    ], motion: Motion.wiggle),
    Sticker('ta_ok', 'சரி', _sky, Eyes.wink, Mouth.smile, Extra.none, [
      'seri',
      'sari',
      'சரி',
    ], motion: Motion.sway),
    Sticker('ta_aiyo', 'ஐயோ!', _red, Eyes.sad, Mouth.wavy, Extra.tears, [
      'aiyo',
      'ayyo',
      'ஐயோ',
    ], motion: Motion.shake),
    Sticker(
      'ta_thanks',
      'நன்றி',
      _pink,
      Eyes.happy,
      Mouth.smile,
      Extra.sparks,
      ['nandri', 'நன்றி'],
    ),
    Sticker('ta_kaapi', 'காபி?', _gold, Eyes.happy, Mouth.smile, Extra.cup, [
      'kaapi',
      'காபி',
    ], motion: Motion.sway),
    Sticker('ta_coming', 'வரேன்!', _mint, Eyes.open, Mouth.grin, Extra.sparks, [
      'varen',
      'vandhuten',
      'வரேன்',
    ]),
  ]),
  StickerPack('Bindaas Hindi', 'Indian languages', [
    Sticker('hi_hello', 'नमस्ते', _gold, Eyes.happy, Mouth.smile, Extra.arms, [
      'namaste',
      'नमस्ते',
    ], motion: Motion.wiggle),
    Sticker('hi_mast', 'मस्त!', _plum, Eyes.cool, Mouth.grin, Extra.sparks, [
      'mast',
      'मस्त',
    ]),
    Sticker(
      'hi_ate',
      'खाना खाया?',
      _mint,
      Eyes.open,
      Mouth.tongue,
      Extra.none,
      ['khana', 'खाना'],
      motion: Motion.wiggle,
    ),
    Sticker('hi_ok', 'ठीक है', _sky, Eyes.wink, Mouth.smile, Extra.none, [
      'theek',
      'thik',
      'ठीक',
    ], motion: Motion.sway),
    Sticker('hi_yaar', 'अरे यार!', _red, Eyes.angry, Mouth.wavy, Extra.steam, [
      'yaar',
      'arre',
      'यार',
    ], motion: Motion.shake),
    Sticker(
      'hi_thanks',
      'शुक्रिया',
      _pink,
      Eyes.happy,
      Mouth.smile,
      Extra.sparks,
      ['shukriya', 'शुक्रिया'],
    ),
    Sticker('hi_chai', 'चाय?', _gold, Eyes.happy, Mouth.smile, Extra.cup, [
      'chai',
      'चाय',
    ], motion: Motion.sway),
    Sticker('hi_chalo', 'चलो!', _mint, Eyes.open, Mouth.grin, Extra.sparks, [
      'chalo',
      'चलो',
    ]),
  ]),
  StickerPack('Two of Us', 'Romance', coupleStickers),
  StickerPack('Bunny & Bear', 'Romance', bunnyBearStickers),
];

/// Bundled animation needs no catalog download or sticker cache.
final friendsPack = StickerPack(
  'Kylo & Friends',
  'Friends',
  [
    for (final r in OrbReply.values)
      Sticker.drawn(r.id, r.text, Color(r.orb.mid), r.words, r.paint),
  ],
  tags: const ['animated', 'emotions', 'orb', 'bubbles'],
);

final builtInPacks = [friendsPack, ...packs];

final _byId = {
  for (final p in [
    ..._retired,
    ..._legacyPacks,
    ..._withdrawn,
    ...builtInPacks,
  ])
    for (final s in p.stickers) s.id: s,
};

bool isSticker(String id) => _byId.containsKey(id);
Sticker stickerById(String id) => _byId[id] ?? packs.first.stickers.first;

/// Stickers that suit any sweet name in place of their own words.
const nameStickers = ['pals_1', 'mochi_4', 'tiny_0', 'pals_8'];
const _oldNames = [
  'bb_hug', 'cp_rose', 'cp_kiss', 'bb_dance', 'cp_hug', 'crazy', //
  'ishq_4', 'ishq_1',
];

/// Splits `sticker|name`. Null when it is not one of [nameStickers].
(String, String)? namedOf(String body) {
  final cut = body.indexOf('|');
  if (cut < 0) return null;
  final id = body.substring(0, cut);
  if (!nameStickers.contains(id) && !_oldNames.contains(id)) return null;
  final name = body.substring(cut + 1).trim();
  return name.isEmpty || name.contains('\n') || name.characters.length > 40
      ? null
      : (body.substring(0, cut), name);
}

String _normalize(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r"[^\p{L}\p{M}\p{N}\p{So}']+", unicode: true), ' ')
    .trim();

List<Sticker> suggestStickers(String text) {
  // A sticker replaces the draft, so avoid suggesting one for a long
  // message or a feeling expressed in an earlier sentence.
  if (text.length > 100 || text.contains('\n')) return const [];
  final last = text
      .trim()
      .replaceFirst(RegExp(r'[.!?]+$'), '')
      .split(RegExp(r'[.!?]'))
      .last;
  final query = _normalize(last.replaceAll('’', "'"));
  if (query.isEmpty || query.split(' ').length > 8) return const [];
  final negated = query
      .split(' ')
      .any(
        const {
          'not',
          'never',
          'dont',
          "don't",
          "can't",
          'nahi',
          'illa',
          'illai',
          'ledu',
          'లేదు',
          'இல்லை',
          'नहीं',
        }.contains,
      );
  final exact = <Sticker>[], phrases = <Sticker>[], single = <Sticker>[];
  final padded = ' $query ';
  for (final p in builtInPacks) {
    for (final s in p.stickers) {
      if (s.words.contains(query)) {
        exact.add(s);
      } else if (negated) {
        continue;
      } else if (s.words.any(
        (w) => w.contains(' ') && padded.contains(' $w '),
      )) {
        phrases.add(s);
      } else if (s.words.any((w) => query.endsWith(' $w'))) {
        single.add(s);
      }
    }
  }
  return [...exact, ...phrases, ...single];
}
