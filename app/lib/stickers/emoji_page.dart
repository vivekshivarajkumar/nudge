import '../core/theme.dart';

import 'package:flutter/material.dart';

/// The usual emojis, drawn by the phone. Only ones that phones from 2018 on
/// know.
const emojiGroups = {
  'Love': '❤️ 🥰 😍 😘 😚 😙 😗 💕 💞 💓 💗 💖 💘 💝 💋 💑 💏 💌 💍 💐 🌹 🧡 💛 💚 💙 💜 🖤 ❣️ 💔 💟 😻 👩‍❤️‍👨 👪 👶',
  'Faces': '😀 😃 😄 😁 😆 😅 😂 🤣 😊 😇 🙂 🙃 😉 😌 😋 😛 😜 🤪 😝 🤑 🤗 🤭 🤫 🤔 🤐 🤨 😐 😑 😶 😏 😒 🙄 😬 😔 😪 🤤 😴 😷 🤒 🤕 🤢 🤮 🤧 🥵 🥶 🥴 😵 🤯 🤠 🥳 😎 🤓 🧐 😕 🙁 😮 😯 😲 😳 🥺 😦 😨 😰 😥 😢 😭 😱 😖 😣 😞 😓 😩 😫 😤 😡 😠 🤬 😈 👿 💀 💩 🤡 👻 👽 🤖 🙈 🙉 🙊',
  'Hands': '👍 👎 👌 ✌️ 🤞 🤟 🤘 🤙 👈 👉 👆 👇 ☝️ ✋ 🤚 🖐️ 👋 👏 🙌 👐 🤲 🤝 🙏 💪 👊 ✊ 🤛 🤜 💅 💃 🕺 🙋‍♀️ 🙋‍♂️ 🤷‍♀️ 🤷‍♂️ 🤦‍♀️ 🤦‍♂️ 🙆‍♀️ 🙅‍♀️ 👀 👑',
  'Animals and nature': '🐶 🐱 🐭 🐹 🐰 🦊 🐻 🐼 🐨 🐯 🦁 🐮 🐷 🐸 🐵 🐔 🐧 🐥 🦆 🦉 🦄 🐝 🦋 🐌 🐞 🐢 🐙 🐬 🐳 🐘 🦚 🦜 🌸 🌺 🌻 🌷 🌼 🍀 🌿 🌴 🌙 ⭐ 🌟 ✨ ☀️ 🌈 ☁️ 🌧️ ⚡ ❄️ 🔥 💧 🌊',
  'Food': '☕ 🍵 🥤 🍕 🍔 🍟 🌮 🍜 🍛 🍚 🍲 🥗 🍿 🍩 🍪 🎂 🍰 🧁 🍫 🍬 🍭 🍦 🍨 🥭 🍎 🍌 🍉 🍇 🍓 🍒 🍍 🥥 🌶️ 🥞 🍳 🍞 🍗 🥂 🍻',
  'Fun and things': '🎉 🎊 🎁 🎈 🎆 🎇 🎵 🎶 🎤 🎧 🎸 🎬 🎮 🏏 ⚽ 🏆 🥇 🚗 🏍️ 🚌 🚆 ✈️ 🏠 🏖️ 📷 📱 💻 ⏰ 💡 💰 📚 ✏️ 💯 ✅ ❌ ❓ ❗ 💤 💬 🔔 🔒',
};

/// Tap a standard emoji to insert it into the draft.
class EmojiPage extends StatelessWidget {
  final ValueChanged<String> onPick;
  const EmojiPage({super.key, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return CustomScrollView(
      slivers: [
        for (final MapEntry(key: name, value: list) in {
          for (final g in emojiGroups.entries) g.key: g.value.split(' '),
        }.entries) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
              child: Text(
                name,
                style: TextStyle(
                  color: skin.muted,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 54,
              ),
              itemCount: list.length,
              itemBuilder: (_, i) => InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => onPick(list[i]),
                child: Center(
                  child: Text(
                    list[i],
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(fontSize: 29),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

final _emoji = RegExp(
  r'^(?:\p{Extended_Pictographic}|\p{Regional_Indicator})',
  unicode: true,
);

bool isOnlyEmoji(String text) {
  final parts = text.replaceAll(RegExp(r'\s'), '').characters;
  return parts.isNotEmpty && parts.every(_emoji.hasMatch);
}

/// Lettering is drawn with letters only.
String withoutEmojis(String text) =>
    text.characters.where((c) => !_emoji.hasMatch(c)).toString().trim();

/// One to three emojis and nothing else are shown big, without a bubble.
bool isBigEmoji(String text) =>
    text.length < 60 &&
    isOnlyEmoji(text) &&
    text.replaceAll(RegExp(r'\s'), '').characters.length <= 3;
