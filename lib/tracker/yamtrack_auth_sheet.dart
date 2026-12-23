import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/network.dart';
import '../theme/suhama_tokens.dart';
import '../widgets/expressive_loader.dart';
import 'yamtrack_tracker_models.dart';
import 'yamtrack_tracker_providers.dart';

Widget _yamtrackFadeScaleTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
      child: child,
    ),
  );
}

Future<YamtrackAuthState?> showYamtrackAuthSheet(BuildContext context) {
  return showModalBottomSheet<YamtrackAuthState>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext sheetContext) {
      final double keyboardInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
      return Padding(
        padding: EdgeInsets.only(bottom: keyboardInset),
        child: const YamtrackAuthSheet(),
      );
    },
  );
}

class YamtrackAuthSheet extends ConsumerStatefulWidget {
  const YamtrackAuthSheet({super.key});

  @override
  ConsumerState<YamtrackAuthSheet> createState() => _YamtrackAuthSheetState();
}

class _YamtrackAuthSheetState extends ConsumerState<YamtrackAuthSheet> {
  final TextEditingController _serverController = TextEditingController();
  final TextEditingController _tokenController = TextEditingController();
  bool _obscureToken = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final YamtrackCredentials? existing = ref
        .read(yamtrackAuthProvider)
        .value
        ?.credentials;
    if (existing != null) {
      _serverController.text = existing.serverUrl;
    }
  }

  @override
  void dispose() {
    _serverController.dispose();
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
          Text('Log in to Yamtrack', style: theme.textTheme.headlineSmall),
          const SizedBox(height: SuhamaSpacing.sm),
          Text(
            'Enter your Yamtrack server URL and an API token from Integrations settings.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: SuhamaSpacing.xl),
          TextField(
            controller: _serverController,
            keyboardType: TextInputType.url,
            autocorrect: false,
            enableSuggestions: false,
            enabled: !_submitting,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Server URL',
              hintText: 'https://yamtrack.example.com',
            ),
          ),
          const SizedBox(height: SuhamaSpacing.md),
          TextField(
            controller: _tokenController,
            obscureText: _obscureToken,
            autocorrect: false,
            enableSuggestions: false,
            enabled: !_submitting,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'API token',
              errorText: _error,
              suffixIcon: IconButton(
                tooltip: _obscureToken ? 'Show token' : 'Hide token',
                onPressed: () {
                  setState(() => _obscureToken = !_obscureToken);
                },
                icon: AnimatedSwitcher(
                  duration: SuhamaMotion.label,
                  switchInCurve: SuhamaMotion.enter,
                  switchOutCurve: SuhamaMotion.exit,
                  transitionBuilder: _yamtrackFadeScaleTransition,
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
              transitionBuilder: _yamtrackFadeScaleTransition,
              child: _submitting
                  ? const SizedBox(
                      key: ValueKey<String>('yamtrack-submitting'),
                      height: 22,
                      width: 22,
                      child: ExpressiveLoader(),
                    )
                  : const Text(
                      'Log in',
                      key: ValueKey<String>('yamtrack-idle'),
                    ),
            ),
          ),
          const SizedBox(height: SuhamaSpacing.md),
          Text(
            'Requires a Yamtrack server running on the dev branch (ghcr.io/fuzzygrim/yamtrack:dev) until the API is included in a release.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    final String serverUrl = _serverController.text.trim();
    final String token = _tokenController.text.trim();
    if (serverUrl.isEmpty) {
      setState(() => _error = 'Enter a server URL');
      return;
    }
    if (token.isEmpty) {
      setState(() => _error = 'Enter an API token');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final YamtrackAuthState auth = await ref
          .read(yamtrackAuthProvider.notifier)
          .login(serverUrl: serverUrl, token: token);
      if (mounted) {
        Navigator.of(context).pop(auth);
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
