import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/haptics.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/transport.dart';
import '../faces/face.dart';
import '../widgets/verified_tick.dart';
import 'scan_friend.dart' show IdBlocks;

enum VerifyResult { verified, wrong, failed }

/// Each phone scans the other. The page always says who has checked whom.
class VerifyContact extends StatefulWidget {
  final Chat chat;
  const VerifyContact(this.chat, {super.key});

  @override
  State<VerifyContact> createState() => VerifyContactState();
}

class VerifyContactState extends State<VerifyContact> {
  var _scanning = false, _busy = false;
  VerifyResult? _result;

  void _scan(BarcodeCapture capture) {
    final code = capture.barcodes.firstOrNull?.rawValue;
    if (_scanning && code != null) check(code);
  }

  @visibleForTesting
  Future<void> check(String code) async {
    if (_busy) return;
    _busy = true;
    VerifyResult result;
    try {
      result = await StoreScope.read(context).verifyContact(widget.chat, code)
          ? VerifyResult.verified
          : VerifyResult.wrong;
    } catch (_) {
      result = VerifyResult.failed;
    }
    Haptics.play(result == VerifyResult.verified ? Haptic.nudge : Haptic.tick);
    if (!mounted) return;
    setState(() {
      _result = result;
      _busy = _scanning = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final skin = context.skin;
    final c = widget.chat, name = c.title;
    final both = c.verified && c.verifiedMe;
    final wrong = _result == VerifyResult.wrong;
    final (title, note) = switch ((c.verified, c.verifiedMe)) {
      (true, true) => (
        'You verified each other',
        'You are both talking to the right person.',
      ),
      (true, false) => (
        'You verified $name',
        'Now let $name scan your code below.',
      ),
      (false, true) => (
        '$name verified you',
        'Scan the code on their phone to verify them too.',
      ),
      _ => (
        'Is this really $name?',
        'Meet in person, open this page on both phones and scan each other.',
      ),
    };
    return Scaffold(
      appBar: AppBar(
        backgroundColor: skin.page,
        foregroundColor: skin.ink,
        leading: const BackButton(),
        title: const Text('Verify identity'),
      ),
      // Always in reach, also on a small phone.
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(24, 8, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _scanning = !_scanning;
                      _result = null;
                    }),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
              icon: Icon(_scanning ? Icons.qr_code : Icons.qr_code_scanner),
              label: Text(
                _scanning
                    ? 'Show my code'
                    : c.verified
                    ? 'Scan again'
                    : 'Scan $name’s code',
              ),
            ),
            if (both)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: FilledButton.tonal(
                  onPressed: () => Navigator.pop(context),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                  child: const Text('Done'),
                ),
              ),
          ],
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          children: [
            Center(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Face(c.face, size: 92),
                  if (c.verified)
                    Positioned(
                      right: -6,
                      bottom: -4,
                      child: TweenAnimationBuilder(
                        // Jumps again after every good scan.
                        key: ValueKey(c.verifiedAt),
                        tween: Tween(begin: 0.0, end: 1.0),
                        duration: const Duration(milliseconds: 700),
                        curve: const ElasticOutCurve(.6),
                        builder: (_, t, child) =>
                            Transform.scale(scale: t, child: child),
                        child: const VerifiedTick(size: 38),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Semantics(
              liveRegion: true,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: skin.ink,
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              note,
              textAlign: TextAlign.center,
              style: TextStyle(color: skin.muted, fontSize: 15.5),
            ),
            const SizedBox(height: 18),
            DecoratedBox(
              decoration: BoxDecoration(
                color: skin.card,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  _Side('You scanned $name', c.verified),
                  _Side('$name scanned you', c.verifiedMe),
                ],
              ),
            ),
            if (_result != null && _result != VerifyResult.verified)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Semantics(
                  liveRegion: true,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0x1FE5203B),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: ListTile(
                      leading: const Icon(
                        Icons.gpp_bad_rounded,
                        color: Color(0xFFE5203B),
                        size: 30,
                      ),
                      title: Text(
                        wrong ? 'Not verified' : 'Could not save it',
                        style: skin.rowTitle,
                      ),
                      subtitle: Text(
                        wrong
                            ? 'That is not $name’s code for you. Check that '
                                  'they opened this page from your chat.'
                            : 'Please scan again.',
                        style: skin.rowNote,
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 20),
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: SizedBox.square(
                  dimension: 250,
                  child: _scanning
                      ? MobileScanner(
                          onDetect: _scan,
                          errorBuilder: (_, _) => const Center(
                            child: Text(
                              'Camera unavailable. Check camera permission in Settings.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : QrImageView(
                          data: store.account.contactCode(c.id),
                          backgroundColor: Colors.white,
                          padding: const EdgeInsets.all(18),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _scanning
                  ? 'Point the camera at the code on $name’s phone'
                  : 'Your code, only for $name',
              textAlign: TextAlign.center,
              style: skin.rowNote,
            ),
            const SizedBox(height: 18),
            Text(
              '$name’s ID',
              textAlign: TextAlign.center,
              style: skin.rowNote,
            ),
            const SizedBox(height: 2),
            IdBlocks(c.id),
            if (store.transport?.lock(c.id) case final lock?
                when !c.isDemo) ...[
              const SizedBox(height: 20),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: skin.card,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Side(
                      'Quantum-safe lock',
                      lock == SecondLock.on,
                      yes: 'On',
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 13),
                      child: Text(switch (lock) {
                        SecondLock.on =>
                          'New messages have a second lock, against '
                              'computers of the future.',
                        SecondLock.waiting =>
                          'Your apps are still setting this up. If it takes '
                              'longer than a day while you both use Nudge, '
                              'the server or network may be blocking it.',
                        SecondLock.off =>
                          'Turns on by itself once $name has this version '
                              'and you have both been online.',
                      }, style: skin.rowNote),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Side extends StatelessWidget {
  final String text;
  final bool done;
  final String yes;
  const _Side(this.text, this.done, {this.yes = 'Done'});

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: skin.rowTitle,
            ),
          ),
          Text(done ? yes : 'Not yet', style: skin.rowNote),
          const SizedBox(width: 8),
          Icon(
            done ? Icons.check_circle_rounded : Icons.circle_outlined,
            size: 23,
            color: done ? const Color(0xFF1FA855) : skin.muted,
          ),
        ],
      ),
    );
  }
}
