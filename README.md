# Stickies

Desktop sticky notes for Omarchy that stay stuck on your laptop background, behind all other windows, and persist across restarts and shutdowns.

## Features

- **Stays on the background**: Runs on Wayland `wlr-layer-shell` (`LayerBottom`) so normal apps always overlay your notes, while empty desktop space stays click-through.
- **Peel-and-place animation**: Creating a new note peels the top sheet off a sticky note pad and attaches it to your cursor so you can stick it wherever you want.
- **Fixed size, movable, recolorable**: Drag any note by its top strip, type freely inside it, and switch between 6 sticky-note colors.
- **Persistent**: Automatically saves atomically to `~/.local/share/stickies/notes.json` and restores on boot via Hyprland autostart.

## Shortcuts

| Shortcut | Action |
| --- | --- |
| `Super + N` | Peel a new sticky note and place it on the desktop |
| `1` – `6` or Scroll (while placing) | Choose sticky note color before placing |
| `Left Click` (while placing) | Stick the note to the desktop |
| `Right Click` or `Esc` (while placing) | Cancel placing |
| `Ctrl + N` (when focused on a note) | Peel a new sticky note |
| `Ctrl + Shift + Z` (when focused on a note) | Undo last deleted note |

## Building & Installing

### Linux (Omarchy / Arch)

```sh
./bin/build
./bin/test
./bin/install
```

### macOS & Windows Executables (GitHub Actions)

Push this repository to GitHub (or tag a release like `v0.1.0`) to automatically build native executables via [`.github/workflows/release.yml`](.github/workflows/release.yml):

- **Windows**: `Stickies-windows-x64.zip` — unzip and run `Stickies.exe`. Click the system tray icon to peel a new sticky note.
- **macOS (Apple Silicon)**: `Stickies-macos-arm64.dmg` — drag `Stickies.app` to Applications. Click the menu bar icon to peel a new sticky note. (On first launch of an ad-hoc signed app, right-click `Stickies.app` → **Open**.)

### Building Locally on macOS or Windows

Install Qt 6 (with `QtQuick` and `QtQuickControls2`) and CMake, then run:

```sh
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build --parallel
```
