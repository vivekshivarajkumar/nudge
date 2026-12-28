import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../looks/bubble/bubble.dart';

/// The file LICENSE at the top of the repository, word for word.
const nudgeLicence = '''
MIT License

Copyright (c) 2026 Vk

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
''';

/// Lettering that comes with the app, and its file in assets/fonts/licences.
const letteringLicences = {
  'Archivo': 'archivo',
  'Barlow': 'barlow',
  'Figtree': 'figtree',
  'Graduate': 'graduate',
  'JetBrains Mono': 'jetbrainsmono',
  'Pixelify Sans': 'pixelifysans',
  'Unbounded': 'unbounded',
  'VT323': 'vt323',
};

const _scanner =
    'The scanner for codes on Android is Google ML Kit. It is not open source. '
    'Its terms are at https://developers.google.com/ml-kit/terms';

/// Flutter knows the libraries by itself, but not these.
Stream<LicenseEntry> extraLicences() async* {
  yield const LicenseEntryWithLineBreaks(['Nudge'], nudgeLicence);
  yield const LicenseEntryWithLineBreaks(['Google ML Kit'], _scanner);
  for (final MapEntry(:key, :value) in letteringLicences.entries) {
    yield LicenseEntryWithLineBreaks([
      '$key (font)',
    ], await rootBundle.loadString('assets/fonts/licences/$value.txt'));
  }
  // Tor, and everything it is made of. See tool/tor-licences.py.
  final tor = await rootBundle.loadString('assets/licences/tor.txt');
  for (final part in tor.split('\n\x1e\n')) {
    final end = part.indexOf('\n');
    yield LicenseEntryWithLineBreaks([
      for (final name in part.substring(0, end).split(' ')) '$name (Tor)',
    ], part.substring(end + 1));
  }
}

bool _added = false;

/// Everything Nudge is made of, and on what terms.
void openLicences(BuildContext context) {
  if (!_added) LicenseRegistry.addLicense(extraLicences);
  _added = true;
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (context) {
        final skin = context.skin;
        return Theme(
          data: Theme.of(context).copyWith(
            appBarTheme: Theme.of(context).appBarTheme.copyWith(
              foregroundColor: skin.onBackdrop,
              backgroundColor: skin.kit is BubbleKit
                  ? skin.strong
                  : skin.backdrop.first,
              systemOverlayStyle: skin.bars,
            ),
          ),
          child: const LicensePage(applicationName: 'Nudge'),
        );
      },
    ),
  );
}
