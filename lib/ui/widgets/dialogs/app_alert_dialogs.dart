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
/// Fingerprint: gold shield hero, a numbered "how to enable" card built from
/// the shared design tokens, and a privacy note — no ad-hoc styling.
class PermissionDialog extends StatelessWidget {
  final PermissionReason reason;

  const PermissionDialog({super.key, required this.reason});

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final c = app.colors;
    final isDark = app.isDarkMode;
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
        padding: 14,
      ),
      title: title,
      subtitle: message,
      content: Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppSectionLabel(isAr ? 'طريقة التفعيل' : 'HOW TO ENABLE'),
            _StepCard(steps: steps, c: c, isDark: isDark),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                AppChip(
                  isAr ? 'الميكروفون فقط' : 'Mic only',
                  icon: Icons.mic_rounded,
                ),
                AppChip(
                  isAr ? 'بدون تسجيل' : 'No recording',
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
              label: isAr ? 'فتح الإعدادات' : 'Open Settings',
              onPressed: () {
                Navigator.pop(context);
                openAppSettings();
              },
            )
          : AppDialogActionItem(
              label: isAr ? 'حسناً' : 'OK',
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

/// Numbered instruction card: gold index discs, ink copy, fading hairlines.
class _StepCard extends StatelessWidget {
  final List<String> steps;
  final ThemeColors c;
  final bool isDark;

  const _StepCard({
    required this.steps,
    required this.c,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? c.surfaceHigh.withValues(alpha: 0.55) : c.surface,
        gradient: AppDesign.wash(c, isDark),
        borderRadius: BorderRadius.circular(AppDesign.rMd),
        border: Border.all(
          color: c.primary.withValues(alpha: isDark ? 0.22 : 0.15),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0) const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: AppHairline(opacity: 0.24),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      gradient: AppDesign.goldGradient,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                        width: 0.8,
                      ),
                      boxShadow: AppDesign.glow(c.primary, alpha: 0.22, blur: 8),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        fontFamily: 'cairo',
                        fontSize: 11,
                        height: 1.0,
                        fontWeight: FontWeight.w900,
                        color: AppDesign.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      steps[i],
                      style: TextStyle(
                        fontFamily: 'cairo',
                        fontSize: 12.8,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// 2. MODEL DOWNLOAD PROMPT DIALOG
// ══════════════════════════════════════════════════════════════════════════════

/// Dialog asking the user before downloading the on-device speech model.
class ModelDownloadDialog extends StatelessWidget {
  final bool? allowLater;

  const ModelDownloadDialog({super.key, this.allowLater});

  @override
  Widget build(BuildContext context) {
    final bool isAr = AppState.instance.isArabic;
    final bool isDark = AppState.instance.isDarkMode;
    final ThemeColors c = AppState.instance.colors;
    final bool showLater = allowLater ?? !PlatformCapabilities.isWeb;

    return AppDialog(
      maxWidth: 395,
      heroIcon: const AppDialogHeroIcon(icon: Icons.download_rounded),
      title: isAr ? 'تحميل نموذج التلاوة' : 'Download Recitation Model',
      subtitle: isAr
          ? 'حزمة التعرف الصوتي تعمل على الجهاز لبدء متابعة التلاوة والتجويد.'
          : 'The on-device voice package powers recitation tracking and Tajweed.',
      content: Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: isDark ? c.surfaceHigh.withValues(alpha: 0.55) : c.surface,
                gradient: AppDesign.wash(c, isDark),
                borderRadius: BorderRadius.circular(AppDesign.rMd),
                border: Border.all(
                  color: c.primary.withValues(alpha: isDark ? 0.22 : 0.15),
                  width: 1,
                ),
              ),
              child: Column(
                children: [
                  _SpecRow(
                    icon: Icons.sd_storage_rounded,
                    label: isAr ? 'حجم التحميل' : 'Download size',
                    value: '~50 MB',
                    c: c,
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    child: AppHairline(opacity: 0.24),
                  ),
                  _SpecRow(
                    icon: Icons.memory_rounded,
                    label: isAr ? 'المعالجة' : 'Processing',
                    value: isAr ? 'على الجهاز' : 'On-device',
                    c: c,
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    child: AppHairline(opacity: 0.24),
                  ),
                  _SpecRow(
                    icon: Icons.wifi_off_rounded,
                    label: isAr ? 'بعد التحميل' : 'After setup',
                    value: isAr ? 'دون إنترنت' : 'Works offline',
                    c: c,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                AppChip(isAr ? 'مرة واحدة' : 'One-time', icon: Icons.history_rounded),
                AppChip(isAr ? 'خصوصية كاملة' : 'Private', icon: Icons.shield_rounded),
                AppChip(isAr ? 'سريع' : 'Fast', icon: Icons.bolt_rounded),
              ],
            ),
          ],
        ),
      ),
      primaryAction: AppDialogActionItem(
        label: isAr ? 'تحميل الآن' : 'Download',
        onPressed: () => Navigator.pop(context, true),
      ),
      secondaryAction: showLater
          ? AppDialogActionItem(
              label: isAr ? 'لاحقاً' : 'Later',
              onPressed: () => Navigator.pop(context, false),
            )
          : null,
    );
  }
}

/// One spec line: gold icon badge, quiet label, gold value.
class _SpecRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final ThemeColors c;

  const _SpecRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.c,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppState.instance.isDarkMode;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          AppIconBadge(icon: icon, size: 30, radius: 9),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'cairo',
                fontSize: 12.6,
                fontWeight: FontWeight.w600,
                color: c.textSecondary,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'cairo',
              fontSize: 12.6,
              fontWeight: FontWeight.w800,
              color: isDark ? AppDesign.gold200 : c.primary,
            ),
          ),
        ],
      ),
    );
  }
}
