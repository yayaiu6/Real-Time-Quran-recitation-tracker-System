# Reader and recitation architecture

`TrackingScreen` composes the reader controls, Mushaf viewport, index, search,
settings, and mistake review. `MushafProvider` resolves Quran coordinates and
page geometry. Page browsing, the active recitation position, and an explicitly
selected practice target are separate. The reader restores the last page unless
the browser opens a valid page link.

Search groups page, Surah, and ayah matches in one reader-width view. Its
microphone uses the existing voice-search session, which cannot run alongside
recitation capture. Selecting a voice match opens the ayah; closing Search or
returning to typing cancels voice capture. Settings applies language immediately
and keeps Tajweed edits as a draft until the user starts Tajweed mode.

A recitation take begins with Quran-wide localization by default. Page practice
uses a selected passage or a page-scoped anchor, and voice search is a separate
interaction. Localization can establish a scorer target but cannot create
verdicts. The engine replays original, token-aligned evidence after a supported
boundary and preserves timing and acoustic data. Recovery follows the active
target; ordinary silence does not produce a mistake.

`quran_tarteel` 2.1.0 supplies the scorer. Verdict generations, revisions, and
tombstones guard against stale updates. `HighlightingController` retains per-take
mistake history and marks corrected words without losing their review evidence.
The feedback policy controls audible cues independently of the review sheet.

Mistake review groups consecutive skipped words and presents the expected text
in ayah context. An exact, unambiguous pronunciation match can be shown as a
possible recited word. Otherwise, the card explains the discrepancy without
guessing a word. Raw phonetic evidence remains internal. Selecting **Review
ayah** opens the corresponding Mushaf position.

The browser fixture at `tests/fixtures/mistakes_browser.dart` exercises populated
review states with controlled events. Run it as a separate Flutter entry point;
it is not part of the production app.
