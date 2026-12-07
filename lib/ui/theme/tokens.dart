/// بسم الله الرحمن الرحيم
///
/// ──────────────────────────────────────────────────────────────────────────
///  UI FOUNDATION TOKENS
///
///  The single source of truth for spacing, shape, typography and layout
///  metrics used by widgets inside `lib/ui/`. Behavioural values that other
///  layers depend on (for example the reader dock inset consumed by the
///  Mushaf) live in [ReaderChrome] so they can be imported without pulling in
///  widget code.
/// ──────────────────────────────────────────────────────────────────────────
library;

import 'package:flutter/material.dart';

/// 4dp spacing scale. Prefer these over ad-hoc numbers inside `lib/ui/`.
abstract final class AppSpace {
  static const double xxs = 4.0;
  static const double xs = 8.0;
  static const double sm = 12.0;
  static const double md = 16.0;
  static const double lg = 20.0;
  static const double xl = 24.0;
  static const double xxl = 32.0;
  static const double xxxl = 40.0;

  static const EdgeInsets screenHorizontal = EdgeInsets.symmetric(
    horizontal: sm,
  );
  static const EdgeInsets dialog = EdgeInsets.fromLTRB(24, 20, 24, 24);
  static const EdgeInsets sheet = EdgeInsets.fromLTRB(20, 4, 20, 20);
}

/// Shared corner radii.
abstract final class AppRadius {
  static const double xs = 8.0;
  static const double sm = 10.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 20.0;
  static const double sheet = 28.0;
  static const double pill = 999.0;

  /// Concentric inner radius for a surface nested inside [outer] with
  /// [padding] of visible inset.
  ///
  /// Material 3 "optical roundness" and the GitLab Pajamas rule agree:
  /// `outer radius - padding = inner radius`. Nested corners of equal radius
  /// read as unbalanced. Past ~24dp of padding the layers are separate
  /// surfaces and each keeps its own token.
  static double inner(double outer, double padding) =>
      (outer - padding).clamp(0, outer);
}

/// State-layer opacities from Material 3
/// (m3.material.io/foundations/interaction/states/state-layers).
///
/// A state layer is the *content* colour painted over a surface at a fixed
/// opacity. Two extra roles cover the app's tonal surfaces, which M3 would
/// express with container colour roles rather than a single accent.
abstract final class AppStateLayer {
  /// Pointer over an interactive surface.
  static const double hover = 0.08;

  /// Keyboard focus ring / focused overlay.
  static const double focus = 0.10;

  /// Held down.
  static const double pressed = 0.10;

  /// Moving (drag / reorder).
  static const double dragged = 0.16;

  /// Quiet tonal fill for cards, badges, info banners and empty states.
  static const double container = 0.08;

  /// Emphasised tonal fill: selected rows, active toggles, prominent pills.
  static const double selected = 0.12;
}

/// Typography ramp. Colours are applied by the widget that owns the surface.
///
/// Rules:
/// • Nothing below 11sp — smaller text is unreadable at arm's length and on
///   low-density screens.
/// • Use a role, never an inline `fontSize`, so the ramp cannot drift.
abstract final class AppType {
  static const String family = 'cairo';

  /// 28 (M3 headlineMedium) — empty-state headline, hero number.
  static const TextStyle display = TextStyle(
    fontFamily: family,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 1.25,
  );

  /// 22 (M3 titleLarge) — modal title, large metric.
  static const TextStyle title = TextStyle(
    fontFamily: family,
    fontSize: 22,
    fontWeight: FontWeight.w700,
    height: 1.3,
  );

  /// 18 — sheet header, section headline.
  static const TextStyle titleSmall = TextStyle(
    fontFamily: family,
    fontSize: 18,
    fontWeight: FontWeight.w700,
    height: 1.3,
  );

  /// 16 (M3 titleMedium) — list row title, compact metric.
  static const TextStyle subtitle = TextStyle(
    fontFamily: family,
    fontSize: 16,
    fontWeight: FontWeight.w700,
    height: 1.35,
  );

  /// 14.5 — paragraph copy.
  static const TextStyle body = TextStyle(
    fontFamily: family,
    fontSize: 14.5,
    fontWeight: FontWeight.w500,
    height: 1.5,
  );

  /// 13 — supporting line next to a title.
  static const TextStyle bodySmall = TextStyle(
    fontFamily: family,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    height: 1.45,
  );

  /// 12 (M3 bodySmall) — dense meta, one-word qualifiers.
  static const TextStyle caption = TextStyle(
    fontFamily: family,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );

  /// 11 (M3 labelSmall) — tracked Latin micro-label.
  static const TextStyle label = TextStyle(
    fontFamily: family,
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.9,
    height: 1.4,
  );

  /// Arabic micro-label.
  ///
  /// Tracking is a Latin-only device: letter-spacing pulls Arabic glyphs apart
  /// and breaks the cursive joins, so the Arabic variant carries none
  /// (W3C Arabic Layout Requirements, m3 bidirectionality).
  static final TextStyle labelArabic = label.copyWith(letterSpacing: 0);

  static TextStyle labelFor(bool isArabic) => isArabic ? labelArabic : label;

  /// 15 (M3 labelLarge) — button label.
  static const TextStyle button = TextStyle(
    fontFamily: family,
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.1,
    height: 1.2,
  );

  static final TextStyle buttonArabic = button.copyWith(letterSpacing: 0);

  static TextStyle buttonFor(bool isArabic) => isArabic ? buttonArabic : button;

  /// 13.5 — reader dock title (surah name, live-session context).
  static const TextStyle dockTitle = TextStyle(
    fontFamily: family,
    fontSize: 13.5,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );

  /// 11 — dock meta: page, ayah, elapsed clock.
  static const TextStyle dockMeta = TextStyle(
    fontFamily: family,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );

  /// 11 — chips and badges.
  static const TextStyle micro = TextStyle(
    fontFamily: family,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );

  /// 26 — diagnostic / status metric.
  static const TextStyle metric = TextStyle(
    fontFamily: family,
    fontSize: 26,
    fontWeight: FontWeight.w700,
    height: 1.1,
  );

  /// 19 — Arabic recitation transcript.
  ///
  /// Arabic glyphs sit optically smaller than Latin at the same size, so the
  /// script role carries its own size and generous leading (1.7) instead of
  /// reusing a UI role.
  static const TextStyle script = TextStyle(
    fontFamily: family,
    fontSize: 19,
    fontWeight: FontWeight.w600,
    height: 1.7,
  );

  /// 17 — Latin counterpart of [script].
  static const TextStyle scriptLatin = TextStyle(
    fontFamily: family,
    fontSize: 17,
    fontWeight: FontWeight.w600,
    height: 1.5,
  );
}

/// Fixed sizes for the reader chrome and modal surfaces.
abstract final class AppSize {
  static const double buttonHeight = 52;
  static const double dialogActionHeight = 48;
  static const double dialogMaxWidth = 420;
  static const double sheetMaxWidth = 500;

  /// Minimum comfortable touch target.
  static const double touchTarget = 48;

  // ── Icon scale ─────────────────────────────────────────────────────────
  // Material 3 draws icons on a 20/24 grid; the intermediate steps are the
  // only other sizes allowed. Mixing 19/21/22 in one bar makes the stroke
  // weight read inconsistently even when each icon looks fine alone.
  static const double iconXs = 14;
  static const double iconSm = 16;
  static const double iconRow = 18;
  static const double icon = 20;
  static const double iconLg = 24;
  static const double iconXl = 28;
  static const double iconHero = 32;
}

/// Layout contract for the reader chrome.
///
/// The Mushaf reserves vertical space for the bottom dock. Keep these numbers
/// in one place so the Mushaf and the UI cannot drift apart.
///
/// Current contract:
///   dock height (56) + bottom margin (10) = 66 logical pixels.
///   Mushaf page reserve = dock inset + 8 = 74 logical pixels, which leaves
///   room for the page-number badge *between* the last ayah and the dock.
///
/// `MushafView` reserves `safeBottom + [mushafBottomInset]`. Keep both in sync.
abstract final class ReaderChrome {
  /// Floating controls have no shared surface any more, so the dock is only as
  /// tall as the record key.
  static const double dockHeight = 56.0;
  static const double dockBottomMargin = 10.0;
  static const double dockInset = dockHeight + dockBottomMargin; // 66
  static const double dockMaxWidth = 520.0;

  /// The floating cluster has no inner surface padding; kept for callers that
  /// still compute a collapsed width.
  static const double dockPadding = 0.0;
  static const double recordSize = 56.0;

  /// Rounded-square radius for the floating record key.
  static const double dockControlRadius = 18.0;
  static const double actionSize = AppSize.touchTarget;

  /// Gap between the bottom dock and the floating notice banner.
  static const double bannerGap = 8.0;

  /// Banner bottom offset measured from the safe-area edge.
  static const double bannerBottomInset = dockInset + bannerGap; // 74

  /// Space the Mushaf page reserves below the last ayah: the dock plus room
  /// for the page-number badge, so the badge sits between the ayah and the
  /// dock instead of overlapping the text.
  static const double mushafBottomInset = dockInset + 8.0; // 74
}

/// Locale-aware numerals.
///
/// Arabic interfaces use either Western or Arabic-Indic digits depending on
/// the market (W3C alreq; CLDR 49 gives ar-SA Arabic-Indic, ar-AE Western).
/// The product decision here is Arabic-Indic for Arabic UI, matching the surah
/// index, and Western digits for English. What is *not* allowed is mixing the
/// two in one screen, which is what happened when only the surah list was
/// localized.
///
/// Digits inside a number always keep their order in both directions.
abstract final class AppDigits {
  static const String _arabicIndic = '٠١٢٣٤٥٦٧٨٩';

  /// Rewrites ASCII digits in [value] to the digit set for [isArabic].
  /// Everything else (separators, units, Latin words) is left untouched.
  static String localize(String value, {required bool isArabic}) {
    if (!isArabic) return value;
    final StringBuffer out = StringBuffer();
    for (final int unit in value.codeUnits) {
      final bool isDigit = unit >= 0x30 && unit <= 0x39;
      out.writeCharCode(isDigit ? _arabicIndic.codeUnitAt(unit - 0x30) : unit);
    }
    return out.toString();
  }
}
