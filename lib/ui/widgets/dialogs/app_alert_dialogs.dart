import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../core/app_state.dart';
import '../../../core/platform_utils.dart';
import '../../theme/app_theme.dart';
import 'dialog_base.dart';

// ══════════════════════════════════════════════════════════════════════════════
// 1. PERMISSION REASON & PROMPT DIALOG
// ══════════════════════════════════════════════════════════════════════════════

enum PermissionReason { tracking, voiceSearch }

/// Dialog prompting user to grant microphone permissions.
///
/// A shield icon and a numbered "how to enable" card built from
/// the shared design tokens, and a privacy note — no ad-hoc styling.
class PermissionDialog extends StatelessWidget {
  final PermissionReason reason;

  const PermissionDialog({super.key, required this.reason});

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final c = app.colors;
    final isAr = app.isArabic;
    final isMobile = PlatformCapabilities.isMobile;

    final title = isAr ? 'إذن الميكروفون' : 'Microphone Access';
    final message = isAr
        ? (reason == PermissionReason.tracking
              ? 'نحتاج إلى الميكروفون لمتابعة تلاوتك كلمة بكلمة.'
              : 'نحتاج إلى الميكروفون للبحث الصوتي عن الآيات.')
        : (reason == PermissionReason.tracking
              ? 'We need the microphone to follow your recitation word by word.'
              : 'We need the microphone to find verses by voice.');

    final steps = isAr
        ? <String>[
            'افتح إعدادات الجهاز',
            'اختر هذا التطبيق من القائمة',
            'فعّل صلاحية «الميكروفون»',
          ]
        : <String>[
            'Open your device Settings',
            'Choose this app from the list',
            'Turn on the Microphone permission',
          ];

    return AppDialog(
      maxWidth: 380,
      heroIcon: AppDialogHeroIcon(
        icon: Icons.mic_off_rounded,
        color: c.red,
        iconSize: 28,
      ),
      title: title,
      subtitle: message,
      content: Padding(
        padding: const EdgeInsets.only(top: AppSpace.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppSectionLabel(isAr ? 'طريقة التفعيل' : 'HOW TO ENABLE'),
            _StepCard(steps: steps, c: c),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: AppSpace.xxs,
              runSpacing: AppSpace.xxs,
              children: [
                AppChip(isAr ? 'ميكروفون' : 'Mic', icon: Icons.mic_rounded),
                AppChip(
                  isAr ? 'بدون تسجيل' : 'No record',
                  icon: Icons.block_rounded,
                ),
                AppChip(
                  isAr ? 'بدون رفع' : 'No upload',
                  icon: Icons.cloud_off_rounded,
                ),
              ],
            ),
          ],
        ),
      ),
      banner: AppDialogInfoBanner(
        icon: Icons.lock_rounded,
        text: isAr
            ? 'الصوت يبقى على جهازك ولا يُرفع إلى أي خادم.'
            : 'Audio stays on your device — it is never uploaded.',
      ),
      primaryAction: isMobile
          ? AppDialogActionItem(
              label: isAr ? 'إعدادات' : 'Settings',
              onPressed: () {
                Navigator.pop(context);
                openAppSettings();
              },
            )
          : AppDialogActionItem(
              // "OK" names nothing; say what the button does (praeclarum/ui.md).
              label: isAr ? 'فهمت' : 'Got it',
              onPressed: () => Navigator.pop(context),
            ),
      secondaryAction: isMobile
          ? AppDialogActionItem(
              label: isAr ? 'لاحقاً' : 'Later',
              onPressed: () => Navigator.pop(context),
            )
          : null,
    );
  }
}

/// Numbered instruction list inside a quiet tonal container.
class _StepCard extends StatelessWidget {
  final List<String> steps;
  final ThemeColors c;

  const _StepCard({required this.steps, required this.c});

  @override
  Widget build(BuildContext context) {
    return _InnerCard(
      c: c,
      child: Column(
        children: [
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: EdgeInsets.only(
                left: AppSpace.sm,
                right: AppSpace.sm,
                top: i == 0 ? AppSpace.sm : AppSpace.xxs,
                bottom: i == steps.length - 1 ? AppSpace.sm : AppSpace.xxs,
              ),
              child: Row(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.primary.withValues(
                        alpha: AppStateLayer.container,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${i + 1}',
                      style: AppType.micro.copyWith(
                        height: 1.0,
                        fontWeight: FontWeight.w700,
                        color: c.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      steps[i],
                      style: AppType.bodySmall.copyWith(color: c.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Shared quiet tonal container for inner dialog content blocks.
class _InnerCard extends StatelessWidget {
  final ThemeColors c;
  final Widget child;

  const _InnerCard({required this.c, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: c.surfaceHigh.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppDesign.rLg),
      ),
      child: child,
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// 2. MODEL DOWNLOAD PROMPT DIALOG
// ══════════════════════════════════════════════════════════════════════════════

/// Dialog asking the user before the one-time on-device model download.
class ModelDownloadDialog extends StatefulWidget {
  final Future<void> Function(void Function(int done, int total)) initialize;

  const ModelDownloadDialog({super.key, required this.initialize});

  @override
  State<ModelDownloadDialog> createState() => _ModelDownloadDialogState();
}

class _ModelDownloadDialogState extends State<ModelDownloadDialog> {
  bool _running = false;
  bool _failed = false;
  ModelDownloadProgress? _progress;

  Future<void> _start() async {
    if (_running) return;
    setState(() {
      _running = true;
      _failed = false;
      _progress = null;
    });
    var finished = false;
    final tracker = ModelDownloadProgressTracker(
      onUpdate: (progress) {
        if (mounted && _running) setState(() => _progress = progress);
      },
    );
    try {
      await widget.initialize((done, total) {
        if (!mounted || finished) return;
        if (total > 0 && done >= total && _progress == null) {
          setState(() => _progress = const ModelDownloadProgress());
        }
        tracker.onProgress(done, total);
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _running = false;
        _failed = true;
      });
    } finally {
      finished = true;
    }
  }

  @override
  Widget build(BuildContext context) =>
      PopScope(canPop: !_running, child: _buildDialog(context));

  AppDialog _buildDialog(BuildContext context) {
    final app = AppState.instance;
    final isAr = app.isArabic;
    if (_running) {
      final progress = _progress;
      final preparing = progress?.isDownloading == false;
      final value = progress?.progress;
      final percent = progress?.percent ?? 0;
      final percentage = isAr
          ? '${QuranTypography.toArabicDigits(percent)}٪'
          : '$percent%';
      return AppDialog(
        maxWidth: 368,
        showCloseButton: false,
        title: preparing
            ? (isAr ? 'جارٍ تجهيز نموذج التلاوة' : 'Preparing recitation model')
            : (isAr ? 'جارٍ تحميل نموذج التلاوة' : 'Loading recitation model'),
        subtitle: isAr
            ? 'يتم التحميل لأول مرة فقط. يُرجى إبقاء هذه الصفحة مفتوحة.'
            : 'First-time setup. Please keep this page open.',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LinearProgressIndicator(
              value: value,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
              semanticsLabel: isAr
                  ? 'تقدّم تحميل النموذج'
                  : 'Model download progress',
            ),
            if (value != null) ...[
              const SizedBox(height: 12),
              ExcludeSemantics(
                child: Text(
                  percentage,
                  textAlign: TextAlign.center,
                  style: AppType.title.copyWith(color: app.colors.primary),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return AppDialog(
      maxWidth: 368,
      title: _failed
          ? (isAr
                ? 'تعذّر تحميل نموذج التلاوة'
                : 'Could not load recitation model')
          : (isAr ? 'تحميل نموذج التلاوة' : 'One-time model download'),
      subtitle: _failed
          ? (isAr
                ? 'تحقّق من اتصالك بالإنترنت، ثم حاول مرة أخرى.'
                : 'Check your internet connection, then try again.')
          : isAr
          ? 'سيتم تحميل نموذج التلاوة مرة واحدة فقط (نحو ٥٠ ميجابايت) ليعمل على جهازك. بعد ذلك يعمل التطبيق بالكامل دون إنترنت ولن يستخدم الشبكة.'
          : 'This downloads once (~50 MB) to run on your device. After that, the app works completely offline and won’t use the internet.',
      primaryAction: AppDialogActionItem(
        label: _failed
            ? (isAr ? 'إعادة المحاولة' : 'Retry')
            : (isAr ? 'تحميل' : 'Download'),
        onPressed: _start,
      ),
      secondaryAction: _failed
          ? null
          : AppDialogActionItem(
              label: isAr ? 'لاحقاً' : 'Not now',
              onPressed: () => Navigator.pop(context, false),
            ),
    );
  }
}
