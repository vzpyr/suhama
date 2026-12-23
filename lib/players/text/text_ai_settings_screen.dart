import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai/ai_client.dart';
import '../../ai/ai_settings.dart';
import '../../core/network.dart';
import '../../screens/settings/settings_widgets.dart';
import '../../theme/suhama_tokens.dart';
import '../../widgets/state_views.dart';
import '../../widgets/suhama_search_field.dart';

class TextAiSettingsScreen extends ConsumerStatefulWidget {
  const TextAiSettingsScreen({super.key});

  @override
  ConsumerState<TextAiSettingsScreen> createState() =>
      _TextAiSettingsScreenState();
}

class _TextAiSettingsScreenState extends ConsumerState<TextAiSettingsScreen> {
  bool _testingConnection = false;
  String? _testResult;
  bool _testFailed = false;

  Future<void> _update(AiSettings Function(AiSettings) mutate) async {
    final AiSettings current = ref.read(aiSettingsProvider);
    final AiSettings next = mutate(current);
    try {
      await ref.read(aiSettingsProvider.notifier).update(next);
      if (mounted && !_testingConnection) {
        setState(() {
          _testResult = null;
          _testFailed = false;
        });
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Could not save AI settings: ${describeAppError(error)}',
            ),
          ),
        );
    }
  }

  Future<void> _testConnection(AiSettings settings) async {
    setState(() {
      _testingConnection = true;
      _testResult = null;
      _testFailed = false;
    });
    try {
      await ref
          .read(aiClientProvider)
          .testConnection(
            baseUrl: settings.baseUrl,
            apiKey: settings.apiKey,
            model: settings.model,
            reasoningEffort: settings.reasoningEffort.apiValue,
          );
      if (!mounted) {
        return;
      }
      setState(() {
        _testingConnection = false;
        _testResult = 'Connected';
        _testFailed = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _testingConnection = false;
        _testResult = 'Could not connect: ${describeAppError(error)}';
        _testFailed = true;
      });
    }
  }

  Future<void> _editBaseUrl(AiSettings settings) async {
    final String? entered = await showDialog<String>(
      context: context,
      builder: (_) => _AiTextDialog(
        title: 'Base URL',
        hintText: 'https://api.openai.com/v1',
        initialValue: settings.baseUrl,
        keyboardType: TextInputType.url,
        validator: validateAiBaseUrl,
      ),
    );
    if (entered == null || !mounted) {
      return;
    }
    await _update(
      (AiSettings current) =>
          current.copyWith(baseUrl: normalizeAiBaseUrl(entered)),
    );
  }

  Future<void> _editApiKey(AiSettings settings) async {
    final String? entered = await showDialog<String>(
      context: context,
      builder: (_) => _AiTextDialog(
        title: 'API key',
        hintText: 'API key',
        initialValue: settings.apiKey,
        obscureText: true,
        validator: (String raw) => null,
      ),
    );
    if (entered == null || !mounted) {
      return;
    }
    await _update(
      (AiSettings current) => current.copyWith(apiKey: entered.trim()),
    );
  }

  Future<void> _editTargetLanguage(AiSettings settings) async {
    final String? entered = await showDialog<String>(
      context: context,
      builder: (_) => _AiTextDialog(
        title: 'Target language',
        hintText: 'English',
        initialValue: settings.targetLanguage,
        validator: (String raw) =>
            raw.trim().isEmpty ? 'Enter a target language' : null,
      ),
    );
    if (entered == null || !mounted) {
      return;
    }
    await _update(
      (AiSettings current) => current.copyWith(targetLanguage: entered.trim()),
    );
  }

  Future<void> _editCustomPrompt(AiSettings settings) async {
    final String? entered = await showDialog<String>(
      context: context,
      builder: (_) => _AiTextDialog(
        title: 'Custom prompt',
        hintText:
            'Translate this text into German with the same layout:\n\n{text}',
        helperText: 'Use {text} where the chapter text goes',
        initialValue: settings.customPrompt,
        maxLines: 8,
        validator: (String raw) {
          final String prompt = raw.trim();
          if (prompt.isEmpty) {
            return 'Enter a custom prompt';
          }
          if (!prompt.contains(aiTextPlaceholder)) {
            return 'Include {text} in the prompt';
          }
          return null;
        },
      ),
    );
    if (entered == null || !mounted) {
      return;
    }
    await _update(
      (AiSettings current) => current.copyWith(customPrompt: entered),
    );
  }

  Future<void> _editChunkSize(AiSettings settings) async {
    final String? entered = await showDialog<String>(
      context: context,
      builder: (_) => _AiTextDialog(
        title: 'Chunk size',
        hintText: '$defaultAiChunkSize',
        initialValue: '${settings.chunkSize}',
        keyboardType: TextInputType.number,
        validator: (String raw) {
          final int? value = int.tryParse(raw.trim());
          if (value == null ||
              value < aiChunkSizeMin ||
              value > aiChunkSizeMax) {
            return 'Enter a number between $aiChunkSizeMin and $aiChunkSizeMax';
          }
          return null;
        },
      ),
    );
    if (entered == null || !mounted) {
      return;
    }
    final int? value = int.tryParse(entered.trim());
    if (value == null) {
      return;
    }
    await _update((AiSettings current) => current.copyWith(chunkSize: value));
  }

  Future<void> _editConcurrency(AiSettings settings) async {
    final String? entered = await showDialog<String>(
      context: context,
      builder: (_) => _AiTextDialog(
        title: 'Parallel requests',
        hintText: '$defaultAiMaxConcurrency',
        initialValue: '${settings.maxConcurrency}',
        keyboardType: TextInputType.number,
        validator: (String raw) {
          final int? value = int.tryParse(raw.trim());
          if (value == null ||
              value < aiMaxConcurrencyMin ||
              value > aiMaxConcurrencyMax) {
            return 'Enter a number between $aiMaxConcurrencyMin and $aiMaxConcurrencyMax';
          }
          return null;
        },
      ),
    );
    if (entered == null || !mounted) {
      return;
    }
    final int? value = int.tryParse(entered.trim());
    if (value == null) {
      return;
    }
    await _update(
      (AiSettings current) => current.copyWith(maxConcurrency: value),
    );
  }

  Future<void> _pickRequestStrategy(AiSettings settings) async {
    final AiRequestStrategy? selected = await showDialog<AiRequestStrategy>(
      context: context,
      builder: (BuildContext dialogContext) {
        final ColorScheme scheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: const Text('Request strategy'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final AiRequestStrategy strategy in AiRequestStrategy.values)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    strategy == settings.requestStrategy
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: strategy == settings.requestStrategy
                        ? scheme.primary
                        : scheme.onSurfaceVariant,
                  ),
                  title: Text(strategy.label),
                  subtitle: Text(
                    strategy.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.of(dialogContext).pop(strategy),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );
    if (selected == null || !mounted || selected == settings.requestStrategy) {
      return;
    }
    await _update(
      (AiSettings current) => current.copyWith(requestStrategy: selected),
    );
  }

  Future<void> _pickModel(AiSettings settings) async {
    final String? selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        final double keyboardInset = MediaQuery.viewInsetsOf(sheetContext)
            .bottom;
        return Padding(
          padding: EdgeInsets.only(bottom: keyboardInset),
          child: _AiModelPickerSheet(
            baseUrl: settings.baseUrl,
            apiKey: settings.apiKey,
            selectedModel: settings.model,
          ),
        );
      },
    );
    if (selected == null || !mounted) {
      return;
    }
    await _update((AiSettings current) => current.copyWith(model: selected));
  }

  @override
  Widget build(BuildContext context) {
    final AiSettings settings = ref.watch(aiSettingsProvider);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final String baseUrlSummary = settings.baseUrl.trim().isEmpty
        ? 'Not set'
        : settings.baseUrl.trim();
    final String apiKeySummary = settings.apiKey.trim().isEmpty
        ? 'Not set'
        : 'Saved';
    final String modelSummary = settings.model.trim().isEmpty
        ? 'Not set'
        : settings.model.trim();
    final String customPromptSummary = settings.customPrompt.trim().isEmpty
        ? 'Not set'
        : 'Saved';
    final String testSubtitle = _testingConnection
        ? 'Checking connection'
        : _testResult ?? 'Verify the endpoint, API key, and model';

    return Scaffold(
      appBar: AppBar(title: const Text('AI processing')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          SuhamaSpacing.lg,
          SuhamaSpacing.sm,
          SuhamaSpacing.lg,
          SuhamaSpacing.xxxl,
        ),
        children: [
          const SettingsSectionHeader(title: 'Connection'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.auto_awesome_outlined,
                title: 'Enable AI',
                subtitle: 'Show AI controls in the reader',
                trailing: Switch(
                  value: settings.enabled,
                  onChanged: (bool value) {
                    _update(
                      (AiSettings current) => current.copyWith(enabled: value),
                    );
                  },
                ),
                onTap: () {
                  _update(
                    (AiSettings current) =>
                        current.copyWith(enabled: !settings.enabled),
                  );
                },
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                icon: Icons.link_rounded,
                title: 'Base URL',
                subtitle: baseUrlSummary,
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _editBaseUrl(settings),
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                icon: Icons.key_outlined,
                title: 'API key',
                subtitle: apiKeySummary,
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _editApiKey(settings),
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                icon: Icons.memory_rounded,
                title: 'Model',
                subtitle: modelSummary,
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _pickModel(settings),
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                icon: Icons.network_check_rounded,
                title: 'Test connection',
                subtitle: testSubtitle,
                trailing: _testingConnection
                    ? const SizedBox(
                        width: SuhamaSizes.iconSmall,
                        height: SuhamaSizes.iconSmall,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        _testResult == null
                            ? Icons.chevron_right_rounded
                            : _testFailed
                            ? Icons.error_outline_rounded
                            : Icons.check_circle_outline_rounded,
                        color: _testResult == null
                            ? null
                            : _testFailed
                            ? scheme.error
                            : scheme.primary,
                      ),
                onTap: _testingConnection
                    ? null
                    : () => _testConnection(settings),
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
              'Connection settings are stored in the device keystore. Requests go directly to the configured endpoint.',
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          const SettingsSectionHeader(title: 'Prompt'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.tune_rounded,
                title: 'Prompt mode',
                trailing: DropdownButton<AiPromptMode>(
                  value: settings.promptMode,
                  isDense: true,
                  borderRadius: SuhamaRadii.md,
                  underline: const SizedBox.shrink(),
                  icon: const Icon(Icons.expand_more_rounded),
                  style: text.bodyLarge?.copyWith(color: scheme.onSurface),
                  items: [
                    for (final AiPromptMode mode in AiPromptMode.values)
                      DropdownMenuItem<AiPromptMode>(
                        value: mode,
                        child: Text(mode.label),
                      ),
                  ],
                  onChanged: (AiPromptMode? value) {
                    if (value == null) {
                      return;
                    }
                    _update(
                      (AiSettings current) =>
                          current.copyWith(promptMode: value),
                    );
                  },
                ),
              ),
              AnimatedSize(
                duration: SuhamaMotion.medium,
                curve: SuhamaMotion.enter,
                alignment: Alignment.topCenter,
                child: AnimatedSwitcher(
                  duration: SuhamaMotion.fast,
                  switchInCurve: SuhamaMotion.enter,
                  switchOutCurve: SuhamaMotion.exit,
                  child: settings.promptMode == AiPromptMode.translation
                      ? Column(
                          key: const ValueKey<String>('translation-prompt'),
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Divider(indent: 70, endIndent: 16),
                            SettingsRow(
                              icon: Icons.translate_rounded,
                              title: 'Target language',
                              subtitle: settings.targetLanguage.trim().isEmpty
                                  ? 'Not set'
                                  : settings.targetLanguage.trim(),
                              trailing: const Icon(Icons.edit_outlined),
                              onTap: () => _editTargetLanguage(settings),
                            ),
                          ],
                        )
                      : Column(
                          key: const ValueKey<String>('custom-prompt'),
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Divider(indent: 70, endIndent: 16),
                            SettingsRow(
                              icon: Icons.edit_note_rounded,
                              title: 'Custom prompt',
                              subtitle: customPromptSummary,
                              trailing: const Icon(Icons.edit_outlined),
                              onTap: () => _editCustomPrompt(settings),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
          const SizedBox(height: SuhamaSpacing.xxl),
          const SettingsSectionHeader(title: 'Processing'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.account_tree_outlined,
                title: 'Request strategy',
                subtitle: settings.requestStrategy.label,
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _pickRequestStrategy(settings),
              ),
              AnimatedSize(
                duration: SuhamaMotion.medium,
                curve: SuhamaMotion.enter,
                alignment: Alignment.topCenter,
                child: AnimatedSwitcher(
                  duration: SuhamaMotion.fast,
                  switchInCurve: SuhamaMotion.enter,
                  switchOutCurve: SuhamaMotion.exit,
                  child: settings.requestStrategy == AiRequestStrategy.chunked
                      ? Column(
                          key: const ValueKey<String>('chunk-size'),
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Divider(indent: 70, endIndent: 16),
                            SettingsRow(
                              icon: Icons.straighten_rounded,
                              title: 'Chunk size',
                              subtitle: '${settings.chunkSize} characters',
                              trailing: const Icon(Icons.edit_outlined),
                              onTap: () => _editChunkSize(settings),
                            ),
                          ],
                        )
                      : const SizedBox.shrink(
                          key: ValueKey<String>('chunk-size-hidden'),
                        ),
                ),
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                icon: Icons.psychology_outlined,
                title: 'Reasoning effort',
                trailing: DropdownButton<AiReasoningEffort>(
                  value: settings.reasoningEffort,
                  isDense: true,
                  borderRadius: SuhamaRadii.md,
                  underline: const SizedBox.shrink(),
                  icon: const Icon(Icons.expand_more_rounded),
                  style: text.bodyLarge?.copyWith(color: scheme.onSurface),
                  items: [
                    for (final AiReasoningEffort effort
                        in AiReasoningEffort.values)
                      DropdownMenuItem<AiReasoningEffort>(
                        value: effort,
                        child: Text(effort.label),
                      ),
                  ],
                  onChanged: (AiReasoningEffort? value) {
                    if (value == null) {
                      return;
                    }
                    _update(
                      (AiSettings current) =>
                          current.copyWith(reasoningEffort: value),
                    );
                  },
                ),
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                icon: Icons.call_split_rounded,
                title: 'Parallel requests',
                subtitle: '${settings.maxConcurrency}',
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _editConcurrency(settings),
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                icon: Icons.stream_rounded,
                title: 'Stream responses',
                subtitle: 'Show AI text while it is generated',
                trailing: Switch(
                  value: settings.streamResponses,
                  onChanged: (bool value) {
                    _update(
                      (AiSettings current) =>
                          current.copyWith(streamResponses: value),
                    );
                  },
                ),
                onTap: () {
                  _update(
                    (AiSettings current) => current.copyWith(
                      streamResponses: !current.streamResponses,
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AiModelPickerSheet extends ConsumerStatefulWidget {
  const _AiModelPickerSheet({
    required this.baseUrl,
    required this.apiKey,
    required this.selectedModel,
  });

  final String baseUrl;
  final String apiKey;
  final String selectedModel;

  @override
  ConsumerState<_AiModelPickerSheet> createState() =>
      _AiModelPickerSheetState();
}

class _AiModelPickerSheetState extends ConsumerState<_AiModelPickerSheet> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  late Future<List<String>> _modelsFuture;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _modelsFuture = _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<List<String>> _load() {
    return ref
        .read(aiClientProvider)
        .listModels(baseUrl: widget.baseUrl, apiKey: widget.apiKey);
  }

  void _retry() {
    setState(() {
      _modelsFuture = _load();
    });
  }

  void _onQueryChanged(String raw) {
    setState(() => _query = raw.trim().toLowerCase());
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  Future<void> _enterManually() async {
    final String? entered = await showDialog<String>(
      context: context,
      builder: (_) => _AiTextDialog(
        title: 'Model',
        hintText: 'Model ID',
        initialValue: widget.selectedModel,
        validator: (String raw) =>
            raw.trim().isEmpty ? 'Enter a model ID' : null,
      ),
    );
    if (entered == null || !mounted) {
      return;
    }
    Navigator.of(context).pop(entered.trim());
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final double keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final double maxHeight =
        (MediaQuery.sizeOf(context).height - keyboardInset) * 0.86;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Material(
        color: scheme.surfaceContainerLow,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Model',
                      style: text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Enter model',
                    onPressed: _enterManually,
                    icon: const Icon(Icons.edit_rounded),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                SuhamaSpacing.lg,
                SuhamaSpacing.md,
                SuhamaSpacing.lg,
                SuhamaSpacing.sm,
              ),
              child: SuhamaSearchField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                hintText: 'Search models',
                onChanged: _onQueryChanged,
                onSubmitted: _onQueryChanged,
                onClear: _clearSearch,
              ),
            ),
            Flexible(
              child: FutureBuilder<List<String>>(
                future: _modelsFuture,
                builder:
                    (
                      BuildContext context,
                      AsyncSnapshot<List<String>> snapshot,
                    ) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const SizedBox(
                          height: 260,
                          child: LoadingStateView(message: 'Loading models'),
                        );
                      }
                      if (snapshot.hasError) {
                        return SizedBox(
                          height: 260,
                          child: ErrorStateView(
                            title: 'Could not load models',
                            message: describeAppError(snapshot.error!),
                            onRetry: _retry,
                          ),
                        );
                      }
                      final List<String> models = snapshot.data ?? const [];
                      final List<String> filtered = _query.isEmpty
                          ? models
                          : models
                                .where(
                                  (String model) =>
                                      model.toLowerCase().contains(_query),
                                )
                                .toList(growable: false);
                      if (filtered.isEmpty) {
                        return SizedBox(
                          height: 260,
                          child: EmptyStateView(
                            icon: Icons.search_off_rounded,
                            title: _query.isEmpty
                                ? 'No models found'
                                : 'No matching models',
                            subtitle: _query.isEmpty
                                ? 'Enter a model manually'
                                : 'Try another search',
                          ),
                        );
                      }
                      return ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.only(
                          bottom: SuhamaSpacing.xxl,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (BuildContext context, int index) {
                          final String model = filtered[index];
                          final bool selected = model == widget.selectedModel;
                          return ListTile(
                            title: Text(
                              model,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: selected
                                ? Icon(
                                    Icons.check_rounded,
                                    color: scheme.primary,
                                  )
                                : null,
                            onTap: () => Navigator.of(context).pop(model),
                          );
                        },
                      );
                    },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AiTextDialog extends StatefulWidget {
  const _AiTextDialog({
    required this.title,
    required this.hintText,
    required this.initialValue,
    required this.validator,
    this.keyboardType,
    this.maxLines = 1,
    this.obscureText = false,
    this.helperText,
  });

  final String title;
  final String hintText;
  final String initialValue;
  final String? Function(String raw) validator;
  final TextInputType? keyboardType;
  final int maxLines;
  final bool obscureText;
  final String? helperText;

  @override
  State<_AiTextDialog> createState() => _AiTextDialogState();
}

class _AiTextDialogState extends State<_AiTextDialog> {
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
          obscureText: widget.obscureText,
          enableSuggestions: !widget.obscureText,
          autocorrect: !widget.obscureText,
          decoration: InputDecoration(
            hintText: widget.hintText,
            helperText: widget.helperText,
          ),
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
