/// Emojis for what is being written. Only for a clear feeling or moment, and
/// worked out on the phone: nothing typed goes anywhere.
enum _Mood {
  sad('😢 🥺 💔'),
  miss('🥺 🤗 ❤️'),
  comfort('🤗 ❤️ 🥺'),
  happy('😊 🥳 😄'),
  love('❤️ 😘 🥰'),
  laugh('😂 😄'),
  angry('😡'),
  sorry('🥺 🙏'),
  thanks('🙏 😊'),
  night('😴 😘'),
  morning('😊 ❤️'),
  birthday('🥳 🤗 ❤️'),
  congrats('🥳 😄'),
  tired('😴'),
  sick('🤒'),
  scared('😱'),
  hungry('😋');

  final String emojis;
  const _Mood(this.emojis);

  bool get down => this == sad || this == angry || this == sick;
  bool get up => this == happy || this == laugh;
}

/// Whole words only, longest first. Also some Tamil and Hindi, as typed.
const _phrases = {
  'happy birthday': _Mood.birthday,
  'hbd': _Mood.birthday,
  'good night': _Mood.night,
  'goodnight': _Mood.night,
  'gn': _Mood.night,
  'sweet dreams': _Mood.night,
  'good morning': _Mood.morning,
  'gm': _Mood.morning,
  'miss you': _Mood.miss,
  'miss u': _Mood.miss,
  'missing you': _Mood.miss,
  'missing u': _Mood.miss,
  'missed you': _Mood.miss,
  'love you': _Mood.love,
  'love u': _Mood.love,
  'luv u': _Mood.love,
  'luv you': _Mood.love,
  'i love': _Mood.love,
  'ily': _Mood.love,
  'feeling low': _Mood.sad,
  'feel low': _Mood.sad,
  'feeling bad': _Mood.sad,
  'broke my heart': _Mood.sad,
  'heart is broken': _Mood.sad,
  'thank you': _Mood.thanks,
  'thank u': _Mood.thanks,
  'well done': _Mood.congrats,
  'so proud': _Mood.congrats,
  'sad': _Mood.sad,
  'cry': _Mood.sad,
  'crying': _Mood.sad,
  'cried': _Mood.sad,
  'upset': _Mood.sad,
  'lonely': _Mood.sad,
  'heartbroken': _Mood.sad,
  'unhappy': _Mood.sad,
  'depressed': _Mood.sad,
  'sogam': _Mood.sad,
  'sogama': _Mood.sad,
  'dukhi': _Mood.sad,
  'udaas': _Mood.sad,
  'udas': _Mood.sad,
  'சோகம்': _Mood.sad,
  'दुखी': _Mood.sad,
  'happy': _Mood.happy,
  'yay': _Mood.happy,
  'excited': _Mood.happy,
  'khush': _Mood.happy,
  'santhosham': _Mood.happy,
  'sandhosham': _Mood.happy,
  'மகிழ்ச்சி': _Mood.happy,
  'खुश': _Mood.happy,
  'lol': _Mood.laugh,
  'lmao': _Mood.laugh,
  'rofl': _Mood.laugh,
  'angry': _Mood.angry,
  'furious': _Mood.angry,
  'kovam': _Mood.angry,
  'gussa': _Mood.angry,
  'sorry': _Mood.sorry,
  'maaf': _Mood.sorry,
  'mannichidu': _Mood.sorry,
  'thanks': _Mood.thanks,
  'thx': _Mood.thanks,
  'nandri': _Mood.thanks,
  'shukriya': _Mood.thanks,
  'congrats': _Mood.congrats,
  'congratulations': _Mood.congrats,
  'tired': _Mood.tired,
  'sleepy': _Mood.tired,
  'exhausted': _Mood.tired,
  'fever': _Mood.sick,
  'unwell': _Mood.sick,
  'scared': _Mood.scared,
  'hungry': _Mood.hungry,
  'pasikudhu': _Mood.hungry,
};

const _not = {
  'not', 'dont', 'isnt', 'arent', 'wasnt', 'didnt', 'aint', 'no', 'never', //
  'cant', 'without', 'nahi', 'nahin', 'illa', 'illai',
};

final _laugh = RegExp(r'^(?:(?:ha){2,}h?|(?:he){2,}h?)$');
final _stretched = RegExp(r'(.)\1{2,}', unicode: true);
final _picture = RegExp(r'\p{Extended_Pictographic}', unicode: true);

bool hasPicture(String text) => _picture.hasMatch(text);

final _word = RegExp(r"[\p{L}\p{M}\p{N}'’]+", unicode: true);

String _plain(String word) => word
    .toLowerCase()
    .replaceAll(RegExp(r"['’]"), '')
    .replaceAllMapped(_stretched, (m) => m[1]!);

/// The feeling in [text], and from where to where it is said. [asked] is a
/// question about it, whose words still matter.
({_Mood mood, int start, int end, bool asked})? _find(String text) {
  if (_picture.hasMatch(text)) return null; // they chose their own
  // Only what is being said now, not the start of a long message.
  final now = RegExp(r'[^.!?\n]+[.!?]*\s*$').firstMatch(text);
  if (now == null) return null;
  final asks = now[0]!.contains('?');
  final at = [
    for (final m in _word.allMatches(text, now.start))
      if (_plain(m[0]!).isNotEmpty) m,
  ];
  final words = [for (final m in at) _plain(m[0]!)];
  if (words.length > 25) return null;

  final moods = <_Mood>[];
  var start = 0, end = 0, asked = false;
  for (var i = 0; i < words.length; i++) {
    _Mood? mood;
    var used = 1;
    for (var n = 3; n > 0 && mood == null; n--) {
      if (i + n > words.length) continue;
      mood = _phrases[words.sublist(i, i + n).join(' ')];
      used = n;
    }
    if (mood == null && _laugh.hasMatch(words[i])) mood = _Mood.laugh;
    if (mood == null) continue;
    var first = i, last = i + used - 1;
    asked = false;
    final before = words.sublist(i < 3 ? 0 : i - 3, i);
    final after = words.skip(i + used).take(1); // "khush nahi"
    if (before.any(_not.contains) || after.any(_not.contains)) {
      mood = switch (mood) {
        _Mood.happy => _Mood.sad,
        _Mood.sad || _Mood.scared => _Mood.comfort, // "don't cry"
        _ => null,
      };
      if (after.any(_not.contains)) last++;
      if (before.any(_not.contains))
        first = words.lastIndexWhere(_not.contains, i);
    } else if (asks && (mood.down || mood == _Mood.scared)) {
      mood = _Mood.comfort; // "are you sad?"
      asked = true;
    }
    if (mood == null) return null;
    moods.add(mood);
    start = at[first].start;
    end = at[last].end;
    i += used - 1;
  }
  if (moods.isEmpty) return null;
  if (moods.any((m) => m.up) && moods.any((m) => m.down)) return null;
  return (mood: moods.last, start: start, end: end, asked: asked);
}

/// At most three emojis, or none when the feeling is not plain.
List<String> suggestEmojis(String text) =>
    _find(text)?.mood.emojis.split(' ') ?? const [];

/// Words that say nothing more once the feeling is a picture.
const _filler = {
  'i', 'im', 'am', 'me', 'my', 'so', 'very', 'really', 'too', 'much', 'soo', //
  'feeling', 'feel', 'a', 'you', 'u', 'it', 'is', 'just', 'lot', 'da', 'di',
  'ra', 'baby', 'babe', 'dear', 'romba', 'bahut', 'chala', 'main', 'mein',
  'hoon', 'hu', 'hun', 'hai', 'naan', 'nenu',
};

/// [text] with [emoji] in place of the feeling: the whole message when it
/// says nothing else, or only those words.
String withFeeling(String text, String emoji) {
  final found = _find(text);
  if (found == null || found.asked) return '${text.trimRight()} $emoji'.trim();
  final before = text.substring(0, found.start);
  final after = text.substring(found.end);
  final rest = _word.allMatches('$before $after').map((m) => _plain(m[0]!));
  if (rest.every(_filler.contains)) return emoji;
  return '$before$emoji$after'.trim();
}
