<div align="center">

**بفضل الله وبرحمته — وما أسألكم عليه من أجر إن أجري إلا على رب العالمين**

<br />

<img src=".github/assets/banner.webp" alt="Quran Tarteel — Real-Time Recitation, Tajweed Diagnostics, Hifz Hide Verses, and Voice Search Showcase" width="100%" />

# Quran Tarteel — ترتيل القرآن

**An open-source, offline-first Tarteel AI alternative built with Flutter, [`quran_tarteel`](https://pub.dev/packages/quran_tarteel), and QuranLab's TajweedFormer V4.**

*100% free • Runs on-device • No internet required after setup • No ads or subscriptions*

</div>

---

## Local web development

After installing the locked dependencies from the project root, run
`flutter test tests --no-pub --concurrency=1` and build with
`flutter build web --no-pub --release --base-href / --pwa-strategy=none --no-web-resources-cdn --no-tree-shake-icons --dart-define-from-file=quranlab.json`.
Keep recognition configuration in the ignored project-root `quranlab.json`.
Serve `build/web/` over HTTP on loopback for local testing.

See [Reader and recitation architecture](docs/reader_architecture.md) for
session, navigation, and mistake-review behavior.

## What It Does

- **Word-by-Word Live Tracking:** Recite while looking at the Mushaf and see instant feedback directly on every word:
  - **Green** — recited correctly
  - **Yellow** — Tajweed or pronunciation warning
  - **Red** — missed or skipped word
- **Tajweed & Pronunciation Checking:** Powered by **TajweedFormer V4** (`quranlab_tajweedformer`) and `quran_tarteel`, with per-rule toggles for:
  - **Tashkeel** (vowels / harakat)
  - **Madd** (elongations)
  - **Ghunnah** (nasalization)
  - **Shaddah** (gemination)
  - **Qalqalah** (echo)
  - **Replaced Letters** (similar articulation letters such as `س` vs `ص`)
  - **Plain-letter duration** (length of unelongated letter sounds)
- **Mistake Review:** Open **Mistakes** for the expected recitation, its ayah context, and an explanation. A possible recited word is shown only when the evidence supports it.
- **Hifz & Hide Verses (Memorization Mode):** Conceal unrecited words on the Mushaf page and reveal each word automatically as you recite from memory.
- **Hands-Free Localization:** Start reciting from any Surah; the app searches Quran-wide for your place. Press and hold the Surah title for **Reading options**, then choose **Recite this page** for page-scoped practice or **Hide controls** for an uncluttered page.
- **Voice Search:** Speak any part of an ayah to search all 6,236 ayahs and jump straight to its page.
- **Offline & Private:** After a one-time ~56 MB model download, speech recognition and Tajweed evaluation run completely on your device without sending audio to the cloud.

---

## Run This App Locally

### Prerequisites
- **Flutter** `>= 3.44.0` (Dart `^3.11.0`)
- **Node.js** on `PATH` if using the web build scripts; the Bash script also uses `npx` for optional JavaScript downleveling.
- Network access to install dependencies and download the initial recognition model. The web reader also fetches uncached Mushaf pages from `cdn.quran.ws`.
- A free API key (`qlk_v1_...`) from **[sdk.quranlab.ai](https://sdk.quranlab.ai)** (choose Apps for Android/iOS, Desktop for Windows, or Web for browser origins)
- Platform tooling as needed: Android (`minSdk 26`), iOS (`15+` with Xcode), Windows (x64 + Visual Studio C++ tools), or Web

### 1. Clone and install dependencies
```bash
git clone <repo-url>
cd <checkout-directory>
flutter pub get --enforce-lockfile
```

Use `--enforce-lockfile` to install the versions recorded in `pubspec.lock`.
Update the lockfile deliberately when changing dependencies.

### 2. Configure your QuranLab API key
Create a `quranlab.json` file in the project root (do not commit personal keys to public repos):
```json
{
  "QURANLAB_KEY": "qlk_v1_your_mobile_apps_key",
  "QURANLAB_KEY_DESKTOP": "qlk_v1_your_desktop_key",
  "QURANLAB_KEY_WEB": "qlk_v1_your_web_key"
}
```
> Note: On Android, the current `applicationId` in `android/app/build.gradle.kts` is `com.recitequran.app`. Match your QuranLab Apps key to your package ID / bundle ID if you change it. On unpackaged Windows builds, `lib/main.dart` passes `TajweedClientOptions(appId: 'com.recitequran.app')`.

### 3. Run
```bash
flutter run --no-pub --dart-define-from-file=quranlab.json
```
Or pass a single key directly:
```bash
flutter run --no-pub --dart-define=QURANLAB_KEY=qlk_v1_your_key
```
For web builds, use `web/scripts/build.sh` (or `web/scripts/build.bat` on Windows).

---

## Use `quran_tarteel` + TajweedFormer V4 in Your Own App

If you are a developer or vibe coder building your own Quran app, you do **not** need to write speech alignment, phoneme matching, or Tajweed grading from scratch.

The heavy lifting is split cleanly between two packages:
1. **`quranlab_tajweedformer`** (from [QuranLab](https://quranlab.ai)) — downloads, caches, and runs the on-device TajweedFormer V4 neural model.
2. **`quran_tarteel`** (re-exports `quranlab_tajweedformer`) — bundles the phonetic Quran reference (`words_phonemes.json`), aligns live ASR output word-by-word (`QuranScorer`), grades Tajweed rules, and runs phonetic voice search (`VoiceSearchController`).

### Minimal Integration Example

```dart
import 'package:quran_tarteel/quran_tarteel.dart';

// 1. Initialize QuranLab client & download/load TajweedFormer V4 (~56 MB once, cached offline)
final client = await TajweedClient.create(
  const String.fromEnvironment('QURANLAB_KEY'),
  options: const TajweedClientOptions(appId: 'com.example.app'), // needed for unpackaged Windows
);
final model = await client.model(
  onProgress: (done, total) {
    // Show first-run download progress
  },
);

// 2. Load the bundled phonetic Quran database (no extra asset files required)
final repo = await QuranRepository.loadBundled();

// 3. Create the word & Tajweed scorer
final scorer = QuranScorer(
  repository: repo,
  isTajweed: true,
  config: TrackerConfig(
    tajweed: TajweedConfig(
      qalqalahTau: TajweedTakeDecoder.resolveValidatedQalqalahTau(model),
    ),
  ),
);
await scorer.initialize();
scorer.setTargetAyah(1, 1);

// Listen for real-time word verdicts (correct / tajweedWarning / skipped + ReciterError list)
scorer.onWordEvaluated.listen((WordMatchedEvent event) {
  print('${event.surah}:${event.ayah} word #${event.wordInAyah} -> ${event.verdict}');
});

// 4. Bind the live microphone session to the scorer
final binder = TajweedSessionBinder(
  vocab: model.tokens,
  scorer: scorer,
  onError: (err, st) => print('SDK error: $err'),
);

final session = await model.listen(
  options: const TajweedSessionOptions(
    heads: TajweedTakeDecoder.activeHeads,
    topK: TajweedTakeDecoder.defaultTopK,
  ),
);
await binder.attach(session);

// When the user stops reciting:
await binder.finishAndFlush(session);
```

- **Desktop / Custom Audio Stream:** On Windows/Linux, `model.listen()` is unsupported by the C SDK; pair `model.session()` with [`quranlab_tajweedformer_record`](https://pub.dev/packages/quranlab_tajweedformer_record) or `record` (`session.pushInt16(...)`).
- **Voice Search:** Use `VoiceSearchController(repository: repo)` to match spoken transcripts against all 6,236 ayahs.

---

## Codebase Map

| File | Responsibility |
| :--- | :--- |
| `lib/main.dart` | App entry point & `_Orchestrator` (coordinates mic, engine, page anchor, voice search, and UI) |
| `lib/engine/tarteel_engine.dart` | Wraps `QuranScorer`, `VoiceSearchController`, and `PageAnchorCoordinator` |
| `lib/engine/sdk_runner.dart` | Manages `TajweedClient`, `TajweedModel`, `TajweedSession`, and `TajweedTakeDecoder` |
| `lib/engine/page_anchor.dart` | Hands-free page-scoped ayah discovery & stall recovery |
| `lib/core/highlighting_controller.dart` | Maps `WordMatchedEvent` verdicts to Green / Yellow / Red word state |
| `lib/mushaf/mushaf_overlays.dart` | Vector Mushaf highlighting and active-ayah rendering on `qvp_flutter` |
| `lib/ui/widgets/dialogs/tajweed_rules_dialog.dart` | Per-rule toggles (`checkTashkeel`, `checkMadd`, `checkGhunnah`, `checkShaddah`, `checkLetterSwap`, `checkQalqalah`) |

---

## For the Sake of Allah Alone (في سبيل الله سبحانه وتعالى وحده)

### **وَمَا أَسْأَلُكُمْ عَلَيْهِ مِنْ أَجْرٍ ۖ إِنْ أَجْرِيَ إِلَّا عَلَىٰ رَبِّ الْعَالَمِينَ**
> *“And I do not ask you for it any payment. My payment is only from the Lord of the worlds.”*

This project and its source code are dedicated solely for the sake of Allah alone:

1. **100% Free for All Users:**
   Freely available to all Muslims and developers worldwide without charge.
2. **Strict Non-Commercialization:**
   It is strictly forbidden to sell this application, place it behind paid subscriptions, paywalls, or in-app ads, or extract financial revenue from it. (QuranLab's SDK and TajweedFormer weights are also released under the Quran-Lab No-Profit License 1.3.)
3. **Educational Practice Aid:**
   Automatic recitation and Tajweed feedback can make mistakes. It is a personal revision tool and does not replace reciting before qualified teachers and scholars.

---

<div align="center">

*Alhamdulillah (الحمد لله والشكر لله تعالى)*

**هذا من فضل ربي — ربنا تقبل منا إنك أنت السميع العليم**

</div>
