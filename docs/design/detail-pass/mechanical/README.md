# Mechanical detail pass (2026-11-26)

Goal: give Mechanical the "it's actually real" treatment from the owner's typewriter concept,
where the parts under each key move with it.

`before.png` / `after.png` / `before-after.png` are the keyboard in Settings search on an
iPhone 17 Pro simulator (light mode). `after-zoom.png` vs `before-zoom.png` show the top-left keys at full
resolution. `typing.mp4` is a 30 fps capture of typing "clack keys" with off-centre space presses.

## Gaps in the old Mechanical keyboard

1. Caps floated on bare glass: no switch, plate, case or anything under them.
2. A press only swapped two images. Nothing moved, overshot or settled.
3. Wide keys were the same image stretched, with no stabilisers.
4. Every cream cap was identical: same colour, same angle, no homing bumps.
5. Legends were flat ink with a highlight. No dye-sub character.
6. No case parts: badge, screws, seam or lock lights. Caps lock had no indicator.
7. The 16° camera hides everything under a cap, so switches could not have shown anyway.

## What was added

The camera is now 32° for Mechanical, so the front of each switch shows below its cap. Every
part is a separate Blender render (`assets-src/mechanical/render_keys.py`), moved by Core
Animation in `Clack/ClackKit/MechanicalRig.swift`.

| Flag (`MechanicalDetail`) | Detail |
|---|---|
| `switches` | Alps-style switch housing under every cap. A blue slider tab rides down a slot in its face, shown only through the slot. A steel click leaf is riveted beside the slot and flicks as the tab trips it on the way down, with a softer tick on the way up. The cap's shadow lands on the switch and the glass. |
| `stabilizers` | Shift, delete, space, return and the 123 key get stabiliser inserts with white sliders, plus a steel wire whose legs shorten as it rotates and whose bar rests on the glass in front. An off-centre press tilts the cap toward the finger, then the wire levels it within 0.1 s. |
| `motion` | Bottom-out: the cap reaches full travel on touch-down, squashes a hair further, then rebounds. Release springs past rest and settles. The plate flexes, dipping neighbouring switches by up to 0.6 pt, more for a larger (harder) touch. The cap's shadow tightens while pressed. |
| `caseRail` | Platinum case rail above the top row: a CLACK badge, Phillips screws at each end, the seam where the case halves meet, and three lock lights. The caps lock LED lights green with a glow when caps lock is on (`after-capslock-snapshot.png`). |
| `capCharacter` | Cream caps come in four slightly different stages of yellowing. Each cap sits at a hair of rotation (≤0.26°) and offset (≤0.15 pt). F and J have moulded homing bars. All seeded, so it looks the same every launch. |
| `legendInk` | Dye-sublimated legends: faint bleed and a grain mask, so the ink reads as soaked into the plastic. |
| `dust` | Dust specks and a few lint fibres on the glass between switches. They adapt to light and dark mode. |

The legend is also foreshortened to match the cap top at 32°. Switch housings show through the gaps
when a neighbour is pressed, because rows are layered front to back.

### Stripping back

Remove flags from `MechanicalDetail.enabled` in `MechanicalRig.swift` (default `.all`). In
debug builds, test without rebuilding: launch the app with `-clackMechDetail switches,motion`
(or `all` / `none`) using `simctl launch --terminate-running-process`, then kill the keyboard
process. The flag set is read once per keyboard launch.

- `stripped-none.png`: every flag off. Caps float on the glass with a ground-only shadow.
- `stripped-switches-stabilizers-motion.png`: just the moving parts.

## Considered and skipped

- **Full plate or case under the keys.** The theme contract says never paint an opaque background over the system glass, so the case is only a rail. Rubber-feet shadows went with it, since there's no case bottom to cast them.
- **Live 3D or per-frame rendering.** Not allowed in the extension. Every moving part is a pre-rendered sprite moved by a transform.
- **Many-frame sprite animation per press (flip-book).** Its memory scales with frames × colours, and a stretched wide key would smear the switch. Separate parts moved by transforms use less memory and stay exact.
- **A visible stem between cap and housing.** At any camera angle that keeps the caps readable, the cap hides the stem. The slider tab in the housing slot is the stand-in, and the colored part you see travel.
- **Spherical dish.** 1985 Alps-era caps were cylindrical; the dish is now deeper (0.085) so the light catches it.
- **Per-key legend texture variation, wear and shine on common keys.** These need per-key legend images (memory). Left for later.
- **Animated LED fade on num/scroll lock.** iOS has no num or scroll lock, so those two stay dark.

## Verification

Simulator: a dedicated slimmed iPhone 17 Pro sim (`Clack Mech Detail`), Debug build with
`CLACK_PERF_FLAG=CLACK_PERF`, 37 scripted presses per pass, same script for both builds.

| | press (`CLACKPERF down`) median | release median | footprint (fresh / after typing) |
|---|---|---|---|
| Baseline `8bd2712` | 0.34, 0.36, 0.39, 0.42 ms | 0.29–0.47 ms | 59 / 64 MB |
| This branch, all detail | 0.32, 0.34 ms | 0.25, 0.33 ms | 62 / 67 MB |
| This branch, `none` | n/a | n/a | 59 MB |

- The press path costs the same as before. Animations are prebuilt at layout, and the parts are plain layers (no views, no drawing, no backing stores).
- Memory is +3 MB on the simulator, whose ~59 MB floor is mostly simulator overhead. Mechanical caps now need one decoded render each instead of four. Parts keep only their resampled images, and the wire legs are fill-colour layers. Real-device memory is still unmeasured (planned in ship-check Task 13).
- Tests: 39 pass (`xcodebuild test -scheme ClackKit`), including 7 new ones in `MechanicalRigTests`: flags, slot geometry, every part bundled, rigs only for Mechanical, caps lock LED, and press moving the cap.
- Checked in light and dark mode, on the Shelf specimen, and stripped back with each flag set.

## Rebuilding the art

```
cd assets-src/mechanical
/Applications/Blender.app/Contents/MacOS/Blender -b -P render_keys.py -- /tmp/mk 256
python3 composite_parts.py /tmp/mk /tmp/mk_final && python3 crop.py /tmp/mk_final
cp /tmp/mk_final/key_sq_*_up*.png /tmp/mk_final/mk_*.png ../../Clack/ClackKit/Resources/
```

`MK_ONLY=<substring>` renders one part. Geometry constants in `render_keys.py` are mirrored in
`MechGeo` (`MechanicalRig.swift`). Change both together.
