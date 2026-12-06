/// بسم الله الرحمن الرحيم
///
/// ──────────────────────────────────────────────────────────────────────────
///  READER FLOATING BANNER
///
///  The single notice surface for the reader. A short card that rises from
///  just above the bottom bar, then falls back.
///
///  Engineering notes:
///  • Animated with [AnimatedSlide] + [AnimatedOpacity] only. The old
///    `AnimatedPositioned` version re-laid-out the subtree on every frame of
///    the animation; transforms keep it on the raster path.
///  • Geometry comes from [ReaderChrome] so the banner and the dock cannot
///    drift apart.
///  • Announces through a live region and exposes a real dismiss target.
///  • Honours reduced motion through [AppMotion.resolve].
/// ──────────────────────────────────────────────────────────────────────────
library;

import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../theme/app_theme.dart';

class ReaderBanner extends StatelessWidget {
  final AppBannerInfo? activeBanner;
  final AppBannerInfo? lastBanner;
  final double bottomSafeInset;
  final VoidCallback onDismiss;

  const ReaderBanner({
    super.key,
    required this.activeBanner,
    required this.lastBanner,
    required this.bottomSafeInset,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AppState.instance;
    final ThemeColors c = theme.colors;
    final bool isAr = theme.isArabic;

    final AppBannerInfo? banner = activeBanner ?? lastBanner;
    if (banner == null) return const SizedBox.shrink();

    final bool isVisible = activeBanner != null;

    final Color accentColor =
        banner.customColor?.call(c) ??
        (banner.isWarning ? c.warning : c.primary);

    final String message = isAr ? banner.messageAr : banner.messageEn;
    final String dismissLabel = isAr ? 'إغلاق التنبيه' : 'Dismiss notice';

    return Positioned(
      left: AppSpace.sm,
      right: AppSpace.sm,
      bottom: ReaderChrome.bannerBottomInset + bottomSafeInset,
      child: IgnorePointer(
        ignoring: !isVisible,
        child: AnimatedSlide(
          duration: AppMotion.resolve(context, AppMotion.base),
          curve: AppMotion.emphasized,
          offset: isVisible ? Offset.zero : const Offset(0, 0.35),
          child: AnimatedOpacity(
            duration: AppMotion.resolve(context, AppMotion.fast),
            curve: AppMotion.ease,
            opacity: isVisible ? 1.0 : 0.0,
            child: RepaintBoundary(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 470),
                  child: Semantics(
                    liveRegion: true,
                    container: true,
                    label: message,
                    child: Material(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: onDismiss,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            12,
                            10,
                            6,
                            10,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: accentColor.withValues(
                                    alpha: AppStateLayer.container,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  banner.icon,
                                  color: accentColor,
                                  size: AppSize.iconRow,
                                ),
                              ),
                              const SizedBox(width: AppSpace.sm),
                              Flexible(
                                child: Text(
                                  message,
                                  style: AppType.bodySmall.copyWith(
                                    color: c.text,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  textAlign: isAr
                                      ? TextAlign.right
                                      : TextAlign.left,
                                  textDirection: isAr
                                      ? TextDirection.rtl
                                      : TextDirection.ltr,
                                ),
                              ),
                              const SizedBox(width: AppSpace.xxs),
                              Tooltip(
                                message: dismissLabel,
                                excludeFromSemantics: true,
                                child: Semantics(
                                  button: true,
                                  label: dismissLabel,
                                  child: InkResponse(
                                    onTap: onDismiss,
                                    radius: 24,
                                    child: SizedBox.square(
                                      dimension: 40,
                                      child: Icon(
                                        Icons.close_rounded,
                                        size: AppSize.iconRow,
                                        color: c.textSecondary,
                                      ),
                                    ),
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
              ),
            ),
          ),
        ),
      ),
    );
  }
}
