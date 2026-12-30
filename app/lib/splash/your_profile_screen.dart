import 'dart:math';

import '../faces/face.dart';
import '../widgets/dusk_sky.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/chat_server.dart';
import '../core/road.dart';
import '../core/store.dart';
import '../profile/log_out.dart';
import '../main.dart';
import '../core/haptics.dart';
import '../core/theme.dart';
import '../looks/bubble/bubble.dart';
import '../widgets/wordmark.dart';
import '../widgets/common.dart';
import 'open_chats.dart';

/// Glides in after Welcome.
Route<void> yourProfileRoute() => PageRouteBuilder(
  transitionDuration: const Duration(milliseconds: 650),
  reverseTransitionDuration: const Duration(milliseconds: 400),
  pageBuilder: (_, _, _) => const YourProfileScreen(),
  transitionsBuilder: (context, a, _, child) => FadeTransition(
    opacity: CurvedAnimation(parent: a, curve: const Interval(0, .6)),
    child: MediaQuery.disableAnimationsOf(context)
        ? child
        : SlideTransition(
            position: Tween(
              begin: const Offset(0, .12),
              end: Offset.zero,
            ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
            child: child,
          ),
  ),
);

class YourProfileScreen extends StatefulWidget {
  const YourProfileScreen({super.key});
  @override
  State<YourProfileScreen> createState() => _YourProfileScreenState();
}

class _YourProfileScreenState extends State<YourProfileScreen> {
  final _name = TextEditingController();
  final _faceKey = GlobalKey();
  var _face = randomFace(Random.secure());
  var _leaving = false;

  final _address = TextEditingController();
  var _own = false;
  String? _problem;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    final name = _name.text.trim();
    if (name.isEmpty || _leaving) return;
    final store = StoreScope.read(context);
    final server = _own ? ChatServer.parse(_address.text) : ChatServer.main;
    if (_own && server == null) {
      return setState(
        () => _problem = 'Enter an address like https://chat.example.com',
      );
    }
    setState(() {
      _leaving = true;
      _problem = null;
    });
    FocusScope.of(context).unfocus();
    Haptics.play(Haptic.tap);
    final ok = server == null || await store.signIn(server);
    if (!mounted) return;
    if (!ok) {
      return setState(() {
        _leaving = false;
        _problem = Road.hidden
            ? 'No Nudge server answered at ${server.host} through Tor'
            : 'No Nudge server answered at ${server.host}';
      });
    }
    store.saveProfile(
      (p) => p
        ..name = name
        ..face = _face,
    );
    final box = _faceKey.currentContext!.findRenderObject()! as RenderBox;
    Navigator.of(context).pushAndRemoveUntil(
      openChats(
        name: name,
        face: _face,
        from: box.localToGlobal(box.size.center(Offset.zero)),
      ),
      (_) => false,
    );
  }

  /// The server sees the IP address then. The switch above the chats says so.
  Future<void> _directly() async {
    await StoreScope.read(context).hideAddress(false);
    if (mounted) await _continue();
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final top = MediaQuery.paddingOf(context).top;
    const face = 148.0;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: skin.bars.clear,
      child: Scaffold(
        backgroundColor: skin.page,
        body: SingleChildScrollView(
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                height: top + (typing ? 170 : 290),
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.topCenter,
                  children: [
                    Positioned.fill(
                      bottom: face / 2,
                      child: skin.isDusk
                          ? ClipRRect(
                              borderRadius: const BorderRadius.vertical(
                                bottom: Radius.elliptical(260, 46),
                              ),
                              child: CustomPaint(
                                painter: DuskSky(planet: false),
                              ),
                            )
                          : DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.vertical(
                                  bottom: Radius.elliptical(
                                    260,
                                    skin.kit is BubbleKit ? 46 : 0,
                                  ),
                                ),
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: skin.backdrop,
                                ),
                              ),
                            ),
                    ),
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      top: typing ? -80 : top + 34,
                      child: const Wordmark(width: 136),
                    ),
                    Positioned(
                      bottom: 0,
                      child: Container(
                        key: _faceKey,
                        padding: const EdgeInsets.all(6),
                        // The other looks frame a picture themselves.
                        decoration: skin.kit is! BubbleKit
                            ? null
                            : BoxDecoration(
                                color: skin.page,
                                borderRadius: skin.round(face / 2),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x22000000),
                                    blurRadius: 18,
                                    offset: Offset(0, 6),
                                  ),
                                ],
                              ),
                        child: Hero(
                          tag: 'mascot',
                          // Looks without characters show your initial.
                          child: ListenableBuilder(
                            listenable: _name,
                            builder: (_, _) => FaceButton(
                              face: _face,
                              name: _name.text,
                              size: face - 12,
                              onChanged: (f) => setState(() => _face = f),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'What should we call you?',
                        textAlign: TextAlign.center,
                        style: skin.kit is BubbleKit
                            ? TextStyle(
                                color: skin.ink,
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                              )
                            : skin.kit
                                  .heading(skin, 26)
                                  .copyWith(color: skin.ink),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      skin.kit is BubbleKit
                          ? 'Tap the picture to pick your face'
                          : 'Tap the picture to add your own',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: skin.muted, fontSize: 16),
                    ),
                    const SizedBox(height: 24),
                    PillField(
                      controller: _name,
                      hint: 'Your name',
                      maxLength: 24,
                      words: true,
                      onSubmitted: (_) => _continue(),
                    ),
                    if (_own) ...[
                      const SizedBox(height: 12),
                      PillField(
                        controller: _address,
                        hint: 'https://chat.example.com',
                        address: true,
                        onSubmitted: (_) => _continue(),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _problem ?? 'You can only chat with friends on the same server.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _problem == null
                              ? skin.muted
                              : warning(context),
                          fontSize: 14.5,
                        ),
                      ),
                      // One at home cannot be reached through Tor.
                      if (_problem != null && Road.hidden)
                        TextButton(
                          onPressed: _leaving ? null : _directly,
                          child: Text(
                            'Try without Tor',
                            style: TextStyle(
                              color: skin.accent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                    const SizedBox(height: 18),
                    ListenableBuilder(
                      listenable: Listenable.merge([_name, _address]),
                      builder: (_, _) => BigButton(
                        _leaving && _own ? 'Connecting…' : 'Continue',
                        onPressed:
                            _leaving ||
                                _name.text.trim().isEmpty ||
                                _own && _address.text.trim().isEmpty
                            ? null
                            : _continue,
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Show the actual default address before connecting.
                    Text.rich(
                      TextSpan(
                        text: _own
                            ? 'Using your own server'
                            : 'Using ${ChatServer.main?.label ?? "default server"}',
                        children: [
                          const TextSpan(text: '  ·  '),
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: _leaving
                                  ? null
                                  : () => setState(() {
                                      _own = !_own;
                                      _problem = null;
                                    }),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 10,
                                ),
                                child: Text(
                                  _own ? 'Use default server' : 'Edit',
                                  semanticsLabel: _own ? null : 'Edit server',
                                  style: TextStyle(
                                    color: skin.accent,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: skin.muted, fontSize: 14.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
