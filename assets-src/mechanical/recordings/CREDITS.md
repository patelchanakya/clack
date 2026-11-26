# Mechanical recordings

Source: BigSoundBank (https://bigsoundbank.com), recorded by Joseph Sardin.
Device: desktop computer keyboard (studio, SoundDevices MixPre-3 + Rode NT5, 48 kHz / 24-bit).
License: CC0 1.0 (public domain), royalty-free: commercial use and redistribution inside apps
allowed, attribution not required. Licence page: https://bigsoundbank.com/licenses.html
Suggested credit (optional): "Additional sounds: Joseph SARDIN - BigSoundBank.com"

| File | BigSoundBank page |
|---|---|
| 1734.flac | https://bigsoundbank.com/quick-keyboard-s1734.html |
| 1733.flac | https://bigsoundbank.com/slow-keyboard-s1733.html |

BigSoundBank has no clicky mechanical-switch recordings; these desktop-keyboard strokes were
chosen with the owner (2026-11-25). Space, shift, delete and return are darker strokes pitched
down 1-4 semitones and low-passed, as larger keys on stabilisers sound.

The app's samples are cut by `../build_sounds.py`; which recording and timestamp each sample
came from is in `sample-manifest.json`.

```bash
python3 assets-src/mechanical/build_sounds.py assets-src/mechanical/recordings Clack/ClackKit/Resources
```
