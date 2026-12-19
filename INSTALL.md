# Installing this Caelestia shell fork on another computer

This repository is a **QML-only fork** of [caelestia-shell](https://github.com/caelestia-dots/shell)
**v2.6.0** with three custom features:

1. **Window bend** — Caelestia popups (bar popouts, dashboard, launcher, OSD, media page, …)
   "cave" into the windows below: around the popup you get the same border ring as the outer
   screen edge, a gap showing the desktop wallpaper, the windows bent away around it with
   their focus-highlight border, and a soft glow along that focus edge.
2. **Standalone media page** — the dashboard's Media tab is now a separate top-left page,
   toggled by the media button on the (left) bar, a keybind, or IPC. It stays open until
   toggled off and collapses its lyrics / dodges the dashboard when both are open.
3. **Clock opens the dashboard** — clicking the bar clock opens the dashboard instead of
   the old popup menu.

Details of what changed and how to maintain the fork are in [`FORK.md`](FORK.md).

The fork is a **complete replacement for the stock shell QML**; the compiled C++ plugins
(`Caelestia.Blobs`, `Caelestia.Config`, …) are **not** forked and always come from the
installed `caelestia-shell` package. Install/activate this fork only on a computer where
`caelestia-shell` **2.6.0** is installed (if a newer release is installed, either rebase the
fork — see `FORK.md` — or use `--force`/manual steps).

## 0. Prerequisites

A working Caelestia setup on Arch Linux:

- Arch Linux with **Hyprland** (Lua config as deployed by Caelestia dots) and the Caelestia
  dotfiles installed: `paru -S caelestia-cli && caelestia install`
  (see [caelestia-dots/caelestia](https://github.com/caelestia-dots/caelestia)).
- **`caelestia-shell` 2.6.0** (the AUR package that installs the shell's compiled plugins and
  the stock shell at `/etc/xdg/quickshell/caelestia`), plus `quickshell-git` and Hyprland.
  Check with `pacman -Q caelestia-shell quickshell-git hyprland`.
- Optional but needed for the updater / shader recompiles: `/usr/lib/qt6/bin/qsb` and
  `/usr/lib/qt6/bin/qmllint` (from `qt6-shadertools` / `qt6-declarative`).

The `caelestia shell` autostart in your Hyprland config (`execs.lua`) starts the stock shell at
login; this fork is enabled by a symlink that Quickshell checks first (see step 2).

## 1. Clone this fork and add the upstream remote

Use the path `~/Documents/CustomCaelestia` — the updater defaults to it (if you clone elsewhere,
set `CAELESTIA_FORK_DIR` or edit `FORK_DIR` in the updater script).

```sh
git clone git@github.com:Mooshy-Swags/Mooshy-Caelestia.git ~/Documents/CustomCaelestia
cd ~/Documents/CustomCaelestia

# needed by the updater and by FORK.md's update routine
git remote add upstream https://github.com/caelestia-dots/shell.git
git remote set-url --push upstream DISABLED   # guard: never push to upstream by mistake
git fetch upstream --tags
```

If you don't have SSH keys set up for GitHub, use the HTTPS URL
`https://github.com/Mooshy-Swags/Mooshy-Caelestia.git` for `git clone` (you will be prompted
for your GitHub credentials / token).

Check that the fork is on the expected base:

```sh
git log --oneline -1                      # newest custom commit
git tag --list 'v*' | sort -V | tail -1   # v2.6.0
git merge-base --is-ancestor v2.6.0 HEAD && echo 'based on v2.6.0'
```

## 2. Activate the fork

```sh
~/Documents/CustomCaelestia/activate.sh
```

`activate.sh` does everything needed on a fresh machine:

- creates `~/.config/quickshell/caelestia` as a **symlink to this repository** (Quickshell
  resolves `qs -c caelestia` there first, before `/etc/xdg/quickshell/caelestia`);
- stops any running `qs -c caelestia` instance (stock or fork);
- starts the fork with `caelestia shell -d`;
- reloads Hyprland (`hyprctl reload`) so new keybinds are picked up.

Hyprland's normal autostart (`caelestia shell -d`) and `caelestia shell -r/-k`, as well as IPC,
will use the fork from then on because of the symlink.

## 3. Optional: keybind for the media page

The media page is already reachable from the **media button** on the bar (`queue_music` icon)
and over IPC:

```sh
caelestia shell drawers toggle media      # toggle the top-left media page
caelestia shell drawers isOpen media      # prints 1/0
```

To get the same `SUPER + ALT + M` keybind as on the original machine, edit the two user-owned
files that Caelestia dots load (`~/.config/hypr/hyprland.lua` requires both; they are never
overwritten by `caelestia update`):

`~/.config/caelestia/hypr-vars.lua` — add to the returned table if not already present:

```lua
return {
    -- ...
    kbShowMedia = "SUPER + ALT + M",
}
```

`~/.config/caelestia/hypr-user.lua` — add:

```lua
-- Standalone media page (custom shell fork): toggle the top-left media page
local vars = require("variables")
hl.bind(vars.kbShowMedia, hl.dsp.global("caelestia:media"))
```

Then reload Hyprland:

```sh
hyprctl reload
```

The global shortcut `caelestia:media` is registered by the fork's `daemons/Shortcuts.qml`
(the keybind is user config, not part of the shell repo). The shortcut is ignored while a
fullscreen window is focused, same as the other shell shortcuts.

## 4. Optional: window-bend tunables

The effect works out of the box with defaults derived from the Caelestia border settings and
Hyprland options (`gaps_out`, `border_size`, `decoration:rounding`). To tune it, create
`~/.config/caelestia/window-bend.json` (watched live, no restart needed):

```json
{
  "enabled": true,
  "thickness": 10,
  "gap": 20,
  "filletRadius": 20,
  "strokeWidth": 2,
  "glowRadius": 10,
  "glowStrength": 0.12
}
```

- `enabled`: `false` disables the bend effect (useful as a quick escape hatch).
- `thickness`: width of the popup's border ring (defaults to `border.thickness` from Caelestia).
- `gap`: width of the wallpaper gap between that ring and the bent windows (defaults to
  Hyprland `general:gaps_out`).
- `filletRadius`: radius where the bent window edge curves into the window outline (defaults to
  `border.smoothing`).
- `strokeWidth`: width of the traced focus highlight (defaults to Hyprland `general:border_size`).
- `glowRadius` / `glowStrength`: size and intensity of the glow on the gap side of the focus edge.

Missing keys or negative values fall back to the defaults.

## 5. Verify

```sh
pgrep -a -f 'qs -c caelestia'                 # the shell process is running
caelestia shell drawers list | grep -qx media && echo 'media page IPC ready'
caelestia shell drawers toggle media         # media page appears top-left
caelestia shell -l | grep -Ei 'windowbend|TypeError|ReferenceError|Unable to assign|missing' | tail
```

Visually check:

- open the launcher / a bar popout / the dashboard over a window — the windows should bend
  away around the popup with the wallpaper gap and focus edge, and the gap should blend into
  the wallpaper;
- click the bar clock — the dashboard opens;
- the media button on the bar toggles the media page at the top-left;
- if both the dashboard and the media page are open, the lyrics section collapses to make
  room (narrow screens: the page slides below the dashboard).

## 6. Updating the fork (upstream releases)

The fork is backed up to `origin` (`Mooshy-Swags/Mooshy-Caelestia`). Upstream Caelestia
releases are new tags (`v2.x.y`) on `caelestia-dots/shell`; the fork has to be rebased onto
them when the `caelestia-shell` package updates. There are two ways:

### Automated (recommended)

The updater lives in a separate repository, `Mooshy-Swags/AutoUpdater`
(`update.sh` = regular system updater, `update-all-custom.sh` = system updater + fork rebase):

```sh
git clone git@github.com:Mooshy-Swags/AutoUpdater.git ~/Documents/Updater
install -Dm755 ~/Documents/Updater/update-all-custom.sh ~/.local/bin/update-all-custom
install -Dm755 ~/Documents/Updater/update.sh ~/.local/bin/update-all
```

Run it after updating packages:

```sh
update-all-custom              # stage 1: system update; stage 2: rebase fork, lint, push, restart shell
update-all-custom --skip-system    # only update the fork
update-all-custom --check          # read-only: simulate the rebase, report conflicts
```

It fetches upstream tags, waits until the installed `caelestia-shell` matches the new tag
(unless `--force`), rebases the custom commits, recompiles `windowbend.frag.qsb` if needed,
runs the offline Qt6 `qmllint` check against the installed plugins, pushes `main` + tags to
`origin`, and restarts the shell if the fork is active. If something needs a human (rebase
conflicts or upstream changed the Blobs/Shaders sources that `WindowBend` mirrors) it rolls
back to the last verified state, exits with code `10` and prints
`CONFLICTS_NEED_MANUAL_RESOLUTION=yes` / `MANUAL_ACTION_REQUIRED=yes`.

### Manual

Follow the steps in [`FORK.md`](FORK.md) ("Update routine"), which also explains what to do
when the updater asks for manual resolution.

## Troubleshooting

### Odd notifications that look like `]10;rgb:dc/e8/e6]11;rgb:0a/0f/0f]4;0;rgb:...`

Source: **KDE's `kwrited` kded module**, not the shell. Caelestia's CLI writes terminal palette
OSC sequences to every `/dev/pts/*` whenever the colour scheme is applied (to recolour already
open terminals). KDE's `kwrited` daemon watches local terminals for `write(1)`/`wall(1)` messages
and shows them as notifications ("Local System Message Service"), so it picks up those colour
sequences as if they were terminal messages. It is harmless noise that happens whenever the
scheme is re-applied.

If you have KDE packages / `kded6` running alongside Hyprland, disable the `kwrited` module:

```sh
qdbus6 org.kde.kded6 /kded setModuleAutoloading kwrited false
qdbus6 org.kde.kded6 /kded unloadModule kwrited
```

The setting is persisted by `kded6` (in `~/.config/kded5rc`, group `[Module-kwrited]`,
`autoload=false`); alternatively put the same two lines there directly if `kded6` is not running.

## Rollback / uninstall

To go back to the stock shell, remove the symlink and restart the shell:

```sh
rm -f ~/.config/quickshell/caelestia
caelestia shell -k          # stop the fork
caelestia shell -d          # start stock /etc/xdg/quickshell/caelestia
```

You can also keep the fork but temporarily disable the bend effect with
`{"enabled": false}` in `~/.config/caelestia/window-bend.json` (live-reloaded, no restart).
