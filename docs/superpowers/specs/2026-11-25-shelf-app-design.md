# Clack companion app: "The Shelf" — Design

Date: 2026-11-25. Status: direction approved by the owner ("lock it in") after reviewing the mockup.
Visual reference (source of truth for the look): `docs/design/shelf-mockup.html`. It is self-contained
and uses the real key renders and recordings. Open it in a browser.

## Intent and why

Clack's companion app today is a typewriter-styled setup flow and a page of paper to type on. It
is styled as the typewriter, so it will stop fitting once Mechanical and later themes arrive, and
it gives no reason to come back after setup.

The owner wants one strong physical idea for the whole app, the way a VHS app would be a rack of
cassettes. It should make Clack fun and useful, scale to new keyboards aimed at different markets,
and support selling those keyboards. Interest in Clack came from organic social posts, so the
app should produce things people want to post.

The idea: **every keyboard is a real object on a lit shelf.** The keyboard you use sits out in
the light. Keyboards you don't own are sealed boxes. New themes arrive as new boxes. Buying
feels like collecting. A sheet of **Paper** is where you type and then share what you typed,
with the sound.

## Goals

- One app identity that fits every current and future theme. The app chrome is neutral (plaster
  wall, oak shelf, brass name plates, spotlights, a serif for names). Each theme brings its own
  personality through its objects, fonts and sounds.
- First open is an unboxing: the user hears and presses real keys before setup.
- Setup keeps today's working logic (live detection of keyboard added / Full Access, then the
  globe step), restyled in the shelf's materials.
- Home is the Shelf: the active keyboard, sealed boxes (store), an "in the workshop" box (more
  coming), and the Paper tab with a strike counter.
- Each keyboard has a detail view styled as a museum label: provenance of the sound, what it does
  (e.g. bell at column 60), and the user's strike count.
- A sealed box is the paywall: hear it muffled, then "Break the seal".
- Paper: type a note with the real Clack keyboard and send it as a short video clip with the
  real key sounds, or as an image of the page, marked "Typed on Clack · No. 01".

## Non-goals

- No store backend. Themes stay bundled in the binary; a sealed box is a bundled theme behind the
  subscription.
- No new keyboard features (autocorrect, languages, iPad) as part of this work.
- No accounts or cloud sync.

## Anti-goals (failure even if it works)

- Looks like a generic settings app or a template paywall. Every screen must read as physical
  objects under light, at the quality of the mockup.
- The app's key objects feel slower or cheaper than the keyboard: a tap on a key in the app must
  sound and animate on touch-down with no perceptible lag, same as the extension.
- Anything typed leaves the device or is stored by the extension. The strike counter counts
  presses only, never characters. Paper content stays local until the user sends it.
- The app and keyboard disagree about what's unlocked or which theme is active.

## Constraints

- Existing rules in `README.md` → "Decisions (keep these)" still hold for the extension: themes
  never paint a background, Apple-matching height, strike on touch-down, no image work on the
  press path, memory budget (< 30 MB resident target).
- Writing to the App Group from the extension only works with Full Access. Strike counting and
  "which theme is active" written by the extension therefore need Full Access; without it the
  counter simply doesn't advance.
- iOS 17 deployment target, iPhone only, portrait. Native Swift/SwiftUI, XcodeGen.
- Paywall is Superwall (README "Next" item 2). Purchase state is mirrored to the App Group so the
  extension can gate themes offline (from the v1 spec).
- Only one theme (Typewriter) exists today. Mechanical (v1.1) is designed (retro cream caps,
  clicky) but not rendered.
- The v1 spec targeted App Review submission on Thursday 2026-11-26.

## Approaches

Considered for the app's identity:

1. **The Shelf (chosen).** Keyboards as objects on lit shelves; unowned ones as sealed boxes.
   Scales to any number of themes and any market, makes the store part of the home screen, and
   gives the paywall a physical form (breaking a seal). Cost: needs a sealed-box asset per theme
   and a "specimen" render of each keyboard for the shelf.
2. **The Desk.** Top-down desk with the active keyboard beside a sheet of paper; others in
   drawers. Keeps today's paper screen, but the store is hidden in drawers and it scales worse
   past a handful of themes. Rejected.
3. **Keep the per-theme look** (the app dresses as whichever theme is active). No new concept
   needed, but the app has no identity of its own and the store has no natural place. Rejected.

## Decided (by the owner)

- Direction: The Shelf, as shown in `docs/design/shelf-mockup.html` (7 screens: unbox, out of the
  box, two switches, shelf, picked up, sealed box, paper).

## Builder's calls (made in the mockup; the owner can override)

- **Palette and type:** plaster `#ede8e0`/`#e6e0d6`, ink `#1a1917`, oak `#c79f6e`→`#93693a`,
  brass `#d9bf86`→`#a98a4c`, kraft `#c9a678`→`#b38c5c`, red `#9d1c1f`, cream `#f1ead8`. Dark stage
  `#1c1a17` for unbox and paywall. Serif for names and headlines (New York on iOS), SF for UI, SF
  Mono for small labels. A theme's own font only appears on its own Paper and keys.
- **Numbering:** each keyboard has a catalogue number (No. 01 Typewriter, No. 02 Mechanical).
- **Shelf specimens are live.** On Home and the detail view, tapping a key on the displayed
  keyboard plays its sound and press animation. This is a display object, not a text input, so it
  doesn't break the "app never embeds a copy of the keyboard" rule. The rule's purpose is that the
  user always types on the real extension, and Paper still uses the real system keyboard. To do
  this, the app target needs the theme images and `SoundEngine` (currently extension-only), shared
  without pulling in the input code.
- **Strike counter:** the extension increments a per-theme counter in the App Group, batched (not
  per key write), and the app shows it as a mechanical odometer.
- **Muffled preview on the sealed box:** the same recordings, low-pass filtered at playback.
- **Paper clip export:** the app records key timings from its own text view while the user types
  on Clack (it can't hear the extension's audio), then rebuilds the audio from the theme's samples
  and renders a short portrait video of the page being typed. "Page" export is a still image.
- **Paywall:** built as a Superwall surface so copy and offer change without a release. Price comes
  from StoreKit, never typed into the copy.
- **The app picks the active keyboard; the extension only reads it.** Choosing an object on the
  Shelf writes the active theme to the App Group, and no theme switcher is added to the keyboard.
  Without Full Access the extension can't read the App Group, so it shows the default theme.
  The app says so plainly on the detail view ("Other keyboards need Full Access") and links to
  Settings. Strike counting also needs Full Access.
- **Lapse or refund:** the app re-checks entitlements on launch and on foreground and mirrors the
  result. The extension reads the mirror each time it loads, so a lapsed user falls back to the
  free theme the next time the keyboard opens. Paper starts stamping again. No grace period beyond
  what StoreKit and Superwall already apply.
- **Sound on silent:** keys pressed inside the app (unboxing, shelf specimens, clip preview) play
  with the ringer switch on silent (`.playback`, mixing with other audio). The user is pressing keys
  on purpose, like an instrument app. The keyboard extension keeps `.ambient` and respects the switch.
- **Free tier assumed in the mockup:** Typewriter free, everything else Pro. Pro also removes the
  "Typed on Clack" stamp. Not decided; see Open.

- **Scope (2026-11-25):** the Shelf replaces the current app now. Build it in full; no phasing
  against the date.
- **Free vs Pro:** Typewriter is free. **Mechanical is built as part of this work** (Blender
  renders, recordings, multi-theme support in the extension) so the first sealed box opens into a
  real keyboard. Pro unlocks every theme and removes the Paper stamp.
- **"In the workshop" box:** shown. The builder keeps its wording to "more keyboards are coming"
  and names no unbuilt theme or feature, to limit App Review (2.3) risk. The paywall copy promises
  only shipped themes plus future ones while subscribed.
- **Paper video export:** included in this release, along with page-as-image.

## Open (the owner's)

- Final app name (the old spec lists it as open). The build uses "Clack" everywhere through one
  constant, so a rename is a single change plus re-rendered box art.

## Left to the builder

- How the shelf specimen and sealed-box art are produced (Blender renders via the existing
  pipeline are expected; the mockup's CSS boxes are placeholders for the look, not final assets).
- Animations for lifting the lid, keys rising, an object coming forward, and the seal breaking,
  within the mockup's tone (springy, physical, short).
- Dark-mode treatment of the plaster screens.
- Code structure, persistence, and how theme metadata (number, name, placard facts, assets) is
  described so a new theme is data plus assets.
- Tests: counter batching, unlock-state mirroring, export timing reconstruction.
