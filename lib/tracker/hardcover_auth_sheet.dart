import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config.dart';
import '../core/network.dart';
import '../theme/suhama_tokens.dart';
import '../widgets/expressive_loader.dart';
import 'hardcover_tracker_models.dart';
import 'hardcover_tracker_providers.dart';

Widget _hardcoverFadeScaleTransition(
  Widget child,
  Animation<double> animation,
) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.94, end: 1).animate(animation),
      child: child,
    ),
  );
}

typedef HardcoverApiKeyLauncher = Future<bool> Function(Uri uri);

Future<bool> _defaultLauncher(Uri uri) {
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

Future<HardcoverViewer?> showHardcoverAuthSheet(
  BuildContext context, {
  HardcoverApiKeyLauncher? launcher,
}) {
  return showModalBottomSheet<HardcoverViewer>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext sheetContext) {
      final double keyboardInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
      return Padding(
        padding: EdgeInsets.only(bottom: keyboardInset),
        child: HardcoverAuthSheet(launcher: launcher),
      );
    },
  );
}

class HardcoverAuthSheet extends ConsumerStatefulWidget {
  const HardcoverAuthSheet({super.key, this.launcher});

  final HardcoverApiKeyLauncher? launcher;

  @override
  ConsumerState<HardcoverAuthSheet> createState() => _HardcoverAuthSheetState();
}

class _HardcoverAuthSheetState extends ConsumerState<HardcoverAuthSheet> {
  final TextEditingController _tokenController = TextEditingController();
  bool _obscureToken = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _tokenController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(
        SuhamaSpacing.xl,
        0,
        SuhamaSpacing.xl,
        SuhamaSpacing.xxl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Log in to Hardcover', style: theme.textTheme.headlineSmall),
          const SizedBox(height: SuhamaSpacing.sm),
          Text(
            'Create an API key in your Hardcover account settings and paste it here.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: SuhamaSpacing.xl),
          FilledButton.icon(
            onPressed: _submitting ? null : _openBrowser,
            icon: const Icon(Icons.open_in_new_rounded),
            label: const Text('Open in browser'),
          ),
          const SizedBox(height: SuhamaSpacing.lg),
          TextField(
            controller: _tokenController,
            obscureText: _obscureToken,
            autocorrect: false,
            enableSuggestions: false,
            enabled: !_submitting,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'API key',
              errorText: _error,
              suffixIcon: IconButton(
                tooltip: _obscureToken ? 'Show API key' : 'Hide API key',
                onPressed: () {
                  setState(() => _obscureToken = !_obscureToken);
                },
                icon: AnimatedSwitcher(
                  duration: SuhamaMotion.label,
                  switchInCurve: SuhamaMotion.enter,
                  switchOutCurve: SuhamaMotion.exit,
                  transitionBuilder: _hardcoverFadeScaleTransition,
                  child: Icon(
                    _obscureToken
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    key: ValueKey<bool>(_obscureToken),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: SuhamaSpacing.lg),
          FilledButton(
            onPressed: _submitting ? null : _submit,
            child: AnimatedSwitcher(
              duration: SuhamaMotion.label,
              switchInCurve: SuhamaMotion.enter,
              switchOutCurve: SuhamaMotion.exit,
              transitionBuilder: _hardcoverFadeScaleTransition,
              child: _submitting
                  ? const SizedBox(
                      key: ValueKey<String>('hardcover-submitting'),
                      height: 22,
                      width: 22,
                      child: ExpressiveLoader(),
                    )
                  : const Text(
                      'Log in',
                      key: ValueKey<String>('hardcover-idle'),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openBrowser() async {
    final HardcoverApiKeyLauncher launcher =
        widget.launcher ?? _defaultLauncher;
    final bool ok = await launcher(Uri.parse(AppConfig.hardcoverApiKeysUrl));
    if (!mounted) {
      return;
    }
    if (!ok) {
      setState(() => _error = 'Could not open browser');
    }
  }

  Future<void> _submit() async {
    final String token = _tokenController.text.trim();
    if (token.isEmpty) {
      setState(() => _error = 'Enter an API key');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final HardcoverViewer viewer = await ref
          .read(hardcoverAuthProvider.notifier)
          .loginWithToken(token);
      if (mounted) {
        Navigator.of(context).pop(viewer);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = describeAppError(error);
        });
      }
    }
  }
}
