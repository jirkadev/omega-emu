# omega-emu (codename Omega)

Free, unofficial Sega emulator for iPhone and iPad, in the spirit of Delta.
Pitch: `~/Downloads/sega_ios_ipados_pitch.pdf`. Build and test commands: `README.md`.

## Decisions
- Free for now; maybe Patreon-like support later. Genesis Plus GX forbids commercial
  use, so ask its authors before adding donations or paid perks.
- The user installs an unsigned IPA (`scripts/make-ipa.sh`) and signs it on the iPad
  with their own signer. Don't set a signing team in the project.
- Don't use "Sega" in the app name or icon.

## Layout
- `App/`: SwiftUI library and player, Metal video, audio, touch and controller input
- `Packages/OmegaKit/`: `CLibretro` (C libretro host), `EmulatorKit` (Swift wrapper)
- `Cores/Genesis-Plus-GX`: git submodule; `Cores/scripts/` builds and embeds it
- `omega-emu.xcodeproj`: hand-written; files added under `App/` are picked up automatically

## Status (2026-12-28)
- One Mac test passes (core loads, renders a test ROM). iOS build and IPA succeed.
- Never run on a device: audio, input, saves and UI are untested.

## Next
1. Play-test on the iPad and fix what it shows
2. Save states and resume
3. Touch layouts per system and orientation (controls can cover the picture)
4. Saturn and Dreamcast speed test without JIT
5. Box art, zip import, favorites, licenses screen
