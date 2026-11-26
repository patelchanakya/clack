# Cash Register — No. 03 (design notes)

An original brass shop register, c. 1905. Not modelled on any maker's machine: no names,
plates or trademarks. The only lettering is the key legends and the flags.

## The object

Read top to bottom, as it sits in the 225 pt keyboard panel:

| Zone (402 pt phone) | What it is | What moves |
|---|---|---|
| 0–46 pt | **Display window**: a brass frame with egg-and-dart moulding, bevelled glass, dark felt behind. Eight enamel **flags** on rods stand in it. **Bell** (left end, behind a pierced brass guard) and **crank hub** (right end). | Typed key's flag pops up showing its letter, overshoots, settles; it drops when the next key lands. Return drops every flag. Bell hammer strikes on return. Crank arm turns a full revolution on space. |
| 46–56 pt | **Flag rods** below the sill, running down to a nickel **coupling shaft** behind row 1. | The active flag's rod slides up with it. |
| rows 1–4 | **Key bank**: one embossed brass rail per row (repeating rosette band between two beads, darker patina in the recesses, slotted screws at the ends). Each key: ivory celluloid face under a glass dome, knurled nickel bezel, on a nickel **plunger stem** that enters the rail through a brass grommet on a green **felt washer**. | Cap drops a full plunger travel (~6 pt on screen), its shadow pulls in tight, the nickel highlight slides; the upper stem slides into its sleeve and the felt washer squashes. |

Keys:
- Letters and numbers: ivory celluloid, black serif legends (Superclarendon). Two ivory stocks,
  fresh and yellowed, assigned per key so the bank looks used. Legends of the most-struck
  letters are a little worn; every legend sits a fraction of a degree off true, hand set.
- Delete: the red **clear** key (red celluloid, ivory legend). Clearing drops the standing flag.
- Shift / 123 / globe / return: black enamel caps, ivory legends.
- Shift **latches**: it stays down while shift is on (register keys stay down until the
  transaction ends). Caps lock slides a brass **lock dog** across its stem.
- Space: a long ivory bar on two plungers; turns the crank.
- Return: the **drawer release**: bell rings, hammer visible, every flag drops, the whole
  register jolts 1.5 pt as the drawer springs.

Touch targets stay the full grid cell (shared KeyboardView hit frames); nothing about the
mechanism changes where a key can be hit.

## Light and render contract

- Blender, Cycles, headless. Same framing as the other themes (face = 2 units, 0.8 unit
  margin) but the camera tilts **34°** (vs 16°) so the plunger stems show below the caps.
  Sources render at PPU 72 (the KeyRenderer resamples to screen; 72 px/unit is >1.3× what a
  440 pt phone needs at @3x) to keep decoded sources small.
- Keys, stems, flags, bell, crank, latch: area-light rig like the other themes, three-pass
  contact shadow (`assets-src/composite.py`), glint pass for the glass domes.
- Rails and window band are horizontally **tileable**: lit by sun lamps and a direction-only
  world so every column of pixels is lit the same; end caps render under the same lights.
- Never an opaque panel background: the brass rails and window are objects with their own
  edges and shadows; the system glass shows at the margins and in the seams between rails.

## Sound

Per key: a short ratchet clack. Space: a longer crank ratchet. Return: bell with the drawer
thump. Delete: a duller clunk. CC0 sources and cuts are logged in
`assets-src/cash_register/recordings/CREDITS.md`.

## Flags (every detail can be switched off)

`CashRegisterDetail` in ClackKit; all on by default. Debug override from the App Group key
`crDetailOff` (comma list), set by the app's `-clackCRDetailOff` launch argument.

| Flag | Detail |
|---|---|
| `window` | display window, flags, rods, shaft |
| `stems` | plunger stems, grommets, felt washers |
| `keyBank` | brass rails |
| `bell` | bell + hammer strike on return |
| `crank` | crank hub + revolution on space |
| `latch` | shift stays down, caps-lock dog |
| `wear` | aged ivory variant, worn legends, legend skew |
| `jolt` | drawer jolt on return |

## Out of scope here (needed later)

- Shelf box art (`assets-src/shelf/render_boxes.py` lid + side label for No. 03), shelf/detail
  specimen rows tuned for the register's taller keys, a Paper font choice review.
- Device memory measurement (simulator footprint is not meaningful, see HANDOFF).
