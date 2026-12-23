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
///  • Announces through a live region; the whole card dismisses on tap.
///  • Honours reduced motion through [AppMotion.resolve].
/// ──────────────────────────────────────────────────────────────────────────
library;

import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../theme/app_theme.dart';

class ReaderBanner extends StatefulWidget {
  final AppBannerInfo? activeBanner;
  final VoidCallback onDismiss;

  const ReaderBanner({
    super.key,
    required this.activeBanner,
    required this.onDismiss,
  });

  @override
  State<ReaderBanner> createState() => _ReaderBannerState();
}

class _ReaderBannerState extends State<ReaderBanner> {
  AppBannerInfo? _renderedBanner;
  bool _isVisible = false;

  @override
  void initState() {
    super.initState();
    _syncBanner(initial: true);
  }

  @override
  void didUpdateWidget(covariant ReaderBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activeBanner != oldWidget.activeBanner) {
      _syncBanner();
    }
  }

  void _syncBanner({bool initial = false}) {
    final incoming = widget.activeBanner;
    if (incoming != null) {
      _renderedBanner = incoming;
      if (initial) {
        _isVisible = true;
      } else if (!_isVisible) {
        // Trigger enter slide/fade smoothly even when mounted from null or
        // while the previous banner is still sliding out. Replacing an already
        // visible banner keeps it visible and swaps its content in place.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && widget.activeBanner != null) {
            setState(() => _isVisible = true);
          }
        });
      }
    } else {
      _isVisible = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppBannerInfo? banner = _renderedBanner;
    if (banner == null) return const SizedBox.shrink();

    final theme = AppState.instance;
    final ThemeColors c = theme.colors;
    final bool isAr = theme.isArabic;
    final double bottomSafeInset = MediaQuery.paddingOf(context).bottom;

    final Color accentColor =
        banner.customColor?.call(c) ??
        (banner.isWarning ? c.warning : c.primary);

    final String message = isAr ? banner.messageAr : banner.messageEn;

    return Positioned(
      left: AppSpace.sm,
      right: AppSpace.sm,
      bottom: ReaderChrome.bannerBottomInset + bottomSafeInset,
      child: IgnorePointer(
        ignoring: !_isVisible,
        child: AnimatedSlide(
          duration: AppMotion.resolve(context, AppMotion.base),
          curve: AppMotion.emphasized,
          offset: _isVisible ? Offset.zero : const Offset(0, 0.35),
          child: AnimatedOpacity(
            duration: AppMotion.resolve(context, AppMotion.fast),
            curve: AppMotion.ease,
            opacity: _isVisible ? 1.0 : 0.0,
            onEnd: () {
              if (!_isVisible && widget.activeBanner == null && mounted) {
                setState(() => _renderedBanner = null);
              }
            },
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
                      elevation: 6,
                      shadowColor: Colors.black.withValues(alpha: 0.10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        side: BorderSide(
                          color: c.border.withValues(alpha: 0.75),
                        ),
                      ),
                      child: InkWell(
                        customBorder: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                        ),
                        onTap: widget.onDismiss,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            12,
                            10,
                            12,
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
