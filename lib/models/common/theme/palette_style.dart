import 'dart:math' as math;

import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:flex_seed_scheme/flex_seed_scheme.dart';
import 'package:material_ui/material_ui.dart';

enum AppPaletteStyle {
  standard('标准'),
  soft('柔雅'),
  material3('Material 3'),
  vivid('鲜明'),
  monochrome('单色');

  const AppPaletteStyle(this.label);

  final String label;

  int get storageValue => switch (this) {
    standard => -1,
    soft => FlexSchemeVariant.soft.index,
    material3 => FlexSchemeVariant.tonalSpot.index,
    vivid => FlexSchemeVariant.vivid.index,
    monochrome => FlexSchemeVariant.monochrome.index,
  };

  FlexSchemeVariant? get flexVariant => switch (this) {
    standard => null,
    soft => FlexSchemeVariant.soft,
    material3 => FlexSchemeVariant.tonalSpot,
    vivid => FlexSchemeVariant.vivid,
    monochrome => FlexSchemeVariant.monochrome,
  };

  static AppPaletteStyle fromStorage(int? raw) {
    if (raw == null || raw == -1) {
      return AppPaletteStyle.standard;
    }
    for (final style in AppPaletteStyle.values) {
      if (style.storageValue == raw) {
        return style;
      }
    }
    return AppPaletteStyle.material3;
  }

  ColorScheme buildColorScheme(Color seed, Brightness brightness) {
    final variant = flexVariant;
    if (variant != null) {
      return seed.asColorSchemeSeed(variant, brightness);
    }
    return _buildStandardColorScheme(seed, brightness);
  }
}

ColorScheme _buildStandardColorScheme(Color seed, Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final baseSeed = seed.withValues(alpha: 1.0);
  final fallback = SeedColorScheme.fromSeeds(
    primaryKey: baseSeed,
    variant: FlexSchemeVariant.fidelity,
    brightness: brightness,
    useExpressiveOnContainerColors: false,
  );

  const darkText = Color(0xFF14161A);
  const lightText = Colors.white;

  final surface = isDark ? const Color(0xFF121316) : const Color(0xFFF7F8FA);
  final surfaceDim = isDark ? const Color(0xFF0E0F12) : const Color(0xFFECEEF2);
  final surfaceBright = isDark ? const Color(0xFF282B33) : Colors.white;
  final surfaceContainerLowest = isDark
      ? const Color(0xFF0B0C0E)
      : Colors.white;
  final surfaceContainerLow = isDark ? const Color(0xFF1B1D22) : Colors.white;
  final surfaceContainer = isDark
      ? const Color(0xFF202228)
      : const Color(0xFFF1F3F6);
  final surfaceContainerHigh = isDark
      ? const Color(0xFF272A32)
      : const Color(0xFFEAECEF);
  final surfaceContainerHighest = isDark
      ? const Color(0xFF31353F)
      : const Color(0xFFE2E5EA);
  final onSurface = isDark ? const Color(0xFFECEEF2) : const Color(0xFF181A1F);
  final onSurfaceVariant = isDark
      ? const Color(0xFF9CA3B0)
      : const Color(0xFF5E6470);
  final outline = isDark ? const Color(0xFF6E7583) : const Color(0xFF8C93A0);
  final outlineVariant = isDark
      ? const Color(0xFF2E323C)
      : const Color(0xFFDDE0E6);
  final inverseSurface = isDark
      ? const Color(0xFFE8EAEE)
      : const Color(0xFF22252B);
  final onInverseSurface = isDark
      ? const Color(0xFF1A1C20)
      : const Color(0xFFF2F4F7);

  final seedHsl = HSLColor.fromColor(baseSeed);
  final isNeutralSeed = seedHsl.saturation < 0.08;

  final Color primaryTarget = isNeutralSeed
      ? (isDark ? const Color(0xFFC4C9D4) : const Color(0xFF4B5160))
      : baseSeed;
  final (primary, onPrimary) = _fitAccentPair(
    primaryTarget,
    surface: surface,
    isDark: isDark,
    darkText: darkText,
    lightText: lightText,
  );

  final Color secondarySeed = _deriveRoleSeed(
    primaryTarget,
    hueShift: 0,
    satScale: 0.72,
    isNeutral: isNeutralSeed,
  );
  final (secondary, onSecondary) = _fitAccentPair(
    secondarySeed,
    surface: surface,
    isDark: isDark,
    darkText: darkText,
    lightText: lightText,
  );

  final Color tertiarySeed = _deriveRoleSeed(
    primaryTarget,
    hueShift: 22,
    satScale: 0.65,
    isNeutral: isNeutralSeed,
  );
  final (tertiary, onTertiary) = _fitAccentPair(
    tertiarySeed,
    surface: surface,
    isDark: isDark,
    darkText: darkText,
    lightText: lightText,
  );

  final primaryContainer = Color.alphaBlend(
    primary.withValues(alpha: isDark ? 0.22 : 0.12),
    isDark ? surfaceContainer : Colors.white,
  );
  final onPrimaryContainer = _ensureContrast(
    primary,
    primaryContainer,
    preferDark: !isDark,
  );

  final secondaryContainer = Color.alphaBlend(
    secondary.withValues(alpha: isDark ? 0.20 : 0.09),
    isDark ? surfaceContainer : Colors.white,
  );
  final onSecondaryContainer = _ensureContrast(
    secondary,
    secondaryContainer,
    preferDark: !isDark,
  );

  final tertiaryContainer = Color.alphaBlend(
    tertiary.withValues(alpha: isDark ? 0.20 : 0.10),
    isDark ? surfaceContainer : Colors.white,
  );
  final onTertiaryContainer = _ensureContrast(
    tertiary,
    tertiaryContainer,
    preferDark: !isDark,
  );

  final (primaryFixed, primaryFixedDim, onPrimaryFixed, onPrimaryFixedVariant) =
      _buildFixedGroup(primaryTarget, lightSurface: Colors.white);
  final (
    secondaryFixed,
    secondaryFixedDim,
    onSecondaryFixed,
    onSecondaryFixedVariant,
  ) = _buildFixedGroup(
    secondarySeed,
    lightSurface: Colors.white,
  );
  final (
    tertiaryFixed,
    tertiaryFixedDim,
    onTertiaryFixed,
    onTertiaryFixedVariant,
  ) = _buildFixedGroup(
    tertiarySeed,
    lightSurface: Colors.white,
  );

  final inversePrimary = _ensureContrast(
    primary,
    inverseSurface,
    preferDark: isDark,
  );

  final error = isDark ? const Color(0xFFF28B82) : const Color(0xFFD93025);
  final onError = isDark ? darkText : Colors.white;
  final errorContainer = isDark
      ? const Color(0xFF4B1D1B)
      : const Color(0xFFFCE8E6);
  final onErrorContainer = isDark
      ? const Color(0xFFFAD2CF)
      : const Color(0xFFA50E0E);

  return fallback.copyWith(
    brightness: brightness,
    primary: primary,
    onPrimary: onPrimary,
    primaryContainer: primaryContainer,
    onPrimaryContainer: onPrimaryContainer,
    primaryFixed: primaryFixed,
    primaryFixedDim: primaryFixedDim,
    onPrimaryFixed: onPrimaryFixed,
    onPrimaryFixedVariant: onPrimaryFixedVariant,
    secondary: secondary,
    onSecondary: onSecondary,
    secondaryContainer: secondaryContainer,
    onSecondaryContainer: onSecondaryContainer,
    secondaryFixed: secondaryFixed,
    secondaryFixedDim: secondaryFixedDim,
    onSecondaryFixed: onSecondaryFixed,
    onSecondaryFixedVariant: onSecondaryFixedVariant,
    tertiary: tertiary,
    onTertiary: onTertiary,
    tertiaryContainer: tertiaryContainer,
    onTertiaryContainer: onTertiaryContainer,
    tertiaryFixed: tertiaryFixed,
    tertiaryFixedDim: tertiaryFixedDim,
    onTertiaryFixed: onTertiaryFixed,
    onTertiaryFixedVariant: onTertiaryFixedVariant,
    error: error,
    onError: onError,
    errorContainer: errorContainer,
    onErrorContainer: onErrorContainer,
    surface: surface,
    surfaceDim: surfaceDim,
    surfaceBright: surfaceBright,
    surfaceContainerLowest: surfaceContainerLowest,
    surfaceContainerLow: surfaceContainerLow,
    surfaceContainer: surfaceContainer,
    surfaceContainerHigh: surfaceContainerHigh,
    surfaceContainerHighest: surfaceContainerHighest,
    onSurface: onSurface,
    onSurfaceVariant: onSurfaceVariant,
    outline: outline,
    outlineVariant: outlineVariant,
    inverseSurface: inverseSurface,
    onInverseSurface: onInverseSurface,
    inversePrimary: inversePrimary,
    surfaceTint: Colors.transparent,
  );
}

Color _deriveRoleSeed(
  Color source, {
  required double hueShift,
  required double satScale,
  required bool isNeutral,
}) {
  if (isNeutral) {
    return source;
  }
  final hsl = HSLColor.fromColor(source);
  final hue = (hsl.hue + hueShift) % 360.0;
  return hsl
      .withHue(hue < 0 ? hue + 360.0 : hue)
      .withSaturation((hsl.saturation * satScale).clamp(0.0, 1.0))
      .toColor();
}

(Color, Color) _fitAccentPair(
  Color target, {
  required Color surface,
  required bool isDark,
  required Color darkText,
  required Color lightText,
}) {
  final hsl = HSLColor.fromColor(target);
  final adjustedHsl = isDark && hsl.saturation > 0.88
      ? hsl.withSaturation(0.88)
      : hsl;
  final preferredL = isDark
      ? math.max(adjustedHsl.lightness, 0.66).clamp(0.62, 0.78)
      : adjustedHsl.lightness.clamp(0.28, 0.56);

  if (isDark) {
    final onDark = _findClosestLightness(
      adjustedHsl,
      preferredL: preferredL,
      isValid: (c) =>
          _contrast(c, surface) >= 4.7 && _contrast(darkText, c) >= 4.7,
    );
    if (onDark != null) {
      return (onDark, darkText);
    }
    final onLight = _findClosestLightness(
      adjustedHsl,
      preferredL: preferredL,
      isValid: (c) =>
          _contrast(c, surface) >= 4.5 && _contrast(lightText, c) >= 4.7,
    );
    return onLight == null
        ? (const Color(0xFFC4C9D4), darkText)
        : (onLight, lightText);
  }

  final withWhite = _findClosestLightness(
    adjustedHsl,
    preferredL: preferredL,
    isValid: (c) =>
        _contrast(c, surface) >= 3.4 && _contrast(lightText, c) >= 4.7,
  );
  if (withWhite != null) {
    return (withWhite, lightText);
  }
  final withDark = _findClosestLightness(
    adjustedHsl,
    preferredL: preferredL,
    isValid: (c) =>
        _contrast(c, surface) >= 3.4 && _contrast(darkText, c) >= 4.7,
  );
  return withDark == null
      ? (const Color(0xFF4B5160), lightText)
      : (withDark, darkText);
}

(Color, Color, Color, Color) _buildFixedGroup(
  Color roleSeed, {
  required Color lightSurface,
}) {
  final hsl = HSLColor.fromColor(roleSeed);
  final toned = hsl.withLightness(hsl.lightness.clamp(0.32, 0.52)).toColor();
  final fixed = Color.alphaBlend(toned.withValues(alpha: 0.14), lightSurface);
  final fixedDim = Color.alphaBlend(
    toned.withValues(alpha: 0.24),
    lightSurface,
  );
  final onFixed = _ensureContrast(
    roleSeed,
    fixedDim,
    minRatio: 5.2,
    preferDark: true,
  );
  final onFixedVariant = _ensureContrast(
    roleSeed,
    fixedDim,
    minRatio: 4.7,
    preferDark: true,
  );
  return (fixed, fixedDim, onFixed, onFixedVariant);
}

Color? _findClosestLightness(
  HSLColor base, {
  required double preferredL,
  required bool Function(Color) isValid,
}) {
  Color? best;
  var bestDelta = double.infinity;
  const steps = 192;
  for (var i = 0; i <= steps; i++) {
    final l = 0.04 + (0.92 * i / steps);
    final candidate = base.withLightness(l).toColor();
    if (!isValid(candidate)) continue;
    final delta = (l - preferredL).abs();
    if (delta < bestDelta) {
      best = candidate;
      bestDelta = delta;
    }
  }
  return best;
}

Color _ensureContrast(
  Color seed,
  Color background, {
  double minRatio = 4.7,
  required bool preferDark,
}) {
  final hsl = HSLColor.fromColor(seed);
  final preferredL = preferDark ? 0.34 : 0.78;
  final luminance = background.computeLuminance();
  bool valid(Color color) {
    final candidate = color.computeLuminance();
    return (math.max(candidate, luminance) + 0.05) /
            (math.min(candidate, luminance) + 0.05) >=
        minRatio;
  }

  final preferred = hsl.withLightness(preferredL).toColor();
  if (valid(preferred)) return preferred;

  // Luminance increases with lightness at a fixed hue and saturation.
  // Search each side from its qualifying endpoint towards the preferred tone.
  double? closest(double validLightness) {
    if (!valid(hsl.withLightness(validLightness).toColor())) return null;
    var invalidLightness = preferredL;
    for (var i = 0; i < 12; i++) {
      final midpoint = (validLightness + invalidLightness) / 2;
      if (valid(hsl.withLightness(midpoint).toColor())) {
        validLightness = midpoint;
      } else {
        invalidLightness = midpoint;
      }
    }
    return validLightness;
  }

  final dark = closest(0.04);
  final light = closest(0.96);
  final nearest = dark != null && light != null
      ? (preferredL - dark <= light - preferredL ? dark : light)
      : dark ?? light;
  if (nearest != null) return hsl.withLightness(nearest).toColor();
  return _contrast(Colors.black, background) >=
          _contrast(Colors.white, background)
      ? Colors.black
      : Colors.white;
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}
