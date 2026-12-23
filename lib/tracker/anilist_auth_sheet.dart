import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config.dart';
import '../core/network.dart';
import '../theme/suhama_tokens.dart';
import '../widgets/expressive_loader.dart';
import 'anilist_tracker_models.dart';
import 'anilist_tracker_providers.dart';

Widget _anilistFadeScaleTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.94, end: 1).animate(animation),
      child: child,
    ),
  );
}

typedef AniListOAuthLauncher = Future<bool> Function(Uri uri);

Future<bool> _defaultLauncher(Uri uri) {
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

Future<AniListViewer?> showAniListAuthSheet(
  BuildContext context, {
  AniListOAuthLauncher? launcher,
}) {
  return showModalBottomSheet<AniListViewer>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext sheetContext) {
      final double keyboardInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
      return Padding(
        padding: EdgeInsets.only(bottom: keyboardInset),
        child: AniListAuthSheet(launcher: launcher),
      );
    },
  );
}

class AniListAuthSheet extends ConsumerStatefulWidget {
  const AniListAuthSheet({super.key, this.launcher});

  final AniListOAuthLauncher? launcher;

  @override
  ConsumerState<AniListAuthSheet> createState() => _AniListAuthSheetState();
}

class _AniListAuthSheetState extends ConsumerState<AniListAuthSheet>
    with WidgetsBindingObserver {
  final TextEditingController _tokenController = TextEditingController();
  bool _showTokenInput = false;
  bool _launchedBrowser = false;
  bool _obscureToken = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tokenController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _launchedBrowser &&
        !_showTokenInput &&
        mounted) {
      setState(() => _showTokenInput = true);
    }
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
          Text('Log in to AniList', style: theme.textTheme.headlineSmall),
          const SizedBox(height: SuhamaSpacing.sm),
          Text(
            _showTokenInput
                ? 'Paste the auth token shown on AniList after authorizing.'
                : 'Open AniList in your browser to authorize Suhama. Copy the displayed token and return here.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: SuhamaSpacing.xl),
          AnimatedSize(
            duration: SuhamaMotion.medium,
            curve: SuhamaMotion.enter,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: SuhamaMotion.medium,
              switchInCurve: SuhamaMotion.enter,
              switchOutCurve: SuhamaMotion.exit,
              transitionBuilder: _anilistFadeScaleTransition,
              child: !_showTokenInput
                  ? Column(
                      key: const ValueKey<String>('anilist-browser-flow'),
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FilledButton.icon(
                          onPressed: _openBrowser,
                          icon: const Icon(Icons.open_in_new_rounded),
                          label: const Text('Open in browser'),
                        ),
                        AnimatedSize(
                          duration: SuhamaMotion.medium,
                          curve: SuhamaMotion.enter,
                          alignment: Alignment.topCenter,
                          child: AnimatedSwitcher(
                            duration: SuhamaMotion.fast,
                            switchInCurve: SuhamaMotion.enter,
                            switchOutCurve: SuhamaMotion.exit,
                            transitionBuilder: _anilistFadeScaleTransition,
                            child: _error == null
                                ? const SizedBox.shrink(
                                    key: ValueKey<String>(
                                      'anilist-error-hidden',
                                    ),
                                  )
                                : Padding(
                                    key: ValueKey<String>(
                                      'anilist-error-$_error',
                                    ),
                                    padding: const EdgeInsets.only(
                                      top: SuhamaSpacing.md,
                                    ),
                                    child: Text(
                                      _error!,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(color: scheme.error),
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: SuhamaSpacing.xs),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _showTokenInput = true;
                              _error = null;
                            });
                          },
                          child: const Text('Already have a token'),
                        ),
                      ],
                    )
                  : Column(
                      key: const ValueKey<String>('anilist-token-flow'),
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _tokenController,
                          obscureText: _obscureToken,
                          autocorrect: false,
                          enableSuggestions: false,
                          enabled: !_submitting,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: 'Auth token',
                            errorText: _error,
                            suffixIcon: IconButton(
                              tooltip: _obscureToken
                                  ? 'Show token'
                                  : 'Hide token',
                              onPressed: () {
                                setState(() => _obscureToken = !_obscureToken);
                              },
                              icon: AnimatedSwitcher(
                                duration: SuhamaMotion.label,
                                switchInCurve: SuhamaMotion.enter,
                                switchOutCurve: SuhamaMotion.exit,
                                transitionBuilder: _anilistFadeScaleTransition,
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
                            transitionBuilder: _anilistFadeScaleTransition,
                            child: _submitting
                                ? const SizedBox(
                                    key: ValueKey<String>('anilist-submitting'),
                                    height: 22,
                                    width: 22,
                                    child: ExpressiveLoader(),
                                  )
                                : const Text(
                                    'Log in',
                                    key: ValueKey<String>('anilist-idle'),
                                  ),
                          ),
                        ),
                        const SizedBox(height: SuhamaSpacing.xs),
                        TextButton(
                          onPressed: _submitting ? null : _openBrowser,
                          child: const Text('Open in browser'),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openBrowser() async {
    final Uri uri = Uri.parse(AppConfig.anilistOAuthUrl);
    final AniListOAuthLauncher launcher = widget.launcher ?? _defaultLauncher;
    final bool ok = await launcher(uri);
    if (!mounted) {
      return;
    }
    if (!ok) {
      setState(() => _error = 'Could not open browser');
      return;
    }
    setState(() {
      _launchedBrowser = true;
      _showTokenInput = true;
      _error = null;
    });
  }

  Future<void> _submit() async {
    final String token = _tokenController.text.trim();
    if (token.isEmpty) {
      setState(() => _error = 'Enter an auth token');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final AniListViewer viewer = await ref
          .read(anilistAuthProvider.notifier)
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
