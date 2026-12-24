import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../theme/suhama_tokens.dart';
import '../../widgets/suhama_logo.dart';
import 'settings_widgets.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spinController;
  double _spinTarget = 0;

  @override
  void initState() {
    super.initState();
    _spinController = AnimationController.unbounded(vsync: this);
  }

  @override
  void dispose() {
    _spinController.dispose();
    super.dispose();
  }

  void _spinLogo() {
    _spinTarget += 1;
    _spinController.animateTo(
      _spinTarget,
      duration: SuhamaMotion.loader,
      curve: SuhamaMotion.enter,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return SettingsPage(
      title: 'About',
      embedded: widget.embedded,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double minHeight =
                constraints.maxHeight > SuhamaSpacing.xxl * 2
                ? constraints.maxHeight - SuhamaSpacing.xxl * 2
                : 0;
            return SingleChildScrollView(
              padding: const EdgeInsets.all(SuhamaSpacing.xxl),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: minHeight),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Tooltip(
                        message: 'Spin logo',
                        child: RotationTransition(
                          turns: _spinController,
                          child: SuhamaLogo(
                            size: SuhamaSizes.aboutLogo,
                            onTap: _spinLogo,
                          ),
                        ),
                      ),
                      const SizedBox(height: SuhamaSpacing.xxl),
                      Text(
                        AppConfig.appName,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium,
                      ),
                      const SizedBox(height: SuhamaSpacing.xs),
                      Text(
                        'Version ${AppConfig.appVersion}',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
