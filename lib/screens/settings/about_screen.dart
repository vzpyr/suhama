import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../theme/suhama_tokens.dart';
import '../../widgets/suhama_logo.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spinController;
  late final Animation<double> _rotation;

  @override
  void initState() {
    super.initState();
    _spinController = AnimationController(
      vsync: this,
      duration: SuhamaMotion.loader,
    );
    _rotation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _spinController, curve: SuhamaMotion.enter),
    );
  }

  @override
  void dispose() {
    _spinController.dispose();
    super.dispose();
  }

  void _spinLogo() {
    if (_spinController.isAnimating) {
      return;
    }
    _spinController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Tooltip(
                message: 'Spin logo',
                child: RotationTransition(
                  turns: _rotation,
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
  }
}
