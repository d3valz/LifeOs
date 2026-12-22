import 'package:material_ui/material_ui.dart';

abstract final class InkTone {
  static const bg = Color(0xff11151b),
      card = Color(0xff202630),
      raised = Color(0xff29313c),
      border = Color(0xff323b47),
      text = Color(0xfff2f4f5),
      muted = Color(0xffa7b0bc),
      peach = Color(0xfff1ae88),
      teal = Color(0xff8ccdc0),
      blue = Color(0xffa8b5ef),
      sage = Color(0xffa8d6b2),
      gold = Color(0xffe9c784),
      coral = Color(0xffe79494),
      lavender = Color(0xffc5b8ee);
  static const accents = [teal, blue, peach, sage, gold, coral];
  static const categories = {
    'Personal': peach,
    'Academic': blue,
    'House-work': sage,
  };
}

Duration motion(BuildContext c, [int ms = 220]) =>
    MediaQuery.disableAnimationsOf(c)
    ? Duration.zero
    : Duration(milliseconds: ms);
const shape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(16)),
  side: BorderSide(color: InkTone.border),
);
const scheme = ColorScheme.dark(
  primary: InkTone.teal,
  onPrimary: InkTone.bg,
  primaryContainer: Color(0xff284945),
  onPrimaryContainer: InkTone.text,
  secondary: InkTone.blue,
  onSecondary: InkTone.bg,
  secondaryContainer: Color(0xff304c4a),
  onSecondaryContainer: InkTone.text,
  tertiary: InkTone.peach,
  error: InkTone.coral,
  onError: InkTone.bg,
  surface: InkTone.card,
  surfaceContainer: InkTone.raised,
  surfaceContainerLow: InkTone.card,
  surfaceContainerHighest: InkTone.border,
  surfaceContainerHigh: InkTone.raised,
  onSurface: InkTone.text,
  onSurfaceVariant: InkTone.muted,
  outline: InkTone.muted,
  outlineVariant: InkTone.border,
);
const heading = TextStyle(
  color: InkTone.text,
  fontWeight: FontWeight.w700,
  letterSpacing: -.35,
  height: 1.2,
);
final lifeTheme = ThemeData(
  brightness: Brightness.dark,
  colorScheme: scheme,
  scaffoldBackgroundColor: InkTone.bg,
  textTheme: TextTheme(
    headlineMedium: heading.copyWith(fontSize: 28),
    headlineSmall: heading.copyWith(fontSize: 24),
    titleLarge: heading.copyWith(fontSize: 21),
    titleMedium: heading.copyWith(fontSize: 16),
    bodyMedium: const TextStyle(fontSize: 14, color: InkTone.text),
    bodySmall: const TextStyle(fontSize: 13, color: InkTone.muted),
  ),
  cardTheme: const CardThemeData(
    color: InkTone.card,
    shape: shape,
    margin: EdgeInsets.only(bottom: 10),
    elevation: 0,
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: InkTone.bg,
    scrolledUnderElevation: 0,
    centerTitle: false,
  ),
  listTileTheme: const ListTileThemeData(
    iconColor: InkTone.teal,
    subtitleTextStyle: TextStyle(color: InkTone.muted, fontSize: 14),
    contentPadding: EdgeInsets.symmetric(horizontal: 12),
    shape: shape,
  ),
  expansionTileTheme: const ExpansionTileThemeData(
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
    ),
    collapsedShape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
    ),
    iconColor: InkTone.teal,
  ),
  dividerTheme: const DividerThemeData(color: InkTone.border, thickness: 1),
  progressIndicatorTheme: const ProgressIndicatorThemeData(
    linearTrackColor: InkTone.border,
    circularTrackColor: InkTone.border,
    borderRadius: BorderRadius.all(Radius.circular(8)),
  ),
  inputDecorationTheme: InputDecorationThemeData(
    filled: true,
    fillColor: InkTone.raised,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: InkTone.border),
    ),
  ),
  dialogTheme: const DialogThemeData(
    backgroundColor: InkTone.card,
    shape: shape,
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: InkTone.card,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
  ),
  navigationBarTheme: const NavigationBarThemeData(
    backgroundColor: Colors.transparent,
    elevation: 0,
    indicatorColor: Colors.transparent,
    height: 70,
  ),
);
