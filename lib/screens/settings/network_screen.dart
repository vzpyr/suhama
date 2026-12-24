import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network.dart';
import '../../core/network_settings.dart';
import '../../theme/suhama_tokens.dart';
import 'settings_widgets.dart';

Widget _networkFadeScaleTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
      child: child,
    ),
  );
}

class NetworkScreen extends ConsumerStatefulWidget {
  const NetworkScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<NetworkScreen> createState() => _NetworkScreenState();
}

class _NetworkScreenState extends ConsumerState<NetworkScreen> {
  bool _testingDns = false;
  String? _dnsTestResult;
  bool _dnsTestFailed = false;

  @override
  Widget build(BuildContext context) {
    final NetworkSettings settings = ref.watch(networkSettingsProvider);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool dohEnabled = settings.isDohEnabled;

    final String customDohSubtitle = settings.customDohUrl.trim().isEmpty
        ? 'Not set'
        : settings.customDohUrl.trim();
    final String customUaSubtitle = settings.customUserAgent.trim().isEmpty
        ? 'Not set'
        : settings.customUserAgent.trim();
    final String testSubtitle = _testingDns
        ? 'Checking DNS resolution'
        : _dnsTestResult ??
              (dohEnabled
                  ? 'Verify resolution through the active server'
                  : 'Select a DNS over HTTPS server first');

    return SettingsPage(
      title: 'DNS and user agent',
      embedded: widget.embedded,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          SuhamaSpacing.lg,
          SuhamaSpacing.sm,
          SuhamaSpacing.lg,
          SuhamaSpacing.xxxl,
        ),
        children: [
          const SettingsSectionHeader(title: 'DNS over HTTPS'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.dns_outlined,
                title: 'DNS server',
                subtitle: settings.dohSummary,
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _pickDohPreset(settings),
              ),
              AnimatedSize(
                duration: SuhamaMotion.medium,
                curve: SuhamaMotion.enter,
                alignment: Alignment.topCenter,
                child: AnimatedSwitcher(
                  duration: SuhamaMotion.fast,
                  switchInCurve: SuhamaMotion.enter,
                  switchOutCurve: SuhamaMotion.exit,
                  transitionBuilder: _networkFadeScaleTransition,
                  child: settings.dohPreset == DohPreset.custom
                      ? Column(
                          key: const ValueKey<String>('custom-doh'),
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Divider(indent: 70, endIndent: 16),
                            SettingsRow(
                              icon: Icons.link_rounded,
                              title: 'Server URL',
                              subtitle: customDohSubtitle,
                              trailing: const Icon(Icons.edit_outlined),
                              onTap: () =>
                                  _editCustomDohUrl(settings.customDohUrl),
                            ),
                          ],
                        )
                      : const SizedBox.shrink(
                          key: ValueKey<String>('custom-doh-hidden'),
                        ),
                ),
              ),
              const Divider(indent: 70, endIndent: 16),
              AnimatedOpacity(
                opacity: dohEnabled ? 1 : 0.45,
                duration: SuhamaMotion.fast,
                curve: SuhamaMotion.enter,
                child: SettingsRow(
                  icon: Icons.network_check_rounded,
                  title: 'Test DNS',
                  subtitle: testSubtitle,
                  trailing: AnimatedSwitcher(
                    duration: SuhamaMotion.label,
                    switchInCurve: SuhamaMotion.enter,
                    switchOutCurve: SuhamaMotion.exit,
                    transitionBuilder: _networkFadeScaleTransition,
                    child: _testingDns
                        ? const SizedBox(
                            key: ValueKey<String>('dns-testing'),
                            width: SuhamaSizes.iconSmall,
                            height: SuhamaSizes.iconSmall,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            _dnsTestResult == null
                                ? Icons.chevron_right_rounded
                                : _dnsTestFailed
                                ? Icons.error_outline_rounded
                                : Icons.check_circle_outline_rounded,
                            key: ValueKey<String>(
                              _dnsTestResult == null
                                  ? 'dns-idle'
                                  : _dnsTestFailed
                                  ? 'dns-failed'
                                  : 'dns-ok',
                            ),
                            color: _dnsTestResult == null
                                ? null
                                : _dnsTestFailed
                                ? scheme.error
                                : scheme.primary,
                          ),
                  ),
                  onTap: dohEnabled && !_testingDns
                      ? () => _testDns(settings)
                      : null,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              SuhamaSpacing.sm,
              SuhamaSpacing.sm,
              SuhamaSpacing.sm,
              SuhamaSpacing.xxl,
            ),
            child: Text(
              'Requests fail if the configured DNS server is unreachable. Applies to HTTP requests, extensions, images, and video playback.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SettingsSectionHeader(title: 'User agent'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.badge_outlined,
                title: 'User agent',
                subtitle: settings.userAgentPreset.label,
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _pickUserAgentPreset(settings),
              ),
              AnimatedSize(
                duration: SuhamaMotion.medium,
                curve: SuhamaMotion.enter,
                alignment: Alignment.topCenter,
                child: AnimatedSwitcher(
                  duration: SuhamaMotion.fast,
                  switchInCurve: SuhamaMotion.enter,
                  switchOutCurve: SuhamaMotion.exit,
                  transitionBuilder: _networkFadeScaleTransition,
                  child: settings.userAgentPreset == UserAgentPreset.custom
                      ? Column(
                          key: const ValueKey<String>('custom-user-agent'),
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Divider(indent: 70, endIndent: 16),
                            SettingsRow(
                              icon: Icons.edit_outlined,
                              title: 'Custom user agent',
                              subtitle: customUaSubtitle,
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () => _editCustomUserAgent(
                                settings.customUserAgent,
                              ),
                            ),
                          ],
                        )
                      : const SizedBox.shrink(
                          key: ValueKey<String>('custom-user-agent-hidden'),
                        ),
                ),
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                icon: Icons.sync_lock_rounded,
                title: 'Override all requests',
                subtitle: 'Replace explicit user agent headers from extensions and players',
                trailing: Switch(
                  value: settings.overrideAllUserAgents,
                  onChanged: (bool value) {
                    ref
                        .read(networkSettingsProvider.notifier)
                        .setOverrideAllUserAgents(value);
                  },
                ),
                onTap: () {
                  ref
                      .read(networkSettingsProvider.notifier)
                      .setOverrideAllUserAgents(
                        !settings.overrideAllUserAgents,
                      );
                },
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              SuhamaSpacing.sm,
              SuhamaSpacing.sm,
              SuhamaSpacing.sm,
              0,
            ),
            child: Text(
              'Active: ${settings.resolvedUserAgent}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickDohPreset(NetworkSettings settings) async {
    final DohPreset? selected = await showModalBottomSheet<DohPreset>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);
        final ColorScheme scheme = theme.colorScheme;
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: SuhamaSpacing.xxl),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  SuhamaSpacing.xl,
                  0,
                  SuhamaSpacing.xl,
                  SuhamaSpacing.md,
                ),
                child: Text('DNS server', style: theme.textTheme.titleLarge),
              ),
              for (final DohPreset preset in DohPreset.values)
                ListTile(
                  selected: preset == settings.dohPreset,
                  leading: Icon(
                    preset == settings.dohPreset
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: preset == settings.dohPreset
                        ? scheme.primary
                        : scheme.onSurfaceVariant,
                  ),
                  title: Text(preset.label),
                  subtitle: Text(
                    preset.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(preset),
                ),
            ],
          ),
        );
      },
    );
    if (selected == null || !mounted) {
      return;
    }
    setState(() {
      _dnsTestResult = null;
      _dnsTestFailed = false;
    });
    if (selected == DohPreset.custom) {
      await _editCustomDohUrl(settings.customDohUrl);
      return;
    }
    await ref.read(networkSettingsProvider.notifier).setDohPreset(selected);
  }

  Future<void> _editCustomDohUrl(String current) async {
    final String? entered = await showDialog<String>(
      context: context,
      builder: (_) => _TextValueDialog(
        title: 'Server URL',
        hintText: 'https://dns.example.com/dns-query',
        initialValue: current,
        keyboardType: TextInputType.url,
        validator: validateDohUrl,
      ),
    );
    if (entered == null || !mounted) {
      return;
    }
    setState(() {
      _dnsTestResult = null;
      _dnsTestFailed = false;
    });
    await ref.read(networkSettingsProvider.notifier).setCustomDohUrl(entered);
  }

  Future<void> _testDns(NetworkSettings settings) async {
    final String? dohUrl = settings.resolvedDohUrl;
    if (dohUrl == null) {
      return;
    }
    setState(() {
      _testingDns = true;
      _dnsTestResult = null;
      _dnsTestFailed = false;
    });
    try {
      final int elapsedMs = await appDohResolver.testServer(dohUrl);
      if (!mounted) {
        return;
      }
      setState(() {
        _testingDns = false;
        _dnsTestResult = 'Connected ($elapsedMs ms)';
        _dnsTestFailed = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _testingDns = false;
        _dnsTestResult =
            'Could not resolve: ${cleanErrorText(error.toString())}';
        _dnsTestFailed = true;
      });
    }
  }

  Future<void> _pickUserAgentPreset(NetworkSettings settings) async {
    final UserAgentPreset? selected =
        await showModalBottomSheet<UserAgentPreset>(
          context: context,
          showDragHandle: true,
          builder: (BuildContext sheetContext) {
            final ThemeData theme = Theme.of(sheetContext);
            final ColorScheme scheme = theme.colorScheme;
            return SafeArea(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: SuhamaSpacing.xxl),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      SuhamaSpacing.xl,
                      0,
                      SuhamaSpacing.xl,
                      SuhamaSpacing.md,
                    ),
                    child: Text(
                      'User agent',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  for (final UserAgentPreset preset in UserAgentPreset.values)
                    ListTile(
                      selected: preset == settings.userAgentPreset,
                      leading: Icon(
                        preset == settings.userAgentPreset
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: preset == settings.userAgentPreset
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                      title: Text(preset.label),
                      subtitle: Text(
                        preset.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.of(sheetContext).pop(preset),
                    ),
                ],
              ),
            );
          },
        );
    if (selected == null || !mounted) {
      return;
    }
    if (selected == UserAgentPreset.custom) {
      await _editCustomUserAgent(settings.customUserAgent);
      return;
    }
    await ref
        .read(networkSettingsProvider.notifier)
        .setUserAgentPreset(selected);
  }

  Future<void> _editCustomUserAgent(String current) async {
    final String? entered = await showDialog<String>(
      context: context,
      builder: (_) => _TextValueDialog(
        title: 'Custom user agent',
        hintText: 'Mozilla/5.0',
        initialValue: current,
        maxLines: 3,
        validator: (String raw) =>
            raw.trim().isEmpty ? 'Enter a user agent string' : null,
      ),
    );
    if (entered == null || !mounted) {
      return;
    }
    await ref
        .read(networkSettingsProvider.notifier)
        .setCustomUserAgent(entered);
  }
}

class _TextValueDialog extends StatefulWidget {
  const _TextValueDialog({
    required this.title,
    required this.hintText,
    required this.initialValue,
    required this.validator,
    this.keyboardType,
    this.maxLines = 1,
  });

  final String title;
  final String hintText;
  final String initialValue;
  final String? Function(String raw) validator;
  final TextInputType? keyboardType;
  final int maxLines;

  @override
  State<_TextValueDialog> createState() => _TextValueDialogState();
}

class _TextValueDialogState extends State<_TextValueDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() != true) {
      return;
    }
    Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          keyboardType: widget.keyboardType,
          maxLines: widget.maxLines,
          minLines: 1,
          decoration: InputDecoration(hintText: widget.hintText),
          validator: (String? value) => widget.validator(value ?? ''),
          onFieldSubmitted: widget.maxLines == 1 ? (_) => _submit() : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}
