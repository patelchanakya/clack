# Cash Register recordings

Source: BigSoundBank (https://bigsoundbank.com), recorded by Joseph Sardin.
License: CC0 1.0 (public domain), royalty-free: commercial use and redistribution inside apps
allowed, attribution not required. Licence page: https://bigsoundbank.com/licenses.html
(each page below reads "CC0 (public domain): Free and royalty-free"; checked 2026-11-25).
Suggested credit (optional): "Additional sounds: Joseph SARDIN - BigSoundBank.com"

| File | BigSoundBank page | Used for |
|---|---|---|
| 0794.flac | https://bigsoundbank.com/small-ratchet-s0794.html | key presses (pawl clicks) |
| 0795.flac | https://bigsoundbank.com/large-ratchet-s0795.html | space (crank sweep), return clunk |
| 1824.flac | https://bigsoundbank.com/ratchet-tensioner-s1824.html | shift latch click |
| 3607.flac | https://bigsoundbank.com/lord-of-the-rings-pinball-flipper-without-glass-6-hits-s3607.html | delete (clear-key clunk) |
| 2531.flac | https://bigsoundbank.com/counter-bell-3-s2531.html | return bell |
| 1499.flac | https://bigsoundbank.com/wooden-drawer-opening-s1499.html | return drawer slide |

(0794 and 0795 were distributed as AIFF and are stored here re-encoded losslessly to FLAC.)

**These are placeholders.** BigSoundBank has no recording of an antique cash register (only
modern scanner beeps and supermarket ambience). The best real recordings found are CC0 on
Freesound, which needs a login to download (not done):

- https://freesound.org/s/452573/ — kyles, "cash register old antique press buttons mechanical mechanism" (CC0, 33 s; has some room echo)
- https://freesound.org/s/452572/ — kyles, "cash register old antique open close drawer with bell ring" (CC0, 2:37)
- https://freesound.org/s/584168/ — clubmydia+, "Old cash register open and close with a bing" (CC0)
- https://freesound.org/s/527439/ — bruno.auzet, "cash register.wav" (CC0)

Not usable: the kjackson "Antique Cash Register" pack (CC BY-NC 3.0), Wikimedia "WWS Cashregister"
files (CC BY 4.0).

The app's samples are cut by `../build_sounds.py`; which recording and timestamp each sample
came from is in `sample-manifest.json`.

```bash
python3 assets-src/cash_register/build_sounds.py assets-src/cash_register/recordings Clack/ClackKit/Resources
```
