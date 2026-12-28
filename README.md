# omega-emu (codename Omega)

A free, unofficial emulator frontend for Sega systems on iPhone and iPad.
Not affiliated with or endorsed by Sega.

## Build
    git submodule update --init
    open omega-emu.xcodeproj        # pick your team under Signing & Capabilities

To keep your signing settings out of git, create `Local.xcconfig`:

    DEVELOPMENT_TEAM = XXXXXXXXXX
    BUNDLE_ID = your.bundle.id

## Unsigned IPA
    scripts/make-ipa.sh         # writes build/omega-emu.ipa

## Test
    Cores/scripts/build-core.sh macosx
    cd Packages/OmegaKit && swift test

## License constraint
Genesis Plus GX forbids sale and use in any commercial product or activity
(`Cores/Genesis-Plus-GX/LICENSE.txt`). Ask its authors before adding donations
or paid perks. The app must reproduce the license text; it is bundled as a
resource but there is no screen that shows it yet.

## Next
- Play-test on a device (video, audio, touch, controller, battery saves)
- Save states, zip import, layouts per system, licenses screen
- Performance spike for Saturn and Dreamcast without JIT
- Mega-CD (needs user-supplied BIOS) and 32X (needs PicoDrive)
