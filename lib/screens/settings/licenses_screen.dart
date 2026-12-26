import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../theme/suhama_tokens.dart';
import '../../widgets/state_views.dart';
import '../../widgets/suhama_search_field.dart';
import 'settings_widgets.dart';

class _LicenseItem {
  const _LicenseItem({
    required this.name,
    required this.subtitle,
    required this.texts,
  });

  final String name;
  final String subtitle;
  final List<String> texts;
}

class _LicenseData {
  const _LicenseData({
    required this.project,
    required this.bundled,
    required this.packages,
  });

  final _LicenseItem project;
  final List<_LicenseItem> bundled;
  final List<_LicenseItem> packages;
}

class LicensesScreen extends StatefulWidget {
  const LicensesScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<LicensesScreen> createState() => _LicensesScreenState();
}

class _LicensesScreenState extends State<LicensesScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  late Future<_LicenseData> _future;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _future = _loadLicenses();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _future = _loadLicenses();
    });
  }

  void _onQueryChanged(String value) {
    setState(() {
      _query = value.trim().toLowerCase();
    });
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _query = '';
    });
  }

  Future<_LicenseData> _loadLicenses() async {
    final List<String> files = await Future.wait<String>([
      rootBundle.loadString('LICENSE'),
      rootBundle.loadString('assets/shaders/Anime4K_Clamp_Highlights.glsl'),
      rootBundle.loadString('assets/shaders/Anime4K_AutoDownscalePre_x2.glsl'),
      rootBundle.loadString('assets/fonts/OFL.txt'),
      rootBundle.loadString('packages/suhama_ios_native/LICENSE.openmp.txt'),
      rootBundle.loadString('native/ncnn/LICENSE.txt'),
      rootBundle.loadString('assets/models/LICENSE.waifu2x'),
      rootBundle.loadString('assets/models/LICENSE.waifu2x-ncnn-vulkan'),
    ]);

    final _LicenseItem project = _LicenseItem(
      name: AppConfig.appName,
      subtitle: 'AGPL-3.0',
      texts: [files[0].trim()],
    );

    final List<_LicenseItem> bundled = [
      _LicenseItem(
        name: 'Anime4K',
        subtitle: 'MIT and Unlicense',
        texts: [_extractGlslHeader(files[1]), _extractGlslHeader(files[2])],
      ),
      _LicenseItem(
        name: 'Google Sans Flex',
        subtitle: 'SIL OFL 1.1',
        texts: [files[3].trim()],
      ),
      _LicenseItem(
        name: 'LLVM OpenMP',
        subtitle: 'Apache-2.0 with LLVM exception',
        texts: [files[4].trim()],
      ),
      _LicenseItem(
        name: 'ncnn',
        subtitle: 'BSD-3-Clause',
        texts: [files[5].trim()],
      ),
      _LicenseItem(name: 'waifu2x', subtitle: 'MIT', texts: [files[6].trim()]),
      _LicenseItem(
        name: 'waifu2x-ncnn-vulkan',
        subtitle: 'MIT',
        texts: [files[7].trim()],
      ),
    ];

    final Map<String, List<String>> grouped = {};
    await for (final LicenseEntry entry in LicenseRegistry.licenses) {
      final String text = entry.paragraphs
          .map((LicenseParagraph paragraph) {
            final String indent = paragraph.indent > 0
                ? '  ' * paragraph.indent
                : '';
            return '$indent${paragraph.text}';
          })
          .join('\n\n')
          .trim();
      if (text.isEmpty) {
        continue;
      }
      for (final String package in entry.packages) {
        if (package == AppConfig.appSlug) {
          continue;
        }
        grouped.putIfAbsent(package, () => []).add(text);
      }
    }

    final List<String> packageNames = grouped.keys.toList()
      ..sort(
        (String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()),
      );

    final List<_LicenseItem> packages = [
      for (final String name in packageNames)
        _LicenseItem(
          name: name,
          subtitle: grouped[name]!.length == 1
              ? '1 license'
              : '${grouped[name]!.length} licenses',
          texts: grouped[name]!,
        ),
    ];

    return _LicenseData(project: project, bundled: bundled, packages: packages);
  }

  static String _extractGlslHeader(String source) {
    final List<String> lines = source.replaceAll('\r\n', '\n').split('\n');
    final List<String> result = [];
    for (final String line in lines) {
      if (line.startsWith('// ')) {
        result.add(line.substring(3));
      } else if (line == '//' || line.trim().isEmpty) {
        result.add('');
      } else {
        break;
      }
    }
    return result.join('\n').trim();
  }

  bool _matches(_LicenseItem item) {
    if (_query.isEmpty) {
      return true;
    }
    return item.name.toLowerCase().contains(_query) ||
        item.subtitle.toLowerCase().contains(_query);
  }

  void _openDetail(BuildContext context, _LicenseItem item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => _LicenseDetailScreen(item: item)),
    );
  }

  Widget _buildGroup(BuildContext context, List<_LicenseItem> items) {
    return SettingsGroup(
      children: [
        for (int index = 0; index < items.length; index++) ...[
          if (index > 0) const Divider(indent: 70, endIndent: 16),
          SettingsRow(
            icon: Icons.description_outlined,
            title: items[index].name,
            subtitle: items[index].subtitle,
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _openDetail(context, items[index]),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: 'Licenses',
      embedded: widget.embedded,
      child: FutureBuilder<_LicenseData>(
        future: _future,
        builder: (BuildContext context, AsyncSnapshot<_LicenseData> snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingStateView();
          }
          if (snapshot.hasError) {
            return ErrorStateView(
              title: 'Could not load licenses',
              message: snapshot.error.toString(),
              onRetry: _reload,
            );
          }
          final _LicenseData data = snapshot.data!;
          final bool showProject = _matches(data.project);
          final List<_LicenseItem> bundled = data.bundled
              .where(_matches)
              .toList();
          final List<_LicenseItem> packages = data.packages
              .where(_matches)
              .toList();
          final bool hasResults =
              showProject || bundled.isNotEmpty || packages.isNotEmpty;

          return ListView(
            padding: const EdgeInsets.fromLTRB(
              SuhamaSpacing.lg,
              SuhamaSpacing.sm,
              SuhamaSpacing.lg,
              SuhamaSpacing.xxxl,
            ),
            children: [
              SuhamaSearchField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                hintText: 'Search',
                onChanged: _onQueryChanged,
                onSubmitted: _onQueryChanged,
                onClear: _clearSearch,
              ),
              const SizedBox(height: SuhamaSpacing.xxl),
              if (!hasResults)
                const EmptyStateView(
                  icon: Icons.search_off_rounded,
                  title: 'No matching licenses',
                )
              else ...[
                if (showProject) ...[
                  const SettingsSectionHeader(title: 'Project'),
                  _buildGroup(context, [data.project]),
                  if (bundled.isNotEmpty || packages.isNotEmpty)
                    const SizedBox(height: SuhamaSpacing.xxl),
                ],
                if (bundled.isNotEmpty) ...[
                  const SettingsSectionHeader(
                    title: 'Assets and native libraries',
                  ),
                  _buildGroup(context, bundled),
                  if (packages.isNotEmpty)
                    const SizedBox(height: SuhamaSpacing.xxl),
                ],
                if (packages.isNotEmpty) ...[
                  const SettingsSectionHeader(title: 'Packages'),
                  _buildGroup(context, packages),
                ],
              ],
            ],
          );
        },
      ),
    );
  }
}

class _LicenseDetailScreen extends StatelessWidget {
  const _LicenseDetailScreen({required this.item});

  final _LicenseItem item;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return SettingsPage(
      title: item.name,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          SuhamaSpacing.lg,
          SuhamaSpacing.sm,
          SuhamaSpacing.lg,
          SuhamaSpacing.xxxl,
        ),
        children: [
          for (int index = 0; index < item.texts.length; index++) ...[
            if (index > 0) const SizedBox(height: SuhamaSpacing.lg),
            SettingsGroup(
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Padding(
                    padding: const EdgeInsets.all(SuhamaSpacing.lg),
                    child: SelectableText(
                      item.texts[index],
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
