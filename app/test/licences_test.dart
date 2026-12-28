import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/profile/licences.dart';

void main() {
  test('the licence in the app is the one of the repository', () {
    expect(nudgeLicence.trim(), File('../LICENSE').readAsStringSync().trim());
  });

  test('every font in the app has its licence on the page', () {
    final files = Directory('assets/fonts/licences')
        .listSync()
        .map((f) => f.uri.pathSegments.last.replaceAll('.txt', ''))
        .toSet();
    expect(letteringLicences.values.toSet(), files);
    final families = RegExp(r'- family: (.+)')
        .allMatches(File('pubspec.yaml').readAsStringSync())
        .map((m) => m[1]!.trim())
        .where((f) => f != 'Schyler' && f != 'Trajan Pro')
        .toSet();
    expect(letteringLicences.keys.toSet(), families);
  });

  testWidgets('all of them can be read', (t) async {
    final all = await t.runAsync(() => extraLicences().toList());
    final tor = all!.where((e) => e.packages.first.endsWith('(Tor)')).toList();
    final names = {for (final e in tor) ...e.packages};
    expect(names, containsAll(['arti-client (Tor)', 'rustls (Tor)']));
    for (final entry in tor) {
      expect(entry.paragraphs.first.text, isNotEmpty);
    }
    expect(all.length - tor.length, 2 + letteringLicences.length);
    for (final entry in all.skip(2).take(letteringLicences.length)) {
      expect(
        entry.paragraphs.map((p) => p.text).join(' '),
        contains('SIL Open Font License'),
      );
    }
  });
}
