import 'package:material_ui/material_ui.dart';

import '../../theme/tsuzuri_tokens.dart';

class SettingsSectionHeader extends StatelessWidget {
  const SettingsSectionHeader({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        TsuzuriSpacing.sm,
        0,
        TsuzuriSpacing.sm,
        10,
      ),
      child: Text(
        title,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: TsuzuriRadii.xl,
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.badgeBackground,
    this.badgeForeground,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? badgeBackground;
  final Color? badgeForeground;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final Widget content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: TsuzuriSpacing.lg,
        vertical: TsuzuriSizes.rowVerticalPadding,
      ),
      child: Row(
        children: [
          SettingsIconBadge(
            icon: icon,
            background: badgeBackground ?? scheme.surfaceContainerHigh,
            foreground: badgeForeground ?? scheme.onSurfaceVariant,
          ),
          const SizedBox(width: TsuzuriSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleMedium),
                if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: text.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: TsuzuriSpacing.md),
            IconTheme(
              data: IconThemeData(
                color: scheme.onSurfaceVariant,
                size: TsuzuriSizes.icon,
              ),
              child: trailing!,
            ),
          ],
        ],
      ),
    );
    if (onTap == null) {
      return content;
    }
    return InkWell(onTap: onTap, child: content);
  }
}

class SettingsIconBadge extends StatelessWidget {
  const SettingsIconBadge({
    super.key,
    required this.icon,
    required this.background,
    required this.foreground,
  });

  final IconData icon;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: TsuzuriSizes.badge,
      height: TsuzuriSizes.badge,
      decoration: BoxDecoration(
        color: background,
        borderRadius: TsuzuriRadii.md,
      ),
      child: Icon(icon, size: TsuzuriSizes.icon, color: foreground),
    );
  }
}
