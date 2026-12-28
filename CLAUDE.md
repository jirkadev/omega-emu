# omega-emu (codename Omega)

Free, unofficial Sega emulator for iPhone and iPad, in the spirit of Delta.
Build and test commands: `README.md`.

## Decisions
- Free and non-commercial: the Genesis Plus GX license forbids commercial use.
- Code is MIT licensed; cores keep their own licenses.
- Keep signing settings out of the project (use `Local.xcconfig`).
  `scripts/make-ipa.sh` builds an unsigned IPA.
- Don't use "Sega" in the app name or icon.
- Never commit without the owner's approval. Show what would be committed and wait for a yes
  ("c" means commit). This holds for every commit, each time.

## Layout
- `App/`: SwiftUI library and player, Metal video, audio, touch and controller input
- `Packages/OmegaKit/`: `CLibretro` (C libretro host), `EmulatorKit` (Swift wrapper)
- `Cores/Genesis-Plus-GX`: git submodule; `Cores/scripts/` builds and embeds it
- `omega-emu.xcodeproj`: hand-written; files added under `App/` are picked up automatically

## Status (2026-12-28)
- One Mac test passes (core loads, renders a test ROM). iOS build and IPA succeed.
- Runs on an iPad (sideloaded): import (files and zip) and playing a game work.
  Audio, touch/controller input, saves and layouts still need checking.
- Import uses a copy-mode document picker; `Info-Extra.plist` exposes `Documents/Roms` in Files.
- `scripts/install-ipad.sh` builds, installs and launches a signed build over USB.

## Next
1. Play-test on the iPad and fix what it shows
2. Save states and resume
3. Touch layouts per system and orientation (controls can cover the picture)
4. Saturn and Dreamcast speed test without JIT
5. Detect the system from the ROM header (not just the extension)
6. Box art, favorites, licenses screen
