import 'package:material_ui/material_ui.dart';

import 'package:jms/theme.dart';

class ThemesData extends InheritedWidget {
  const ThemesData({
    super.key,
    required this.light,
    required this.dark,
    required super.child,
  });

  final ThemeData light;
  final ThemeData dark;

  static ThemesData? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<ThemesData>();
  }

  // Pages with a fixed dark backdrop also need dark typography and icon themes.
  static ThemeData darkOf(BuildContext context) =>
      maybeOf(context)?.dark ??
      JmsTheme.theme(
        JmsTheme.defaultScheme(Brightness.dark),
        DynamicSchemeVariant.tonalSpot,
        locale: Localizations.localeOf(context),
      );

  static ThemesData of(BuildContext context) {
    final ThemesData? result = maybeOf(context);
    return result!;
  }

  @override
  bool updateShouldNotify(ThemesData oldWidget) => light != oldWidget.light || dark != oldWidget.dark;
}
