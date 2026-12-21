# DW1Godot

<a href="https://recomplauncher.com"><picture><source media="(prefers-color-scheme: dark)" srcset="https://recomplauncher.com/assets/press/launcher/badge-light.svg"><img alt="Get it on RecompLauncher" src="https://recomplauncher.com/assets/press/launcher/badge-dark.svg" height="48"></picture></a>

A re-implementation of the first point-and-click adventure game, **Discworld (1995)**, in the Godot engine.

Version 1.1.5, December 2026.

Copyright (C) 2026 RentedRubbery. Licensed under GPL-3.0-or-later; see [LICENSE](LICENSE) and [NOTICE](NOTICE).

This is an unofficial fan project. It is in no way affiliated with or endorsed by the rights holders.

As this is a re-implementation, **no game files are distributed**. You must supply your own copy of Discworld 1.

## AI usage declaration

AI was used largely to move the game into the Godot engine. Everything done by AI was verified by humans, and the game was tested by humans.

## Adding your game files

Put your Discworld 1 files in `DW1Godot/data`. The game loads as soon as it can read them. Only the `DISCWLD` folder is needed, so your `data` folder should look like this:

```
data/
  DISCWLD/
<<<<<<< HEAD
	INDEX
	RINCEROO.SCN
	...
=======
    INDEX
    ACT1.SCN
    ACT2.SCN
    ...
>>>>>>> 12940fa82a4a83cc9cbdc2cda7bceadd5afa879f
```

(Other files from the original disc, such as `DISC.EXE` or `DRIVERS`, are not needed.)

## Linux

1. Download `DW1Godot-v<version>-linux-x86_64.tar.gz` and unpack it: `tar -xzf DW1Godot-v*-linux-x86_64.tar.gz`
2. Put your `DISCWLD` folder inside `DW1Godot/data` (letter case does not matter: `discwld` works too).
3. Run `./DW1Godot.x86_64` (if it won't start, run `chmod +x DW1Godot.x86_64` once).

Keep `libtinsel_mt32.linux.template_release.x86_64.so` next to the program; it is the MT-32 emulator. The "Microsoft GS Wavetable Synth" music option is Windows-only and does not appear on Linux. You need a normal desktop with working graphics and audio drivers.

## Which version?

This re-implementation needs the **Discworld 1 CD v2** files. These are packaged as `.SCN` files.

If your copy uses `.GRA` files, it is Discworld 1 CD v1, which is not currently compatible with this re-implementation.

Still unsure? Look inside your `DISCWLD` folder:

- If you see `RINCEROO.SCN`, `ALSHOP.SCN` and `BARBER.SCN`, you have the right files.
- If you see `RINCEROO.GRA`, `ALSHOP.GRA` or `BARBER.GRA`, you have the v1 files, which are not verified with this release.

The game has been verified against the English release (the `INDEX` file dated 7 May 1995). Other releases may not work.

## Saving

This re-implementation has an autosave feature, but saving manually is still recommended. While the game is saving, a small white Luggage walks in the bottom-left corner of the screen. You can turn autosave off in the Subtitles menu page.

- Saves are in `DW1Godot/data/save`.
- Configuration files are in `DW1Godot/data/user`.
- Started from RecompLauncher, both go in `recompdata/save` and `recompdata/user` inside the game's folder instead, and the log is `recompdata/logs/godot.log`. Saves from an earlier non-launcher install are not copied over; copy `data/save` across by hand if you want them.

## Music

You can pick the music renderer from the Sound page of the menu. If you want MT-32 music, supply your own `MT32_CONTROL.ROM` and `MT32_PCM.ROM` (they are not included). You can also add your own `.sf2` SoundFont. Put these in the `data` folder.

## Known limitations

- **Windows and Linux (64-bit x86) only.** There is no macOS build. The Linux build is newer and has had less testing than the Windows one.
- **English release only is verified** (the `INDEX` file dated 7 May 1995). Other releases may not work, or may run with the fixes and additions switched off.
- **Discworld 1 CD v1 (`.GRA` files) is not supported.**
- **MT-32 music needs your own ROMs.** Without them, use another music renderer from the Sound page.
- **The program is not code-signed.** Windows SmartScreen may warn you the first time you run it: choose "More info", then "Run anyway". Some antivirus tools can also flag unsigned programs they haven't seen before. If you'd rather not trust the download, the full source is in this repository and you can build it yourself (see below).

## What's new

This re-implementation contains various fixes to sprites, audio and speech files, as well as some quality-of-life additions. If the reworks are not to your taste, please note that ScummVM runs the original game faithfully, with its own selection of fixes.

### Fixes and additions

- Added Recomp Achievements (1.1.0): when the game is started from RecompLauncher it reports 20 achievements to the launcher. Nothing changes when it is started any other way. The list is in `achievements/`.
- Added a "Shape" option to the Display page (1.1.0): "4:3 (original)" stretches the picture the way the original looked on a 4:3 monitor.
- Esc now skips the opening logos straight to the title (1.1.0).
- Added support for RecompLauncher (1.0.1).
- Fixed an issue where Rincewind would appear over sprites when using items.
- Fixed an issue where the sprite for soap bubbles would incorrectly play in the corner of the screen when cleaning the bumper bar.
- Fixed an issue where Rincewind would clear a cobweb from the Dark Woods after it was already cleared.
- Fixed an issue where the Bouncer's sprite from the Broken Drum would cycle incorrectly when seeing the bogeyman.
- Fixed an issue where Rincewind would be above the floor when entering the Broken Drum cellar.
- Fixed an issue where Rincewind's subtitles would be incorrectly coloured in several scenes.
- Fixed an issue where two different silhouettes would appear when Rincewind peels it from the Shade's wall.
- Fixed an issue where a sprite would disappear when hanging the painting in the Broken Drum.
- Fixed an issue where the Receptionist sprite would change incorrectly and say a line twice.
- Fixed an issue where two sprites of the drinks behind the barman in the Broken Drum would appear.
- Fixed several audio issues where sound effects would cut off early.
- Fixed an issue where Rincewind could walk through the gate at Lady Ramkin's manor if it wasn't open.
- Fixed an issue where the game would not correctly lock controls when Rincewind is taking a nail from Lady Ramkin's Dragon Cage.
- Fixed an issue where the opening and closing sounds for the door to Rincewind's room were swapped.
- Fixed an issue where the Lecturer of Ancient Runes would use the wrong voice line.
- Fixed a graphical issue in the Barber shop where a piece of the apparatus was missing and a black bar showed instead.
- Changed the opacity of the smoke in the Alchemist shop to reveal art that was never seen before.
- Fixed a layering issue in Nanny Ogg's house when Rincewind is following the wool.
- Fixed an issue where Rincewind's speech would get cut off early at the Gorge.
- Made slight changes to certain items to make them easier to see in the world, with less pixel hunting.
- Re-enabled a special easter egg during the finale.
- Added an autosave feature.
- Changed some buttons to be more in line with current games.
- Added controller input. Controls are shown in the Controls menu.
- Improved the ending credits.
- Made changes to some sequences to make them slightly shorter.

## Controls

The original game used F1 for its menu. This has been changed to **Escape**. You can now pause during cutscenes and dialogue, so you don't miss anything if you need to look away.

During dialogue and cutscenes, you can right-click to skip to the end of the scene.

Everything else remains the same as the original game:

- Single click: move to / go through a door
- Double click: use
- Right click: look

## Building from source

You only need this if you want to build DW1Godot yourself. Players can use the release zip.

1. Install [Godot](https://godotengine.org/) 4.7 (the project was made with 4.7.2). The standard build is enough; no C# is used.
2. Get the MT-32 extension library, either:
   - from the **Actions** tab on GitHub (the "build-mt32-extension" workflow builds Windows and Linux libraries; download the artifact), or
   - build it yourself: `bash extension/fetch_deps.sh`, then `cmake -S extension -B build -A x64 -DGODOTCPP_TARGET=template_release` and `cmake --build build --config Release --parallel` (CMake 3.21+ and a C++17 compiler; see `extension/README.md`).

   Put the library in `addons/tinsel_mt32/bin/`. Without it the game still runs; only the MT-32 option is unavailable.
3. Put your own game files in `data/` (see above), then open the project in Godot and press Play.
4. To make a release package, install the Godot export templates and run, on Windows, `make_release.ps1 -Godot "path\to\Godot.exe"` (it writes `build\DW1Godot-v<version>-windows-x64.zip`), or, on Linux, `./make_release.sh /path/to/godot` (it writes `build/DW1Godot-v<version>-linux-x86_64.tar.gz`). Both refuse to finish if any game data ended up in the package. The "Build Linux release" workflow on GitHub (Actions tab, "Run workflow") makes the Linux package for you.

The `docs` folder holds notes on how the engine works, and `tests` holds the headless tests (`godot --headless --path . -s tests/<name>.gd`).

## Credits

- Sir Terry Pratchett, for the Discworld.
- Perfect Entertainment, Teeny Weeny Games and Psygnosis, for the original game.
- [ScummVM](https://www.scummvm.org/), whose Tinsel engine source this work was checked against.
- [Munt](https://github.com/munt/munt) (Dean Beeler, Jerome Fisher, Sergey V. Mikayev and contributors), for MT-32 emulation.
- [Godot](https://godotengine.org/): Juan Linietsky, Ariel Manzur and Godot contributors.
- RentedRubbery and Claude (Anthropic).

See [NOTICE](NOTICE) for the full list and licences.
