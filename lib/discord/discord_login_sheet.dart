import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/config.dart';
import '../core/platform.dart';
import '../theme/suhama_tokens.dart';
import '../widgets/expressive_loader.dart';
import 'discord_gateway_transport.dart';
import 'discord_providers.dart';

Future<bool> showDiscordGatewayWarningDialog(BuildContext context) async {
  final bool? accepted = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        title: const Text('Use direct gateway?'),
        content: const Text(
          'Direct gateway mode logs in with your Discord account token and connects without a local Discord client. Automating a user account violates Discord Terms of Service and may lead to account suspension. A Discord token also grants full access to your account and is stored locally in secure storage.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Continue'),
          ),
        ],
      );
    },
  );
  return accepted ?? false;
}

Future<DiscordUserProfile?> showDiscordLoginSheet(BuildContext context) {
  return showModalBottomSheet<DiscordUserProfile>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _DiscordLoginSheet(),
  );
}

class _DiscordLoginSheet extends ConsumerStatefulWidget {
  const _DiscordLoginSheet();

  @override
  ConsumerState<_DiscordLoginSheet> createState() => _DiscordLoginSheetState();
}

class _DiscordLoginSheetState extends ConsumerState<_DiscordLoginSheet> {
  final TextEditingController _tokenController = TextEditingController();
  bool _obscureToken = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _submitToken([String? overrideToken]) async {
    final String raw = overrideToken ?? _tokenController.text;
    final String cleaned = cleanDiscordToken(raw);
    if (cleaned.isEmpty) {
      setState(() {
        _error = 'Enter a Discord token';
      });
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final DiscordUserProfile profile = await ref
          .read(discordAuthProvider.notifier)
          .loginWithToken(cleaned);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(profile);
    } on DiscordGatewayException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _submitting = false;
        _error = error.message;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _submitting = false;
        _error = 'Could not verify token: $error';
      });
    }
  }

  Future<void> _openWebViewLogin() async {
    final String? token = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => const DiscordWebViewLoginScreen(),
      ),
    );
    if (token == null || token.trim().isEmpty || !mounted) {
      return;
    }
    _tokenController.text = token;
    await _submitToken(token);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final bool supportsWebView = suhamaIsMobilePlatform;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        SuhamaSpacing.xl,
        0,
        SuhamaSpacing.xl,
        bottomInset + SuhamaSpacing.xxl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Log in to Discord', style: theme.textTheme.titleLarge),
          const SizedBox(height: SuhamaSpacing.sm),
          Text(
            supportsWebView
                ? 'Sign in with the in-app webview or paste your Discord account token directly. Your token is saved only in secure storage on this device.'
                : 'Paste your Discord account token below. In-app webview login is available on Android and iOS. Your token is saved only in secure storage on this device.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (supportsWebView) ...[
            const SizedBox(height: SuhamaSpacing.lg),
            FilledButton.icon(
              onPressed: _submitting ? null : _openWebViewLogin,
              icon: const Icon(Icons.login_rounded),
              label: const Text('Log in with Discord'),
            ),
            const SizedBox(height: SuhamaSpacing.md),
            Row(
              children: [
                const Expanded(child: Divider()),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: SuhamaSpacing.md,
                  ),
                  child: Text(
                    'or',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const Expanded(child: Divider()),
              ],
            ),
          ],
          const SizedBox(height: SuhamaSpacing.md),
          TextField(
            controller: _tokenController,
            enabled: !_submitting,
            obscureText: _obscureToken,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'Auth token',
              border: const OutlineInputBorder(borderRadius: SuhamaRadii.lg),
              errorText: _error,
              suffixIcon: IconButton(
                tooltip: _obscureToken ? 'Show token' : 'Hide token',
                onPressed: () {
                  setState(() {
                    _obscureToken = !_obscureToken;
                  });
                },
                icon: Icon(
                  _obscureToken
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
            onSubmitted: (_) {
              if (!_submitting) {
                unawaited(_submitToken());
              }
            },
          ),
          const SizedBox(height: SuhamaSpacing.lg),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: _submitting
                    ? null
                    : () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: SuhamaSpacing.sm),
              FilledButton(
                onPressed: _submitting ? null : () => _submitToken(),
                child: _submitting
                    ? const SizedBox.square(
                        dimension: SuhamaSizes.iconSmall,
                        child: ExpressiveLoader(),
                      )
                    : const Text('Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class DiscordWebViewLoginScreen extends StatefulWidget {
  const DiscordWebViewLoginScreen({super.key});

  @override
  State<DiscordWebViewLoginScreen> createState() =>
      _DiscordWebViewLoginScreenState();
}

class _DiscordWebViewLoginScreenState extends State<DiscordWebViewLoginScreen> {
  static const String _extractTokenScript = r'''
(function() {
  try {
    var iframe = document.createElement('iframe');
    document.body.appendChild(iframe);
    var value = iframe.contentWindow.localStorage.getItem('token');
    iframe.remove();
    if (value) {
      return value;
    }
  } catch (e) {}
  try {
    var found = null;
    if (window.webpackChunkdiscord_app) {
      window.webpackChunkdiscord_app.push([[Math.random()], {}, function(req) {
        for (var id in req.c) {
          var mod = req.c[id];
          if (mod && mod.exports && mod.exports.default && typeof mod.exports.default.getToken === 'function') {
            var token = mod.exports.default.getToken();
            if (token) {
              found = token;
              break;
            }
          }
        }
      }]);
    }
    return found || '';
  } catch (e) {
    return '';
  }
})()
''';

  late final WebViewController _controller;
  Timer? _pollTimer;
  bool _loading = true;
  bool _checkingToken = false;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) {
              setState(() {
                _loading = true;
              });
            }
          },
          onPageFinished: (_) {
            if (mounted) {
              setState(() {
                _loading = false;
              });
            }
            unawaited(_tryExtractToken());
          },
          onUrlChange: (_) {
            unawaited(_tryExtractToken());
          },
        ),
      )
      ..loadRequest(Uri.parse(AppConfig.discordLoginUrl));

    _pollTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(_tryExtractToken()),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  String _decodeJsResult(Object result) {
    final String raw = result.toString().trim();
    if (raw.isEmpty || raw == 'null' || raw == 'undefined') {
      return '';
    }
    String value = raw;
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is String) {
        value = decoded;
      }
    } catch (_) {}
    return cleanDiscordToken(value);
  }

  Future<void> _tryExtractToken() async {
    if (_completed || _checkingToken || !mounted) {
      return;
    }
    _checkingToken = true;
    try {
      final String? url = await _controller.currentUrl();
      if (url == null || !url.contains('discord.com')) {
        return;
      }
      if (url.contains('/login') || url.contains('/register')) {
        return;
      }
      final Object result = await _controller.runJavaScriptReturningResult(
        _extractTokenScript,
      );
      final String token = _decodeJsResult(result);
      if (token.isNotEmpty && token.length >= 20 && !_completed && mounted) {
        _completed = true;
        _pollTimer?.cancel();
        Navigator.of(context).pop(token);
      }
    } catch (_) {
    } finally {
      _checkingToken = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Log in to Discord'),
        actions: [
          IconButton(
            tooltip: 'Reload',
            onPressed: () => _controller.reload(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
        ],
      ),
    );
  }
}
