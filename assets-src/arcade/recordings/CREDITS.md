# Arcade recordings

Source: Freesound (https://freesound.org). Each file is the sound's HQ preview (MP3, 128 kbps)
from cdn.freesound.org; Freesound's original WAV/FLAC downloads need an account.
License: every sound below is CC0 1.0 (public domain), checked on each sound's own page
(2026-11-25): commercial use and redistribution inside apps allowed, attribution not required.
Licence: https://creativecommons.org/publicdomain/zero/1.0/
Suggested credit (optional): "Additional sounds from Freesound.org by Sadiquecat, portwain,
Bicko, iut_Paris8, bassmosphere and kyles (CC0)"

| File | Author | Freesound page |
|---|---|---|
| 737421-sadiquecat-arcade-button-presses.mp3 | Sadiquecat | https://freesound.org/people/Sadiquecat/sounds/737421/ |
| 261178-portwain-cabinet-buttons.mp3 | portwain | https://freesound.org/people/portwain/sounds/261178/ |
| 428640-iut-paris8-arcade-stick.mp3 | iut_Paris8 | https://freesound.org/people/iut_Paris8/sounds/428640/ |
| 131306-bicko-bigmack-microswitch.mp3 | Bicko | https://freesound.org/people/Bicko/sounds/131306/ |
| 384700-bassmosphere-quarter-inserted.mp3 | bassmosphere | https://freesound.org/people/bassmosphere/sounds/384700/ |
| 637369-kyles-coin-in-jukebox-slot.mp3 | kyles | https://freesound.org/people/kyles/sounds/637369/ |

- 737421: a small arcade button pressed and released about 30 times, close-miked in a quiet
  room (Zoom H5 + Rode NT5, 48 kHz mono, trimmed and +9 dB). The main source.
- 261178: A fighting-game cabinet's buttons and joystick played in a real arcade (Bradford, UK),
  44.1 kHz stereo; fast play with room noise and joystick rattle mixed in.
- 428640: arcade stick buttons and stick while playing, 48 kHz mono, with amplification,
  levelling and reverb added by the author.
- 131306: one press of an AAC "BIGmack" switch (a large button on a microswitch), 44.1 kHz mono.
- 384700: a quarter inserted into a coin slot and dropping into the coin return, 44.1 kHz stereo.
- 637369: a coin put into a jukebox slot and falling through the mech, 48 kHz mono.

## How the app's samples are made

`../build_sounds.py` cuts them (which recording and timestamp each sample came from is in
`sample-manifest.json`): letters are single arcade-button presses from 737421 (press only, no
release), shift/delete are further presses pitched down 1–2 semitones, space is the large
microswitch button (131306), return is the coin dropping into a slot (637369). 261178, 428640
and 384700 are kept as alternates and are not used yet.

```bash
python3 -I assets-src/arcade/build_sounds.py assets-src/arcade/recordings Clack/ClackKit/Resources
```
