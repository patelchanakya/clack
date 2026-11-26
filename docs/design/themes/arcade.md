# Arcade — theme design notes (No. 04, prototype)

An original 80s/90s arcade control panel, seen from the player's side: translucent
push-buttons sunk into a laminated deck under a sheet of scratched plexi, a T-molded edge,
carriage bolts, and a credit counter that ticks up as you type. No specific cabinet, game,
brand or character is referenced; the artwork, colours and labels are generic.

Catalogue number 4 (Cash Register, built in parallel, takes 3). Not free.

## What a player sees

| Part | Real thing | In Clack |
|---|---|---|
| Letter buttons | 30 mm concave translucent plunger in a matching opaque bezel | Blender render per colour, up and down, row-coded: row 1 blue, row 2 yellow, row 3 green |
| Modifiers (shift, 123/ABC, globe) | Convex white plunger, black bezel | Convex render |
| Delete | Red button | Convex red plunger, chrome bezel |
| Space | Long bar button | Concave white plunger, chrome bezel, stretched through its centre column into a bar |
| Return | Illuminated "start" button | Amber plunger, chrome bezel, stretched pill; flashes on press; optional slow idle pulse ("attract") |
| LED | Lamp/LED inside the translucent plunger | Light-only render of the lit plunger (up and down), tinted per cap, fades out over 0.45 s after release |
| Light bleed | Glow spilling onto the panel around a lit button | Radial glow sprite under the button, tinted, fades with the LED |
| Plunger travel | Plunger drops ~4 mm into the bezel; bezel never moves | Down render: plunger lower, bezel identical, plunger shadow inside the bezel shrinks |
| Microswitch | Lever microswitch under each button, clicks when the plunger stem hits it | "Inspection window" cut-away below each button: the switch body, its steel lever and the plunger stem; on press the stem drops and the lever snaps flat |
| Deck | Printed artwork laminate on MDF | Generated original artwork (indigo base, neon speed stripes, starburst dots, halftone), printed-panel matte |
| Plexi | 3 mm clear acrylic over the laminate | Overlay: hairline scratches that sparkle where they cross the reflection band, broad window reflection, faint edge haze |
| Edge | T-molding along the panel edge | 9-slice render of ribbed black T-molding with a rounded corner |
| Bolts | Domed carriage bolt heads through the deck | Chrome dome sprites at fixed spots along the edges |
| Wear | Worn rings around the most-used buttons | Scuff ring sprite per key, random rotation and strength |
| Credit counter | Coin door + LED credit display | Coin door sprite with a lit red slot, 7-segment red LED digits (unlit segments ghosted), ticks per key strike |
| Per-button variance | Hand-assembled panels are never perfect | Legend rotation ±1.6°, offset ±0.4 pt, LED peak 0.82–1.0, wear strength |

## Layering (back to front)

1. System keyboard glass (never painted over outside the deck).
2. Deck: laminate → plexi overlay → T-molding frame → bolts (one static `ArcadePanelView`).
3. Per-key under-layers in the same panel view: light bleed (pooled), microswitch window.
4. Keys (`KeyView`): cap image → LED glow → printed legend → window glint.
5. Credit strip (coin door + digits) on the deck above row 1, ring-wear sprites over the bezels.

The deck is an object, not a background: it is inset 3 pt from the panel edges with rounded
corners, so the system glass still frames it in light and dark mode. Turning the `deck` flag
off drops back to the house rule (objects only on the glass).

## Detail flags

`ArcadeDetail` (ClackKit/ArcadePanel.swift) is an option set; everything is on by default.
Debug builds can switch any off with a launch argument, e.g.
`-clackArcadeOff plexi,bolts,attract` (comma list of the names below), stored in the App
Group so the extension sees it.

`deck`, `plexi`, `tmolding`, `bolts`, `led`, `bleed`, `microswitch`, `wear`, `variance`,
`credits`, `startFlash`, `attract`.

## Motion

- Press is instant (images swap with actions disabled), like every Clack theme.
- LED: peak on press; on release the glow image swaps to the "up" lit image and fades to 0
  over 0.45 s (ease-out). The light bleed follows the same curve.
- Microswitch: on press the window shows the actuated switch (stem down, lever flat, pin in);
  on release it snaps back.
- Start: on press the LED flashes three times (0.36 s) then fades. With `attract` the start
  LED pulses slowly when idle, capped at 12 fps so the render server is not woken at 60.
- Credits: each strike adds 1; only the digit images that changed are swapped.

## Performance contract

Nothing on the press path decodes, scales or allocates images. All tints, radial glows,
digits and resampled sprites are built once per layout and cached. Per press: a few
`UIImageView.image` swaps, alpha changes and at most two Core Animation animations.

Memory: arcade sources render at 64 px/unit (vs 120 for the older themes; on a 3x phone the
face is ~110 px, so 128 px source faces still oversample). Deck art is 2x (880 x 480) and
scaled by the GPU. Budget estimate: sources ~5 MB, per-size caches ~6 MB, deck ~3.5 MB.

## Sound

Arcade microswitch clicks, CC0, cut by `assets-src/arcade/build_sounds.py`; sources and
licences in `assets-src/arcade/recordings/CREDITS.md`.

## Out of scope / needed for the Shelf

- Box art (sealed box, lid label, specimen photo) — needs a render of a short button row on a
  deck offcut, a lid label "No. 04 Arcade", and the placard copy below.
- Specimen detail copy (proposal): "An after-school control panel,\nbuttons and all."
- Joystick-style space (nudge a stick left/right) — stubbed; the bar button ships first.
