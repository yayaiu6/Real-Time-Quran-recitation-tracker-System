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

/// Shared reader chrome and interaction colors.
abstract final class AppBrand {
  static const accent = Color(0xff00744e);
  static const strong = Color(0xff006b85);
  static const ink = Color(0xff14251d);
  static const muted = Color(0xff53665d);
  static const surface = Color(0xfff7fcfa);
  static const control = Color(0xffedf3f1);
  static const selection = Color(0xffdcf7eb);
  static const border = Color(0xffcce8e2);
  static const divider = Color(0xffe9efec);
  static const recitationInk = Color(0xff143c2c);
  static const recitationGradient = [
    Color(0xff91dd56),
    Color(0xff79dd78),
    Color(0xff64dd99),
  ];
}

/// 4dp spacing scale. Prefer these over ad-hoc numbers inside `lib/ui/`.
abstract final class AppSpace {
  static const double xxs = 4.0;
  static const double xs = 8.0;
  static const double sm = 12.0;
  static const double md = 16.0;
  static const double lg = 20.0;
  static const double xl = 24.0;
  static const double xxl = 32.0;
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
}

/// State-layer opacities from Material 3.
abstract final class AppStateLayer {
  /// Pointer over an interactive surface.
  static const double hover = 0.08;

  /// Held down.
  static const double pressed = 0.10;

  static const double focus = 0.12;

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
  static const double dialogMaxWidth = 420;

  /// Minimum comfortable touch target.
  static const double touchTarget = 48;

  // ── Icon scale ─────────────────────────────────────────────────────────
  static const double iconXs = 14;
  static const double iconSm = 16;
  static const double iconRow = 18;
  static const double icon = 20;
  static const double iconLg = 24;
  static const double iconXl = 28;
}

/// Layout contract for the reader chrome.
///
/// `MushafView` reserves `safeBottom + [mushafBottomInset]`. Keep both in sync.
abstract final class ReaderChrome {
  static const double dockHeight = 56.0;
  static const double dockBottomMargin = 10.0;
  static const double dockInset = dockHeight + dockBottomMargin; // 66
  static const double dockMaxWidth = 520.0;
  static const double recordSize = 56.0;

  /// Edge size of the compact, non-record dock controls and status pills.
  static const double dockControlSize = 40.0;

  /// Circle radius for the floating record key when idle.
  static const double recordIdleRadius = recordSize / 2;

  /// Rounded-square radius for the floating record key when recording.
  static const double dockControlRadius = 16.0;

  /// Gap between the bottom dock and the floating notice banner.
  static const double bannerGap = 8.0;

  /// Banner bottom offset measured from the safe-area edge.
  static const double bannerBottomInset = dockInset + bannerGap; // 74

  /// Space the Mushaf page reserves below the last ayah: the dock plus room
  /// for the page-number badge, so the badge sits between the ayah and the
  /// dock instead of overlapping the text.
  static const double mushafBottomInset = dockInset + 8.0; // 74

  // ── Mushaf page geometry ───────────────────────────────────────────────
  // Shared with the dock so a notice can reserve the page-number badge's real
  // position on every window shape. Keep in sync with `MushafView`.

  /// Viewport width above which the page is height-constrained and centered
  /// instead of filling the width.
  static const double mushafWideBreakpoint = 650.0;

  /// Page width as a fraction of usable height on wide screens.
  static const double mushafPageWidthFactor = 0.72;

  /// Inset of the page-number label from the page container's left edge.

  /// Worst-case width of the page badge's three Arabic-Indic digits at 10.5sp.
  static const double mushafPageBadgeMaxWidth = 24.0;
}
