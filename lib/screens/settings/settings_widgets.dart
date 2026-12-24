import 'package:material_ui/material_ui.dart';

import '../../theme/suhama_tokens.dart';
import '../../widgets/suhama_adaptive.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.title,
    required this.child,
    this.embedded = false,
  });

  final String title;
  final Widget child;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final Widget content = SuhamaAdaptiveContent(
      maxWidth: SuhamaSizes.settingsContentMaxWidth,
      child: child,
    );
    if (embedded) {
      return content;
    }
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: content,
    );
  }
}

class SettingsSectionHeader extends StatelessWidget {
  const SettingsSectionHeader({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SuhamaSpacing.sm,
        0,
        SuhamaSpacing.sm,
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
      borderRadius: SuhamaRadii.xl,
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    this.icon,
    this.iconWidget,
    required this.title,
    this.subtitle,
    this.badgeBackground,
    this.badgeForeground,
    this.trailing,
    this.onTap,
    this.selected = false,
  }) : assert(icon != null || iconWidget != null);

  final IconData? icon;
  final Widget? iconWidget;
  final String title;
  final String? subtitle;
  final Color? badgeBackground;
  final Color? badgeForeground;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final Color foreground = selected
        ? scheme.onSecondaryContainer
        : scheme.onSurface;
    final Color muted = selected
        ? scheme.onSecondaryContainer.withValues(alpha: 0.8)
        : scheme.onSurfaceVariant;
    final Widget content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: SuhamaSpacing.lg,
        vertical: SuhamaSizes.rowVerticalPadding,
      ),
      child: Row(
        children: [
          SettingsIconBadge(
            icon: icon,
            iconWidget: iconWidget,
            background: badgeBackground ?? scheme.surfaceContainerHigh,
            foreground: badgeForeground ?? scheme.onSurfaceVariant,
          ),
          const SizedBox(width: SuhamaSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: text.titleMedium?.copyWith(color: foreground),
                ),
                if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: text.bodySmall?.copyWith(color: muted),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: SuhamaSpacing.md),
            IconTheme(
              data: IconThemeData(color: muted, size: SuhamaSizes.icon),
              child: trailing!,
            ),
          ],
        ],
      ),
    );
    if (onTap == null) {
      return selected
          ? Material(color: scheme.secondaryContainer, child: content)
          : content;
    }
    return Material(
      color: selected ? scheme.secondaryContainer : Colors.transparent,
      child: InkWell(onTap: onTap, child: content),
    );
  }
}

class SettingsIconBadge extends StatelessWidget {
  const SettingsIconBadge({
    super.key,
    this.icon,
    this.iconWidget,
    required this.background,
    required this.foreground,
  }) : assert(icon != null || iconWidget != null);

  final IconData? icon;
  final Widget? iconWidget;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: SuhamaSizes.badge,
      height: SuhamaSizes.badge,
      decoration: BoxDecoration(
        color: background,
        borderRadius: SuhamaRadii.md,
      ),
      child: Center(
        child:
            iconWidget ?? Icon(icon, size: SuhamaSizes.icon, color: foreground),
      ),
    );
  }
}
