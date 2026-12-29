import '../core/groups.dart';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/crypto.dart' show Seen;
import '../core/haptics.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../faces/face.dart';
import '../widgets/verified_tick.dart';
import 'scan_friend.dart' show IdBlocks;

enum VerifyResult { verified, wrong, waiting, failed }

/// Each phone scans the other. The page always says who has checked whom.
class VerifyContact extends StatefulWidget {
  final Chat chat;
  final Member? member;
  const VerifyContact(this.chat, {super.key, this.member});

  @override
  State<VerifyContact> createState() => VerifyContactState();
}

class VerifyContactState extends State<VerifyContact> {
  bool _sent = false;
  var _scanning = false, _busy = false;
  VerifyResult? _result;

  /// Was scanned before the long half of it came, see [Store.showsCode].
  String? _early;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = StoreScope.of(context), code = _early;
    // Not while the page is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final member = widget.member;
      if (member == null) {
        store.showsCode(widget.chat);
      } else if (!_sent) {
        _sent = true;
        store.showMemberCode(widget.chat, member);
      }
      if (code != null &&
          (member == null ? widget.chat.proof : member.proof) != null) {
        check(code);
      }
    });
  }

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
      final store = StoreScope.read(context), member = widget.member;
      result = switch (member == null
          ? await store.verifyContact(widget.chat, code)
          : await store.verifyMember(widget.chat, member, code)) {
        Seen.right => VerifyResult.verified,
        Seen.waiting => VerifyResult.waiting,
        Seen.wrong => VerifyResult.wrong,
      };
    } catch (_) {
      result = VerifyResult.failed;
    }
    _early = result == VerifyResult.waiting ? code : null;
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
    final c = widget.chat, m = widget.member;
    final name = m?.name ?? c.title;
    final verified = m?.verified ?? c.verified,
        verifiedMe = m?.verifiedMe ?? c.verifiedMe;
    final verifiedAt = m == null ? c.verifiedAt : m.verifiedAt;
    final me = m == null ? store.mine(c) : store.memberIdentity(c, m);
    if (me == null) {
      return const Scaffold(
        body: Center(child: Text('Verification unavailable')),
      );
    }
    final peer = m == null ? c.id : store.memberCard(c, m)!.id;
    final both = verified && verifiedMe;
    final wrong = _result == VerifyResult.wrong;
    final (title, note) = switch ((verified, verifiedMe)) {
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
                      _early = null;
                    }),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
              icon: Icon(_scanning ? Icons.qr_code : Icons.qr_code_scanner),
              label: Text(
                _scanning
                    ? 'Show my code'
                    : verified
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
                  Face(
                    m == null ? c.face : m.face ?? friendFace(m.id),
                    size: 92,
                  ),
                  if (verified)
                    Positioned(
                      right: -6,
                      bottom: -4,
                      child: TweenAnimationBuilder(
                        // Jumps again after every good scan.
                        key: ValueKey(verifiedAt),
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
                borderRadius: context.skin.round(18),
              ),
              child: Column(
                children: [
                  _Side('You scanned $name', verified),
                  _Side('$name scanned you', verifiedMe),
                ],
              ),
            ),
            if (_result == VerifyResult.waiting)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Semantics(
                  liveRegion: true,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: skin.card,
                      borderRadius: context.skin.round(16),
                    ),
                    child: ListTile(
                      leading: Icon(
                        Icons.hourglass_top_rounded,
                        color: skin.accent,
                        size: 28,
                      ),
                      title: Text('Almost there', style: skin.rowTitle),
                      subtitle: Text(
                        'The other half of the code is still on its way. '
                        'Keep both phones online.',
                        style: skin.rowNote,
                      ),
                    ),
                  ),
                ),
              ),
            if (_result == VerifyResult.wrong || _result == VerifyResult.failed)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Semantics(
                  liveRegion: true,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0x1FE5203B),
                      borderRadius: context.skin.round(16),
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
                borderRadius: context.skin.round(24),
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
                          data: me.contactCode(peer),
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
            IdBlocks(peer),
          ],
        ),
      ),
    );
  }
}

class _Side extends StatelessWidget {
  final String text;
  final bool done;
  const _Side(this.text, this.done);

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
          Text(done ? 'Done' : 'Not yet', style: skin.rowNote),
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
