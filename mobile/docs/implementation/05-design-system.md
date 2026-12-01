# 05 · Design system and theme

The UX track designs the screens. This track decides how the look is **implemented** so that it stays consistent with the box and is
cheap to test.

## Package: `swarmbox_ui`

```
swarmbox_ui/lib/
├── tokens/        # generated: colors per theme, spacing, radii, durations, elevations
├── theme/         # ThemeData builders (Material 3) + ThemeExtensions
├── typography/    # text styles: UI (system font) and mono (JetBrains Mono)
├── components/    # SbAgentTile, SbStateDot, SbApprovalCard, SbQuestionCard, SbComposer, SbHoldToTalk, SbToast, SbDiffView …
├── icons/         # agent icons (generic glyphs, no vendor logos), state icons
└── motion/        # standard curves and durations, reduced-motion aware helpers
```

## Tokens from the box, not copied by hand

The box has five palettes (Catppuccin Mocha by default, SwarmBox Purple Glow, Tokyo Night, Nord, Rosé Pine) in
`container/web/herdr/themes.mjs`, and the purple glow is documented in `docs/theme.md`. A generator (`mobile/scripts/gen_tokens.dart`) reads
an exported JSON of those themes (one `node -e` export script, run in CI) and writes `tokens/palettes.g.dart`. CI fails if the generated
file differs, so a palette change in the Web Studio reaches the app in the same PR.

Each palette maps to **semantic roles**, never raw colors in widgets:

| Role | Example (purple glow) | Used for |
|---|---|---|
| `surface`, `surfaceRaised`, `band` | `#0c0b10`, …, `#27222f` | backgrounds, selected item |
| `text`, `textDim`, `separator` | `#d4d4d8`, `#a1a1aa`, `#52525b` | text hierarchy |
| `accent`, `accentStrong`, `cursor` | `#a78bfa`, `#6d28d9`, `#c4b5fd` | sysop identity, focus, selection |
| `stateIdle`, `stateWorking`, `stateBlocked`, `stateError` | gray, violet, amber `#fbbf24`, red `#ff6b78` | the OSC 7501 state dots |
| `success`, `warning`, `danger` | green `#4ade80`, amber, red | results, risk levels of held actions |
| `terminal.*` | the 16 ANSI colours + fg/bg/cursor/selection | the terminal view |

Implementation: `SbColors extends ThemeExtension<SbColors>` with `lerp` for animated theme switches; `ColorScheme` is derived from it so
Material widgets look right without per-widget overrides. A light variant per palette is derived for daylight readability (Catppuccin
Latte for Mocha; computed tints for the others, checked for contrast in tests, 06).

The theme follows the box (`theme` in the snapshot) by default, with a per-device override in settings.

## Typography

- UI: **Inter**, bundled, on every platform, as in the design, the Web Studio and the site (decided 2026-11-30; this said the platform
  font, SF Pro / Roboto, before). Sizes and weights from the design's TYPE table (`design/index.html`): Inter is what is said, mono is
  the chrome. Dynamic Type still applies: Flutter scales any font with the system setting.
- Mono: JetBrains Mono bundled, with Symbols Nerd Font as a fallback family for prompt glyphs; used in the terminal, commands inside
  approval cards, paths and branch names.
- All text scales with the system setting (`MediaQuery.textScaler`), tested up to 200 % (06). The terminal has its own zoom.

## Key components

| Component | Notes |
|---|---|
| `SbAgentTile` | agent glyph, tab name, folder/branch, state dot with a pulse only while `working` (disabled with reduced motion), last sysop step in this tab; gesture handling below |
| `SbApprovalCard` | full text of the held action in mono, risk level, countdown ring, **Allow** / **Cancel**; Allow is a hold or a step-up unlock, not a light tap |
| `SbQuestionCard` | options as buttons, a free answer field, the remaining time |
| `SbComposer` | goal input with the hold-to-talk button, send, stop while a goal runs |
| `SbStepLog` | the folded "Sysop · ▸ N actions" of the panel, expandable, each step linking to its tab |
| `SbDiffView` | unified diff with mono text, virtualized, horizontal scroll per hunk |

Widgetbook (`mobile/widgetbook/`) shows each component in every palette, light/dark, text scale 1.0 / 2.0, and LTR/RTL, and is the source
for golden tests.

## The double tap, implemented

> **Superseded (2026-11-30):** a tap now opens an agent and a long press offers "Point the sysop at it" first
> ([ux §4](../ux/README.md#4-navigation-and-gestures), [09-skeleton](09-skeleton.md) decision 38). Kept for the record.

The concept opens an agent with a **double tap**. Three implementation facts the UX track needs:

1. **Delay.** A widget with both `onTap` and `onDoubleTap` delays every single tap by `kDoubleTapTimeout` (300 ms). So the single tap
   should give **instant feedback** on `onTapDown` (highlight, select, show the preview strip) and commit on the timeout; the double tap
   then opens the detail with a shared-element (Hero) transition from the tile.
2. **Screen readers.** With VoiceOver and TalkBack, double tap is the system's "activate". Under `MediaQuery.accessibleNavigation`, the
   tile's activation opens the agent, and the secondary actions (preview, focus on desktop, ask the sysop about it) are
   `CustomSemanticsAction`s. The tile's label reads: name, agent, state, branch.
3. **Discoverability.** A visible affordance (chevron or "Open") on the tile and a long-press menu give the same entry for people who do
   not know the gesture. Both are cheap and covered by widget tests.

## Motion and haptics

Standard durations (100 / 200 / 300 ms), emphasized easing for the detail open, a light haptic on a state change of an agent you are
looking at, a heavier one when an approval appears. Everything respects "reduce motion" (`MediaQuery.disableAnimations`).
