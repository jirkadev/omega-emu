# omega-emu (codename Omega)

A free, unofficial emulator frontend for Sega systems on iPhone and iPad.
Not affiliated with or endorsed by Sega.

## Build
    git submodule update --init
    open omega-emu.xcodeproj        # pick your team under Signing & Capabilities

To keep your signing settings out of git, create `Local.xcconfig`:

    DEVELOPMENT_TEAM = XXXXXXXXXX
    BUNDLE_ID = your.bundle.id

## Install on a connected iPad
    scripts/install-ipad.sh     # signed build over USB (team from Local.xcconfig)

## Unsigned IPA
    scripts/make-ipa.sh         # writes build/omega-emu-v<version>-<dd.mm.yyyy>-<hh.mm>.ipa (plus .zip)

## Test
    Cores/scripts/build-core.sh macosx
    cd Packages/OmegaKit && swift test

## Games
No games or BIOS files are included. Use files you are legally entitled to use.

## License
The code in this repository is under the MIT License (`LICENSE`).

That does not cover the emulator core. Genesis Plus GX keeps its own license,
which forbids selling it or using it in any commercial product or activity
(`Cores/Genesis-Plus-GX/LICENSE.txt`). This applies to any build of the app that
includes the core. `libretro.h` carries its own MIT notice.

## Next
- Play-test on a device (video, audio, touch, controller, battery saves)
- Save states, layouts per system, ROM header detection, licenses screen
- Performance spike for Saturn and Dreamcast without JIT
- Mega-CD (needs user-supplied BIOS) and 32X (needs PicoDrive)
