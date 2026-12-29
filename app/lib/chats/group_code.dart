import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/groups.dart';
import '../core/haptics.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import 'group_page.dart' show ChatPicture, peopleText;

/// Two members compare the group in person, or read the numbers out. The owner
/// who gave them different people would be found out.
class GroupCode extends StatefulWidget {
  final Chat chat;
  const GroupCode(this.chat, {super.key});

  @override
  State<GroupCode> createState() => GroupCodeState();
}

class GroupCodeState extends State<GroupCode> {
  var _scanning = false;

  /// What to say about the last scan, and whether it was good.
  (bool, String)? _said;

  void _scan(BarcodeCapture capture) {
    final code = capture.barcodes.firstOrNull?.rawValue;
    if (_scanning && code != null) check(code);
  }

  @visibleForTesting
  void check(String code) {
    final store = StoreScope.read(context);
    final got = store.compareGroup(widget.chat, code);
    Haptics.play(got?.same ?? false ? Haptic.nudge : Haptic.tick);
    setState(() {
      _scanning = false;
      _said = (got?.same ?? false, _words(got));
    });
  }

  String _words(({bool same, List<Member> here, int there})? got) {
    if (got == null) {
      return 'That is not the code of a group. They have to open this page too.';
    }
    if (got.same) return 'You both have the same people with the same keys.';
    final names = got.here.map((m) => m.name).join(', ');
    return [
      if (names.isNotEmpty) 'Only on your phone: $names.',
      if (got.there > 0) 'Only on their phone: ${peopleText(got.there)}.',
      'If somebody just came or left, wait until both phones are online and '
          'scan again. If it stays like this, the owner gave you different '
          'people. Do not trust this group.',
    ].join(' ');
  }

  @override
  Widget build(BuildContext context) {
    StoreScope.of(context);
    final skin = context.skin, group = widget.chat.group!;
    final same = group.compared != null && group.compared == group.everybody;
    final said = _said;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: skin.page,
        foregroundColor: skin.ink,
        leading: const BackButton(),
        title: const Text('Compare the group'),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(24, 8, 24, 16),
        child: FilledButton.icon(
          onPressed: () => setState(() {
            _scanning = !_scanning;
            _said = null;
          }),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
          icon: Icon(_scanning ? Icons.qr_code : Icons.qr_code_scanner),
          label: Text(_scanning ? 'Show my code' : 'Scan their code'),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          children: [
            Center(child: ChatPicture(widget.chat, size: 84)),
            const SizedBox(height: 14),
            Text(
              same ? 'It is the same group' : 'Is it the same group?',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: skin.ink,
                fontSize: 23,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Meet somebody from the group and open this page on both phones. '
              'Scan each other, or compare the numbers.',
              textAlign: TextAlign.center,
              style: TextStyle(color: skin.muted, fontSize: 15.5),
            ),
            if (said != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Semantics(
                  liveRegion: true,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: said.$1
                          ? const Color(0x1F1FA855)
                          : const Color(0x1FE5203B),
                      borderRadius: skin.round(16),
                    ),
                    child: ListTile(
                      leading: Icon(
                        said.$1
                            ? Icons.verified_user_rounded
                            : Icons.gpp_bad_rounded,
                        color: said.$1
                            ? const Color(0xFF1FA855)
                            : const Color(0xFFE5203B),
                        size: 30,
                      ),
                      title: Text(
                        said.$1 ? 'The same' : 'Not the same',
                        style: skin.rowTitle,
                      ),
                      subtitle: Text(said.$2, style: skin.rowNote),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 20),
            Center(
              child: ClipRRect(
                borderRadius: skin.round(24),
                child: SizedBox.square(
                  dimension: 270,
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
                          data: group.scanCode,
                          backgroundColor: Colors.white,
                          padding: const EdgeInsets.all(16),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                [
                  for (var i = 0; i < 72; i += 24)
                    group.code.substring(i, i + 23),
                ].join('\n'),
                textAlign: TextAlign.center,
                semanticsLabel: group.code,
                style: TextStyle(
                  color: skin.ink,
                  fontFamily: 'monospace',
                  fontSize: 19,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
