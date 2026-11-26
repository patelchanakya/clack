# Themed Keyboards for iOS — Design (v1)

Date: 2026-11-25. Target: submit to App Review Thursday 2026-11-26 morning, live Friday 2026-11-27.

## Intent and why

An iOS custom keyboard app that replaces the system keyboard with photoreal, tactile themes, each with matching sounds and haptics. v1 ships two themes: a vintage **Typewriter** and a **Mechanical** keyboard. Visual bar: the owner's reference image — round black typewriter keys with chrome rims and cream legends, a red delete key, typebar mechanism visible behind the keys, soft studio lighting on a light-grey plate.

Why: organic social posts about the concept got real interest. The owner wants to ship fast and test a paid product (IAP or subscription). It's a fun app; quality is the product, so nothing ships that looks cheap. Priority order: (1) the keyboard works flawlessly as a daily driver, (2) it looks and sounds premium, (3) monetization.

## Goals

- A keyboard extension a person can type on all day: letters, numbers, symbols, shift/caps lock, delete with hold-to-repeat, space, return, globe (next keyboard), auto-capitalization at sentence start, double-space inserts ". ".
- Two themes that look photoreal at @3x on current iPhones, in light and dark system appearance.
- Per-key sound with zero perceptible latency, distinct sounds for space, return, delete. Haptic tap on each press.
- Companion app: setup walkthrough (add keyboard, enable Full Access, why it's needed), theme picker with a live typing preview, sound/haptics toggles and volume.
- Passes App Review on the first try.

## Non-goals (v1)

- Autocorrect, predictive text, swipe typing, dictation (system mic key is shown by iOS itself).
- Languages other than English QWERTY.
- iPad layouts (app runs on iPad in iPhone compatibility; keyboard not optimized).
- Theme store backend; themes are bundled in the binary.
- Mechanical theme in v1 (moves to v1.1).

## Anti-goals (failure even if it works)

- Any visible lag between touch and sound/visual press.
- The keyboard crashing or getting killed for memory (users silently fall back to the system keyboard and never return).
- Keys that look like flat app UI rather than physical objects.
- Collecting or transmitting anything typed. Full Access is used only for sound/haptics and shared settings; the privacy policy says so.

## Constraints

- Keyboard extensions have a memory ceiling of roughly 50–70 MB. All assets must be loaded lazily per active theme and sized to stay well under it (target < 30 MB resident).
- Custom audio and haptics require "Allow Full Access" (`RequestsOpenAccess = YES`). Without it, the keyboard must still work fully, silently, with a banner pointing to the app.
- No live 3D in the extension. All realism comes from pre-rendered images.
- Tooling on this Mac: Xcode 27.2 (iOS 27.2 SDK/simulator), Blender 5.2.1 (headless via `/Applications/Blender.app/Contents/MacOS/Blender -b -P`), XcodeGen. No ElevenLabs key configured.
- Simulators must be slimmed with simslim (`--except store`) before booting.

## Approaches considered

1. **Scripted Blender renders — chosen.** Model one key per theme, render via script, layer in the app. Photoreal, consistent across every key, fits the memory cap, and the pipeline is reused for every future theme sold. Cost: ~half a day of asset work.
2. AI-generated images sliced into keys. Fastest to a first look, but 40+ keys never match in lighting/perspective, legends warp, any change means regenerating. Rejected: fails consistency and repeatability.
3. Drawn in code (gradients/shadows). Tiny and crisp, but reads as app UI, not a physical object. Rejected: fails the visual bar.

## Decided

### Stack
- Native Swift. Project generated with XcodeGen. Targets: `App` (SwiftUI companion), `KeyboardExtension` (UIInputViewController hosting a SwiftUI/Core Animation key grid), shared `ThemeKit` framework (theme model, layout engine, audio engine, settings).
- Settings shared through an App Group `UserDefaults`.
- Audio: `AVAudioEngine` with a pool of pre-loaded `AVAudioPCMBuffer`s per theme, multiple player nodes so fast typing overlaps instead of cutting off. Slight random pitch/volume variation and 3–5 sample variants per key class so it never sounds like a loop. Haptics: `UIImpactFeedbackGenerator`, prepared ahead.

### Asset pipeline (Blender, scripted, re-runnable)
- One `.blend` + Python render script per theme in `assets-src/<theme>/`.
- **Keys are rendered blank** (no legend), per width class (1u, 1.5u, 2u, space, return), in **up** and **pressed** states, with transparent background and baked contact shadow. Legends are drawn in-app on top of the blank cap with a print/inlay treatment (font + subtle inner shadow + texture multiply) so shift/caps, number pages, and future themes don't require re-rendering.
- Background plate per theme (typewriter: light-grey plate with typebar segment fan and wire key levers rising behind the rows, matching the reference; mechanical: case + plate).
- Output: PNG @3x (and @2x), compressed, into an asset catalog per theme.

### Themes
- **Typewriter:** round black keys, chrome rim, cream serif-ish legends, red-tinted delete key, wire key levers visible behind each key, typebar fan above. Pressed state: key drops and its lever drops with it.
- **Mechanical:** sculpted keycaps on a visible plate, light switch-housing peek between keys. Colorway and sound profile per the open question below.

### Sounds
- Recorded samples, not generated. Source: CC0 recordings (freesound.org) or a licensed pack; ElevenLabs only to fill a gap if a key class has no good sample. Each file trimmed to the transient, normalized, -1 dBFS peak, 44.1 kHz mono, < 150 ms.
- Classes per theme: key (3–5 variants), space, return (typewriter: carriage-return bell + ratchet), delete, shift.

### Layout
- Keyboard height ~ 290 pt on 6.1"–6.9" phones (taller than system to give the mechanism room), adapts on smaller phones.
- Touch targets use the full grid cell, not the visible keycap, so round typewriter keys don't cause misses.
- Key press shows the pressed render instantly on touch-down; character commits on touch-up (system behavior), sound plays on touch-down.

### Reference and appearance (builder's calls)
- Reference image: `assets-src/reference/typewriter-reference.webp`.
- One render set per theme. The theme supplies its own plate/background, so system light/dark does not change key renders; only the companion app follows system appearance. Keeps the memory budget single.

### Owner decisions (2026-11-25)
- **Date wins over scope.** v1 (Friday) ships the Typewriter theme only, fully polished. Mechanical ships as v1.1 days later via the same pipeline.
- **Superwall paywall ships in v1** with an auto-renewing subscription. Subscription products are created in App Store Connect and submitted with the binary. Purchase state is mirrored to the App Group so the extension can gate themes without network calls.
- **Mechanical theme (v1.1):** retro cream and grey keycaps in a 1980s style, crisp clicky switch sound.
- **Store prerequisites:** a paid Apple Developer account exists. The app name and a hosted privacy policy do not exist yet. The builder drafts the privacy policy (nothing typed leaves the device; Full Access is used only for sound, haptics and shared settings).

## Open (theirs)

- What is free and what is paid while only Typewriter ships.
- App name.
- Where the privacy policy is hosted.

## Left to the builder

- Exact Blender materials, lighting rig, and camera; matching the reference look.
- Code structure inside each target, the audio pool size, and image compression settings.
- Companion app visual design, within the premium tone of the themes.
- Test strategy: unit tests for the layout engine and text-input rules (auto-cap, double-space period, delete repeat); manual typing tests on simulator and device.
