import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../security/app_lock_models.dart';
import '../../security/app_lock_providers.dart';
import '../../theme/suhama_tokens.dart';
import '../lock/pin_screen.dart';
import 'settings_widgets.dart';

class AppLockScreen extends ConsumerWidget {
  const AppLockScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLockState state = ref.watch(appLockProvider);
    final bool enabled = state.settings.enabled;
    final bool biometricsEnabled = enabled && state.settings.biometricsEnabled;
    final bool biometricsSelectable = enabled && state.biometricsAvailable;

    final String biometricsSubtitle = !enabled
        ? 'Locked while app lock is off'
        : state.biometricsAvailable
        ? 'Use fingerprint or face unlock'
        : 'No biometrics available on this device';

    return Scaffold(
      appBar: AppBar(title: const Text('App lock')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          SuhamaSpacing.lg,
          SuhamaSpacing.sm,
          SuhamaSpacing.lg,
          SuhamaSpacing.xxxl,
        ),
        children: [
          const SettingsSectionHeader(title: 'PIN'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.lock_outline_rounded,
                title: 'App lock',
                subtitle: 'Require a 6-digit PIN to open Suhama',
                trailing: Switch(
                  value: enabled,
                  onChanged: (bool value) =>
                      _toggleAppLock(context, ref, value),
                ),
                onTap: () => _toggleAppLock(context, ref, !enabled),
              ),
              const Divider(indent: 70, endIndent: 16),
              Opacity(
                opacity: enabled ? 1 : 0.45,
                child: SettingsRow(
                  icon: Icons.pin_outlined,
                  title: 'Change PIN',
                  subtitle: enabled
                      ? 'Update your 6-digit PIN'
                      : 'Locked while app lock is off',
                  trailing: Icon(
                    enabled
                        ? Icons.chevron_right_rounded
                        : Icons.lock_outline_rounded,
                  ),
                  onTap: enabled ? () => _changePin(context, ref) : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: SuhamaSpacing.xxl),
          const SettingsSectionHeader(title: 'Biometrics'),
          SettingsGroup(
            children: [
              Opacity(
                opacity: biometricsSelectable ? 1 : 0.45,
                child: SettingsRow(
                  icon: Icons.fingerprint_rounded,
                  title: 'Biometric unlock',
                  subtitle: biometricsSubtitle,
                  trailing: Switch(
                    value: biometricsEnabled,
                    onChanged: biometricsSelectable
                        ? (bool value) => _toggleBiometrics(context, ref, value)
                        : null,
                  ),
                  onTap: biometricsSelectable
                      ? () =>
                            _toggleBiometrics(context, ref, !biometricsEnabled)
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _toggleAppLock(
    BuildContext context,
    WidgetRef ref,
    bool enable,
  ) async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    if (enable) {
      final String? pin = await Navigator.of(context).push<String>(
        MaterialPageRoute<String>(
          builder: (_) => const PinScreen(mode: PinScreenMode.setup),
        ),
      );
      if (pin == null || !context.mounted) {
        return;
      }
      await ref.read(appLockProvider.notifier).enableWithPin(pin);
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('App lock enabled')));
      return;
    }

    final bool? verified = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const PinScreen(mode: PinScreenMode.verify),
      ),
    );
    if (verified != true || !context.mounted) {
      return;
    }
    await ref.read(appLockProvider.notifier).disable();
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('App lock disabled')));
  }

  Future<void> _changePin(BuildContext context, WidgetRef ref) async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final bool? verified = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const PinScreen(mode: PinScreenMode.verify),
      ),
    );
    if (verified != true || !context.mounted) {
      return;
    }
    final String? newPin = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => const PinScreen(mode: PinScreenMode.change),
      ),
    );
    if (newPin == null || !context.mounted) {
      return;
    }
    await ref.read(appLockProvider.notifier).changePin(newPin);
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('PIN updated')));
  }

  Future<void> _toggleBiometrics(
    BuildContext context,
    WidgetRef ref,
    bool enable,
  ) async {
    final AppLockNotifier notifier = ref.read(appLockProvider.notifier);
    if (!enable) {
      await notifier.setBiometricsEnabled(false);
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Biometric unlock disabled')),
        );
      return;
    }

    final BiometricAuthResult result = await notifier
        .authenticateWithBiometrics(reason: 'Enable biometric unlock');
    if (!context.mounted) {
      return;
    }
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar();
    switch (result) {
      case BiometricAuthResult.success:
        await notifier.setBiometricsEnabled(true);
        if (!context.mounted) {
          return;
        }
        messenger.showSnackBar(
          const SnackBar(content: Text('Biometric unlock enabled')),
        );
      case BiometricAuthResult.canceled:
        break;
      case BiometricAuthResult.lockedOut:
        messenger.showSnackBar(
          const SnackBar(content: Text('Biometrics temporarily locked')),
        );
      case BiometricAuthResult.unavailable:
        messenger.showSnackBar(
          const SnackBar(content: Text('No biometrics available')),
        );
      case BiometricAuthResult.failed:
        messenger.showSnackBar(
          const SnackBar(content: Text('Could not verify biometrics')),
        );
    }
  }
}
