import 'package:material_ui/material_ui.dart';

/// Colour palette for the VisionAssist "violet / indigo" design language.
class AppColors {
  const AppColors._();

  static const Color indigoDeep = Color(0xFF190F3C);
  static const Color indigo = Color(0xFF2C1B63);
  static const Color violet = Color(0xFF6C3FE4);
  static const Color violetBright = Color(0xFF9B6BFF);
  static const Color blue = Color(0xFF3D7BFA);
  static const Color lavender = Color(0xFFF3F1FC);
  static const Color lavenderCard = Color(0xFFEAE6F9);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color textDark = Color(0xFF1F1B2E);
  static const Color textMuted = Color(0xFF7A7691);
  static const Color orange = Color(0xFFFF9A3D);
  static const Color red = Color(0xFFF2544B);
  static const Color mint = Color(0xFF19C39A);
  static const Color outline = Color(0xFFE2DEF3);
}

/// Gradients used for hero panels, primary actions and the navigation bar.
class AppGradients {
  const AppGradients._();

  static const LinearGradient hero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.indigo, Color(0xFF3B2286)],
  );
  static const LinearGradient primary = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [AppColors.violet, AppColors.blue],
  );
  static const LinearGradient warm = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [AppColors.orange, AppColors.red],
  );
  static const LinearGradient nav = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AppColors.indigo, AppColors.indigoDeep],
  );
}

const double _kRadius = 24;

OutlineInputBorder _inputBorder(Color color, double width) =>
    OutlineInputBorder(
      borderRadius: BorderRadius.circular(_kRadius),
      borderSide: BorderSide(color: color, width: width),
    );

/// Builds the shared theme. High contrast keeps solid, maximally legible
/// colours instead of the soft lavender surfaces.
ThemeData buildAppTheme({required bool highContrast}) {
  final base = highContrast
      ? const ColorScheme.highContrastLight()
      : ColorScheme.fromSeed(
          seedColor: AppColors.violet,
          brightness: Brightness.light,
        );
  final scheme = base.copyWith(
    primary: AppColors.violet,
    onPrimary: Colors.white,
    secondary: AppColors.blue,
    onSecondary: Colors.white,
    surface: AppColors.surface,
    onSurface: AppColors.textDark,
    error: AppColors.red,
  );
  final pageBackground = highContrast ? Colors.white : AppColors.lavender;
  final fieldFill = highContrast ? Colors.white : AppColors.lavenderCard;

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: pageBackground,
    appBarTheme: AppBarThemeData(
      backgroundColor: pageBackground,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      foregroundColor: AppColors.textDark,
      titleTextStyle: const TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w800,
        color: AppColors.textDark,
        letterSpacing: -0.3,
      ),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_kRadius),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: fieldFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      hintStyle: const TextStyle(color: AppColors.textMuted),
      labelStyle: const TextStyle(
        color: AppColors.textMuted,
        fontWeight: FontWeight.w600,
      ),
      floatingLabelStyle: const TextStyle(
        color: AppColors.violet,
        fontWeight: FontWeight.w700,
      ),
      border: _inputBorder(Colors.transparent, 0),
      enabledBorder: _inputBorder(Colors.transparent, 0),
      focusedBorder: _inputBorder(AppColors.violet, 1.6),
      errorBorder: _inputBorder(AppColors.red, 1.2),
      focusedErrorBorder: _inputBorder(AppColors.red, 1.6),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.violet,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.violet,
        backgroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        side: const BorderSide(color: AppColors.outline, width: 1.4),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.violet,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: fieldFill,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      labelStyle: const TextStyle(
        fontWeight: FontWeight.w600,
        color: AppColors.textDark,
      ),
      secondaryLabelStyle: const TextStyle(color: AppColors.textDark),
      iconTheme: const IconThemeData(color: AppColors.violet, size: 18),
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: AppColors.violet,
      thumbColor: AppColors.violet,
      inactiveTrackColor: AppColors.lavenderCard,
      trackHeight: 6,
      overlayColor: Color(0x1F6C3FE4),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? AppColors.violet
            : const Color(0xFFD9D5EA),
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.outline,
      thickness: 1,
      space: 28,
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: AppColors.violet,
      textColor: AppColors.textDark,
      contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_kRadius + 4),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.indigo,
      contentTextStyle: const TextStyle(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      side: const BorderSide(color: AppColors.textMuted, width: 1.6),
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? AppColors.violet
            : Colors.transparent,
      ),
    ),
  );
}

/// Dark gradient hero panel that opens every screen.
class AppHeroHeader extends StatelessWidget {
  const AppHeroHeader({
    required this.title,
    this.subtitle,
    this.icon,
    this.trailing,
    this.gradient = AppGradients.hero,
    super.key,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? trailing;
  final LinearGradient gradient;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: AppColors.indigo.withValues(alpha: 0.30),
            blurRadius: 26,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(icon, color: Colors.white, size: 22),
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    height: 1.15,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 12),
            Text(
              subtitle!,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.80),
                fontSize: 13.5,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Rounded white surface that groups related controls.
class AppSectionCard extends StatelessWidget {
  const AppSectionCard({
    required this.child,
    this.title,
    this.icon,
    this.trailing,
    this.padding = const EdgeInsets.all(18),
    super.key,
  });

  final Widget child;
  final String? title;
  final IconData? icon;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(_kRadius),
        boxShadow: [
          BoxShadow(
            color: AppColors.indigo.withValues(alpha: 0.06),
            blurRadius: 22,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(_kRadius),
        child: Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null) ...[
                Row(
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 19, color: AppColors.violet),
                      const SizedBox(width: 9),
                    ],
                    Expanded(
                      child: Text(
                        title!,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textDark,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    ?trailing,
                  ],
                ),
                const SizedBox(height: 16),
              ],
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Pill-shaped primary action with a violet→blue (or custom) gradient.
class GradientButton extends StatelessWidget {
  const GradientButton({
    required this.label,
    this.onPressed,
    this.icon,
    this.gradient = AppGradients.primary,
    this.expand = true,
    this.height = 54,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final LinearGradient gradient;
  final bool expand;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final button = Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(height / 2),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: gradient.colors.last.withValues(alpha: 0.38),
                    blurRadius: 18,
                    offset: const Offset(0, 9),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(height / 2),
            onTap: onPressed,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, color: Colors.white, size: 20),
                      const SizedBox(width: 10),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Soft lavender pill used to surface status and helper messages.
class StatusPill extends StatelessWidget {
  const StatusPill({
    required this.message,
    this.icon = Icons.info_outline,
    this.tone = StatusTone.neutral,
    super.key,
  });

  final String message;
  final IconData icon;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (tone) {
      StatusTone.neutral => (AppColors.lavenderCard, AppColors.indigo),
      StatusTone.warning => (const Color(0xFFFFEEDD), const Color(0xFF9A5B00)),
      StatusTone.error => (const Color(0xFFFDE7E6), const Color(0xFFB3261E)),
      StatusTone.success => (const Color(0xFFDFF6EF), const Color(0xFF0A7A5C)),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: foreground),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: foreground,
                fontSize: 13.5,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum StatusTone { neutral, warning, error, success }
