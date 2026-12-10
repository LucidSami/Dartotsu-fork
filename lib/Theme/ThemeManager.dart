import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../Widgets/DropdownMenu.dart';
import 'ThemeProvider.dart';
import 'Themes/blue.dart';
import 'Themes/fromCode.dart';
import 'Themes/green.dart';
import 'Themes/lavender.dart';
import 'Themes/material.dart';
import 'Themes/ocean.dart';
import 'Themes/oriax.dart';
import 'Themes/pink.dart';
import 'Themes/purple.dart';
import 'Themes/red.dart';
import 'Themes/saikou.dart';

ThemeData getTheme(ColorScheme? material, ThemeNotifier themeManager) {
  final isOled = themeManager.isOled && themeManager.isDarkMode;
  final theme = themeManager.theme;
  final useMaterial = themeManager.useMaterialYou;
  final useCustomColor = themeManager.useCustomColor;
  final customColor = themeManager.customColor;
  final isDarkMode = themeManager.isDarkMode;
  ThemeData baseTheme;

  switch (theme) {
    case 'blue':
      baseTheme = isDarkMode ? cyanDarkTheme : cyanLightTheme;
      break;
    case 'green':
      baseTheme = isDarkMode ? greenDarkTheme : greenLightTheme;
      break;
    case 'purple':
      baseTheme = isDarkMode ? purpleDarkTheme : purpleLightTheme;
      break;
    case 'pink':
      baseTheme = isDarkMode ? pinkDarkTheme : pinkLightTheme;
      break;
    case 'oriax':
      baseTheme = isDarkMode ? oriaxDarkTheme : oriaxLightTheme;
      break;
    case 'saikou':
      baseTheme = isDarkMode ? saikouDarkTheme : saikouLightTheme;
      break;
    case 'red':
      baseTheme = isDarkMode ? redDarkTheme : redLightTheme;
      break;
    case 'lavender':
      baseTheme = isDarkMode ? lavenderDarkTheme : lavenderLightTheme;
      break;
    case 'ocean':
      baseTheme = isDarkMode ? oceanDarkTheme : oceanLightTheme;
      break;
    default:
      baseTheme = isDarkMode ? saikouDarkTheme : saikouLightTheme;
      break;
  }

  if (useMaterial && material != null) {
    baseTheme = isDarkMode
        ? materialThemeDark(material)
        : materialThemeLight(material);
  }
  if (useCustomColor) {
    baseTheme = isDarkMode
        ? getCustomDarkTheme(customColor)
        : getCustomLightTheme(customColor);
  }

  ColorScheme scheme = baseTheme.colorScheme;
  final baseSurface = isOled ? Colors.black : scheme.surface;

  scheme = scheme.copyWith(
    surface: baseSurface,
    surfaceContainerLow: isOled
        ? const Color(0xFF0A080C)
        : Color.alphaBlend(scheme.primary.withValues(alpha: 0.03), baseSurface),
    surfaceContainer: isOled
        ? const Color(0xFF120E14)
        : Color.alphaBlend(scheme.primary.withValues(alpha: 0.05), baseSurface),
    surfaceContainerHigh: isOled
        ? const Color(0xFF1A141D)
        : Color.alphaBlend(scheme.primary.withValues(alpha: 0.08), baseSurface),
    surfaceContainerHighest: isOled
        ? const Color(0xFF241C28)
        : Color.alphaBlend(scheme.primary.withValues(alpha: 0.11), baseSurface),
  );

  baseTheme = baseTheme.copyWith(colorScheme: scheme);
  const fontFamily = "Poppins";
  return baseTheme.copyWith(
    scaffoldBackgroundColor: isOled
        ? Colors.black
        : baseTheme.scaffoldBackgroundColor,
    canvasColor: isOled ? Colors.black : baseTheme.canvasColor,
    cardColor: isOled ? const Color(0xFF0D0A0E) : baseTheme.cardColor,
    colorScheme: scheme,
    textTheme: baseTheme.textTheme.copyWith(
      labelLarge: baseTheme.textTheme.labelLarge?.copyWith(
        fontFamily: fontFamily,
        fontWeight: FontWeight.w800,
        fontSize: 16,
      ),
      labelMedium: baseTheme.textTheme.labelMedium?.copyWith(
        fontFamily: fontFamily,
        fontWeight: FontWeight.w600,
        fontSize: 14,
      ),
      labelSmall: baseTheme.textTheme.labelSmall?.copyWith(
        fontFamily: fontFamily,
        fontWeight: FontWeight.w400,
        fontSize: 12,
      ),
      bodyLarge: baseTheme.textTheme.bodyLarge?.copyWith(
        fontFamily: fontFamily,
        fontWeight: FontWeight.w500,
        fontSize: 14,
      ),
      bodyMedium: baseTheme.textTheme.bodyMedium?.copyWith(
        fontFamily: fontFamily,
        fontWeight: FontWeight.w400,
        fontSize: 12,
      ),
      bodySmall: baseTheme.textTheme.bodySmall?.copyWith(
        fontFamily: fontFamily,
        fontWeight: FontWeight.w300,
        fontSize: 10,
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        return states.contains(WidgetState.selected)
            ? baseTheme.colorScheme.surface
            : baseTheme.colorScheme.primary;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        return states.contains(WidgetState.selected)
            ? baseTheme.colorScheme.primary
            : baseTheme.colorScheme.surfaceContainerHighest;
      }),
      overlayColor: WidgetStateProperty.all(
        baseTheme.colorScheme.primary.withValues(alpha: 0.2),
      ),
    ),
  );
}

Widget themeDropdown(BuildContext context) {
  final themeNotifier = Provider.of<ThemeNotifier>(context);
  final themeOptions = [
    'saikou',
    'red',
    'pink',
    'purple',
    'blue',
    'ocean',
    'lavender',
    'green',
    'oriax',
  ];
  return buildDropdownMenu(
    padding: const EdgeInsets.symmetric(vertical: 12.0),
    currentValue: themeNotifier.theme.toUpperCase(),
    options: themeOptions.map((e) => e.toUpperCase()).toList(),
    onChanged: (String newValue) =>
        themeNotifier.setTheme(newValue.toLowerCase()),
    prefixIcon: Icons.color_lens,
  );
}

Widget ThemedWidget({
  required BuildContext context,
  required Widget materialWidget,
}) {
  return materialWidget;
}

Widget ThemedContainer({
  required BuildContext context,
  required Widget child,
  Color? color,
  Border? border,
  BorderRadiusGeometry? borderRadius,
  EdgeInsetsGeometry? padding,
  AlignmentGeometry? alignment,
  EdgeInsetsGeometry? margin,
}) {
  final theme = Theme.of(context).colorScheme;
  final effectiveBorderRadius = borderRadius ?? BorderRadius.circular(64);
  final effectivePadding = padding ?? const EdgeInsets.all(8);

  return Container(
    padding: effectivePadding,
    alignment: alignment,
    margin: margin,
    decoration: BoxDecoration(
      color: color ?? Theme.of(context).cardColor,
      border:
          border ??
          Border.all(color: theme.onSurface.withValues(alpha: 0.6), width: 0.5),
      borderRadius: effectiveBorderRadius,
      boxShadow: [
        BoxShadow(
          color: theme.shadow.withValues(alpha: 0.1),
          blurRadius: 20,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Material(color: Colors.transparent, child: child),
  );
}
