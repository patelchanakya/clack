# Clack — handoff (2026-11-25)

## Goal
Replace Clack's companion app with **The Shelf** (keyboards as objects on lit shelves; sealed boxes are the store; Paper is the share loop) and ship the **Mechanical** theme so the first sealed box opens into a real keyboard.

- Design (approved): `docs/superpowers/specs/2026-11-25-shelf-app-design.md`
- Plan (13 tasks): `docs/superpowers/plans/2026-11-25-shelf-app.md`
- Visual source of truth: `docs/design/shelf-mockup.html` (rebuild with `python3 assets-src/design/build_mockup.py`)
- Ledger with every ruling, measurement and fix: `/Users/cp/clack/.superpowers/sdd/2026-11-25-shelf-app/progress.md` (git-ignored, lives only in the main checkout; read it first)

Work is on git branch **`shelf`** (`main` = baseline snapshot `29a69bc`). Nothing pushed. Owner rule: never push unless asked; commit messages end with a 1–2 line outcome summary, no attribution lines.

## Current progress
Tasks 1–9 complete and committed (`29a69bc..fddac8e`); Task 10 partial (`705639e`). 32 unit tests green.

| # | Task | State |
|---|---|---|
| 1 | ClackKit framework + ClackKitTests | done |
| 2 | Themes as data (`ThemeSpec`, `KeyRenderer`), `SoundEngine(theme:mode:)` | done |
| 3 | `ClackStore` (chosen theme, Pro mirror, strike buckets), `StrikeCounter` | done |
| 4 | Extension reads theme, counts strikes | done |
| 5 | Mechanical renders (`assets-src/mechanical/render_keys.py`) + sounds (BigSoundBank CC0 s1734/s1733) | done |
| 6 | Mechanical keyboard in extension (square caps, no typebars/bell, own row spacing) | done |
| 7 | Shelf materials: box/lid/workshop/ledge renders (`assets-src/shelf/`), `ShelfStyle.swift`, `Odometer` | done |
| 8 | `SpecimenKeysView` (ClackKit) + unboxing onboarding (`App/Onboarding/`) | done |
| 9 | `ShelfHome`, `SpecimenDetail`, `ShelfModel`, `ShelfCopy` | done |
| 10 | Sealed-box paywall (Superwall) | **partial**: `ClackStore.apply(entitlements:)` + tests; `SealedBoxScreen` UI done; `App/Paywall/Purchases.swift` is a no-op stub |
| 11 | Paper typing capture (`TypingTape`) | not started; `App/Paper/PaperScreen.swift` is a stub |
| 12 | Paper export (clip with sound, page image) | not started |
| 13 | Ship check + final whole-branch review | not started |

Superwall: app created 2026-11-26 — project 45220 "Clack", app id 61012, bundle `com.callingmoonshots.clack`, public key `pk__-ZVRoR7X41DV31VFopHe`. No entitlement, products, paywall or campaign yet. **No App Store Connect app record exists**; the owner must create it in Apple's web UI (needs final app name).

**Pricing decided (owner, 2026-11-25): $24.99/yr and $4.99/wk** at launch; A/B testing comes later.
**Storefront pricing (owner):** US and Canada at the same number: US$24.99 / CA$24.99 yearly, US$4.99 / CA$4.99 weekly (do not let Apple's equalization raise Canada). Every other storefront uses Apple's local equivalent of the US price.
**Decline offer (researched 2026-11-25, awaiting owner OK):** on `paywall_decline` only, once per person for life (user attribute), skip anyone who already used an intro offer. Product `clack_pro_yearly_welcome` in the same subscription group, list $24.99/yr, intro offer pay-up-front 1 year at $14.99 (40% off; Adapty median decline discount is 38%, and ≤30–60% off keeps ~70–90% of full-price 6-month revenue). Copy: "Keep the clack. Your first year of Pro for $14.99", "then $24.99/yr, cancel anytime". No countdown, no "gone forever" (an app was rejected under 5.6 for that, Nov 2024). Ship it in the reviewed build, don't switch it on remotely after approval. A/B alternative: a $24.99/yr product with a 7-day free trial. Judge by revenue per viewer after trials and refunds. Sources: superwall.com/blog/17-revenue-boost-with-transaction-abandon-paywalls-a-case-study, adapty.io/blog/paywall-optimization-tests, developer.apple.com/forums/thread/768912. Unverified: whether promotional offers now reach never-subscribed users (check in sandbox).

Research behind the prices (research 2026-11-25, US App Store listings):
- Comparable keyboard apps: Mechanical Keyboard RGB Keys $3.99/wk, $22.99/yr, $34.99 lifetime; True Clicky $13.49/yr; Facemoji $4.99/wk (3-day trial); Kika $7.99/wk, $59.99/yr; Fonts Keyboard $19.99–29.99/yr. Klack (Mac) $4.99 one-time.
- Benchmarks (Adapty): US median $6.99/wk, $39.99/yr; 79% of trials are 1–3 days; lifetime ≈1.3× annual, adding it lifts revenue 10–15%. Weekly-with-trial has the highest 12-month LTV but 5.5% one-year retention vs 19.9% for annual.
- Options to test on Superwall: **A (recommended launch)** $19.99/yr with 3-day trial pre-selected + $3.99/wk no trial; **B** $4.99/wk with 3-day trial + $29.99/yr anchor; **C** $14.99/yr no trial + $29.99 lifetime. Judge by revenue per install at day 30–60, refund rate, and keyboard-still-enabled rate.

## What worked
- Build/test: `cd Clack && xcodegen generate && xcodebuild test -project Clack.xcodeproj -scheme ClackKit -destination 'platform=iOS Simulator,id=10A49524-5257-4018-A5D8-AC1C173EB1F7' -derivedDataPath build` (wrapper: `.superpowers/sdd/test.sh`). Simulator "Clack iPhone 17 Pro" is slimmed, has Clack added and Full Access on.
- Debug launch args (Debug only): `-clackDebugPro YES -clackDebugTheme mechanical`.
- Driving the sim: `axe tap -x <pt> -y <pt> --udid <UDID>`; screenshots via the iOS Simulator tool. After reinstall iOS may switch to Apple's keyboard — tap the globe (42, 834).
- Perf check: build with `CLACK_PERF_FLAG=CLACK_PERF`, read `CLACKPERF down` lines. Baseline ~0.46 ms median, current ~0.49 ms.
- Simulator footprint is ~59 MB for both baseline and new build (simulator overhead) — real memory must be measured on device (Task 13).
- Asset pipeline: Blender headless + `assets-src/composite.py`; shelf PNGs live in `Clack/App/Resources` (app only); load them with `rendered("name")` (loose PNGs, not an asset catalog).

## What didn't work (don't repeat)
- Connecting many `AVAudioPlayerNode`s straight to an `AVAudioUnitEQ` (single input bus) → crash "player started when in a disconnected state". Players go through a submixer first.
- Boolean modifiers in Blender leave an empty material slot → caps rendered white. `materials.clear()` before assigning.
- Mechanical key renders at exposure 0 blow out; shadow passes must stay at exposure 0 while the object pass uses `EXPOSURE`.
- SwiftUI reuses a `UIViewRepresentable` across theme changes → wrong keys shown. Specimens need `.id(theme)`.
- `Image("name")` doesn't find loose PNGs; the baked ledge wall-shadow was a hard band (plank-only + SwiftUI shadow instead); box shadows needed edge feathering (`assets-src/shelf/feather.py`).
- BigSoundBank has no clicky mechanical recordings; WAV downloads are gated (`UPLOAD/flac/<n>.flac` works).

## Next steps (each is its own session)
1. **Paywall (Task 10)** — after pricing is decided: add SuperwallKit (SPM, app target only), configure with the key above in `ClackApp.init`, implement `Purchases` (present placement `sealed_box`, restore, subscription status → `ClackStore.shared.apply(entitlements:)` on launch/foreground), StoreKit config file for sim testing, build the paywall surface with the superwall-framework skill. Ask the owner before creating the entitlement/products/paywall/campaign and before any App Store Connect change.
2. **Paper (Tasks 11–12)** — `TypingTape` (ClackKit/Paper) with the plan's tests, `PaperScreen` (theme paper font, stamp unless Pro, Send disabled on empty), `ClipAudioRenderer` (offline AVAudioEngine) + `ClipVideoRenderer` (AVAssetWriter 1080×1920) + page image, share sheet.
3. **Ship check (Task 13)** — merge the above into `shelf`, full test run, device run (memory < 30 MB per theme), README/privacy updates, then the final whole-branch review per the executing-plans skill.
