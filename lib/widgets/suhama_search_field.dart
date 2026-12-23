import 'package:material_ui/material_ui.dart';

import '../theme/suhama_tokens.dart';

Widget _searchFadeScaleTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
      child: child,
    ),
  );
}

class SuhamaSearchField extends StatefulWidget {
  const SuhamaSearchField({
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
  State<SuhamaSearchField> createState() => _SuhamaSearchFieldState();
}

class _SuhamaSearchFieldState extends State<SuhamaSearchField> {
  bool _focused = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _focused = widget.focusNode.hasFocus;
    _hasText = widget.controller.text.isNotEmpty;
    widget.focusNode.addListener(_handleFocusChanged);
    widget.controller.addListener(_handleTextChanged);
  }

  @override
  void didUpdateWidget(SuhamaSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_handleFocusChanged);
      _focused = widget.focusNode.hasFocus;
      widget.focusNode.addListener(_handleFocusChanged);
    }
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleTextChanged);
      _hasText = widget.controller.text.isNotEmpty;
      widget.controller.addListener(_handleTextChanged);
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_handleFocusChanged);
    widget.controller.removeListener(_handleTextChanged);
    super.dispose();
  }

  void _handleFocusChanged() {
    final bool focused = widget.focusNode.hasFocus;
    if (focused != _focused && mounted) {
      setState(() => _focused = focused);
    }
  }

  void _handleTextChanged() {
    final bool hasText = widget.controller.text.isNotEmpty;
    if (hasText != _hasText && mounted) {
      setState(() => _hasText = hasText);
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
      duration: SuhamaMotion.fast,
      curve: SuhamaMotion.enter,
      height: SuhamaSizes.searchHeight,
      padding: const EdgeInsets.only(left: 18, right: 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: SuhamaRadii.pill,
        border: Border.all(color: borderColor, width: _focused ? 1.6 : 1),
      ),
      child: Row(
        children: [
          Icon(
            Icons.search_rounded,
            size: SuhamaSizes.icon,
            color: _focused ? scheme.primary : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: SuhamaSpacing.md),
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
              decoration: InputDecoration(
                hintText: widget.hintText,
                hintStyle: theme.textTheme.bodyLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                isCollapsed: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          AnimatedSize(
            duration: SuhamaMotion.fast,
            curve: SuhamaMotion.enter,
            alignment: Alignment.centerRight,
            child: AnimatedSwitcher(
              duration: SuhamaMotion.label,
              switchInCurve: SuhamaMotion.enter,
              switchOutCurve: SuhamaMotion.exit,
              transitionBuilder: _searchFadeScaleTransition,
              child: _hasText
                  ? IconButton(
                      key: const ValueKey<String>('search-clear'),
                      tooltip: 'Clear search',
                      onPressed: widget.onClear,
                      icon: const Icon(Icons.close_rounded),
                    )
                  : const SizedBox.shrink(
                      key: ValueKey<String>('search-clear-hidden'),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
