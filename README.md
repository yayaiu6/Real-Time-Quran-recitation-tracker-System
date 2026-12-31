# Real-Time Quran Recitation Tracker — ترتيل القرآن

A free, open-source app. You read the Quran, and it listens. It follows you word by word and shows your mistakes, including Tajweed. It listens on your own device.

**بفضل الله وبرحمته — وما أسألكم عليه من أجر إن أجري إلا على رب العالمين**

---

## The problem

When you read alone, you may make a mistake and not hear it. Then you may memorize the mistake. A teacher can catch it, but your teacher is not always with you.

## One example

You are reading Al-Fatiha. The word is **صِرَٰطَ**. But you say **س**, not **ص**. *(This is a simple example.)*

| Step | What happens |
|---|---|
| 1. You speak | The microphone hears **سِرَاطَ** |
| 2. The model listens | It writes the *sounds* you made |
| 3. The app finds your place | It matches your sounds with Al-Fatiha |
| 4. It compares | It needs **ص**, but it heard **س** |
| 5. You see it | The app marks the word and shows you the right way |

The idea is simple: **find where you are, then compare your sounds with the right sounds.**

Why sounds, not text? A normal voice-to-text tool may fix your mistake and write the correct word. Then no one sees the mistake.

We follow three rules:

- Finding your place is never counted as a mistake.
- Stopping to breathe is not a mistake.
- An old result cannot replace a new one.

[Read more about how it works](docs/reader_architecture.md).

---

## Our story

We did not build this in one step.

**The first version (2025).** We asked: can a computer follow someone who is reading the Quran? The answer was yes. It changed speech into text. Then it compared that text with the Quran, even when the text had small errors. It used two well-known methods: Levenshtein distance and Needleman-Wunsch. [See the first version](https://github.com/yayaiu6/Real-Time-Quran-recitation-tracker-System/tree/main-old) or [watch the demo](https://youtu.be/QQmGZw-mYtY).

**The next step.** Text was not enough for Tajweed. We needed to hear sounds. Open work like [obadx's Muaalem model](https://huggingface.co/obadx/muaalem-model-v3_0) helped show the way.

**Today.** It is a full app, built with [`quran_tarteel`](https://pub.dev/packages/quran_tarteel) and [TajweedFormer V4](https://huggingface.co/Quran-Lab/tajweedformer-v4). You download the model once (about 56 MB). After that, your voice is not sent to the cloud.

As far as we know, our first version was one of the early open-source apps of this kind. Many people helped us get here.

## More features

- **Voice search:** say part of an ayah and go to its page.
- **Hide verses:** words appear when you say them.
- **Mistake list:** see each mistake and the right way to read it.
- **Your choice of rules:** turn each Tajweed check on or off.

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
git clone https://github.com/yayaiu6/Real-Time-Quran-recitation-tracker-System
cd Real-Time-Quran-recitation-tracker-System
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

### Web build and tests

```bash
flutter test tests --no-pub --concurrency=1
flutter build web --no-pub --release --base-href / --pwa-strategy=none --no-web-resources-cdn --no-tree-shake-icons --dart-define-from-file=quranlab.json
```
Keep your keys in the ignored `quranlab.json`, and serve `build/web/` over HTTP on loopback for local testing.

---

<details>
<summary><b>👩‍💻 For developers: add tracking to your own app, and the codebase map</b></summary>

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

</details>

---

## FAQ

**Is this like Tarteel?** It helps with the same need. It is a separate, free project and is not connected to Tarteel.

**Does it work without internet?** It can listen without internet after the first download. You need an API key. The web version may need internet to load pages.

**Can it replace a teacher?** No. It can make mistakes. Practice with it, then read to a good teacher.

**Can I use it in my app?** Yes. See the developer section, and read the Quran-Lab No-Profit License 1.3 first.

---

## Thanks and contributing

Thanks to [obadx](https://github.com/obadx/quran-muaalem), [QuranLab](https://quranlab.ai), [Tarteel AI](https://tarteel.ai/blog) for its published research, [Iam-Muslim/Quran-tarteel](https://github.com/Iam-Muslim/Quran-tarteel), and everyone who helped.

Found a bug or have an idea? Open an issue or a pull request. Email: yahyamahroof35@gmail.com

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
