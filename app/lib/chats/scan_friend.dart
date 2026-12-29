import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/haptics.dart';
import '../core/identity.dart';
import '../core/store.dart';
import '../core/theme.dart';
import 'seen_as.dart';

/// A whole ID in blocks of four, so two of them can be compared.
class IdBlocks extends StatelessWidget {
  final String id;
  const IdBlocks(this.id, {super.key});

  @override
  Widget build(BuildContext context) {
    final blocks = [
      for (var i = 0; i < id.length; i += 4) id.substring(i, i + 4),
    ];
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        [
          for (var i = 0; i < blocks.length; i += 6)
            blocks.sublist(i, i + 6).join(' '),
        ].join('\n'),
        textAlign: TextAlign.center,
        style: TextStyle(
          color: context.skin.ink,
          fontFamily: 'monospace',
          fontSize: 15,
          height: 1.5,
        ),
      ),
    );
  }
}

/// Adding a friend who is next to you. Nothing in between can swap the ID.
/// Closes with the invite that was scanned.
class ScanFriend extends StatefulWidget {
  final bool scanning;
  const ScanFriend({super.key, this.scanning = false});

  @override
  State<ScanFriend> createState() => ScanFriendState();
}

class ScanFriendState extends State<ScanFriend> {
  late var _scanning = widget.scanning;
  var _done = false;
  String? _wrong;

  /// Works for one friend. Once they scanned it, another one shows.
  Invite? _mine;
  var _asking = false, _failed = false;

  Future<void> _make(Store store) async {
    if (_asking) return;
    _asking = true;
    final made = await store.newInvite(
      toShow: true,
      cancelled: () => !mounted || _scanning,
    );
    _asking = false;
    if (!mounted) return;
    if (made?.id != _mine?.id || _failed != (made == null)) {
      setState(() {
        _mine = made;
        _failed = made == null;
      });
    }
  }

  @visibleForTesting
  void check(String code) {
    if (_done) return;
    if (Invite.parse(code) == null) {
      if (_wrong != code) {
        Haptics.play(Haptic.tick);
        setState(() => _wrong = code);
      }
      return;
    }
    _done = true;
    Haptics.play(Haptic.tap);
    Navigator.pop(context, code);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final skin = context.skin;
    if (!_scanning && (_mine == null || !store.waits(_mine!))) _make(store);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: skin.page,
        foregroundColor: skin.ink,
        leading: const BackButton(),
        title: Text(_scanning ? 'Scan their code' : 'My code'),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(24, 8, 24, 16),
        child: FilledButton.icon(
          onPressed: () => setState(() {
            _scanning = !_scanning;
            _wrong = null;
          }),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
          icon: Icon(_scanning ? Icons.qr_code : Icons.qr_code_scanner),
          label: Text(_scanning ? 'Show my code' : 'Scan their code'),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          children: [
            Center(
              child: ClipRRect(
                borderRadius: context.skin.round(24),
                child: SizedBox.square(
                  dimension: 270,
                  child: _scanning
                      ? MobileScanner(
                          onDetect: (c) {
                            final code = c.barcodes.firstOrNull?.rawValue;
                            if (code != null) check(code);
                          },
                          errorBuilder: (_, _) => const Center(
                            child: Text(
                              'Camera unavailable. Check camera permission in Settings.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : ColoredBox(
                          color: Colors.white,
                          child: _mine == null
                              ? Center(
                                  child: _failed
                                      ? const Padding(
                                          padding: EdgeInsets.all(24),
                                          child: Text(
                                            'You need to be connected to show '
                                            'your code.',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: Colors.black87,
                                            ),
                                          ),
                                        )
                                      : const CircularProgressIndicator(),
                                )
                              : QrImageView(
                                  data: _mine!.link,
                                  padding: const EdgeInsets.all(18),
                                ),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Semantics(
              liveRegion: true,
              child: Text(
                _wrong != null
                    ? 'That is not a Nudge code'
                    : _scanning
                    ? 'On their phone: Profile, then the code next to Invite friends'
                    : 'Let a friend scan this to add you. It works for one '
                          'friend, then there is a new one.',
                textAlign: TextAlign.center,
                style: skin.rowTitle,
              ),
            ),
            if (!_scanning && _mine != null) ...[
              const SizedBox(height: 18),
              SeenAsCard(store.invitedAs(_mine!), (v) async {
                await store.inviteAs(_mine!, v);
                if (mounted) setState(() {});
              }, onPage: true),
              const SizedBox(height: 22),
              Text(
                'The ID in it',
                textAlign: TextAlign.center,
                style: skin.rowNote,
              ),
              const SizedBox(height: 4),
              IdBlocks(_mine!.id),
            ],
          ],
        ),
      ),
    );
  }
}
