import '../widgets/dusk_sky.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/chat_server.dart';
import '../core/store.dart';
import '../profile/log_out.dart';
import '../main.dart';
import '../core/haptics.dart';
import '../core/theme.dart';
import '../widgets/wordmark.dart';
import '../widgets/common.dart';
import 'open_chats.dart';

/// Glides in after Welcome, whose mascot becomes the first avatar.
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
  var _face = Brand.avatar;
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
        _problem = 'No Nudge server answered at ${server.host}';
      });
    }
    store.saveProfile(
      (p) => p
        ..name = name
        ..face = _face
        ..bio = 'New here. Send me a sticker!',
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

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final top = MediaQuery.paddingOf(context).top;
    const face = 148.0;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.clear,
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
                                painter: DuskSky(
                                  night: !skin.isLight,
                                  planet: false,
                                ),
                              ),
                            )
                          : DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: const BorderRadius.vertical(
                                  bottom: Radius.elliptical(260, 46),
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
                        decoration: BoxDecoration(
                          color: skin.page,
                          shape: BoxShape.circle,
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
                          child: FaceButton(
                            face: _face,
                            size: face - 12,
                            onChanged: (f) => setState(() => _face = f),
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
                    Text(
                      'What should we call you?',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: skin.ink,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tap the picture to pick your face',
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
                    const SizedBox(height: 22),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 8),
                        child: Text(
                          'Server',
                          style: TextStyle(
                            color: skin.ink,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (final (own, title, note) in const [
                          (false, 'Nudge main', 'Ready to use'),
                          (true, 'Self-hosted', 'Your own server'),
                        ]) ...[
                          if (own) const SizedBox(width: 10),
                          Expanded(
                            child: _Choice(
                              title,
                              note,
                              on: _own == own,
                              onTap: _leaving
                                  ? null
                                  : () => setState(() {
                                      _own = own;
                                      _problem = null;
                                    }),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (_own) ...[
                      const SizedBox(height: 10),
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

class _Choice extends StatelessWidget {
  final String title, note;
  final bool on;
  final VoidCallback? onTap;
  const _Choice(this.title, this.note, {required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: skin.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            width: 2.5,
            color: on ? skin.accent : Colors.transparent,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: skin.ink,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(note, style: TextStyle(color: skin.muted, fontSize: 14)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
