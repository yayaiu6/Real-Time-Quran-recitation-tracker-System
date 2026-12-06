# UI rules — `lib/ui/`

The design contract for every widget in this folder. Goals, in order:
**correct → calm → fast → pretty.** If a change trades correctness for looks, it is wrong.

## 1. Sources

These are external, public rule sets — not repo-local taste. Each rule below
carries the source that imposes it.

| Source | What we take from it |
|---|---|
| [Web Interface Guidelines — `vercel-labs/web-interface-guidelines/AGENTS.md`](https://github.com/vercel-labs/web-interface-guidelines/blob/main/AGENTS.md) | MUST/SHOULD/NEVER checklist: focus visibility, targets, motion, tabular numbers, redundant status cues, truncation, contrast |
| [Google Labs `design.md`](https://github.com/google-labs-code/design.md) | Design tokens as the single source of truth; contrast-ratio lint (4.5:1); no orphaned tokens |
| [`praeclarum/ui.md` — UI Design Rules for Coding Agents](https://github.com/praeclarum/ui.md) | Mental model, predictability, "named actions not OK", errors that say what to do next, preserve context |
| [Human Interface Guidelines skill](https://github.com/sezaakgun/human-interface-guidelines) | Errors next to the problem, every empty state has a next action, one dominant element per screen |
| [Material 3 — applying type](https://m3.material.io/styles/typography/applying-type) | Line-height ratios (1.2 display/title, ~1.5 body/label), tabular figures for clocks |
| [Material 3 — state layers](https://m3.material.io/foundations/interaction/states/state-layers) / [motion tokens](https://m3.material.io/styles/motion/easing-and-duration/tokens-specs) | The 8/10/12/16 % overlays and the duration/easing token set |
| [Material 3 — bidirectionality](https://m3.material.io/m3/pages/bidirectionality-rtl) / [W3C Arabic Layout Requirements](https://www.w3.org/TR/alreq/) | RTL flow, right alignment, **no letter-spacing on Arabic** |
| [WCAG 2.2](https://www.w3.org/TR/WCAG22/) | 2.5.8 target size, 1.4.3 contrast, 2.3.3 animation from interactions, 1.4.4 resize text |

## 2. Non-negotiables

| Rule | Value | Source |
|---|---|---|
| Touch target | **≥ 48 × 48 dp** (`AppSize.touchTarget`) | Material; Vercel "mobile ≥ 44 px"; WCAG 2.5.8 |
| Smallest text | **11 sp** (`AppType.micro` / `label`) | Vercel "labels ≥ 10 px, never below"; our legibility floor |
| Body contrast | **≥ 4.5 : 1**, large text ≥ 3 : 1 | WCAG 1.4.3, `design.md` lint |
| Focus | every focusable control shows a **visible inset ring** (`AppFocusRing`) | Vercel MUST "visible, unobscured focus rings" |
| Motion | every duration through `AppMotion.resolve` | WCAG 2.3.3, Vercel "honor reduced-motion" |
| Animation cost | transform + opacity only; paint via `CustomPainter(repaint:)` | Vercel NEVER "animate layout props" |
| Numbers that change | `FontFeature.tabularFigures()` | M3 typography, Vercel MUST tabular-nums |
| Status cues | never colour alone — pair with icon shape, label or position | Vercel MUST "redundant status cues" |
| Direction | layout flips with `Directionality`; `EdgeInsetsDirectional` | M3 bidirectionality |
| Arabic type | **no tracking**; extra leading (≥ 1.6 for script) | W3C alreq, M3 RTL |
| No new visual language | flat M3 surfaces, one gold accent, no gradients/bevels | `app_theme.dart` header |

## 3. Type ramp — the only place sizes exist

Sizes live in `AppType` and **nowhere else**. There are no inline `fontSize`
literals in `lib/ui` (enforced by grep; see §9).

| Role | Size | Line height | Use |
|---|---|---|---|
| `display` | 28 | 1.25 | empty-state headline, hero number |
| `title` | 22 | 1.3 | modal title, large metric |
| `titleSmall` | 18 | 1.3 | sheet header, section headline |
| `subtitle` | 16 | 1.35 | list row title, compact metric |
| `body` | 14.5 | 1.5 | paragraph copy |
| `bodySmall` | 13 | 1.45 | supporting line |
| `caption` | 12 | 1.4 | dense meta, one-word qualifier |
| `label` / `labelArabic` | 11 | 1.4 | tracked Latin micro-label / untracked Arabic |
| `button` / `buttonArabic` | 15 | 1.2 | button label |
| `dockTitle` | 13.5 | 1.2 | dock context (surah name) |
| `dockMeta` | 11 | 1.2 | page, ayah, elapsed clock |
| `micro` | 11 | 1.2 | chips, badges, step numbers |
| `metric` | 26 | 1.1 | diagnostic metric |
| `script` / `scriptLatin` | 19 / 17 | 1.7 / 1.5 | recitation transcript |

Deviation, with reason: Arabic glyphs sit optically smaller than Latin, so
`script` is 19 while `scriptLatin` is 17 — one role per script instead of one
compromise size. Tracking (0.9) exists **only** on Latin micro-labels; Arabic
uses `labelArabic` (tracking 0) because letter-spacing breaks the joins.

`AppDialog.titleStyle` is the single sanctioned override for a modal title.
There is no size parameter anywhere else.

## 4. Spacing — 4 dp grid

`AppSpace`: `xxs 4`, `xs 8`, `sm 12`, `md 16`, `lg 20`, `xl 24`, `xxl 32`, `xxxl 40`.

No literal spacing numbers remain in `lib/ui` (§9). A value that is not a
multiple of 4 is drift: the parent padding is wrong, not the child gap.

## 5. Shape

`AppRadius`: `xs 8`, `sm 10`, `md 12`, `lg 16`, `xl 20`, `sheet 28`, `pill 999`.

- Bar surface `xl` (20), its inner controls `md` (12), record key 18.
- Modals `sheet` (28); cards inside dialogs `lg` (16). Child radius ≤ parent.
- Elevation is `AppDesign.lift` — ambient + tight contact shadow, never a single
  flat shadow, never a coloured glow.

## 6. State layers

Content colour painted over a surface — never a new colour.

| State | Opacity | Token |
|---|---|---|
| hover | 8 % | `AppStateLayer.hover` |
| focus | 10 % | `AppStateLayer.focus` |
| pressed | 10 % | `AppStateLayer.pressed` |
| dragged | 16 % | `AppStateLayer.dragged` |
| tonal container | 8 % | `AppStateLayer.container` |
| selected / active | 12 % | `AppStateLayer.selected` |

Selected state must also change **shape or content** (filled vs outlined icon,
weight, check), never colour alone.

## 7. Motion

| Transition | Duration | Curve |
|---|---|---|
| press feedback | 100 ms (`instant`) | `AppMotion.ease` |
| small change in place | 200 ms (`fast`) | `emphasized` |
| component change | 250 ms (`base`) | `emphasized` |
| content swap | 300 ms (`slow`) | in `emphasized`, out `emphasizedAccelerate` |
| element entering screen | 400 ms (`enter`) | `emphasizedDecelerate` |
| element leaving | 200 ms | `emphasizedAccelerate` |

- Enter and leave differ: decelerate in, accelerate out.
- Content swaps pair **fade + small translate/scale** (≤ 12 % of size).
- Continuous indicators (waveform, sonar, breathing dot) stop when a modal
  covers the reader (`AppModalRouteObserver`) and under reduce-motion.

## 8. Layout contracts

- **Reader bar**: `ReaderChrome.dockHeight (68) + dockBottomMargin (6) = 74`,
  which is exactly what `MushafView` reserves above the safe-area inset. Changing
  one without the other overlaps the page bottom.
- **Banner**: `ReaderChrome.bannerBottomInset + safe area`.
- **Record key**: fixed size, fixed position in both states. Only its content
  crossfades.
- **Zone order** is fixed, so a control never changes place:

  | State | Order (record key is always right-most) |
  |---|---|
  | idle | surah selector → voice search |
  | live | surah anchor + clock → hide verses → tajweed |

  Tajweed settings are a **session tool**: they stay out of the idle bar so the
  surah name keeps its full width. Do not add a third control to the idle zone.
- **Session clock**: ticks once per second and rebuilds only itself
  (`_SessionClock`). It is *not* a `liveRegion` — a per-second announcement
  would flood a screen reader; the session state is announced once on entry.

## 9. Micro-details — the last 10 %

These separate "styled" from "designed". Each is checkable.

### Concentric radii

`outer radius − padding = inner radius` — M3 [corner-radius scale](https://m3.material.io/styles/shape/corner-radius-scale),
[GitLab Pajamas](https://design.gitlab.com/product-foundations/border), and the
`better-ui` skill recipes agree. Equal radii on nested corners read lopsided.

- Reader dock: `AppRadius.xl` (20) − `ReaderChrome.dockPadding` (6) =
  **`ReaderChrome.dockControlRadius` (14)**. The record key, both bar actions
  and the surah selector all use it. Nothing inside the dock uses `md` (12) or
  a literal 18 any more.
- Past ~24 dp of inset the layers are separate surfaces: a dialog's inner cards
  keep `AppRadius.lg`, they do not inherit the panel's 28.
- Helper: `AppRadius.inner(outer, padding)`.

### Optical alignment

- **Icon side takes one step less padding than the text side**, otherwise the
  icon reads as pushed outward. `AppGoldButton` 20/24, `AppQuietButton` 16/20,
  both via `EdgeInsetsDirectional` so RTL mirrors correctly.
- Asymmetric glyphs are nudged, not centred geometrically ([Apple HIG, icons](https://developer.apple.com/design/human-interface-guidelines/icons)).
- Optical beats geometric: ±1–2 dp is a legitimate adjustment, not grid drift.

### Icon scale

`AppSize.iconXs 14 · iconSm 16 · iconRow 18 · icon 20 · iconLg 24 · iconXl 28 ·
iconHero 32`.

M3 draws icons on a 20/24 grid; 19/21/22 in one row makes the stroke weight read
inconsistently even when each icon looks fine alone. A widget never carries a
literal icon size.

### Typography details

- `…` (U+2026), never `...` — picker hint, voice-search and listening states.
- Tabular figures for any value that changes in place: clock, rule counter,
  hold countdown, error durations.
- Tracking only on Latin micro-labels (`labelFor` / `buttonFor`).

### Numerals

Arabic UI renders Arabic-Indic digits (٠١٢٣) to match the surah index; English
renders Western digits. **One digit set per screen, never mixed** —
`AppDigits.localize`. Digit order is never reversed; only progress and sequence
*direction* mirror in RTL ([W3C alreq](https://www.w3.org/TR/alreq/), CLDR 49,
Apple RTL).

### Surfaces

Shadows for elevation, borders for structure. `AppDesign.lift` is always the
ambient + contact pair, tinted toward the warm ground, never a single flat
shadow and never a coloured glow.

## 10. Measured compliance

Checked with grep + `flutter analyze` after the last change:

| Check | Command | Result |
|---|---|---|
| Type sizes only in tokens | `grep -rn "fontSize:" lib/ui \| grep -v theme/tokens.dart` | **0** |
| No off-grid spacing literals | spacing grep (§4) | **0** |
| Text below 11 sp | `fontSize: (7\|8\|9\|10)` | **0** |
| Raw low-alpha state colours | `withValues(alpha: 0.0[5-9]\|0.1[0-9])` | **0** |
| Analyzer | `flutter analyze lib` | clean for `lib/ui` |

After editing, always re-run all five. Two warnings in `lib/main.dart`
(`unused_field _recordingTimer`, `_recordingElapsed`) are pre-existing and
outside this folder.

## 11. Components

- `AppGoldButton` — one per surface, the committing action. Disabled ink is
  `muted`, never white-on-tonal.
- `AppQuietButton` — secondary tonal; tint at `selected` opacity.
- `AppIconButton` / `_BarAction` — 48 dp, tooltip, `Semantics(button:)`,
  `AppFocusRing`. An action that opens a panel reports `hint`, not `toggled`.
- `AppPressable` — press scale + keyboard activation + inset focus ring.
- `AppFocusRing` — the only focus indicator; wraps `InkWell` controls.
- `AppDialog` / `AppFloatingModal` — the only modal shells. Titles are
  `Semantics(header: true)`; entrance is `AppMotion.base` `emphasized`;
  reduce-motion collapses it to zero; close is 48 dp.
- `ReaderBanner` — the only notice surface.

## 12. Review checklist

- [ ] Every target ≥ 48 dp, every text ≥ 11 sp
- [ ] Sizes come from `AppType`; spacing/radii from `AppSpace` / `AppRadius`
- [ ] State colours come from `AppStateLayer`
- [ ] Duration via `AppMotion.resolve`, curve from the table
- [ ] Focus ring present on every new `InkWell` / `GestureDetector` control
- [ ] Nested surface radii are concentric: `outer − padding`
- [ ] Icon sizes come from `AppSize.icon*`; icon-side padding is one step less
- [ ] `…` not `...`; tabular figures on any value that changes
- [ ] One digit set per screen (`AppDigits.localize`)
- [ ] No `AnimatedPositioned`, no per-frame `setState`, painter `repaint:` used
- [ ] Works RTL and LTR; no tracking on Arabic; long English names ellipsize
- [ ] `Semantics` label / `toggled` / `hint` / `liveRegion` where the visual is ambiguous
- [ ] `dart format lib/ui`, `flutter analyze lib` pass

## 13. Known limits

- Nothing in this folder has been visually verified. The ramp, spacing and
  motion are reviewed by rule and by analyzer, not by eye.
- `lib/mushaf/` owns page layout and paint; its frame cost is out of scope here.
- The compact diagnostic grid in `error_detail_dialog` still carries paired
  `isCompact ? a : b` spacing and icon values that predate the scale. They are
  deliberate density adjustments inside one dense grid, not drift — retune them
  only with the grid visible on a narrow device.
- Language switching, the web shell and global shortcuts live in `lib/core`
  and `lib/main.dart`; they cannot be fixed from `lib/ui`.
