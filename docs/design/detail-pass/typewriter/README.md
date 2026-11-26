# Typewriter detail pass (2026-11-26)

Screens are keyboard crops from the iPhone 17 Pro simulator (402 pt wide, @3x).

| File | What it shows |
|---|---|
| `before-light.png`, `before-dark.png` | The theme before this pass |
| `before-press-g.png`, `before-press-space.png` | Before, key held |
| `after-light.png`, `after-dark.png` | After, at rest |
| `after-dark-press-g.png` | After, dark glass, `g` held (parts lifted to read on dark, like the typebars) |
| `after-press-g-right.png` | `g` held, finger on its right side: key tips right, rim glint rotates, collar rides down its lever, crank turns, the `g` typebar hangs part-way up |
| `after-press-space-left.png` | Space held at its left end: the left bracket drops further than the right, so the bar rocks |
| `after-press-delete.png` | Delete held: its own lever and edge crank |
| `after-shift-basket-up.png` | Shift on: the basket (segment, felt rest, bars) lifted off the cranks, capitals |
| `after-numbers-page.png` | Numbers page with its own linkage |
| `after-carriage-col.png` | Carriage scale stepped along under the pointer |
| `after-bell-ring-frames.png` | Six frames of the margin bell at column 60: hammer strikes, dome shakes, sound rings spread |
| `after-return-frames.png` | Four frames of return: lever swings, carriage glides from column 30 back to the 0 stop |

## Gaps found before

1. Key levers were static lines drawn in Core Graphics; nothing moved but the cap and a typebar.
2. No bellcranks, pivots or return springs.
3. 22 identical bars shared by 26+ keys, in a flat row with no segment and no rest.
4. Every key identical: no tilt, a static rim, pristine glass.
5. The space bar floated on nothing.
6. Shift changed only the legends.
7. Delete and return had no linkage of their own.
8. The bell at column 60 was sound only, and silent without Full Access.
9. No carriage, scale, ribbon or printing point.
10. Bare plate: no screws or rivets.
11. Release was a 70 ms fade, with no spring.

## Added (each a switch in `TypewriterDetails`, `Clack/ClackKit/TypewriterRig.swift`)

Moving mechanism:
- `levers`: a steel wire from each key back to its own typebar. The key end dips 3.4 pt on press and springs back with overshoot.
- `collars`: a clevis collar on each lever where it clears the row in front. It rides down the lever with the key.
- `bellcranks`: a crank at the back of each lever, rocking 0.34 rad on its rivet and springing back.
- `springs`: a return spring under each letter, compressing on the stroke and wobbling back.
- `typebars`: 26 bars, one per key, assigned to the nearest free bar so levers run nearly straight. The bar swings to the printing point, rebounds, and hangs part-way up while the key is held. On release it drops onto the felt rest and bounces.
- `segment`: slotted segment blocks along the fan, a felt rest under the type heads, and rivets at the segment ends.
- `basketShift`: shift lifts the whole basket 3.2 pt (3.6 pt for caps lock) on a spring.
- `spaceBrackets`: two hooked steel brackets under the space bar. Both drop on press, and the end nearer the finger drops further, so the bar rocks.
- `functionLevers`: shift and delete each have a lever and crank at the board's edge.
- `returnLever`: the carriage-return lever swings, and the line-space ratchet turns one tooth.
- `carriage`: a nickel scale with margin stops. It steps one column left per character, glides home on return, and locks just past the right margin.
- `escapement`: an escapement wheel that ticks one tooth per character (backwards on delete).
- `ribbon`: a two-tone ribbon, type guide, and the ribbon vibrator, which pops up on every strike.
- `bell`: the margin bell rings visibly at column 60, with or without Full Access: the hammer strikes, the dome shakes, and two sound rings spread.

Fine detail:
- `keyTilt`: the key tips toward where the finger lands (perspective rotation up to about 15°). Pills rock less.
- `rimGlint`: a highlight on the chrome rim that rotates round and dims as the key goes down.
- `keyVariation`: each round key sits a little differently (turn up to about 1.3°, offset up to 0.3 pt, rim brightness). The seed comes from position, so it is stable between launches.
- `dust`: four dust and hairline-wear variants on the glass tops, randomly rotated per key.
- `contactShadow`: a tight shadow under each key that pulls in and darkens on press.
- `releaseBounce`: the key springs back past rest and settles (CASpringAnimation).
- `plateHardware`: slotted screws at the plate corners.

New Blender parts: `assets-src/typewriter/render_parts.py` (16 parts, same camera tilt, lights and pixel density as the keys, three-pass shadows through `assets-src/composite.py`). Output is in `Clack/ClackKit/Resources/tw_*.png` (116 KB total).

To strip back, edit one line: `static var details: TypewriterDetails = .all` (for example `.all.subtracting([.dust, .keyTilt])`).

## Shared-code footprint (for merging)

- New `KeyboardRig` protocol (in `TypewriterRig.swift`). `KeyboardView` owns at most one rig: it installs it per theme and calls `layout`, `show`, `press`, `release`, `setDark`, `setShift`, `setCarriage` and `ringBell`. The old plate levers and bars are hidden only when the rig draws its own. Any theme can supply a rig.
- `KeyboardEngine`: `column` calls `view.setCarriage(column:)` in a `didSet`, and the bell branch calls `view.ringBell()`. That is two lines.
- `KeyView`, `KeyRenderer` and `ThemeSpec` are unchanged. The rig works on keys through `layer.sublayerTransform` and an extra sublayer, never `frame`.

## Measurements

Perf: same simulator ("Clack TW Detail", slimmed, iOS 27.2). The build uses `CLACK_PERF_FLAG=CLACK_PERF`; each run is 81 taps across every letter row plus space, typed into Safari's address bar.

| Build | median down | p90 down | median up |
|---|---|---|---|
| baseline (`8bd2712`) | 0.24–0.25 ms | 0.28–0.36 ms | 0.23–0.24 ms |
| this pass | 0.34–0.35 ms | 0.44–0.52 ms | 0.32–0.33 ms |

- The rig adds about 0.1 ms per touch-down: animations are added, nothing is drawn.
- First press after launch: 1.35 ms.
- One run in five showed a single 60–75 ms down. It did not reproduce in the next four runs (324 presses), and the rig's own timer never exceeded 0.5 ms. This needs re-checking on device.

Memory (`footprint`, keyboard process after typing): baseline 24 MB, this pass 24 MB (peak 24–28 MB). The simulator figure includes simulator overhead; check on device before shipping.

Tests: 5 new tests in `ClackKitTests/TypewriterRigTests.swift`. They check that every part is bundled, that every letter drives its own bar on every page, the nearest-free bar assignment, that Mechanical has no rig, and that the detail flags default to everything on.

## Considered, skipped

- Worn legends on the most-used letters: this needs a change to the shared legend renderer. The dust overlay gives some of the look without touching it.
- A platen with the typed line visible: there's no room in a 225 pt panel, and it would draw typed text.
- Ribbon spools turning: they would be 2–3 pt at this scale.
- A tilt-driven glint (CoreMotion): battery cost and a sensor permission in an extension.
- A lever comb rail between rows: it would draw horizontal lines across the whole board and clutter it.
- A wire from the return key: it crowded the right edge; return gets the carriage-return lever and ratchet instead.
- Typebar motion blur, and a caps-lock indicator lever.
- Numbers and symbols pages: 25 keys share 26 bars, so some punctuation levers fan diagonally. Real segment linkages fan too; this is left as is.
