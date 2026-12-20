# Third-party code used by the MT-32 extension

| Component | Version (pinned in `fetch_deps.sh`) | License | How it is used |
|---|---|---|---|
| [Munt / libmt32emu](https://github.com/munt/munt) | tag `libmt32emu_2_8_6`, commit `91d2205e` | LGPL-2.1-or-later | Statically linked into `libtinsel_mt32.*.dll/.so`. Source is fetched from upstream at build time; this repository does not modify it. |
| [godot-cpp](https://github.com/godotengine/godot-cpp) | tag `godot-4.5-stable`, commit `e83fd090` | MIT | GDExtension C++ bindings. |

LGPL note: because Munt is statically linked, anyone who receives the extension binary can rebuild it
with a modified Munt using the build files in this directory (`fetch_deps.sh`, `CMakeLists.txt`) and
the GitHub workflow. The license texts are copied next to the binary into `addons/tinsel_mt32/licenses/`.

**ROMs.** The extension does not contain, download or generate Roland ROM data. The player supplies
`MT32_CONTROL.ROM` and `MT32_PCM.ROM` from their own hardware or licensed copies.
