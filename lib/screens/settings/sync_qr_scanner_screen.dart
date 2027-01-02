import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../sync/sync_crypto.dart';
import '../../theme/suhama_tokens.dart';

class SyncQrScannerScreen extends StatefulWidget {
  const SyncQrScannerScreen({super.key});

  @override
  State<SyncQrScannerScreen> createState() => _SyncQrScannerScreenState();
}

class _SyncQrScannerScreenState extends State<SyncQrScannerScreen> {
  final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  bool _handled = false;
  bool _invalidShown = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) {
      return;
    }
    for (final Barcode barcode in capture.barcodes) {
      final String? raw = barcode.rawValue;
      if (raw == null || raw.trim().isEmpty) {
        continue;
      }
      try {
        final String keyHex = normalizeSyncKeyHex(raw);
        _handled = true;
        HapticFeedback.selectionClick();
        Navigator.of(context).pop(keyHex);
        return;
      } on FormatException {
        if (!_invalidShown && mounted) {
          setState(() => _invalidShown = true);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan sync key'),
        actions: [
          ValueListenableBuilder<MobileScannerState>(
            valueListenable: _controller,
            builder:
                (
                  BuildContext context,
                  MobileScannerState value,
                  Widget? child,
                ) {
                  if (!value.isInitialized ||
                      value.torchState == TorchState.unavailable) {
                    return const SizedBox.shrink();
                  }
                  final bool torchOn = value.torchState == TorchState.on;
                  return IconButton(
                    tooltip: torchOn ? 'Turn off flash' : 'Turn on flash',
                    onPressed: _controller.toggleTorch,
                    icon: Icon(
                      torchOn
                          ? Icons.flash_on_rounded
                          : Icons.flash_off_rounded,
                    ),
                  );
                },
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (BuildContext context, MobileScannerException error) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(SuhamaSpacing.xxl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.videocam_off_outlined,
                        size: 48,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: SuhamaSpacing.md),
                      Text(
                        'Could not open camera',
                        style: theme.textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: SuhamaSpacing.xs),
                      Text(
                        error.errorDetails?.message ?? 'Allow camera access in system settings and try again.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  borderRadius: SuhamaRadii.xxl,
                  border: Border.all(
                    color: SuhamaColors.onMedia.withValues(alpha: 0.85),
                    width: 2.5,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: SuhamaSpacing.lg,
            right: SuhamaSpacing.lg,
            bottom: SuhamaSpacing.xxxl,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: SuhamaSpacing.lg,
                  vertical: SuhamaSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: SuhamaColors.scrim.withValues(alpha: 0.72),
                  borderRadius: SuhamaRadii.pill,
                ),
                child: Text(
                  _invalidShown
                      ? 'Not a valid sync key'
                      : 'Point the camera at a sync key QR code',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: SuhamaColors.onMedia,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
