import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';

class VerifyContact extends StatefulWidget {
  final Chat chat;
  const VerifyContact(this.chat, {super.key});

  @override
  State<VerifyContact> createState() => _VerifyContactState();
}

class _VerifyContactState extends State<VerifyContact> {
  bool scanning = false, busy = false;
  String? result;

  Future<void> scan(BarcodeCapture capture) async {
    if (busy || !scanning) return;
    final code = capture.barcodes.firstOrNull?.rawValue;
    if (code == null) return;
    busy = true;
    final store = StoreScope.read(context);
    try {
      final ok = await store.verifyContact(widget.chat, code);
      result = ok ? 'Identity verified on this phone.' : 'Codes do not match. Check the contact on both phones before sharing sensitive information.';
    } catch (_) {
      result = 'Could not save verification. Try again.';
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          scanning = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final c = widget.chat;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: context.skin.page,
        foregroundColor: context.skin.ink,
        leading: const BackButton(),
        title: const Text('Verify identity'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              c.title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            const Text(
              'Meet in person and open this screen on both phones. Take turns scanning each other’s code. Each scan verifies the other person on one phone.',
            ),
            const SizedBox(height: 24),
            Center(
              child: SizedBox.square(
                dimension: 260,
                child: scanning
                    ? MobileScanner(
                        onDetect: scan,
                        errorBuilder: (_, _) => const Center(
                          child: Text(
                            'Camera unavailable. Check camera permission in Settings.',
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
            const SizedBox(height: 24),
            if (result != null) Text(result!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: busy
                  ? null
                  : () => setState(() {
                      scanning = !scanning;
                      result = null;
                    }),
              icon: Icon(scanning ? Icons.qr_code : Icons.qr_code_scanner),
              label: Text(scanning ? 'Show my code' : 'Scan their code'),
            ),
          ],
        ),
      ),
    );
  }
}
