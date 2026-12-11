/// بسم الله الرحمن الرحيم
///
/// ──────────────────────────────────────────────────────────────────────────
///  DOCK NOTICE PILL
///
///  The one presentation used for every [DockNotice] beside the record key.
///  The message is data; severity is expressed through [DockNoticeTone] so a
///  new notice needs no new widget.
///
///  Engineering notes:
///  • Fixed 40dp height matches the compact dock controls; the record key
///    never moves.
///  • The copy shrinks with [FittedBox] instead of truncating, because the
///    yellow-word hint must stay readable on narrow phones.
///  • Announced as a live region; the whole pill is one semantic node.
/// ──────────────────────────────────────────────────────────────────────────
library;

import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../theme/app_theme.dart';
import 'dock_notice.dart';

class DockNoticePill extends StatelessWidget {
  final DockNotice notice;
  final bool isArabic;
  final ThemeColors colors;

  const DockNoticePill({
    super.key,
    required this.notice,
    required this.isArabic,
    required this.colors,
  });

  static const double _badgeSize = 30.0;

  Color _accent() => switch (notice.tone) {
    DockNoticeTone.info => colors.primary,
    DockNoticeTone.warning => colors.warning,
    DockNoticeTone.error => colors.error,
  };

  @override
  Widget build(BuildContext context) {
    final String message = isArabic ? notice.messageAr : notice.messageEn;
    final Color accent = _accent();

    return Semantics(
      liveRegion: true,
      container: true,
      excludeSemantics: true,
      label: message,
      child: Directionality(
        textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Material(
          color: Color.alphaBlend(
            accent.withValues(alpha: AppStateLayer.container),
            colors.surfaceHigh,
          ),
          elevation: 2,
          shadowColor: Colors.black.withValues(alpha: 0.16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            side: BorderSide(color: accent.withValues(alpha: 0.32)),
          ),
          child: SizedBox(
            height: ReaderChrome.dockControlSize,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                start: AppSpace.xxs,
                end: AppSpace.sm,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: _badgeSize,
                    height: _badgeSize,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: accent.withValues(
                        alpha: AppStateLayer.selected,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      notice.icon,
                      size: AppSize.iconSm,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        message,
                        maxLines: 1,
                        softWrap: false,
                        style: AppType.caption.copyWith(
                          color: colors.text,
                          fontWeight: FontWeight.w700,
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
    );
  }
}
