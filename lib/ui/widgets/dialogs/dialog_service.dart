import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:quran_tarteel/quran_tarteel.dart' show VoiceSearchResult;
import 'app_alert_dialogs.dart';
import 'voice_search_dialog.dart';
import 'tajweed_rules_dialog.dart';
import 'dialog_base.dart';

export 'app_alert_dialogs.dart' show PermissionReason;
export 'package:quran_tarteel/quran_tarteel.dart' show VoiceSearchResult;
export 'tajweed_rules_dialog.dart' show TajweedRulesDialog;
export 'dialog_base.dart';

/// Centralized Dialog Service facade.
///
/// Prevents dialog collision, standardizes barrier dim styling,
/// and unifies modal presentations across the application.
abstract final class DialogService {
  /// Standard modal barrier dimming color across all application dialogs & sheets.
  static final Color barrierColor = DialogTokens.barrierColor;

  /// Displays the Voice Search modal dialog.
  static void showVoiceSearch(
    BuildContext context, {
    required VoidCallback onStop,
    ValueListenable<bool>? isLoading,
    ValueListenable<VoiceSearchResult?>? searchResultNotifier,
    void Function(int surah, int ayah)? onSelectCandidate,
    ValueChanged<bool>? onHoldChanged,
  }) {
    VoiceSearchDialog.show(
      context,
      onStop: onStop,
      isLoading: isLoading,
      searchResultNotifier: searchResultNotifier,
      onSelectCandidate: onSelectCandidate,
      onHoldChanged: onHoldChanged,
    );
  }

  /// Confirms and displays progress until the on-device model is ready.
  static Future<bool> showModelDownload(
    BuildContext context, {
    required Future<void> Function(void Function(int done, int total))
    initialize,
  }) async {
    return await showDialog<bool>(
          context: context,
          barrierColor: barrierColor,
          barrierDismissible: true,
          builder: (ctx) => ModelDownloadDialog(initialize: initialize),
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
  /// Opens the Tajweed verification rules modal dialog.
  static Future<void> showTajweedSettings(BuildContext context) {
    return TajweedRulesDialog.show(context);
  }
}
