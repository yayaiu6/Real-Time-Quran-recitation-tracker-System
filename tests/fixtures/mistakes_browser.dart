import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quran_tarteel/quran_tarteel.dart';
import 'package:the_great_quran/core/app_state.dart';
import 'package:the_great_quran/core/highlighting_controller.dart';
import 'package:the_great_quran/ui/notifications/dock_notice.dart';
import 'package:the_great_quran/ui/tracking_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppState.instance.setLanguage(
    Uri.base.queryParameters['lang'] == 'ar' ? AppLanguage.ar : AppLanguage.en,
  );
  runApp(_Fixture(await QuranRepository.loadBundled()));
}

class _Fixture extends StatefulWidget {
  const _Fixture(this.repository);
  final QuranRepository repository;

  @override
  State<_Fixture> createState() => _FixtureState();
}

class _FixtureState extends State<_Fixture> {
  final controller = HighlightingController();
  final notice = ValueNotifier<DockNotice?>(null);
  final waiting = ValueNotifier(false);
  bool recording = false;

  void report() {
    setState(() => recording = true);
    controller.applyWordVerdict(
      surah: 17,
      ayah: 5,
      wordInAyah: 5,
      verdict: WordEvaluationVerdict.skipped,
      isMismatch: true,
      heardPhonemes: 'عaلaيهiم',
      expectedPhonemes: 'عaلaيكuم',
    );
    controller.applyWordVerdict(
      surah: 2,
      ayah: 3,
      wordInAyah: 0,
      verdict: WordEvaluationVerdict.skipped,
      isMismatch: true,
      heardPhonemes: 'n0t',
      expectedPhonemes: 'لaذii',
    );
    for (final word in [1, 2]) {
      controller.applyWordVerdict(
        surah: 2,
        ayah: 3,
        wordInAyah: word,
        verdict: WordEvaluationVerdict.skipped,
      );
    }
    controller.applyWordVerdict(
      surah: 2,
      ayah: 3,
      wordInAyah: 3,
      verdict: WordEvaluationVerdict.tajweedWarning,
      errors: const [
        ReciterError(
          errorType: ErrorCategory.tajweed,
          speechErrorType: SpeechErrorType.replace,
          expectedPh: 'ق',
          predictedPh: 'ق',
          expectedRule: QalqalahRule(),
        ),
        ReciterError(
          errorType: ErrorCategory.tajweed,
          speechErrorType: SpeechErrorType.replace,
          expectedPh: 'ii',
          predictedPh: 'i',
          expectedRule: MaddRule(goldenLen: 2),
          durationStatus: TajweedDurationStatus.underheld,
        ),
        ReciterError(
          errorType: ErrorCategory.tashkeel,
          speechErrorType: SpeechErrorType.replace,
          expectedPh: 'ag',
          predictedPh: 'iu',
        ),
      ],
    );
  }

  void correct() {
    controller.applyWordVerdict(
      surah: 2,
      ayah: 3,
      wordInAyah: 0,
      verdict: WordEvaluationVerdict.correct,
      revision: 2,
    );
  }

  @override
  void dispose() {
    controller.dispose();
    notice.dispose();
    waiting.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(
        LogicalKeyboardKey.digit1,
        control: true,
        shift: true,
      ): report,
      const SingleActivator(
        LogicalKeyboardKey.digit2,
        control: true,
        shift: true,
      ): correct,
      const SingleActivator(
        LogicalKeyboardKey.digit3,
        control: true,
        shift: true,
      ): () =>
          setState(() => recording = false),
      const SingleActivator(
        LogicalKeyboardKey.digit4,
        control: true,
        shift: true,
      ): controller.resetMistakeHistory,
    },
    child: Focus(
      autofocus: true,
      child: MaterialApp(
        home: TrackingScreen(
          controller: controller,
          repository: widget.repository,
          isRecording: recording,
          isVoiceSearching: false,
          dockNoticeListenable: notice,
          onToggleRecord: () async {},
          onStartPagePractice: () {},
          waitingForTracking: waiting,
          onVoiceSearchToggle: () {},
        ),
      ),
    ),
  );
}
