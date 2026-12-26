/// Sweet names to call each other by, all in English letters. English first
/// with fifty each. Other languages say what the name means.
class CuteNames {
  final String language;
  final List<(String, String)> her, him;
  CuteNames._(this.language, String her, String him)
    : her = _read(her),
      him = _read(him);

  static List<(String, String)> _read(String s) => [
    for (final n in s.split(','))
      (
        n.split('=').first.trim(),
        n.contains('=') ? n.split('=')[1].trim() : '',
      ),
  ];
}

final cuteNames = [
  CuteNames._(
    'English',
    'Angel, Baby Girl, Babydoll, Beautiful, Bubbles, Bunny, Buttercup, '
        'Butterfly, Candy, Cherry, Cinnamon, Cookie, Cuddles, Cupcake, Cutie Pie, '
        'Daisy, Darling, Diamond, Dimples, Dove, Dream Girl, Fairy, Gorgeous, '
        'Honeybee, Jellybean, Ladybug, Little One, Love Bug, Lovely, Marshmallow, '
        'Moonlight, My Queen, Peaches, Pearl, Petal, Precious, Princess, Pumpkin, '
        'Rosebud, Snowflake, Sparkle, Starlight, Strawberry, Sugar Plum, Sunshine, '
        'Sweet Pea, Sweetheart, Sweetie, Twinkle, Wifey',
    'Baby Boy, Bear, Beloved, Better Half, Big Guy, Boo, Bubba, Buddy, '
        'Captain, Casanova, Champ, Charming, Cowboy, Cuddle Bear, Cuddle Monster, '
        'Cutie, Dear Heart, Dimple Boy, Dream Boy, Dreamboat, Favourite, '
        'Handsome, Hero, Heartbeat, Heartthrob, Honey Bear, Honey Bun, Hotshot, '
        'Hubby, Hunk, King, Knight, Lion, Lover Boy, Macho Man, Mister, '
        'My King, My Man, My Person, Panda, Prince, Prince Charming, Rockstar, '
        'Romeo, Snuggles, Stud Muffin, Sugar Bear, Superman, Teddy Bear, Tiger',
  ),
  CuteNames._(
    'Tamil',
    'Chellam=darling, Kannamma=dear one, Thangam=gold, Kutty=little one, '
        'Azhagi=beautiful, Uyire=my life, Anbe=my love, Muthu=pearl, '
        'Pattu=silk, Rasathi=queen, Mayil=peacock, Kuyil=songbird, Devathai=angel',
    'Kanna=dear one, Chellam=darling, Thangam=gold, Raja=king, '
        'Uyire=my life, Anbe=my love, Azhaga=handsome, Mama=for a sweetheart, '
        'Machan=for a sweetheart, Rasa=king, Singam=lion, Maara=god of love',
  ),
  CuteNames._(
    'Hindi',
    'Jaan=my life, Jaanu=my life, Sona=gold, Rani=queen, Pari=fairy, '
        'Gudiya=doll, Chanda=moon, Titli=butterfly, Shona=precious, '
        'Meri Jaan=my life, Dilruba=heart stealer, Jaaneman=beloved',
    'Jaan=my life, Jaanu=my life, Raja=king, Sona=gold, Babu=baby, '
        'Shona=precious, Hero=hero, Sher=lion, Dilbar=beloved, '
        'Sanam=beloved, Saajan=beloved, Cheetah=fast one',
  ),
  CuteNames._(
    'Telugu',
    'Bangaram=gold, Bujji=little one, Kanna=dear one, Bujjamma=little one, '
        'Chinni=tiny one, Muddu=cute one, Chitti=little one, Priya=dear, '
        'Navvula Rani=queen of smiles',
    'Bangaram=gold, Bujji=little one, Kanna=dear one, Raja=king, '
        'Chinna=little one, Nanna=dear one, Priyathama=beloved, Bava=for a sweetheart',
  ),
  CuteNames._(
    'Malayalam',
    'Muthe=my pearl, Chakkare=my sugar, Ponne=my gold, Kunje=little one, '
        'Mole=dear girl, Thankam=gold, Omane=darling, Sundari=beautiful, Kanmani=apple of my eye',
    'Muthe=my pearl, Chakkare=my sugar, Ponne=my gold, Kunje=little one, '
        'Mone=dear boy, Kanna=dear one, Etta=for a sweetheart, Sundara=handsome',
  ),
  CuteNames._(
    'Kannada',
    'Chinna=gold, Bangara=gold, Muddu=cute one, Kanda=little one, '
        'Putti=little girl, Ratna=gem, Gombe=doll, Chinnu=dear one, Sundari=beautiful',
    'Chinna=gold, Bangara=gold, Muddu=cute one, Kanda=little one, '
        'Putta=little boy, Raja=king, Chinnu=dear one, Simha=lion',
  ),
  CuteNames._(
    'Bengali',
    'Shona=gold, Jaan=my life, Sonamoni=golden jewel, Pakhi=little bird, '
        'Moyna=songbird, Pori=fairy, Rani=queen, Misti=sweet, Putul=doll',
    'Shona=gold, Jaan=my life, Babu=baby, Raja=king, Moyna=songbird, '
        'Pagol=crazy one, Priyo=dear',
  ),
  CuteNames._(
    'Marathi',
    'Pillu=little one, Sonu=golden one, Chimni=little sparrow, Rani=queen, '
        'Baby=baby, Pari=fairy, Chakuli=sweet little girl',
    'Pillu=little one, Sonu=golden one, Raja=king, Bachcha=kid, '
        'Bokya=tomcat, Wagh=tiger',
  ),
  CuteNames._(
    'Gujarati',
    'Dikku=dear one, Jaanu=my life, Rani=queen, Vhali=beloved, '
        'Dhingli=doll, Pari=fairy, Chakli=little sparrow',
    'Dikku=dear one, Jaanu=my life, Raja=king, Vhala=beloved, '
        'Sinh=lion, Hiro=hero',
  ),
  CuteNames._(
    'Punjabi',
    'Soniye=beautiful, Heeriye=my diamond, Jaan=my life, Rani=queen, '
        'Makhna=soft as butter, Kudiye=girl, Billo=light-eyed girl',
    'Sohneya=handsome, Heera=diamond, Jaan=my life, Mahi=beloved, '
        'Makhna=soft as butter, Ranjha=true lover, Sher=lion, Channa=moon',
  ),
  CuteNames._(
    'Urdu',
    'Jaaneman=beloved, Mehbooba=beloved, Noor=light, Gulab=rose, '
        'Chand=moon, Jaan-e-Jahan=life of my world, Shehzadi=princess',
    'Janum=beloved, Mehboob=beloved, Chand=moon, Shehzada=prince, '
        'Humsafar=travels with me, Dildar=big-hearted',
  ),
  CuteNames._(
    'Spanish',
    'Mi Amor=my love, Cariño=darling, Mi Reina=my queen, Princesa=princess, '
        'Corazón=heart, Mi Cielo=my sky, Preciosa=precious, Muñeca=doll, Bonita=pretty',
    'Mi Amor=my love, Cariño=darling, Mi Rey=my king, Príncipe=prince, '
        'Corazón=heart, Mi Cielo=my sky, Guapo=handsome, Osito=teddy bear, Papi=for a sweetheart',
  ),
  CuteNames._(
    'French',
    'Mon Amour=my love, Chérie=darling, Ma Belle=my beauty, Mon Ange=my angel, '
        'Princesse=princess, Ma Puce=my little flea, Mon Coeur=my heart, Ma Biche=my doe',
    'Mon Amour=my love, Chéri=darling, Mon Coeur=my heart, Mon Ange=my angel, '
        'Mon Prince=my prince, Mon Chou=my cream puff, Doudou=cuddly toy, Mon Lapin=my rabbit',
  ),
  CuteNames._(
    'Italian',
    'Amore=love, Tesoro=treasure, Bella=beautiful, Stellina=little star, '
        'Principessa=princess, Cara=dear, Vita Mia=my life, Dolcezza=sweetness',
    'Amore=love, Tesoro=treasure, Bello=handsome, Caro=dear, '
        'Principe=prince, Vita Mia=my life, Orsetto=teddy bear, Cucciolo=puppy',
  ),
  CuteNames._(
    'Portuguese',
    'Meu Amor=my love, Querida=dear, Princesa=princess, Linda=beautiful, '
        'Docinho=little sweet, Minha Flor=my flower, Fofa=cute, Anjo=angel',
    'Meu Amor=my love, Querido=dear, Príncipe=prince, Lindo=handsome, '
        'Meu Rei=my king, Fofo=cute, Gatinho=kitten, Mozão=big love',
  ),
  CuteNames._(
    'German',
    'Schatz=treasure, Liebling=darling, Süße=sweet one, Engel=angel, '
        'Maus=mouse, Prinzessin=princess, Mausi=little mouse, Sonnenschein=sunshine',
    'Schatz=treasure, Liebling=darling, Süßer=sweet one, Bärchen=little bear, '
        'Hase=bunny, Prinz=prince, Tiger=tiger, Held=hero',
  ),
  CuteNames._(
    'Dutch',
    'Schatje=little treasure, Liefje=little love, Lieverd=darling, '
        'Prinses=princess, Engeltje=little angel, Popje=little doll',
    'Schatje=little treasure, Lieverd=darling, Liefje=little love, '
        'Prins=prince, Beertje=little bear, Knapperd=handsome',
  ),
  CuteNames._(
    'Russian',
    'Lyubimaya=beloved, Zolotse=little gold, Solnyshko=little sun, '
        'Milaya=dear, Zayka=little bunny, Kotyonok=kitten, Printsessa=princess',
    'Lyubimy=beloved, Zolotse=little gold, Solnyshko=little sun, '
        'Mily=dear, Zaychik=little bunny, Kotik=little cat, Medvezhonok=little bear',
  ),
  CuteNames._(
    'Turkish',
    'Aşkım=my love, Canım=my life, Güzelim=my beauty, Prensesim=my princess, '
        'Bebeğim=my baby, Meleğim=my angel, Çiçeğim=my flower, Balım=my honey',
    'Aşkım=my love, Canım=my life, Yakışıklım=my handsome, Prensim=my prince, '
        'Bebeğim=my baby, Aslanım=my lion, Tatlım=my sweet, Kahramanım=my hero',
  ),
  CuteNames._(
    'Arabic',
    'Habibti=my love, Hayati=my life, Omri=my life, Rouhi=my soul, '
        'Amira=princess, Qamar=moon, Albi=my heart, Malaki=my angel',
    'Habibi=my love, Hayati=my life, Omri=my life, Rouhi=my soul, '
        'Amir=prince, Albi=my heart, Batal=hero, Asad=lion',
  ),
  CuteNames._(
    'Persian',
    'Azizam=my dear, Eshgham=my love, Jigaram=my dearest, Khoshgelam=my beauty, '
        'Joonam=my life, Nafasam=my breath, Golam=my flower',
    'Azizam=my dear, Eshgham=my love, Jigaram=my dearest, Joonam=my life, '
        'Nafasam=my breath, Shahzadeh=prince, Ghahreman=hero',
  ),
  CuteNames._(
    'Korean',
    'Jagiya=darling, Yeobo=honey, Aegiya=baby, Gongjunim=princess, '
        'Yeppeuni=pretty one, Nae Sarang=my love, Cheonsa=angel',
    'Jagiya=darling, Yeobo=honey, Oppa=for a sweetheart, Aegiya=baby, '
        'Wangjanim=prince, Nae Sarang=my love, Gomdori=teddy bear',
  ),
  CuteNames._(
    'Japanese',
    'Hime=princess, Tenshi=angel, Koibito=sweetheart, Kawaiko=cute girl, '
        'Hana=flower, Hoshi=star, Usagi=bunny',
    'Ouji=prince, Koibito=sweetheart, Kuma=bear, Hoshi=star, '
        'Taiyo=sun, Danna=hubby, Tora=tiger',
  ),
  CuteNames._(
    'Chinese',
    'Baobei=treasure, Qin Ai De=dearest, Baobao=baby, Tianxin=sweetheart, '
        'Xiao Gongzhu=little princess, Laopo=wifey, Tianshi=angel',
    'Baobei=treasure, Qin Ai De=dearest, Baobao=baby, Wangzi=prince, '
        'Laogong=hubby, Shuaige=handsome, Xiao Xiong=little bear',
  ),
  CuteNames._(
    'Indonesian',
    'Sayang=darling, Cinta=love, Cantik=beautiful, Manis=sweet, '
        'Bidadari=angel, Putri=princess, Bunga=flower',
    'Sayang=darling, Cinta=love, Ganteng=handsome, Pangeran=prince, '
        'Abang=for a sweetheart, Manis=sweet, Pahlawan=hero',
  ),
  CuteNames._(
    'Filipino',
    'Mahal=love, Ganda=beautiful, Prinsesa=princess, Sinta=beloved, '
        'Irog=beloved, Tala=star, Langga=darling',
    'Mahal=love, Pogi=handsome, Prinsipe=prince, Sinta=beloved, '
        'Irog=beloved, Langga=darling, Bayani=hero',
  ),
  CuteNames._(
    'Swahili',
    'Mpenzi=beloved, Malkia=queen, Malaika=angel, Kipenzi=favourite, '
        'Mrembo=beautiful, Ua=flower, Nyota=star',
    'Mpenzi=beloved, Mfalme=king, Kipenzi=favourite, Simba=lion, '
        'Shujaa=hero, Nyota=star, Asali=honey',
  ),
];

/// The same kind of names in their own letters, and other ways to write them.
const _more =
    'Baby, Babe, Honey, Sweety, Chellame, Chellakutty, Kanne, Kutti, Thangame, '
    'Pattukutty, Ammu, Jaanu, Janu, Shonu, '
    'கண்ணா, கண்ணே, கண்ணம்மா, செல்லம், செல்லமே, தங்கம், தங்கமே, குட்டி, உயிரே, '
    'அன்பே, ராசாத்தி, जान, जानू, जानेमन, सोना, शोना, बाबू, రాణి, బంగారం, '
    'బుజ్జి, కన్నా, മുത്തേ, ചക്കരേ, പൊന്നേ, ಚಿನ್ನ, ಬಂಗಾರ, ಮುದ್ದು, حبيبي, حبيبتي';

final _all = {
  for (final l in cuteNames)
    for (final (n, _) in [...l.her, ...l.him]) n.toLowerCase(),
  for (final n in _more.split(',')) n.trim().toLowerCase(),
};
final _around = RegExp(r'^[^\p{L}\p{N}]+|[^\p{L}\p{M}\p{N}]+$', unicode: true);

/// The cute name, or the nickname [nick], when [text] is that and nothing
/// else. Within a sentence a name is just a word.
String? cuteName(String text, [String? nick]) {
  if (text.length > 80) return null;
  final name = text
      .replaceAll(RegExp('[\uFE00-\uFE0F]'), '') // hidden parts of emojis
      .replaceAll(_around, '');
  final small = name.toLowerCase();
  if (name.isEmpty || !(_all.contains(small) || small == nick?.toLowerCase())) {
    return null;
  }
  return name[0].toUpperCase() + name.substring(1);
}

/// A few ideas for a nickname, following what is being typed.
List<String> nameIdeas(String typed) {
  final start = typed.trim().toLowerCase();
  if (start.isEmpty) {
    return const ['Kanna', 'Chellam', 'Sweetheart', 'Jaanu', 'Sunshine'];
  }
  return {
    for (final l in cuteNames)
      for (final (n, _) in [...l.her, ...l.him])
        if (n.toLowerCase().startsWith(start) && n.toLowerCase() != start) n,
  }.take(4).toList();
}
