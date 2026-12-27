import 'package:material_ui/material_ui.dart';

import '../models/app_settings.dart';
import '../services/app_services.dart';
import 'app_strings.dart';
import 'app_theme.dart';
import 'enrollment_page.dart';
import 'library_page.dart';
import 'live_assist_page.dart';
import 'logs_page.dart';
import 'onboarding_page.dart';
import 'settings_page.dart';
import 'test_lab_page.dart';

class VisionAssistApp extends StatefulWidget {
  const VisionAssistApp({
    required this.services,
    required this.initialSettings,
    super.key,
  });

  final AppServices services;
  final AppSettings initialSettings;

  @override
  State<VisionAssistApp> createState() => _VisionAssistAppState();
}

class _VisionAssistAppState extends State<VisionAssistApp> {
  late AppSettings _settings = widget.initialSettings;

  Future<void> _saveSettings(AppSettings settings) async {
    final finishedOnboarding =
        !_settings.onboardingComplete && settings.onboardingComplete;
    await widget.services.gallery.saveSettings(settings);
    await widget.services.speech.configure(settings);
    if (!mounted) return;
    setState(() => _settings = settings);
    if (finishedOnboarding) {
      await widget.services.speech.speak(
        widget.services.phrases.render('system_ready', settings.languageCode),
        settings.languageCode,
      );
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'VisionAssist',
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(highContrast: _settings.highContrast),
    home: AppShell(
      services: widget.services,
      settings: _settings,
      onSettingsChanged: _saveSettings,
    ),
  );
}

class AppShell extends StatefulWidget {
  const AppShell({
    required this.services,
    required this.settings,
    required this.onSettingsChanged,
    super.key,
  });

  final AppServices services;
  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;

  void _openLogs() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LogsPage(
          repository: widget.services.gallery,
          languageCode: widget.settings.languageCode,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    final strings = AppStrings(settings.languageCode);
    if (!settings.onboardingComplete) {
      return OnboardingPage(
        settings: settings,
        onSettingsChanged: widget.onSettingsChanged,
      );
    }
    final labels = [
      strings.assist,
      strings.enroll,
      strings.library,
      strings.testLab,
      strings.settings,
    ];
    final pages = [
      LiveAssistPage(
        services: widget.services,
        settings: settings,
        onSettingsChanged: widget.onSettingsChanged,
      ),
      EnrollmentPage(
        repository: widget.services.gallery,
        speech: widget.services.speech,
        embedder: widget.services.embedder,
        languageCode: settings.languageCode,
      ),
      LibraryPage(
        repository: widget.services.gallery,
        languageCode: settings.languageCode,
      ),
      TestLabPage(services: widget.services, settings: settings),
      SettingsPage(
        repository: widget.services.gallery,
        modelLoader: widget.services.modelLoader,
        deviceBridge: widget.services.deviceBridge,
        settings: settings,
        onSettingsChanged: widget.onSettingsChanged,
        onOpenLogs: _openLogs,
      ),
    ];
    const icons = [
      Icons.visibility_outlined,
      Icons.person_add_alt_1_outlined,
      Icons.collections_bookmark_outlined,
      Icons.science_outlined,
      Icons.settings_outlined,
    ];

    return Directionality(
      textDirection: strings.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  gradient: AppGradients.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.visibility_rounded,
                  size: 18,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(strings.appTitle, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          actions: [
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: ActionChip(
                onPressed: () => widget.onSettingsChanged(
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
        body: IndexedStack(index: _selectedIndex, children: pages),
        bottomNavigationBar: _AppBottomNav(
          selectedIndex: _selectedIndex,
          labels: labels,
          icons: icons,
          onSelected: (index) => setState(() => _selectedIndex = index),
        ),
      ),
    );
  }
}

/// Dark, rounded navigation bar that carries the design's signature colour.
class _AppBottomNav extends StatelessWidget {
  const _AppBottomNav({
    required this.selectedIndex,
    required this.labels,
    required this.icons,
    required this.onSelected,
  });

  final int selectedIndex;
  final List<String> labels;
  final List<IconData> icons;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: AppGradients.nav,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        boxShadow: [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 24,
            offset: Offset(0, -8),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Row(
            children: [
              for (var index = 0; index < labels.length; index++)
                Expanded(
                  child: _AppNavItem(
                    icon: icons[index],
                    label: labels[index],
                    selected: index == selectedIndex,
                    onTap: () => onSelected(index),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppNavItem extends StatelessWidget {
  const _AppNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? Colors.white
        : Colors.white.withValues(alpha: 0.55);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: selected
                    ? Colors.white.withValues(alpha: 0.16)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, size: 22, color: color),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: color,
                fontSize: 10,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
