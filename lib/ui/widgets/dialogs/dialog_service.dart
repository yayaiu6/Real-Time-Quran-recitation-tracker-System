import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:quran_tarteel/quran_tarteel.dart'
    show ReciterError, TajweedSharing, VoiceSearchResult;
import '../../../core/app_state.dart';
import '../../../core/highlighting_controller.dart';
import 'app_alert_dialogs.dart';
import 'app_picker_dialogs.dart';
import 'app_guide_dialogs.dart';
import 'error_detail_dialog.dart';
import 'voice_search_dialog.dart';
import 'settings_sheet.dart';
import 'surah_picker_sheet.dart';
import 'tajweed_rules_dialog.dart';
import 'dialog_base.dart';

export 'app_alert_dialogs.dart' show PermissionReason;
export 'package:quran_tarteel/quran_tarteel.dart'
    show VoiceSearchResult;
export 'tajweed_rules_dialog.dart' show TajweedRulesDialog;
export 'dialog_base.dart';

/// Centralized Dialog Service facade.
///
/// Prevents dialog collision, standardizes barrier dim styling,
/// and unifies modal presentations across the application.
abstract final class DialogService {
  /// Standard modal barrier dimming color across all application dialogs & sheets.
  static final Color barrierColor = DialogTokens.barrierColor;

  /// Opens the Tajweed Phonetic Error breakdown bottom sheet.
  static void showTajweedError(
    BuildContext context, {
    required String word,
    required List<ReciterError> errors,
    int? surah,
    int? ayah,
    int? wordIndex,
  }) {
    ErrorDetailDialog.show(
      context,
      word: word,
      errors: errors,
      surah: surah,
      ayah: ayah,
      wordIndex: wordIndex,
    );
  }

  /// Displays the Voice Search modal dialog.
  static void showVoiceSearch(
    BuildContext context, {
    required VoidCallback onStop,
    ValueListenable<bool>? isLoading,
    ValueListenable<String>? asrTextNotifier,
    ValueListenable<VoiceSearchResult?>? searchResultNotifier,
    void Function(int surah, int ayah)? onSelectCandidate,
    ValueChanged<bool>? onHoldChanged,
  }) {
    VoiceSearchDialog.show(
      context,
      onStop: onStop,
      isLoading: isLoading,
      asrTextNotifier: asrTextNotifier,
      searchResultNotifier: searchResultNotifier,
      onSelectCandidate: onSelectCandidate,
      onHoldChanged: onHoldChanged,
    );
  }

  /// Opens the App Theme selection dialog.
  static Future<void> showThemeSelection(
    BuildContext context, {
    required VoidCallback onThemeSelected,
    bool barrierDismissible = false,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: barrierColor,
      barrierDismissible: barrierDismissible,
      builder: (ctx) => ThemeSelectionDialog(onThemeSelected: onThemeSelected),
    );
  }

  /// Prompts the user before downloading the on-device recitation model.
  static Future<bool> showModelDownload(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          barrierColor: barrierColor,
          barrierDismissible: true,
          builder: (ctx) => const ModelDownloadDialog(),
        ) ??
        false;
  }

  /// Opens the Microphone permission prompt dialog.
  static Future<void> showPermission(
    BuildContext context, {
    required PermissionReason reason,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: barrierColor,
      barrierDismissible: true,
      builder: (ctx) => PermissionDialog(reason: reason),
    );
  }

  /// Displays the interactive "How to Use" / App Guide modal dialog.
  static Future<void> showAppGuide(BuildContext context) {
    return AppGuideDialog.show(context);
  }

  /// Displays the What's New / Guide dialog (alias for [showAppGuide]).
  static void showWhatsNew(BuildContext context) {
    showAppGuide(context);
  }

  /// Opens the auto-scroll speed selection dialog.
  static Future<void> showSpeedSelection(
    BuildContext context, {
    VoidCallback? onSpeedSelected,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: barrierColor,
      barrierDismissible: true,
      builder: (ctx) => SpeedSelectionDialog(
        onSpeedSelected: () {
          onSpeedSelected?.call();
          if (Navigator.of(ctx).canPop()) {
            Navigator.of(ctx).pop();
          }
        },
      ),
    );
  }

  /// Opens the app settings modal bottom sheet.
  static Future<void> showSettings(
    BuildContext context, {
    TajweedSharing? sharing,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: barrierColor,
      elevation: 0,
      builder: (_) => SettingsSheet(sharing: sharing),
    );
  }

  /// Opens the Tajweed verification rules modal dialog.
  static Future<void> showTajweedSettings(BuildContext context) {
    return TajweedRulesDialog.show(context);
  }

  /// Opens the Surah Navigator bottom sheet.
  static Future<void> showSurahPicker(
    BuildContext context, {
    required int current,
    required bool isRecording,
    required bool isVoiceSearching,
    bool showLayoutToggle = true,
    required VoidCallback onToggleRecord,
    required VoidCallback onVoiceSearchToggle,
    required void Function(int surah, {int? ayah}) onPick,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: barrierColor,
      elevation: 0,
      enableDrag: true,
      builder: (_) => SurahPickerSheet(
        current: current,
        isRecording: isRecording,
        isVoiceSearching: isVoiceSearching,
        showLayoutToggle: showLayoutToggle,
        onToggleRecord: onToggleRecord,
        onVoiceSearchToggle: onVoiceSearchToggle,
        onPick: onPick,
      ),
    );
  }
}

/// Centralized Quran User Interaction Service.
///
/// Handles Ayah selection and word clicks (Tajweed error dialog)
/// across both Mushaf Vector and Verse List views.
abstract final class QuranInteractionService {
  /// Handles selecting/tapping an Ayah: manual selection, and persisting last position.
  static Future<void> selectAyah({
    required int surah,
    required int ayah,
    required HighlightingController controller,
    VoidCallback? onTap,
  }) async {
    controller.setManualAyah(surah, ayah);
    onTap?.call();
  }

  /// Handles tapping a Quranic word.
  static void handleWordTap({
    required BuildContext context,
    required int surah,
    required int ayah,
    required int wordIndex,
    required String wordText,
    required HighlightingController controller,
    bool isRecording = false,
    VoidCallback? onWordErrorTap,
    VoidCallback? onAyahTap,
    List<ReciterError>? overrideErrors,
  }) {
    final bool isAlreadySelected =
        controller.targetSurah == surah && controller.activeAyah.value == ayah;

    final bool isYellow = controller.isWordYellow(
      ayah,
      wordIndex,
      surah: surah,
    );
    final errors = overrideErrors ??
        (isYellow
            ? controller.getWordErrors(ayah, wordIndex, surah: surah)
            : null);
    final bool hasYellowError = errors != null && errors.isNotEmpty;

    if (hasYellowError) {
      if (!isRecording && !isAlreadySelected) {
        selectAyah(
          surah: surah,
          ayah: ayah,
          controller: controller,
          onTap: onAyahTap,
        );
        return;
      }

      AppState.instance.markTajweedWordClicked();
      DialogService.showTajweedError(
        context,
        word: wordText,
        errors: errors,
        surah: surah,
        ayah: ayah,
        wordIndex: wordIndex,
      );
      onWordErrorTap?.call();
      return;
    }

    if (!isAlreadySelected) {
      selectAyah(
        surah: surah,
        ayah: ayah,
        controller: controller,
        onTap: onAyahTap,
      );
    }
  }

  /// Resolves the word display color, handling zero-GPU blur hiding for unrecited words.
  static Color resolveWordDisplayColor({
    required int ayah,
    required int wordIndex,
    required HighlightingController controller,
    required AppState app,
    required ThemeColors colors,
    int? surah,
    bool isBlurEffective = false,
  }) {
    if (wordIndex < 0) return colors.text;
    final int s = surah ??
        (controller.targetSurah != 0
            ? controller.targetSurah
            : AppState.instance.lastSurah);

    if (isBlurEffective && !controller.isWordRead(ayah, wordIndex, surah: s)) {
      return Colors.transparent;
    }

    return colors.text;
  }
}
