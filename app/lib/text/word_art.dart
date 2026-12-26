import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Longest text, in grapheme clusters, that can become lettering.
const maxWordArt = 24;

/// Names are sent over the network, so never rename one.
enum WordStyle {
  love,
  party,
  night,
  laugh,
  angry,
  sorry,
  hello,
  wow,
  chill,
  neon,
}

// ---------------------------------------------------------------------------
// Which lettering suits a message
// ---------------------------------------------------------------------------

/// Whole words, romanised and in script. A phrase counts for more than a word.
const _words = <WordStyle, String>{
  WordStyle.love:
      'love loves loved luv lub lovely ily ilu iloveyou kiss kisses muah mwah '
      'ummah xoxo hug hugs hugging cuddle cuddles darling baby babe sweetheart '
      'sweetie honey dear cutie cute heart crush marry valentine beautiful '
      'gorgeous pretty handsome miss missing missed forever jaan jaanu janu '
      'janeman jaaneman pyaar pyar ishq mohabbat dil dilbar sona shona '
      'kadhal kaadhal kadhalikiren anbe anbu chellam chella chellame kanna '
      'kannamma kanmani uyire kutty thangam azhagi azhagu mutham '
      'प्यार इश्क मोहब्बत दिल जान जानू जानेमन '
      'காதல் காதலிக்கிறேன் அன்பே அன்பு செல்லம் கண்ணம்மா கண்மணி உயிரே தங்கம் '
      'முத்தம் அழகு அழகி',
  WordStyle.party:
      'party congrats congratulations congratulation birthday bday hbd hbday '
      'happy yay yayy yippee hurray hooray woohoo woo celebrate celebration '
      'cheers won win winner diwali deepavali holi pongal eid christmas xmas '
      'onam navratri newyear anniversary dance badhai badhaai mubarak mubaarak '
      'shubh vaazhthukkal vazhthukkal valthukkal '
      'बधाई मुबारक जन्मदिन दिवाली दीपावली होली शुभ खुश '
      'வாழ்த்துக்கள் வாழ்த்துகள் பிறந்தநாள் தீபாவளி பொங்கல்',
  WordStyle.night:
      'night nite goodnight gn gnite gudnite sleep sleepy sleeping dream '
      'dreams moon tired bed bedtime thoongu thoonga thookam iravu neend sona '
      'sojao raat रात रात्रि नींद सपने இரவு தூக்கம் தூங்கு நிலா',
  WordStyle.laugh:
      'lol lmao lmfao rofl funny hilarious joke joking kidding comedy lolz '
      'sirippu siripu semma mazak mazaak hasi haha हाहा हाहाहा हसी मजाक '
      'ஹாஹா ஹாஹாஹா ஹஹா சிரிப்பு',
  WordStyle.angry:
      'angry anger hate mad furious annoyed annoying grr grrr argh ugh '
      'stop shutup idiot stupid enough gussa gusse kovam kobam loosu poda podi '
      'गुस्सा बस कோபம் கோபம் போடா போடி லூசு',
  WordStyle.sorry:
      'sorry sry soz sad cry crying cried hurt hurts broken alone lonely upset '
      'apologies apologise apologize forgive oops maaf maafi dukh udaas '
      'mannichidu mannichudu mannikkavum sogam varutham rip died condolences '
      'माफ माफी दुख दुखी उदास क्षमा '
      'மன்னிச்சிடு மன்னிக்கவும் மன்னிப்பு சோகம் வருத்தம் அழுகை',
  WordStyle.hello:
      'hello hi hey heya hiya helo hai hii yo sup namaste namaskar namaskaram '
      'vanakkam vanakam welcome morning gm bye goodbye tata byebye cya hola '
      'howdy salaam salam assalamualaikum '
      'नमस्ते नमस्कार हेलो हैलो सुप्रभात स्वागत '
      'வணக்கம் ஹலோ ஹாய் காலை நன்றி',
  WordStyle.wow:
      'wow omg omfg whoa woah wah waah boom bang wtf what whaat why really '
      'seriously amazing awesome superb super epic fire lit mass vera level '
      'kya kyu kyun kyon kyaa enna yen ayyo aiyo aiyyo arre arrey '
      'क्या क्यों क्यूं वाह अरे कमाल என்ன ஏன் ஐயோ சூப்பர் அடேங்கப்பா',
  WordStyle.chill:
      'chill chilling cool ok okay okie okey kk fine relax vibes vibe weekend '
      'beach coffee chai tea lunch dinner soon thanks thank thanku thankyou '
      'thx ty nandri seri sari sari theek thik accha acha haan done sure '
      'ठीक अच्छा चाय हां हाँ धन्यवाद शुक्रिया சரி டீ காபி',
  WordStyle.neon:
      'tonight hot sexy babes night-out club music song movie movies date '
      'dj bar drinks weekend come waiting பாட்டு சினிமா गाना',
};

const _phrases = <WordStyle, List<String>>{
  WordStyle.love: [
    'i love you', 'love you', 'love u', 'luv u', 'miss you', 'miss u', //
    'missing you', 'be mine', 'marry me', 'ennoda uyir', 'mera dil',
    'my heart', 'i love u',
  ],
  WordStyle.party: [
    'happy birthday', 'happy bday', 'new year', 'well done', 'good luck', //
    'janamdin mubarak', 'piranthanaal vaazhthukkal', 'பிறந்த நாள்',
    'जन्मदिन मुबारक', 'let s go',
  ],
  WordStyle.night: [
    'good night', 'gud night', 'gud nite', 'good nite', 'sweet dreams', //
    'sleep well', 'sleep tight', 'shubh ratri', 'shubh raatri', 'so jao',
    'iniya iravu', 'இனிய இரவு', 'शुभ रात्रि', 'सो जाओ',
  ],
  WordStyle.laugh: ['so funny', 'just kidding', 'too funny'],
  WordStyle.angry: [
    'shut up', 'go away', 'leave me', 'get lost', 'hate you', 'hate u', //
    'so mad', 'talk to me', 'not funny',
  ],
  WordStyle.sorry: [
    'so sorry', 'forgive me', 'my bad', 'so sad', 'maaf karo', //
    'maaf kar do', 'माफ करो', 'माफ कर दो', 'feel better', 'not happy',
  ],
  WordStyle.hello: [
    'good morning', 'gud morning', 'good evening', 'good afternoon', //
    'whats up', 'what s up', 'how are you', 'how r u', 'kaise ho',
    'epdi iruka', 'epdi irukka', 'see you', 'see u', 'suprabhat',
    'காலை வணக்கம்', 'shubh prabhat',
  ],
  WordStyle.wow: ['oh my god', 'no way', 'vera level', 'what the', 'kya baat'],
  WordStyle.chill: ['no worries', 'no problem', 'take care', 'good vibes'],
  WordStyle.neon: ['date night', 'party tonight', 'movie night'],
};

const _emoji = <WordStyle, String>{
  WordStyle.love: '❤ 🧡 💛 💚 💙 💜 🤎 🖤 🤍 💕 💞 💓 💗 💖 💘 💝 😍 🥰 😘 😚 😙 💋 🌹 🫶 💑 💏 ♥',
  WordStyle.party: '🎉 🎊 🥳 🎂 🎁 🎈 🪔 🎆 🎇 🏆 💃 🕺 🍾 🥂',
  WordStyle.night: '🌙 🌛 🌜 🌚 🌝 😴 💤 🥱 ⭐ 🌟 ✨ 🌃 🌌 🛌',
  WordStyle.laugh: '😂 🤣 😆 😹 😁 😄 😝 😜 🤪',
  WordStyle.angry: '😠 😡 🤬 💢 👿 😤 🖕',
  WordStyle.sorry: '😢 😭 😞 😔 🥺 💔 😿 ☹ 🙁 😥 😓',
  WordStyle.hello: '👋 🙏 🤗 🙋 😊 🙂 ☀ 🌞 🌅',
  WordStyle.wow: '😮 😲 🤯 😱 🔥 💥 ⚡ 🤩 😳 💯',
  WordStyle.chill: '😎 ☕ 🍵 🏖 🌴 🌊 👍 👌 😌',
  WordStyle.neon: '🍸 🍹 🎶 🎵 🎧 🍿 🎬 😈 😏',
};

/// Styles that would be cruel or silly under a sad or angry message.
const _cheery = {
  WordStyle.party,
  WordStyle.laugh,
  WordStyle.wow,
  WordStyle.hello,
};

String _plain(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[\u200B-\u200D\u2060\uFE01\uFE0F\u093C\'’]'), '')
    .replaceAll('\u0BC6\u0BBE', '\u0BCA')
    .replaceAll('\u0BC7\u0BBE', '\u0BCB');

Map<String, Set<WordStyle>> _index(Iterable<(WordStyle, String)> entries) {
  final map = <String, Set<WordStyle>>{};
  for (final (style, key) in entries) {
    if (key.isNotEmpty) (map[_plain(key)] ??= {}).add(style);
  }
  return map;
}

final _wordIndex = _index([
  for (final e in _words.entries)
    for (final w in e.value.split(' ')) (e.key, w),
]);
final _phraseIndex = _index([
  for (final e in _phrases.entries)
    for (final p in e.value) (e.key, p),
]);
final _emojiIndex = _index([
  for (final e in _emoji.entries)
    for (final w in e.value.split(' ')) (e.key, w),
]);

final _gap = RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true);
final _skinTone = RegExp('[\u{1F3FB}-\u{1F3FF}]', unicode: true);
final _giggle = RegExp(r'^[ab]?(?:h+[aeio]+){2,}h*$|^k{4,}$|^(?:lol)+$');

/// "loveee" and "goood" as the words they stretch.
Iterable<String> _unstretched(String w) sync* {
  yield w;
  final run = RegExp(r'(.)\1{2,}', unicode: true);
  if (run.hasMatch(w)) {
    yield w.replaceAllMapped(run, (m) => m[1]! * 2);
    yield w.replaceAllMapped(run, (m) => m[1]!);
  }
  final end = RegExp(r'(.)\1+$', unicode: true);
  if (end.hasMatch(w)) yield w.replaceAllMapped(end, (m) => m[1]!);
}

/// Three styles for [text], best match first. Empty when it is blank, has a
/// line break or is longer than [maxWordArt].
List<WordStyle> suggestWordStyles(String text) {
  final t = text.trim();
  if (t.isEmpty || text.contains(RegExp('[\n\r\u2028\u2029]'))) return const [];
  if (t.characters.length > maxWordArt) return const [];

  final score = List<double>.filled(WordStyle.values.length, 0);
  void add(Iterable<WordStyle>? styles, double by) {
    for (final s in styles ?? const <WordStyle>[]) {
      score[s.index] += by;
    }
  }

  final tokens = _plain(t).split(_gap).where((w) => w.isNotEmpty).toList();
  const negators = {'not', 'dont', 'never', 'no', 'nahi', 'mat', 'नहीं'};
  for (final (i, token) in tokens.indexed) {
    if (_giggle.hasMatch(token)) {
      add(const [WordStyle.laugh], 3);
      continue;
    }
    for (final w in _unstretched(token)) {
      final hit = _wordIndex[w];
      if (hit == null) continue;
      final negated =
          (i > 0 && negators.contains(tokens[i - 1])) ||
          (i > 1 && negators.contains(tokens[i - 2]));
      if (negated &&
          hit.any((s) => s == WordStyle.love || _cheery.contains(s))) {
        add(const [WordStyle.sorry], 3);
      } else {
        add(hit, 3);
      }
      break;
    }
  }
  final joined = ' ${tokens.join(' ')} ';
  for (final e in _phraseIndex.entries) {
    if (joined.contains(' ${e.key} ')) add(e.value, 4);
  }
  for (final c in t.characters) {
    add(_emojiIndex[_plain(c).replaceAll(_skinTone, '')], 2.5);
  }

  final letters = t.replaceAll(RegExp('[^A-Za-z]'), '');
  if (letters.length > 1 && letters == letters.toUpperCase()) {
    add(const [WordStyle.wow], 1);
    add(const [WordStyle.angry], .4);
  }
  if (RegExp(r'\?!|!\?|!!|\?\?').hasMatch(t)) {
    add(const [WordStyle.wow], 2);
  } else if (t.endsWith('?')) {
    add(const [WordStyle.wow], 1);
  } else if (t.endsWith('!')) {
    add(const [WordStyle.party, WordStyle.wow], .7);
  } else if (t.endsWith('...') || t.endsWith('…')) {
    add(const [WordStyle.sorry], .7);
  }

  final ranked = [...WordStyle.values]
    ..sort((a, b) {
      final d = score[b.index].compareTo(score[a.index]);
      return d != 0 ? d : a.index - b.index;
    });
  final picks = [...ranked.where((s) => score[s.index] > 0).take(3)];

  // The rest comes from a ring that starts at the first letter, so the strip
  // does not reshuffle on every key press.
  final heavy =
      picks.isNotEmpty &&
      (picks.first == WordStyle.sorry || picks.first == WordStyle.angry);
  if (heavy) picks.removeWhere(_cheery.contains);
  final ring = heavy
      ? const [WordStyle.chill, WordStyle.night, WordStyle.neon]
      : const [
          WordStyle.hello,
          WordStyle.neon,
          WordStyle.love,
          WordStyle.chill,
          WordStyle.party,
          WordStyle.wow,
        ];
  final start = t.toLowerCase().runes.first;
  for (var i = 0; picks.length < 3; i++) {
    final s = ring[(start + i) % ring.length];
    if (!picks.contains(s)) picks.add(s);
  }
  return picks;
}

// ---------------------------------------------------------------------------
// The widget
// ---------------------------------------------------------------------------

/// Short text as big animated lettering. It holds still unless [play] is set.
class WordArt extends StatefulWidget {
  final String text;
  final WordStyle style;
  final double height, maxWidth;
  final bool play;
  const WordArt(
    this.text,
    this.style, {
    super.key,
    this.height = 90,
    this.maxWidth = 280,
    this.play = false,
  });

  @override
  State<WordArt> createState() => _WordArtState();
}

class _WordArtState extends State<WordArt> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  );
  _Lettering? _art;

  void _sync() {
    if (widget.play && !MediaQuery.disableAnimationsOf(context)) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.value = 0;
    }
  }

  void _arrange() {
    _art?.dispose();
    // The text may come from another phone, so its length is not trusted.
    final text = widget.text.trim().characters.take(maxWordArt).toString();
    final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    _art = words.isEmpty || widget.height <= 0 || widget.maxWidth <= 0
        ? null
        : _Lettering([...words], widget.style, widget.height, widget.maxWidth);
  }

  @override
  void initState() {
    super.initState();
    _arrange();
    // Fonts can arrive after the first layout.
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() => setState(_arrange);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(WordArt old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text ||
        old.style != widget.style ||
        old.height != widget.height ||
        old.maxWidth != widget.maxWidth) {
      _arrange();
    }
    if (old.play != widget.play) _sync();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _c.dispose();
    _art?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final art = _art;
    return Semantics(
      label: widget.text,
      textDirection: _rightToLeft.hasMatch(widget.text)
          ? TextDirection.rtl
          : TextDirection.ltr,
      child: art == null
          ? const SizedBox.shrink()
          : RepaintBoundary(
              child: CustomPaint(
                size: art.size,
                painter: _WordPainter(art, _c),
              ),
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// Looks
// ---------------------------------------------------------------------------

/// Fonts and spacing of one style. Lengths are in em.
class _Look {
  final String font;

  /// For text in capitals, which joined scripts make unreadable.
  final String? capsFont;
  final List<String> others;
  final FontWeight weight;
  final bool italic;

  /// Animate letter by letter. Joined scripts always move as whole words.
  final bool letters;

  /// [below] is extra room for the tails of letters like g and y.
  final double spacing, lead, padX, padY, below;

  /// Makes up for fonts with small letters.
  final double grow;
  const _Look(
    this.font,
    this.others, {
    this.capsFont,
    this.weight = FontWeight.w700,
    this.italic = false,
    this.letters = true,
    this.spacing = .02,
    this.lead = 1,
    this.padX = .3,
    this.padY = .22,
    this.below = .12,
    this.grow = 1,
  });
}

const _looks = <WordStyle, _Look>{
  WordStyle.love: _Look(
    'Snell Roundhand',
    ['Savoye LET', 'cursive'],
    capsFont: 'Didot',
    weight: FontWeight.w900,
    letters: false,
    lead: 1.05,
    padX: .56,
    padY: .35,
    grow: 1.2,
    below: .32,
  ),
  WordStyle.party: _Look(
    'Chalkboard SE',
    ['Arial Rounded MT Bold', 'sans-serif-black'],
    spacing: .05,
    padX: .34,
    padY: .28,
    below: .16,
  ),
  WordStyle.night: _Look(
    'Noteworthy',
    ['Bradley Hand', 'casual'],
    spacing: .03,
    padX: .56,
    padY: .2,
    lead: 1.08,
    below: .31,
  ),
  WordStyle.laugh: _Look(
    'Marker Felt',
    ['Chalkboard SE', 'sans-serif-black'],
    spacing: .05,
    padX: .38,
    padY: .28,
  ),
  WordStyle.angry: _Look(
    'Avenir Next Condensed',
    ['Futura', 'sans-serif-black'],
    weight: FontWeight.w900,
    italic: true,
    spacing: .03,
    lead: .9,
    padX: .56,
    padY: .34,
  ),
  WordStyle.sorry: _Look(
    'Bradley Hand',
    ['Noteworthy', 'casual'],
    spacing: .03,
    padX: .38,
    padY: .28,
    grow: 1.12,
    lead: 1.05,
    below: .24,
  ),
  WordStyle.hello: _Look(
    'Arial Rounded MT Bold',
    ['Chalkboard SE', 'sans-serif-black'],
    spacing: .04,
    padX: .37,
    padY: .28,
  ),
  WordStyle.wow: _Look(
    'Futura',
    ['Avenir Next Condensed', 'sans-serif-black'],
    weight: FontWeight.w900,
    spacing: .05,
    lead: .95,
    padX: .56,
    padY: .42,
  ),
  WordStyle.chill: _Look(
    'Futura',
    ['Avenir Next', 'sans-serif-black'],
    letters: false,
    padX: .26,
    padY: .24,
    lead: 1.1,
    below: .2,
  ),
  WordStyle.neon: _Look(
    'SignPainter',
    ['Snell Roundhand', 'cursive'],
    letters: false,
    lead: 1,
    padX: .48,
    padY: .3,
    grow: 1.15,
    below: .14,
  ),
};

/// Bold enough for lettering on iOS; Android finds its own.
const _indic = [
  'Tamil Sangam MN',
  'Devanagari Sangam MN',
  'Kohinoor Devanagari',
];

const _rainbow = [
  Color(0xFFFF3D7F),
  Color(0xFFFF8A00),
  Color(0xFFF2B600),
  Color(0xFF1FB85C),
  Color(0xFF1E9BF0),
  Color(0xFF8B4DF0),
];

Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

/// One coat of paint over every letter: all letters get the first coat before
/// any gets the second, so an outline never cuts into its neighbour.
class _Coat {
  final Paint paint;
  final Offset shift;
  const _Coat(this.paint, [this.shift = Offset.zero]);
}

_Coat _edge(Color color, double width, [double dx = 0, double dy = 0]) => _Coat(
  Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round
    ..strokeWidth = width,
  Offset(dx, dy),
);

/// [bold] thickens thin letters by that much.
_Coat _fill(
  double em,
  List<Color> colors, {
  List<double>? stops,
  double bold = 0,
}) => _Coat(
  Paint()
    ..style = bold > 0 ? PaintingStyle.stroke : PaintingStyle.fill
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = bold * em
    ..shader = ui.Gradient.linear(
      Offset(0, em * .12),
      Offset(0, em * .9),
      colors,
      stops ??
          [for (var i = 0; i < colors.length; i++) i / (colors.length - 1)],
    ),
);

List<_Coat> _coats(WordStyle style, double em, int i) {
  const white = Color(0xFFFFFFFF);
  switch (style) {
    case WordStyle.love:
      return [
        _edge(const Color(0xFFF9B4CE), .3 * em, 0, .035 * em),
        _edge(white, .28 * em),
        _edge(const Color(0xFF9C0A42), .11 * em),
        for (final bold in const [.035, .0])
          _fill(em, const [
            Color(0xFFFF8DB9),
            Color(0xFFFA3C86),
            Color(0xFFDB1660),
          ], bold: bold),
      ];
    case WordStyle.party:
      final c = _rainbow[i % _rainbow.length];
      final deep = _mix(c, const Color(0xFF2A0A4A), .5);
      return [
        _edge(_mix(c, white, .6), .3 * em, 0, .035 * em),
        _edge(white, .28 * em),
        _edge(deep, .13 * em),
        _fill(em, [_mix(c, white, .3), c, c], stops: const [0, .55, 1]),
      ];
    case WordStyle.night:
      return [
        _edge(const Color(0xFF2A2272), .17 * em),
        _fill(em, const [
          Color(0xFFFFF6CF),
          Color(0xFFF3EDFF),
          Color(0xFFB9B2FF),
        ]),
      ];
    case WordStyle.laugh:
      return [
        _edge(const Color(0xFFFFD98A), .3 * em, 0, .035 * em),
        _edge(white, .28 * em),
        _edge(const Color(0xFF7A2E00), .14 * em),
        _fill(em, const [
          Color(0xFFFFE45C),
          Color(0xFFFFB800),
          Color(0xFFFF7A00),
        ]),
      ];
    case WordStyle.angry:
      return [
        _edge(const Color(0xFF6E0010), .12 * em, .03 * em, .04 * em),
        for (final bold in const [.03, .0])
          _fill(em, const [
            Color(0xFFFFDD55),
            Color(0xFFFF7A2E),
            Color(0xFFFF3527),
          ], bold: bold),
      ];
    case WordStyle.sorry:
      return [
        _edge(const Color(0xFFAFCFF2), .3 * em, 0, .035 * em),
        _edge(white, .28 * em),
        _edge(const Color(0xFF173F7A), .13 * em),
        for (final bold in const [.045, .0])
          _fill(em, const [
            Color(0xFFA6DAFF),
            Color(0xFF55A8F2),
            Color(0xFF3479D6),
          ], bold: bold),
      ];
    case WordStyle.hello:
      return [
        _edge(const Color(0xFF9BE3DA), .3 * em, 0, .035 * em),
        _edge(white, .28 * em),
        _edge(const Color(0xFF05605F), .12 * em),
        _fill(em, const [
          Color(0xFF7CF0D2),
          Color(0xFF12C2B0),
          Color(0xFF089A9C),
        ]),
      ];
    case WordStyle.wow:
      return [
        for (var k = 5; k >= 1; k--)
          _edge(const Color(0xFF3A0F6B), .12 * em, .02 * k * em, .022 * k * em),
        _edge(white, .1 * em),
        _fill(em, const [
          Color(0xFFFF5FA8),
          Color(0xFFF0246E),
          Color(0xFFC30F58),
        ]),
      ];
    case WordStyle.chill:
      return [
        _edge(white, .3 * em, .03 * em, .04 * em),
        _edge(const Color(0xFF6B2C91), .1 * em, .09 * em, .1 * em),
        _edge(const Color(0xFFE23E77), .1 * em, .06 * em, .066 * em),
        _edge(const Color(0xFFFF9A3D), .1 * em, .03 * em, .033 * em),
        _edge(const Color(0xFF45185F), .09 * em),
        _fill(
          em,
          const [
            Color(0xFFFFE08A), Color(0xFFFFC24D), //
            Color(0xFFFFF4DC), Color(0xFFFFF4DC),
            Color(0xFFFF9A3D), Color(0xFFFF7A4D),
            Color(0xFFFFF4DC), Color(0xFFFFF4DC),
            Color(0xFFF4517A), Color(0xFFE23E77),
            Color(0xFFFFF4DC), Color(0xFFFFF4DC),
            Color(0xFFB23A9A), Color(0xFF8F3BB0),
          ],
          stops: const [
            0, .4, .4, .43, .43, .57, .57, .61, .61, .73, .73, .78, .78, 1, //
          ],
        ),
      ];
    case WordStyle.neon:
      return [
        _edge(const Color(0xFFFF4FA3), .07 * em),
        _fill(em, const [Color(0xFFFFF3F9), Color(0xFFFFD3E8)]),
      ];
  }
}

/// A soft glow is costly, so it is drawn once per line, not per letter.
Paint? _glow(WordStyle style, double em) => switch (style) {
  WordStyle.night => _edge(
    const Color(0xAA7C70FF),
    .22 * em,
  ).paint..maskFilter = MaskFilter.blur(BlurStyle.normal, .07 * em),
  WordStyle.neon => _edge(
    const Color(0xFFFF1F8A),
    .14 * em,
  ).paint..maskFilter = MaskFilter.blur(BlurStyle.normal, .08 * em),
  _ => null,
};

// ---------------------------------------------------------------------------
// Layout, done once
// ---------------------------------------------------------------------------

bool _isEmoji(String cluster) {
  if (cluster.contains('\uFE0F')) return true;
  final r = cluster.runes.first;
  return r >= 0x1F000 && r < 0x20000 ||
      r >= 0x2600 && r < 0x27C0 ||
      r >= 0x2B00 && r < 0x2C00;
}

/// Letters that stand alone: Latin, Greek, Cyrillic and CJK.
final _loose = RegExp(
  '^[\u0021-\u052F\u1E00-\u1FFF\u2010-\u2027\u2030-\u205E\u20A0-\u20CF'
  '\u3000-\u9FFF\uAC00-\uD7AF]+\$',
);
final _rightToLeft = RegExp('[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFC]');

class _Piece {
  final String text;
  final bool emoji;
  final int line, i;
  final List<(TextPainter, Offset)> coats;
  final double width;

  /// Centre in the box.
  Offset at = Offset.zero;

  /// -1 at the start of the line, 1 at its end.
  double u = 0;
  double scale = 1;
  _Piece(this.text, this.emoji, this.line, this.i, this.coats, this.width);
}

class _Lettering {
  final WordStyle style;
  final _Look look;
  late final String font;

  /// Padding above and below, in em. Room for tails and for the marks on top
  /// of Indic letters is only taken when the text has them.
  late final double up, down;

  /// Padding left and right, in em.
  late final double side;
  late double em;
  late Size size;
  final pieces = <_Piece>[];
  final glows = <(TextPainter, Offset)>[];

  /// The rectangle the words fill, without padding.
  late Rect inner;

  /// The first line.
  Rect top = Rect.zero;
  Path? plate;

  _Lettering(List<String> words, this.style, double height, double maxWidth)
    : look = _looks[style]! {
    final latin = words.join().replaceAll(RegExp('[^A-Za-z]'), '');
    final caps = latin.length > 1 && latin == latin.toUpperCase();
    font = caps ? look.capsFont ?? look.font : look.font;
    final all = words.join();
    final marks = all.characters.any(
      (c) => !_isEmoji(c) && !_loose.hasMatch(c),
    );
    up = marks ? max(look.padY, .5) : look.padY;
    final tails = all.contains(RegExp('[gjpqyQ,;çğ]'));
    down =
        look.padY +
        (tails
            ? look.below
            : marks
            ? .14
            : .03);
    // The tail of a script j reaches far to the left.
    final hook = look.grow > 1 && words.any((w) => RegExp('^[jJ]').hasMatch(w));
    side = look.padX + (hook ? .42 : 0);
    final rtl = words.any(_rightToLeft.hasMatch);
    // Right-to-left lines stay whole so that the words keep their order.
    final parts = [for (final w in words) _split(w, rtl)];
    const probe = 100.0;
    final widths = [for (final p in parts) _wordWidth(p, probe) / probe];
    final space = max(
      .24 + (look.grow - 1) * .7,
      _measure('n n', probe) / probe - _measure('nn', probe) / probe,
    );

    double fit(List<List<int>> lines) {
      final widest = lines
          .map(
            (l) =>
                l.fold(0.0, (s, i) => s + widths[i]) + space * (l.length - 1),
          )
          .reduce(max);
      final tall = lines.length * look.lead + (1 - look.lead) + up + down;
      return min(
        maxWidth / (widest + side * 2),
        height * (lines.length == 1 ? 1 : 1.6) / tall,
      );
    }

    final order = [for (var i = 0; i < words.length; i++) i];
    var lines = [order];
    em = fit(lines);
    final full = height / (1 + up + down);
    if (em < full * .8) {
      for (var a = 1; a < order.length; a++) {
        final two = [order.sublist(0, a), order.sublist(a)];
        for (final option in [
          two,
          for (var b = a + 1; b < order.length; b++)
            [two[0], order.sublist(a, b), order.sublist(b)],
        ]) {
          final e = fit(option);
          if (e > em * 1.08) {
            em = e;
            lines = option;
          }
        }
      }
    }
    em *= .995; // hinting can widen a letter by a hair

    _place(lines, parts, space, rtl);
    var widest = 0.0;
    for (var l = 0; l < lines.length; l++) {
      widest = max(widest, _lineWidth(l, lines[l].length, space));
    }
    size = Size(
      min(maxWidth, widest + side * 2 * em),
      (lines.length * look.lead + 1 - look.lead + up + down) * em,
    );
    inner = Rect.fromLTRB(
      side * em,
      up * em,
      size.width - side * em,
      size.height - down * em,
    );
    _position(lines, space);
    if (style == WordStyle.wow) plate = _spikes(.3, .34, 3);
    if (style == WordStyle.angry) plate = _spikes(.26, .3, 11);
  }

  List<(String, bool)> _split(String word, bool rtl) {
    if (rtl) return [(word, false)];
    final out = <(String, bool)>[];
    final run = StringBuffer();
    void flush() {
      if (run.isEmpty) return;
      final s = run.toString();
      run.clear();
      if (look.letters && _loose.hasMatch(s)) {
        out.addAll(s.characters.map((c) => (c, false)));
      } else {
        out.add((s, false));
      }
    }

    for (final c in word.characters) {
      if (_isEmoji(c)) {
        flush();
        out.add((c, true));
      } else {
        run.write(c);
      }
    }
    flush();
    return out;
  }

  TextPainter _lay(String s, double em, Paint? paint, {bool emoji = false}) {
    // Tamil and Hindi have no black or italic cut, and are already large.
    final plain = _loose.hasMatch(s);
    final grow = plain && font == look.font ? look.grow : 1.0;
    return TextPainter(
      textDirection: _rightToLeft.hasMatch(s)
          ? TextDirection.rtl
          : TextDirection.ltr,
      maxLines: 1,
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontFamily: emoji ? null : font,
          fontFamilyFallback: emoji
              ? const ['Apple Color Emoji']
              : [...look.others, ..._indic],
          fontSize: em * (emoji ? .8 : grow),
          fontWeight: emoji ? null : (plain ? look.weight : FontWeight.w700),
          fontStyle: plain && !emoji && (look.italic || font != look.font)
              ? FontStyle.italic
              : null,
          height: 1 / (emoji ? .8 : grow),
          leadingDistribution: TextLeadingDistribution.even,
          foreground: paint,
        ),
      ),
    )..layout();
  }

  double _measure(String s, double em, {bool emoji = false}) {
    final p = _lay(s, em, null, emoji: emoji);
    final w = p.width;
    p.dispose();
    return w;
  }

  double _wordWidth(List<(String, bool)> parts, double em) =>
      parts.fold(0.0, (s, p) => s + _measure(p.$1, em, emoji: p.$2)) +
      look.spacing * em * (parts.length - 1);

  final _wordOf = <_Piece, int>{};

  void _place(
    List<List<int>> lines,
    List<List<(String, bool)>> parts,
    double space,
    bool rtl,
  ) {
    var n = 0;
    for (final (l, line) in lines.indexed) {
      for (final w in line) {
        for (final (s, emoji) in parts[w]) {
          final coats = emoji
              ? [(_lay(s, em, null, emoji: true), Offset.zero)]
              : [
                  for (final c in _coats(style, em, n))
                    (_lay(s, em, c.paint), c.shift),
                ];
          final p = _Piece(s, emoji, l, n++, coats, coats.first.$1.width);
          _wordOf[p] = w;
          pieces.add(p);
        }
      }
    }
    this.rtl = rtl;
  }

  bool rtl = false;

  double _lineWidth(int l, int words, double space) {
    final row = pieces.where((p) => p.line == l);
    return row.fold(0.0, (s, p) => s + p.width) +
        look.spacing * em * (row.length - words) +
        space * em * (words - 1);
  }

  void _position(List<List<int>> lines, double space) {
    final glow = _glow(style, em);
    for (final (l, words) in lines.indexed) {
      final row = pieces.where((p) => p.line == l).toList();
      final width = _lineWidth(l, words.length, space);
      final y = (up + look.lead * l) * em;
      final base = row
          .where((p) => !p.emoji)
          .map(_baseline)
          .fold<double?>(null, (a, b) => a ?? b);
      var x = (size.width - width) / 2;
      if (l == 0) top = Rect.fromLTWH(x, y, width, em);
      final order = rtl ? row.reversed.toList() : row;
      for (final (i, p) in order.indexed) {
        if (i > 0) {
          x += _wordOf[order[i - 1]] == _wordOf[p]
              ? look.spacing * em
              : space * em;
        }
        final h = p.coats.first.$1.height;
        final top = p.emoji || base == null ? 0.0 : base - _baseline(p);
        p.at = Offset(x + p.width / 2, y + top + h / 2);
        p.u = row.length < 2 ? 0 : (p.at.dx - size.width / 2) / (width / 2);
        // Laughter gets louder.
        if (style == WordStyle.laugh && row.length > 2) {
          p.scale = .97 + .13 * p.u;
        }
        x += p.width;
        if (glow != null && !p.emoji) {
          glows.add((_lay(p.text, em, glow), p.at));
        }
      }
    }
  }

  double _baseline(_Piece p) =>
      p.coats.first.$1.computeDistanceToActualBaseline(TextBaseline.alphabetic);

  /// A burst that hugs the words. [reach] is how far spikes go, in em.
  Path _spikes(double reach, double step, int seed) {
    final gap = em * (look.padY - reach - .035);
    final body = Rect.fromLTRB(
      inner.left - gap,
      inner.top - gap - (up - look.padY) * em,
      inner.right + gap,
      inner.bottom + gap + (down - look.padY) * em,
    );
    final m =
        (Path()..addRRect(
              RRect.fromRectAndRadius(body, Radius.circular(.3 * em)),
            ))
            .computeMetrics()
            .first;
    final count = max(12, (m.length / (step * em)).round());
    final rnd = Random(seed);
    final path = Path();
    for (var i = 0; i < count; i++) {
      final a = m.getTangentForOffset(m.length * i / count)!;
      final b = m.getTangentForOffset(m.length * (i + .5) / count)!;
      final dir = Offset(b.vector.dy, -b.vector.dx);
      final tip =
          b.position +
          dir * em * (reach - .09) * (.55 + .45 * rnd.nextDouble());
      i == 0
          ? path.moveTo(a.position.dx, a.position.dy)
          : path.lineTo(a.position.dx, a.position.dy);
      path.lineTo(tip.dx, tip.dy);
    }
    return path..close();
  }

  void dispose() {
    for (final p in pieces) {
      for (final (t, _) in p.coats) {
        t.dispose();
      }
    }
    for (final (t, _) in glows) {
      t.dispose();
    }
  }
}

// ---------------------------------------------------------------------------
// Painting
// ---------------------------------------------------------------------------

class _WordPainter extends CustomPainter {
  final _Lettering a;
  final Animation<double> clock;
  _WordPainter(this.a, this.clock) : super(repaint: clock);

  double get em => a.em;
  Size get box => a.size;

  static double _wave(double t, [double phase = 0]) => sin(2 * pi * t + phase);

  /// 0 to 1 and back within [from]..[from]+[length] of the loop.
  static double _bump(double t, double from, double length) {
    final x = (t - from) % 1 / length;
    return x < 1 ? sin(pi * x) : 0;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = clock.value;
    canvas.save();
    // A parent may give less room than was asked for.
    final k = min(1.0, min(size.width / box.width, size.height / box.height));
    canvas.translate(
      (size.width - box.width * k) / 2,
      (size.height - box.height * k) / 2,
    );
    canvas.scale(k);
    canvas.clipRect(Offset.zero & box);
    _behind(canvas, t);
    canvas.save();
    _whole(canvas, t);
    _glows(canvas, t);
    final coats = a.pieces.map((p) => p.coats.length).reduce(max);
    for (var layer = 0; layer < coats; layer++) {
      for (final p in a.pieces) {
        // An emoji has one coat, painted last.
        final own = p.emoji ? layer - coats + 1 : layer;
        if (own < 0) continue;
        final (text, shift) = p.coats[own];
        canvas.save();
        _move(canvas, p, t);
        // A gradient starts at the canvas origin, not where text is painted.
        canvas.translate(shift.dx - text.width / 2, shift.dy - text.height / 2);
        text.paint(canvas, Offset.zero);
        canvas.restore();
      }
    }
    canvas.restore();
    _front(canvas, t);
    canvas.restore();
  }

  void _scaleMid(Canvas c, double k) {
    c.translate(box.width / 2, box.height / 2);
    c.scale(k);
    c.translate(-box.width / 2, -box.height / 2);
  }

  /// Motion of all the words together.
  void _whole(Canvas c, double t) {
    switch (a.style) {
      case WordStyle.love:
        _scaleMid(c, 1 + .035 * _bump(t, .08, .16) + .05 * _bump(t, .26, .2));
      case WordStyle.laugh:
        _scaleMid(c, 1 + .025 * _wave(t * 2));
      case WordStyle.wow:
        _scaleMid(c, 1 + .04 * _bump(t, .05, .3) - .02 * _bump(t, .5, .4));
      case WordStyle.chill:
        c.translate(0, .02 * em * _wave(t));
      default:
        break;
    }
  }

  /// Motion of one letter, or of one word in joined scripts.
  void _move(Canvas c, _Piece p, double t) {
    var dx = 0.0, dy = 0.0, turn = 0.0, sx = p.scale, sy = p.scale;
    final odd = p.i.isOdd ? 1.0 : -1.0;
    switch (a.style) {
      case WordStyle.party:
        final hop = _wave(t, p.i * .7).abs();
        dy = .05 - .13 * hop;
        turn = odd * .05 + .03 * _wave(t, p.i * 1.1);
        sx *= 1.03 - .06 * hop;
        sy *= .97 + .06 * hop;
      case WordStyle.night:
        dy = .028 * _wave(t, p.i * .55);
        turn = .012 * _wave(t, p.i * .4 + 1);
      case WordStyle.laugh:
        dy = -.02 * p.u + .03 * _wave(t * 4, p.i * 1.4);
        turn = odd * .05 + .05 * _wave(t * 3, p.i * 1.0);
      case WordStyle.angry:
        final rage = .35 + .65 * _bump(t, .15, .7);
        dx = .022 * rage * _wave(t * 10, p.i * 2.1);
        dy = odd * .022 + .018 * rage * _wave(t * 8, p.i * 1.7);
        turn = odd * .035;
      case WordStyle.sorry:
        dy = .1 * p.u * p.u - .03 + .012 * _wave(t, p.i * .5);
        turn = .1 * p.u + .02 * _wave(t, p.i * .8);
      case WordStyle.hello:
        final hop = _bump(t, .06 + .42 * (p.u + 1) / 2, .3);
        dy = -.12 * hop;
        turn = odd * .035 - odd * .12 * hop;
        sy *= 1 + .05 * hop;
      case WordStyle.wow:
        dy = .05 * p.u * p.u - .03;
        turn = .05 * p.u;
        sx *= 1.06 - .08 * p.u * p.u;
        sy = sx;
      case WordStyle.love:
      case WordStyle.chill:
      case WordStyle.neon:
        break;
    }
    c.translate(p.at.dx + dx * em, p.at.dy + dy * em);
    if (turn != 0) c.rotate(turn);
    if (sx != 1 || sy != 1) c.scale(sx, sy);
  }

  /// The neon tube dims once in a loop, softly.
  double _power(double t) => 1 - .5 * _bump(t, .5, .4);

  void _glows(Canvas c, double t) {
    if (a.glows.isEmpty) return;
    final level = a.style == WordStyle.neon ? _power(t) : .85 + .15 * _wave(t);
    c.saveLayer(
      Offset.zero & box,
      Paint()..color = Colors.white.withValues(alpha: level),
    );
    for (final (g, at) in a.glows) {
      g.paint(c, at - Offset(g.width / 2, g.height / 2));
    }
    c.restore();
  }

  void _behind(Canvas c, double t) {
    switch (a.style) {
      case WordStyle.wow:
        final path = a.plate!;
        _dieCut(c, path, const Color(0xFFFFC21A), const Color(0xFF3A0F6B));
        c.save();
        c.clipPath(path);
        _rays(c, t);
        c.restore();
      case WordStyle.angry:
        c.save();
        c.translate(.01 * em * _wave(t * 7), 0);
        _dieCut(c, a.plate!, const Color(0xFF2B0610), const Color(0xFFE8001C));
        c.restore();
      case WordStyle.neon:
        final r = RRect.fromRectAndRadius(
          (Offset.zero & box).deflate(.04 * em),
          Radius.circular(.3 * em),
        );
        c.drawRRect(r, Paint()..color = const Color(0xFF1C0F3D));
        c.drawRRect(
          r.deflate(.03 * em),
          Paint()
            ..color = const Color(0xFF6A4BC4)
            ..style = PaintingStyle.stroke
            ..strokeWidth = .03 * em,
        );
      case WordStyle.party:
        _confetti(c, t);
      case WordStyle.love:
        _hearts(c, t);
      default:
        break;
    }
  }

  void _front(Canvas c, double t) {
    switch (a.style) {
      case WordStyle.night:
        _moon(c, t);
      case WordStyle.sorry:
        _tears(c, t);
      case WordStyle.angry:
        _vein(c, t);
      case WordStyle.laugh:
        _dashes(c, t, const Color(0xFFFF7A00));
      case WordStyle.hello:
        _dashes(c, t, const Color(0xFF12C2B0));
      default:
        break;
    }
  }

  void _dieCut(Canvas c, Path path, Color fill, Color line) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    c.drawPath(
      path,
      stroke
        ..color = Colors.white
        ..strokeWidth = .15 * em,
    );
    c.drawPath(
      path,
      stroke
        ..color = line
        ..strokeWidth = .07 * em,
    );
    c.drawPath(path, Paint()..color = fill);
  }

  void _rays(Canvas c, double t) {
    final mid = Offset(box.width / 2, box.height / 2);
    final paint = Paint()..color = const Color(0xFFFFDD5C);
    const n = 14;
    final r = box.longestSide;
    for (var i = 0; i < n; i++) {
      final from = (i + t) * 2 * pi / n;
      c.drawPath(
        Path()
          ..moveTo(mid.dx, mid.dy)
          ..lineTo(mid.dx + cos(from) * r, mid.dy + sin(from) * r)
          ..lineTo(
            mid.dx + cos(from + pi / n) * r,
            mid.dy + sin(from + pi / n) * r,
          )
          ..close(),
        paint,
      );
    }
  }

  void _heart(Canvas c, Offset o, double r, Color color, double alpha) {
    final p = Path()
      ..moveTo(0, r)
      ..cubicTo(-r * 2, -r * .3, -r * .8, -r * 1.4, 0, -r * .4)
      ..cubicTo(r * .8, -r * 1.4, r * 2, -r * .3, 0, r)
      ..close();
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate((o.dx < box.width / 2 ? -.25 : .25));
    c.drawPath(
      p,
      Paint()
        ..color = Colors.white.withValues(alpha: alpha)
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = .06 * em,
    );
    c.drawPath(p, Paint()..color = color.withValues(alpha: alpha));
    c.restore();
  }

  void _hearts(Canvas c, double t) {
    final w = box.width, h = box.height;
    for (final (x, y, r, phase, color) in [
      (.25 * em, .62 * h, .1, .35, const Color(0xFFFF6FA5)),
      (w - .27 * em, .6 * h, .12, .6, const Color(0xFFF5327E)),
      (.34 * em, .34 * h, .07, .75, const Color(0xFFF5327E)),
      (w - .36 * em, .3 * h, .07, .2, const Color(0xFFFF6FA5)),
    ]) {
      final p = (t + phase) % 1;
      _heart(
        c,
        Offset(x + .03 * em * _wave(p * 2), y + (.12 - .24 * p) * em),
        r * em * (.8 + .3 * p),
        color,
        min(1, sin(pi * p) * 1.8),
      );
    }
  }

  void _confetti(Canvas c, double t) {
    final rnd = Random(4);
    final n = (box.width / em * 5).round().clamp(10, 34);
    for (var i = 0; i < n; i++) {
      final x = (i + .2 + .6 * rnd.nextDouble()) / n * box.width;
      final p = (t + rnd.nextDouble()) % 1;
      final color = _rainbow[rnd.nextInt(_rainbow.length)];
      final spin = rnd.nextDouble() * 6;
      final margin = .13 * em;
      c.save();
      c.translate(
        x.clamp(margin, box.width - margin),
        margin + p * (box.height - 2 * margin),
      );
      c.rotate(spin + 2 * pi * t);
      c.scale(1, .45 + .55 * _wave(t, spin).abs());
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: .14 * em,
            height: .09 * em,
          ),
          Radius.circular(i.isEven ? .012 * em : .04 * em),
        ),
        Paint()..color = color.withValues(alpha: min(1, sin(pi * p) * 2)),
      );
      c.restore();
    }
  }

  void _star(Canvas c, Offset o, double r, double alpha) {
    final p = Path()..moveTo(o.dx, o.dy - r);
    for (var i = 1; i < 8; i++) {
      final angle = -pi / 2 + i * pi / 4, k = i.isEven ? r : r * .36;
      p.lineTo(o.dx + cos(angle) * k, o.dy + sin(angle) * k);
    }
    p.close();
    c.drawPath(
      p,
      Paint()
        ..color = const Color(0xFF2A2272).withValues(alpha: alpha)
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = .05 * em,
    );
    c.drawPath(
      p,
      Paint()..color = const Color(0xFFFFE07A).withValues(alpha: alpha),
    );
  }

  void _moon(Canvas c, double t) {
    final w = box.width, h = box.height;
    final o = Offset(w - .24 * em, .27 * em + .015 * em * _wave(t));
    final r = .17 * em;
    final moon = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: o, radius: r)),
      Path()..addOval(
        Rect.fromCircle(center: o + Offset(-r * .5, -r * .3), radius: r * .82),
      ),
    );
    c.drawPath(
      moon,
      Paint()
        ..color = const Color(0xFF2A2272)
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = .07 * em,
    );
    c.drawPath(moon, Paint()..color = const Color(0xFFFFE07A));
    for (final (x, y, s, phase) in [
      (.2 * em, .3 * h, .11, 0.0),
      (.32 * em, h - .16 * em, .07, 2.0),
      (w - .2 * em, .74 * h, .09, 4.0),
      (w * .5, .11 * em, .065, 1.0),
    ]) {
      final shine = .75 + .25 * _wave(t, phase);
      _star(c, Offset(x, y), s * em * (.8 + .2 * shine), shine);
    }
  }

  void _tears(Canvas c, double t) {
    // Under the first and the last letter, like the corners of two eyes.
    final low = a.pieces.where((p) => p.line == a.pieces.last.line).toList();
    for (final (x, phase) in [
      (low.first.at.dx, .45),
      if (low.last.at.dx - low.first.at.dx > em) (low.last.at.dx, .95),
    ]) {
      final p = (t + phase) % 1;
      final alpha = min(1.0, sin(pi * p) * 2);
      final r = .075 * em * min(1.0, .5 + p * 2);
      final o = Offset(x, box.height - (.42 - .28 * p * p) * em);
      final drop = Path()
        ..moveTo(o.dx, o.dy - r * 1.9)
        ..cubicTo(
          o.dx + r * .4,
          o.dy - r,
          o.dx + r,
          o.dy - r * .4,
          o.dx + r,
          o.dy, //
        )
        ..arcToPoint(Offset(o.dx - r, o.dy), radius: Radius.circular(r))
        ..cubicTo(
          o.dx - r,
          o.dy - r * .4,
          o.dx - r * .4,
          o.dy - r, //
          o.dx,
          o.dy - r * 1.9,
        )
        ..close();
      c.drawPath(
        drop,
        Paint()
          ..color = Colors.white.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .05 * em,
      );
      c.drawPath(
        drop,
        Paint()..color = const Color(0xFF39A7F5).withValues(alpha: alpha),
      );
      c.drawCircle(
        o + Offset(-r * .35, r * .1),
        r * .25,
        Paint()..color = Colors.white.withValues(alpha: alpha * .9),
      );
    }
  }

  /// The comic mark for a throbbing vein.
  void _vein(Canvas c, double t) {
    final o = Offset(box.width - .3 * em, .3 * em);
    final k = .15 * em * (1 + .12 * _wave(t * 2));
    final p = Path();
    for (var i = 0; i < 4; i++) {
      final m = Matrix4.translationValues(o.dx, o.dy, 0)
        ..rotateZ(i * pi / 2 + .2)
        ..scaleByDouble(k, k, 1, 1);
      p.addPath(
        Path()
          ..moveTo(.25, -1)
          ..quadraticBezierTo(.25, -.25, 1, -.25),
        Offset.zero,
        matrix4: m.storage,
      );
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    c.drawPath(
      p,
      paint
        ..color = Colors.white
        ..strokeWidth = .13 * em,
    );
    c.drawPath(
      p,
      paint
        ..color = const Color(0xFFE8001C)
        ..strokeWidth = .065 * em,
    );
  }

  /// Small lines of movement at both ends.
  void _dashes(Canvas c, double t, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeWidth = .05 * em;
    final out = .03 * em * _wave(t * 2);
    for (final (o, side) in [
      (Offset(a.top.left - .02 * em, a.top.top + .24 * em), -1.0),
      (Offset(a.top.right + .02 * em, a.top.top + .24 * em), 1.0),
    ]) {
      for (final (angle, long) in [(-.95, .07), (-.45, .1), (.05, .07)]) {
        final d = Offset(cos(angle) * side, sin(angle));
        c.drawLine(
          o + d * (.14 * em + out),
          o + d * ((.14 + long) * em + out),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_WordPainter old) => old.a != a;
}
