import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../ui/theme/tokens.dart';

/// The same quiet placeholder for startup and for an unready page in the strip.
class MushafPageLoading extends StatelessWidget {
  const MushafPageLoading({super.key, this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final arabic = AppState.instance.isArabic;
    final direction = arabic ? TextDirection.rtl : TextDirection.ltr;
    if (onRetry != null) {
      return ColoredBox(
        color: colors.surface,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                arabic ? 'تعذّر تحميل الصفحة' : 'Could not load the page',
                textDirection: direction,
                style: AppType.bodySmall,
              ),
              TextButton(
                onPressed: onRetry,
                child: Text(arabic ? 'إعادة المحاولة' : 'Retry'),
              ),
            ],
          ),
        ),
      );
    }
    final label = arabic ? 'جارٍ تحميل الصفحة…' : 'Loading the page…';

    return ColoredBox(
      color: colors.surface,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Semantics(
              label: label,
              liveRegion: true,
              excludeSemantics: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                textDirection: direction,
                children: [
                  SizedBox.square(
                    dimension: 16,
                    child: reduceMotion
                        ? Icon(
                            Icons.hourglass_empty,
                            color: colors.primary,
                            size: 16,
                          )
                        : CircularProgressIndicator(
                            strokeWidth: 1.5,
                            strokeCap: StrokeCap.round,
                            color: colors.primary,
                            backgroundColor: colors.primary.withValues(
                              alpha: 0.12,
                            ),
                          ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    label,
                    textDirection: direction,
                    style: AppType.bodySmall.copyWith(
                      color: colors.onSurface.withValues(alpha: 0.76),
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

/// Reveals a previously missing page while keeping its paper surface stable.
class MushafPageReveal extends StatelessWidget {
  const MushafPageReveal({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(
          begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0,
          end: 1,
        ),
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        builder: (context, opacity, child) => Opacity(
          opacity: opacity,
          alwaysIncludeSemantics: true,
          child: child,
        ),
        child: child,
      ),
    );
  }
}
