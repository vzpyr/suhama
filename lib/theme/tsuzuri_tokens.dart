import 'package:material_ui/material_ui.dart';

abstract final class TsuzuriRadii {
  static const BorderRadius thumb = BorderRadius.all(Radius.circular(14));
  static const BorderRadius rankBadge = BorderRadius.all(Radius.circular(10));
  static const BorderRadius micro = BorderRadius.all(Radius.circular(8));
  static const BorderRadius switcher = BorderRadius.all(Radius.circular(11));
  static const BorderRadius listTile = BorderRadius.all(Radius.circular(22));
  static const BorderRadius chip = BorderRadius.all(Radius.circular(14));
  static const BorderRadius control = BorderRadius.all(Radius.circular(16));
  static const BorderRadius badge = BorderRadius.all(Radius.circular(14));
  static const BorderRadius media = BorderRadius.all(Radius.circular(20));
  static const BorderRadius poster = BorderRadius.all(Radius.circular(20));
  static const BorderRadius nav = BorderRadius.all(Radius.circular(22));
  static const BorderRadius card = BorderRadius.all(Radius.circular(24));
  static const BorderRadius hero = BorderRadius.all(Radius.circular(28));
  static const BorderRadius dialog = BorderRadius.all(Radius.circular(28));
  static const BorderRadius snack = BorderRadius.all(Radius.circular(18));
  static const BorderRadius pill = BorderRadius.all(Radius.circular(999));
  static const BorderRadius sheet = BorderRadius.vertical(
    top: Radius.circular(28),
  );
}

abstract final class TsuzuriSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
}

abstract final class TsuzuriSizes {
  static const double searchHeight = 56;
  static const double icon = 22;
  static const double iconSmall = 18;
  static const double badge = 40;
  static const double badgeSmall = 36;
  static const double navHeight = 74;
  static const double navPillWidth = 64;
  static const double navPillHeight = 32;
  static const double navIcon = 24;
  static const double navLabel = 12;
  static const double rowVerticalPadding = 14;
  static const double switcherSegmentWidth = 38;
  static const double switcherSegmentHeight = 34;
  static const double switcherIcon = 19;
  static const double heroHeight = 360;
}

abstract final class TsuzuriMotion {
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration label = Duration(milliseconds: 200);
  static const Duration medium = Duration(milliseconds: 240);
  static const Duration nav = Duration(milliseconds: 280);
  static const Duration slide = Duration(milliseconds: 300);
  static const Curve enter = Curves.easeOutCubic;
  static const Curve exit = Curves.easeInCubic;
  static const Curve press = Curves.easeOutBack;
}

abstract final class TsuzuriColors {
  static const Color scrim = Color(0xFF080A0E);
  static const Color onMedia = Color(0xFFFFFFFF);
  static const Color rating = Color(0xFFFFCA28);
}
