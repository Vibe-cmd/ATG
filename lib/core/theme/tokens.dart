import 'dart:ui';

/// Glass Haven design tokens. Source: `docs/design/style-3-glass-haven.html`
/// and `DESIGN.md` section 4. Screens must use these, never raw values.
abstract final class AtgColors {
  static const azure = Color(0xFF1B84FC);
  static const azureLight = Color(0xFF78ACFC);
  static const azureCta = Color(0xFF4D9BFF);
  static const violet = Color(0xFF8A6BFF);
  static const navy = Color(0xFF0B2A55);
  static const ink = Color(0xFF1F2F4A);
  static const mute = Color(0xFF6B7E99);
  static const red = Color(0xFFEF5B6B);
  static const redLight = Color(0xFFFF8A96);
  static const redDark = Color(0xFFD93A50);
  static const ok = Color(0xFF22B07D);

  /// Amber for "expires soon" chips. Not in the mockup palette: added in
  /// Phase 2 because expiry needs a third state between ok and red (D-017).
  static const warn = Color(0xFFE08A00);
  static const sky = Color(0xFFEAF3FF);

  // Screen background blend and orbs.
  static const bgTop = Color(0xFFBCDCFF);
  static const bgMid = Color(0xFFE4EFFF);
  static const bgBottom = Color(0xFFF3ECFF);
  static const orbBlue = Color(0xFF8EC5FF);
  static const orbViolet = Color(0xFFC9B6FF);

  // Avatar gradient.
  static const avatarFrom = Color(0xFF8EC5FF);
  static const avatarTo = Color(0xFFB69CFF);

  // Shadow base: rgba(27, 80, 160, .14)
  static const shadow = Color(0xFF1B50A0);

  static const ctaGradient = [azure, azureCta];
  static const headlineGradient = [azure, violet];
  static const botGradient = [azure, violet];
  static const sosGradient = [redLight, red, redDark];
}

abstract final class AtgRadii {
  static const double cardSm = 24;
  static const double card = 28;
  static const double cardLg = 32;
  static const double tile = 18;
  static const double pill = 99;
}

abstract final class AtgGlass {
  static const double blurSigma = 22;
  static const double fillAlpha = 0.62;
  static const double fillAlphaReduced = 0.86;
  static const double borderAlpha = 0.85;
  static const double borderWidth = 1.5;
  static const double shadowAlpha = 0.14;
  static const double shadowBlur = 30;
  static const double shadowDy = 10;
}

abstract final class AtgDurations {
  static const sosHold = Duration(milliseconds: 1500);
  static const quick = Duration(milliseconds: 180);
}

/// Font family name declared in `pubspec.yaml` (bundled in `assets/fonts/`).
const atgFontFamily = 'PlusJakartaSans';
