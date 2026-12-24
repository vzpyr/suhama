import 'package:material_ui/material_ui.dart';

abstract final class SuhamaRadii {
  static const Radius rXs = Radius.circular(8);
  static const Radius rSm = Radius.circular(12);
  static const Radius rMd = Radius.circular(16);
  static const Radius rLg = Radius.circular(20);
  static const Radius rXl = Radius.circular(24);
  static const Radius rXxl = Radius.circular(28);
  static const Radius rPill = Radius.circular(999);

  static const BorderRadius xs = BorderRadius.all(rXs);
  static const BorderRadius sm = BorderRadius.all(rSm);
  static const BorderRadius md = BorderRadius.all(rMd);
  static const BorderRadius lg = BorderRadius.all(rLg);
  static const BorderRadius xl = BorderRadius.all(rXl);
  static const BorderRadius xxl = BorderRadius.all(rXxl);
  static const BorderRadius pill = BorderRadius.all(rPill);
  static const BorderRadius sheet = BorderRadius.vertical(top: rXxl);
}

abstract final class SuhamaSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
}

abstract final class SuhamaSizes {
  static const double searchHeight = 56;
  static const double headerHeight = 64;
  static const double headerLogoWidth = 72;
  static const double headerLogoHeight = 32;
  static const double iconTiny = 12;
  static const double iconSmall = 18;
  static const double icon = 22;
  static const double iconLarge = 24;
  static const double badge = 40;
  static const double badgeSmall = 36;
  static const double paletteSwatch = 40;
  static const double paletteSwatchRing = 48;
  static const double navHeight = 74;
  static const double navPillWidth = 64;
  static const double navPillHeight = 32;
  static const double navIcon = 24;
  static const double navLabel = 12;
  static const double railWidth = 120;
  static const double railItemHeight = 76;
  static const double railPillWidth = 104;
  static const double railPillHeight = 68;
  static const double rowVerticalPadding = 14;
  static const double goodContentMaxWidth = 1280;
  static const double narrowContentMaxWidth = 960;
  static const double settingsListWidth = 320;
  static const double settingsContentMaxWidth = 880;
  static const double sheetMaxWidth = 560;
  static const double desktopInitialWidth = 1280;
  static const double desktopInitialHeight = 800;
  static const double desktopMinWidth = 720;
  static const double desktopMinHeight = 560;
  static const double detailWideHeaderHeight = 240;
  static const double detailWideHeaderMinHeight = 192;
  static const double controlHeight = 48;
  static const double switcherSegmentWidth = 48;
  static const double switcherSegmentHeight = controlHeight;
  static const double switcherIndicatorHeight = 40;
  static const double switcherIcon = 20;
  static const double heroHeight = 360;
  static const double storyBarHeight = 3;
  static const double playerAction = 42;
  static const double aboutLogo = 144;
  static const double pinKeySize = 76;
  static const double pinBadgeSize = 68;
  static const double pinIndicatorSlot = 28;
  static const double pinDotSize = 12;
  static const double pinShapeSize = 24;
  static const double pinMaxWidth = 316;
}

abstract final class SuhamaBreakpoints {
  static const double wide = 720;
}

abstract final class SuhamaMotion {
  static const Duration fast = Duration(milliseconds: 140);
  static const Duration label = Duration(milliseconds: 180);
  static const Duration medium = Duration(milliseconds: 220);
  static const Duration nav = Duration(milliseconds: 280);
  static const Duration slide = Duration(milliseconds: 320);
  static const Duration loader = Duration(milliseconds: 1100);
  static const Duration blush = Duration(milliseconds: 3000);
  static const Duration story = Duration(seconds: 6);
  static const Curve enter = Curves.easeOutCubic;
  static const Curve exit = Curves.easeInCubic;
  static const Curve press = Curves.easeOutBack;
  static final ChipAnimationStyle instant = ChipAnimationStyle(
    selectAnimation: AnimationStyle.noAnimation,
    enableAnimation: AnimationStyle.noAnimation,
    avatarDrawerAnimation: AnimationStyle.noAnimation,
    deleteDrawerAnimation: AnimationStyle.noAnimation,
  );
}

abstract final class SuhamaColors {
  static const Color scrim = Color(0xFF080A0E);
  static const Color canvas = Color(0xFF000000);
  static const Color onMedia = Color(0xFFFFFFFF);
  static const Color rating = Color(0xFFFFCA28);
}

abstract final class SuhamaLogoColors {
  static const Color background = Color(0xFF121417);
  static const Color foreground = Color(0xFFFFFFFF);
  static const Color blush = Color(0xFFFF6B8A);
}

enum SuhamaPaletteSwatch {
  red('Red', Color(0xFFF44336)),
  pink('Pink', Color(0xFFE91E63)),
  purple('Purple', Color(0xFF9C27B0)),
  deepPurple('Deep purple', Color(0xFF673AB7)),
  indigo('Indigo', Color(0xFF3F51B5)),
  blue('Blue', Color(0xFF2196F3)),
  lightBlue('Light blue', Color(0xFF03A9F4)),
  cyan('Cyan', Color(0xFF00BCD4)),
  teal('Teal', Color(0xFF009688)),
  green('Green', Color(0xFF4CAF50)),
  lightGreen('Light green', Color(0xFF8BC34A)),
  lime('Lime', Color(0xFFCDDC39)),
  yellow('Yellow', Color(0xFFFFEB3B)),
  amber('Amber', Color(0xFFFFC107)),
  orange('Orange', Color(0xFFFF9800)),
  deepOrange('Deep orange', Color(0xFFFF5722)),
  brown('Brown', Color(0xFF795548)),
  grey('Grey', Color(0xFF9E9E9E)),
  blueGrey('Blue grey', Color(0xFF607D8B));

  static const Color defaultColor = Color(0xFF9C27B0);

  const SuhamaPaletteSwatch(this.label, this.color);

  final String label;
  final Color color;

  static SuhamaPaletteSwatch fromName(String? value) {
    for (final SuhamaPaletteSwatch swatch in SuhamaPaletteSwatch.values) {
      if (swatch.name == value) {
        return swatch;
      }
    }
    return SuhamaPaletteSwatch.purple;
  }
}

abstract final class SuhamaPlayerColors {
  static const Color panel = Color(0xFF16171C);
  static const Color panelScrim = Color(0xE816171C);
  static const Color panelSurface = Color(0xFF282A33);
  static const Color panelSurfaceHigh = Color(0xFF333642);
  static const Color subtitleWhite = Color(0xFFFFFFFF);
  static const Color subtitleYellow = Color(0xFFFFE566);
  static const Color subtitleCyan = Color(0xFF7CE8FF);

  static ColorScheme panelScheme(ColorScheme base) {
    return base.copyWith(
      brightness: Brightness.dark,
      primary: SuhamaColors.onMedia,
      onPrimary: SuhamaColors.canvas,
      primaryContainer: SuhamaColors.onMedia,
      onPrimaryContainer: SuhamaColors.canvas,
      secondary: SuhamaColors.onMedia,
      onSecondary: SuhamaColors.canvas,
      secondaryContainer: SuhamaColors.onMedia,
      onSecondaryContainer: SuhamaColors.canvas,
      tertiary: SuhamaColors.onMedia,
      onTertiary: SuhamaColors.canvas,
      tertiaryContainer: panelSurfaceHigh,
      onTertiaryContainer: SuhamaColors.onMedia,
      surface: panelSurface,
      onSurface: SuhamaColors.onMedia,
      surfaceDim: panelSurface,
      surfaceBright: panelSurfaceHigh,
      surfaceContainerLowest: panel,
      surfaceContainerLow: panelSurface,
      surfaceContainer: panelSurface,
      surfaceContainerHigh: panelSurface,
      surfaceContainerHighest: panelSurfaceHigh,
      onSurfaceVariant: SuhamaColors.onMedia.withValues(alpha: 0.70),
      outline: SuhamaColors.onMedia.withValues(alpha: 0.38),
      outlineVariant: SuhamaColors.onMedia.withValues(alpha: 0.24),
      inverseSurface: SuhamaColors.onMedia,
      onInverseSurface: SuhamaColors.canvas,
      inversePrimary: panelSurface,
      shadow: SuhamaColors.canvas,
      scrim: SuhamaColors.canvas,
      surfaceTint: SuhamaColors.onMedia,
    );
  }

  static SliderThemeData get sliderTheme => SliderThemeData(
    activeTrackColor: SuhamaColors.onMedia,
    inactiveTrackColor: SuhamaColors.onMedia.withValues(alpha: 0.24),
    secondaryActiveTrackColor: SuhamaColors.onMedia.withValues(alpha: 0.54),
    thumbColor: SuhamaColors.onMedia,
    overlayColor: SuhamaColors.onMedia.withValues(alpha: 0.24),
    trackHeight: 4,
    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
  );
}

abstract final class SuhamaReaderColors {
  static const Color paperLight = Color(0xFFFCFBF8);
  static const Color paper = Color(0xFFFAF8F3);
  static const Color paperWarm = Color(0xFFF4F1EA);
  static const Color ink = Color(0xFF1A1C20);
  static const Color pageInk = Color(0xFF141418);
  static const Color pageInkMuted = Color(0xFF4F515B);
  static const Color sepia = Color(0xFFF4EBD7);
  static const Color sepiaInk = Color(0xFF352A1F);
  static const Color night = Color(0xFF15171C);
  static const Color nightInk = Color(0xFFE8EAF0);
  static const Color amoled = Color(0xFF000000);
  static const Color amoledInk = Color(0xFFF2F4F8);
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);
  static const Color toneLight = Color(0xFFE3DFD6);
  static const Color toneDark = Color(0xFF23242B);
  static const Color speedLight = Color(0x28FFFFFF);
  static const Color speedDark = Color(0x20141418);
  static const Color halftoneLight = Color(0x22FFFFFF);
  static const Color halftoneDark = Color(0x1E141418);
  static const Color accentLight = Color(0x36FFFFFF);
  static const Color accentDark = Color(0x18141418);
  static const Color watermark = Color(0xD8141418);
  static const Color badgeFill = Color(0xECFAF8F3);
}
