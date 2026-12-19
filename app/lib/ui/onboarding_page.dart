import 'package:material_ui/material_ui.dart';

import '../models/app_settings.dart';
import 'app_strings.dart';
import 'app_theme.dart';

class OnboardingPage extends StatelessWidget {
  const OnboardingPage({
    required this.settings,
    required this.onSettingsChanged,
    super.key,
  });

  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(settings.languageCode);
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.appTitle),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: ActionChip(
              onPressed: () => onSettingsChanged(
                settings.copyWith(
                  languageCode: settings.languageCode == 'ar' ? 'en' : 'ar',
                ),
              ),
              avatar: const Icon(Icons.translate_rounded, size: 16),
              label: Text(strings.language),
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              AppHeroHeader(
                title: strings.onboardingTitle,
                subtitle: strings.onboardingPrivacy,
                icon: Icons.auto_awesome_rounded,
              ),
              const SizedBox(height: 20),
              AppSectionCard(
                child: Column(
                  children: [
                    _OnboardingPoint(
                      icon: Icons.camera_alt_outlined,
                      title: strings.cameraPermission,
                      subtitle: strings.cameraPermissionContext,
                    ),
                    const Divider(height: 26),
                    _OnboardingPoint(
                      icon: Icons.bluetooth_disabled_outlined,
                      title: strings.bluetoothFirmwareLater,
                      subtitle: strings.mockOnly,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              StatusPill(
                message: strings.safetyNotice,
                icon: Icons.warning_amber_rounded,
                tone: StatusTone.warning,
              ),
              const SizedBox(height: 24),
              GradientButton(
                label: strings.nextToLive,
                icon: Icons.arrow_forward_rounded,
                onPressed: () => onSettingsChanged(
                  settings.copyWith(onboardingComplete: true),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OnboardingPoint extends StatelessWidget {
  const _OnboardingPoint({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            gradient: AppGradients.primary,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
