# tinsel_mt32: Roland MT-32 emulation for Godot (GDExtension)

A thin Godot wrapper (`TinselMt32Device`) around Munt's libmt32emu. It validates and loads the
player's own ROM files, accepts MIDI messages and renders audio. Game-specific driver behaviour
(start-up SysEx, controller filtering) is in GDScript: `engine/audio/mt32_driver.gd`,
`engine/audio/mt32_synth.gd`; see `docs/MT32_DRIVER.md`.

## API (`TinselMt32Device`, a `RefCounted`)

| Method | Returns |
|---|---|
| `load_roms(control_path, pcm_path)` | `{ok, code, error, control{id,description,sha1}, pcm{...}, machine}`. Codes: `file_not_found`, `file_not_loaded`, `not_a_rom` (checksum not recognised), `wrong_kind` (swapped files), `roms_not_pairable`, `ok`. Works without a synth; never throws. |
| `open(sample_rate)` | `{ok, code, error, rate}`; fails with `missing_roms` until `load_roms` succeeded. 0 = Munt's native rate. |
| `play_msg(packed)`, `play_sysex(bytes)` | Queue MIDI. Harmless when closed. |
| `render(frames)` | `PackedVector2Array` (silence when closed). |
| `close()`, `is_open()`, `get_output_rate()`, `set_output_gain(g)`, `get_last_error()` | |
| static `get_library_version()`, `get_extension_version()` | |

## Building

Requirements: CMake 3.21+, git, a C++17 compiler (MSVC 2022 or GCC/Clang). No scons needed.

```
bash extension/fetch_deps.sh                     # clones pinned Munt + godot-cpp into extension/third_party
cmake -S extension -B build -A x64 -DGODOTCPP_TARGET=template_release     # Windows (MSVC)
cmake -S extension -B build -DCMAKE_BUILD_TYPE=Release                    # Linux
cmake --build build --config Release --parallel
```

The library lands in `addons/tinsel_mt32/bin/` (`libtinsel_mt32.windows.template_release.x86_64.dll`,
`libtinsel_mt32.linux.template_release.x86_64.so`) and is picked up through
`addons/tinsel_mt32/tinsel_mt32.gdextension`. GitHub Actions (`.github/workflows/build-mt32-extension.yml`)
builds both on every change to `extension/`; download the artifact and drop the files into
`addons/tinsel_mt32/bin/`. The first build of godot-cpp takes several minutes.

Without the library file Godot logs one "can't open dynamic library" error at start-up; the game still
runs and the MT-32 option is simply unavailable (the F1 overlay says why).

## Using it with ROMs

Put `MT32_CONTROL.ROM` and `MT32_PCM.ROM` (any letter case) in `data/`, `data/ROMs/`, next to the
exe or in a `ROMs` folder there, or pass `--mt32-roms=<folder>`. Munt identifies them by checksum;
MT-32 and CM-32L sets are both recognised, other files are refused with a clear message.
