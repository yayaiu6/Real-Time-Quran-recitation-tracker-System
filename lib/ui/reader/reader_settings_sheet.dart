import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_state.dart';
import '../theme/tokens.dart';
import 'reader_shell.dart';

const readerSettingsSurface = AppBrand.surface;
const readerSettingsInk = AppBrand.ink;
const readerSettingsMuted = AppBrand.muted;
const readerSettingsAccent = AppBrand.accent;
const readerSettingsControl = AppBrand.control;
const readerSettingsBorder = AppBrand.divider;

enum ReaderSettingsAction { tajweed, install }

Future<ReaderSettingsAction?> showReaderSettings(
  BuildContext context, {
  String Function(bool arabic)? installLabel,
}) => showReaderSettingsSheet<ReaderSettingsAction>(
  context,
  title: (arabic) => arabic ? 'الإعدادات' : 'Settings',
  body: (context, language) {
    final arabic = language == AppLanguage.ar;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: readerSettingsBorder),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  arabic ? 'اللغة' : 'Language',
                  style: const TextStyle(
                    color: readerSettingsInk,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ReaderSettingsChoices<AppLanguage>(
                options: const {
                  AppLanguage.ar: 'العربية',
                  AppLanguage.en: 'English',
                },
                selected: language,
                onSelect: AppState.instance.setLanguage,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        ValueListenableBuilder<bool>(
          valueListenable: AppState.instance.continuousReading,
          builder: (context, continuous, _) => Container(
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: readerSettingsBorder),
              borderRadius: BorderRadius.circular(16),
            ),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  arabic ? 'وضع القراءة' : 'Reading mode',
                  style: AppType.subtitle,
                ),
                const SizedBox(height: 8),
                ReaderSettingsChoices<bool>(
                  options: {
                    false: arabic ? 'المصحف' : 'Mushaf',
                    true: arabic ? 'قراءة متواصلة' : 'Continuous',
                  },
                  selected: continuous,
                  onSelect: AppState.instance.setContinuousReading,
                ),
                if (continuous) ...[
                  const SizedBox(height: 12),
                  Text(
                    arabic ? 'حجم النص' : 'Text size',
                    style: AppType.subtitle,
                  ),
                  const SizedBox(height: 8),
                  ValueListenableBuilder<int>(
                    valueListenable: AppState.instance.readingTextSize,
                    builder: (context, size, _) => ReaderSettingsChoices<int>(
                      options: {
                        1: arabic ? 'عادي' : 'Standard',
                        2: arabic ? 'كبير' : 'Large',
                        3: arabic ? 'أكبر' : 'Largest',
                      },
                      selected: size,
                      onSelect: AppState.instance.setReadingTextSize,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: readerSettingsBorder),
          ),
          child: ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            textColor: readerSettingsInk,
            iconColor: readerSettingsMuted,
            title: Text(
              arabic ? 'أحكام التجويد' : 'Tajweed Rules',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            trailing: const Icon(Icons.chevron_right, size: 18),
            onTap: () => Navigator.pop(context, ReaderSettingsAction.tajweed),
          ),
        ),
        if (installLabel != null) ...[
          const SizedBox(height: 8),
          Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: readerSettingsBorder),
            ),
            child: ListTile(
              leading: const Icon(Icons.install_mobile),
              title: Text(installLabel(arabic), style: AppType.subtitle),
              onTap: () => Navigator.pop(context, ReaderSettingsAction.install),
            ),
          ),
        ],
      ],
    );
  },
);

Future<T?> showReaderSettingsSheet<T>(
  BuildContext context, {
  required String Function(bool isArabic) title,
  required Widget Function(BuildContext context, AppLanguage language) body,
}) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: true,
  barrierLabel: AppState.instance.isArabic ? 'إغلاق' : 'Dismiss',
  barrierColor: const Color(0x59020817),
  transitionDuration: MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 220),
  transitionBuilder: (context, animation, _, child) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) {
      final progress = Curves.easeOut.transform(animation.value);
      return Opacity(
        opacity: progress,
        child: Transform.translate(
          offset: Offset(0, 40 * (1 - progress)),
          child: child,
        ),
      );
    },
  ),
  pageBuilder: (context, _, _) => LayoutBuilder(
    builder: (context, bounds) => SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: SizedBox(
          width: ReaderShell.readerWidth(bounds.maxWidth, bounds.maxHeight),
          child: ValueListenableBuilder<AppLanguage>(
            valueListenable: AppState.instance.languageNotifier,
            builder: (context, language, _) {
              final arabic = language == AppLanguage.ar;
              var gripDrag = 0.0;
              return Directionality(
                textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
                child: CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.escape): () =>
                        Navigator.pop(context),
                  },
                  child: Material(
                    color: readerSettingsSurface,
                    elevation: 24,
                    clipBehavior: Clip.antiAlias,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        10,
                        16,
                        16 + MediaQuery.viewPaddingOf(context).bottom,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onVerticalDragStart: (_) => gripDrag = 0,
                            onVerticalDragUpdate: (event) =>
                                gripDrag += event.delta.dy,
                            onVerticalDragEnd: (event) {
                              if (gripDrag > 48 ||
                                  (event.primaryVelocity ?? 0) > 500) {
                                Navigator.pop(context);
                              }
                            },
                            child: SizedBox(
                              width: double.infinity,
                              height: 12,
                              child: Center(
                                child: Container(
                                  width: 36,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: const Color(0xffcdd7d2),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: Semantics(
                                  header: true,
                                  child: Text(
                                    title(arabic),
                                    style: const TextStyle(
                                      color: readerSettingsInk,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                              IconButton(
                                autofocus: true,
                                tooltip: arabic ? 'إغلاق' : 'Close',
                                onPressed: () => Navigator.pop(context),
                                icon: const Icon(Icons.close, size: 18),
                                color: readerSettingsMuted,
                                constraints: const BoxConstraints.tightFor(
                                  width: 44,
                                  height: 44,
                                ),
                                style: IconButton.styleFrom(
                                  backgroundColor: readerSettingsControl,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Flexible(
                            child: SingleChildScrollView(
                              child: body(context, language),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ),
  ),
);

class ReaderSettingsChoices<T> extends StatelessWidget {
  const ReaderSettingsChoices({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelect,
  });

  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    final textStyle = DefaultTextStyle.of(context).style;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 150);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: readerSettingsControl,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final option in options.entries)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Semantics(
                  selected: option.key == selected,
                  inMutuallyExclusiveGroup: true,
                  child: AnimatedContainer(
                    duration: duration,
                    curve: const Cubic(.4, 0, .2, 1),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: option.key == selected
                          ? Colors.white
                          : readerSettingsControl,
                      boxShadow: option.key == selected
                          ? const [
                              BoxShadow(
                                color: Color(0x24022518),
                                blurRadius: 3,
                                offset: Offset(0, 1),
                              ),
                            ]
                          : const [],
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => onSelect(option.key),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 44),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: AnimatedDefaultTextStyle(
                            duration: duration,
                            style: textStyle.copyWith(
                              color: option.key == selected
                                  ? readerSettingsAccent
                                  : readerSettingsMuted,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                            child: Text(
                              option.value,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
