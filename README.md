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

```sh
./bin/build
./bin/test
./bin/install
```
