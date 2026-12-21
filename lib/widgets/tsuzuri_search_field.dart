import 'package:material_ui/material_ui.dart';

import '../theme/tsuzuri_tokens.dart';

class TsuzuriSearchField extends StatefulWidget {
  const TsuzuriSearchField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.hintText,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hintText;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;

  @override
  State<TsuzuriSearchField> createState() => _TsuzuriSearchFieldState();
}

class _TsuzuriSearchFieldState extends State<TsuzuriSearchField> {
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focused = widget.focusNode.hasFocus;
    widget.focusNode.addListener(_handleFocusChanged);
  }

  @override
  void didUpdateWidget(TsuzuriSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_handleFocusChanged);
      _focused = widget.focusNode.hasFocus;
      widget.focusNode.addListener(_handleFocusChanged);
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_handleFocusChanged);
    super.dispose();
  }

  void _handleFocusChanged() {
    final bool focused = widget.focusNode.hasFocus;
    if (focused != _focused && mounted) {
      setState(() => _focused = focused);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color borderColor = _focused
        ? scheme.primary
        : scheme.outlineVariant.withValues(alpha: 0.55);

    return AnimatedContainer(
      duration: TsuzuriMotion.fast,
      curve: TsuzuriMotion.enter,
      height: TsuzuriSizes.searchHeight,
      padding: const EdgeInsets.only(left: 18, right: 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: TsuzuriRadii.pill,
        border: Border.all(color: borderColor, width: _focused ? 1.6 : 1),
      ),
      child: Row(
        children: [
          Icon(
            Icons.search_rounded,
            size: TsuzuriSizes.icon,
            color: _focused ? scheme.primary : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: TsuzuriSpacing.md),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: widget.focusNode,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: scheme.onSurface,
              ),
              cursorColor: scheme.primary,
              textInputAction: TextInputAction.search,
              onChanged: widget.onChanged,
              onSubmitted: widget.onSubmitted,
              decoration: InputDecoration.collapsed(
                hintText: widget.hintText,
                hintStyle: theme.textTheme.bodyLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          if (widget.controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Clear search',
              visualDensity: VisualDensity.compact,
              onPressed: widget.onClear,
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
    );
  }
}
