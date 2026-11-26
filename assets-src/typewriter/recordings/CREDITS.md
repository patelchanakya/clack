# Typewriter recordings

Source: BigSoundBank (https://bigsoundbank.com), recorded by Joseph Sardin.
Machine: Hermes Precisa 305.
License: BigSoundBank royalty-free licence (CC0 1.0 / public-domain dedication):
commercial use and redistribution inside apps allowed, attribution not required.
Suggested credit (optional, appreciated): "Additional sounds: Joseph SARDIN - BigSoundBank.com"
Licence page: https://bigsoundbank.com/licenses.html

| File | BigSoundBank page |
|---|---|
| 1065.flac | https://bigsoundbank.com/typewriter-s1065.html |
| 2835.flac | https://bigsoundbank.com/typewriter-2-s2835.html |
| 2836.flac | https://bigsoundbank.com/typewriter-3-s2836.html |
| 2837.flac | https://bigsoundbank.com/typewriter-4-s2837.html |
| 2839.flac | https://bigsoundbank.com/typewriter-6-s2839.html |
| 2842.flac | https://bigsoundbank.com/typewriter-key-s2842.html |
| 2843.flac | https://bigsoundbank.com/typewriter-space-s2843.html |
| 2844.flac | https://bigsoundbank.com/typewriter-bell-s2844.html |
| 2845.flac | https://bigsoundbank.com/typewriter-bell-s2845.html |

The app's samples are cut from these by `../build_sounds.py`; which recording and
timestamp each sample came from is in `sample-manifest.json`.

## Rebuilding the app's sound set

```bash
python3 build_sounds.py recordings ../../Clack/Shared/Resources
```
Raw cuts, no voicing (preferred on the phone over the voiced variants that were tried).
Return = carriage only; the bell is a separate sample the keyboard rings near column 60.
