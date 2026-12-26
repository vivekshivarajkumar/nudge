import 'package:flutter/material.dart';

import '../widgets/cute_icons.dart';

import '../core/theme.dart';
import '../emoji/emoji_view.dart';
import '../widgets/common.dart';
import 'splash_screen.dart';
import 'your_profile_screen.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SplashPage(
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const _Hearts(),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Hero(
                          tag: 'heart',
                          child: HeartMark(
                            size: 50,
                            color: Colors.white,
                            face: Brand.berry,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Wordmark(),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      Brand.tagline,
                      style: TextStyle(color: Colors.white, fontSize: 17),
                    ),
                  ],
                ),
              ),
              Text(
                'No phone number needed',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 15),
              ),
              const SizedBox(height: 14),
              BigButton(
                'Get started',
                white: true,
                onPressed: () => Navigator.of(context).push(yourProfileRoute()),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Three of Nudge's own hearts, close together.
class _Hearts extends StatelessWidget {
  const _Hearts();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 320,
    height: 230,
    child: Stack(
      alignment: Alignment.center,
      children: [
        for (final (mood, x, y, size, turn) in const [
          ('😂', -98.0, 34.0, 122.0, -.2),
          ('😎', 98.0, 34.0, 122.0, .2),
          ('🥰', 0.0, -6.0, 190.0, 0.0),
        ])
          Transform.translate(
            offset: Offset(x, y),
            child: Transform.rotate(
              angle: turn,
              child: EmojiView.ours(mood, size: size, play: true),
            ),
          ),
      ],
    ),
  );
}
