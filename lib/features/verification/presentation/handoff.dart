import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lottie/lottie.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/widgets/ui.dart';
import '../../../shared/providers.dart';

Future<void> showCode(BuildContext context, String code, bool pickup) =>
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(pickup ? 'Pickup handoff QR' : 'Delivery handoff code'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                color: Colors.white,
                child: QrImageView(data: code, size: 175),
              ),
              const SizedBox(height: 12),
              SelectableText(
                code,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Show this code to the assigned volunteer at the handoff. It expires within 10 minutes.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );

class ScannerPage extends ConsumerStatefulWidget {
  const ScannerPage({super.key, required this.id, required this.pickup});
  final String id;
  final bool pickup;
  @override
  ConsumerState<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends ConsumerState<ScannerPage> {
  final field = TextEditingController();
  MobileScannerController? scanner;
  bool busy = false;
  @override
  void dispose() {
    field.dispose();
    scanner?.dispose();
    super.dispose();
  }

  Future<void> verify(String code) async {
    if (busy || code.trim().isEmpty) return;
    setState(() => busy = true);
    try {
      final result = await ref.read(gatewayProvider)!.write(
        widget.pickup ? 'verify_pickup' : 'verify_delivery',
        {'id': widget.id, 'code': code.trim()},
      );
      if (!mounted) return;
      if (result['error'] != null) {
        toast(context, result['error'].toString());
        return;
      }
      if (widget.pickup) {
        context.pop();
      } else {
        context.pushReplacement('/success');
      }
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.pickup ? 'Verify pickup' : 'Verify delivery'),
    ),
    body: PageList(
      children: [
        const Text(
          'Scan the handoff QR or enter the code that the other participant shows you.',
        ),
        const SizedBox(height: 14),
        if (!kIsWeb && !ref.read(modeProvider)) ...[
          if (scanner == null)
            OutlinedButton.icon(
              onPressed: () => setState(
                () => scanner = MobileScannerController(
                  detectionSpeed: DetectionSpeed.noDuplicates,
                ),
              ),
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Open camera scanner'),
            )
          else
            SizedBox(
              height: 260,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: MobileScanner(
                  controller: scanner,
                  onDetect: (capture) {
                    final value = capture.barcodes.firstOrNull?.rawValue;
                    if (value != null) verify(value);
                  },
                ),
              ),
            ),
          const SizedBox(height: 14),
        ],
        TextField(
          controller: field,
          maxLength: 64,
          autocorrect: false,
          decoration: const InputDecoration(labelText: 'Handoff code'),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: busy ? null : () => verify(field.text),
          child: Text(busy ? 'Verifying…' : 'Verify handoff'),
        ),
      ],
    ),
  );
}

class SuccessPage extends StatelessWidget {
  const SuccessPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: PageList(
      children: [
        const SizedBox(height: 45),
        Center(
          child: MediaQuery.disableAnimationsOf(context)
              ? const Icon(Icons.check_circle_outline, size: 88)
              : Lottie.asset(
                  'assets/animations/success.json',
                  width: 135,
                  height: 135,
                  repeat: false,
                ),
        ),
        const SizedBox(height: 15),
        Text(
          'Handoff verified',
          style: Theme.of(context).textTheme.headlineLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 7),
        const Text(
          'The receiver can now confirm delivery. Completed rescues count towards your impact.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () => context.go('/mine'),
          child: const Text('Back to deliveries'),
        ),
      ],
    ),
  );
}
