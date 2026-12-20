# Maintaining this Caelestia fork

This directory is a **QML-only fork** of `caelestia-shell` v2.6.0 with these customisations:

1. **Window bend** (`modules/drawers/WindowBend.qml`, `modules/drawers/shaders/windowbend.frag[.qsb]`,
   hunks in `modules/drawers/ContentWindow.qml`): mirrors the outer-edge arrangement around each
   popup — the same border ring as the screen edge (`border.thickness`), then a re-drawn copy of the
   desktop background filling the outer-edge gap width (`general:gaps_out`), then the windows bent
   away around that edge with their focus-highlight border traced along the outer edge of the
   re-drawn background. The gap is a straight, unmodified copy of the wallpaper texture (no tint,
   blur or shading), so it reads as transparent to the wallpaper, matching the outer-edge gap.
   Along the focus edge, the gap side gets a soft glow of the focus-edge colour
   (`glowRadius`/`glowStrength`), reproducing the haze a highlighted window's border casts onto
   the desktop background around it. The background patch mask extends off the windows across
   the desktop gaps within the popup's cut zone, down to the outer-edge frame's inner edge, so
   the window glow/shadow that would otherwise remain visible in those gaps is overwritten.
   The popup silhouette includes the blob's base fillet where a popup attaches to the outer edge
   frame, so the ring and the bent-window gap merge into the outer border with the same curvature
   as the stock blob. Tunables: `~/.config/caelestia/window-bend.json`
   (`{"enabled": true, "thickness": 10, "gap": 20, "filletRadius": 20, "strokeWidth": 2,
   "glowRadius": 10, "glowStrength": 0.12}`).
   Layering: the ring is drawn in the drawers blob layer (so its shadow falls onto the background
   patch and windows); the background patch + focus highlights are drawn in a single shader pass
   below the scrim. The patch extends 1px past each window's silhouette, so it fully covers the
   window's own border/AA fringe and blends into the real background without a seam line at the
   window's original edge.
2. **Standalone media page** (`modules/media/Wrapper.qml`, hunks in `components/ScreenState.qml`,
   `daemons/Shortcuts.qml`, `modules/drawers/{ContentWindow,Interactions,Panels,Regions}.qml`,
   `modules/dashboard/Content.qml`, `modules/nexus/pages/panels/DashboardPanel.qml`):
   the dashboard's Media tab moved to a top-left page toggled by `screenState.media`
   (`caelestia:media` global shortcut, IPC `drawers toggle media`). It stays open until toggled
   off (no hover auto-close; the launcher opening/closing does not close it either). When the
   dashboard is open at the same time and the page would overlap it, the lyrics section collapses
   first (`MediaPage.Wrapper.hideLyrics`; `Dashboard.Media.showLyrics`, page width 1000 → 672);
   only if the condensed page still overlaps (narrow screens) does it slide down below the
   dashboard (`MediaPage.Wrapper.dodgeOffset`, targeting the dashboard's full height so it moves
   in step with the dashboard's open animation rather than lagging behind it). Both the lyrics
   collapse and the dodge are gated on the media page actually being open, and the dodge is
   scaled by the page's open state (`1 - offsetScale`), because the popup blob is drawn from the
   wrapper's geometry even while closed — otherwise a wide dashboard tab (e.g. Performance)
   would push the closed page's blob on screen as a ghost panel.
   Keybind lives in `~/.config/caelestia/hypr-vars.lua` (`kbShowMedia`) and `hypr-user.lua` —
   user-owned files.
   A bar button (`modules/bar/components/MediaButton.qml`, `queue_music` icon) toggles the same
   page; `Bar.qml` injects a `"media"` bar entry just before the `clock` entry by default
   (suppressed when `dashboard.showMedia` is off, or if the bar `entries` config already
   contains a `media` entry).
3. **Clock opens the dashboard** (`modules/bar/components/Clock.qml`, `modules/bar/Bar.qml`).
4. **Audio control panel** (`modules/bar/components/StatusIcons.qml`,
   `modules/bar/popouts/AudioPopout.qml`, `services/Audio.qml`): a speaker button is injected into the
   bottom status pill between the Bluetooth and Battery icons (unless the bar `statusIcons` config
   already enables an `audio` entry). Hovering it opens a KDE-style audio popout with master output
   volume and mute, live per-app playback stream volumes and mute, microphone volume and mute,
   output/input device selection (`Audio.sink`/`Audio.source` radio groups), and an **Open settings**
   button that opens the detached Audio nexus page. Mouse wheel over any slider steps the volume by
   `services.audioIncrement`. Added `Audio.setMuted` / `Audio.setSourceMuted` helpers.

Extra files here that are not part of the shell: `activate.sh` (switch the live session to the fork),
`INSTALL.md` (step-by-step installation on another computer running Caelestia), `FORK.md` (this file).

## How the fork is wired

- Quickshell resolves `qs -c caelestia` to `~/.config/quickshell/caelestia` first, then `/etc/xdg/...`.
  `activate.sh` creates that as a **symlink to this directory**; then `caelestia shell -d/-r/-k`,
  Hyprland's autostart (`caelestia shell -d`) and IPC all use the fork.
- The fork is a **complete replacement, no merge/fallback**: every QML file/asset comes from here.
- **Compiled C++ plugins are NOT forked.** `Caelestia.Blobs`, `Caelestia.Config`, `Caelestia.Shaders`,
  `Caelestia.State`, etc. are installed from the `caelestia-shell` package in
  `/usr/lib/qt6/qml/Caelestia`. The fork's QML always runs against the *installed* plugin version.
- `shell.qml` here has `settings.watchFiles: false` (the installed build patches upstream's `true` to
  `false`; keep it `false` when rebasing).
- Upstream's `.github/workflows` were removed from this fork: they reference upstream's
  `ghcr.io/<owner>/shell-arch-env` image and repo-local actions / `caelestia-dots/.github`
  reusable workflows, which cannot run in a fork. Verification is done locally by
  `update-all-custom.sh` (Qt6 qmllint against the installed plugins). If a rebase brings a
  modified workflow file back, resolve the conflict by dropping it (`git rm .github/workflows/...`).
- Instance identity is `md5(resolved shell.qml path)`: the old instance started from `/etc/xdg/...` is
  invisible to `qs -c caelestia kill` once the symlink exists — always stop it first
  (`activate.sh` does this).

## What happens when Caelestia updates

A package update (`pacman`/`yay -Syu`, `caelestia update`) upgrades:

- `/etc/xdg/quickshell/caelestia` — stock QML/stock plugins stay in sync with each other;
- `/usr/lib/qt6/qml/Caelestia/**` — the compiled plugins (Blobs/Config/Shaders/State/...);
- `/usr/bin/caelestia` (CLI).

It does **not** touch this directory or the `~/.config/quickshell/caelestia` symlink. The running
shell process keeps running its loaded code. **Breakage appears on the next start of the fork**
(login/reboot, `caelestia shell -r`, or `caelestia update`, which runs `caelestia shell -r -d` when
the dots changed) because the fork's frozen v2.6.0 QML then runs against the new plugins.

- Stock shell is always self-consistent: while the symlink is absent (current state) or removed,
  updates are safe.
- Do **not** run `caelestia update` while the fork is active and unverified — it updates packages
  and restarts the shell straight into the new plugins. Switch to stock first (see below).
- `hypr-user.lua` / `hypr-vars.lua` / `shell.json` / `window-bend.json` are user-owned and untouched
  by updates (but dots-managed Hyprland updates can rename `variables.lua` / `utils/functions.lua`
  APIs they use — check `hyprctl configerrors` and `diff -rq ~/.local/state/caelestia/dots/hypr ~/.config/hypr`).

### What is most likely to break

| Area | Why | Spot / fix |
|---|---|---|
| `Caelestia.Config` schema | plugin renames/removes options (`showMedia`, `border.*`, ...) | Qt6 qmllint (`missing-property`), `caelestia shell -l` TypeErrors; rename in fork QML |
| `Caelestia.Blobs` algorithm/layout | `WindowBend.*` reimplements `blob.frag`/`blobshape.cpp`/`blobrect.*` (16 rects, 5 vec4/rect, circular smin, corner fill, minEig, frame inner area) | diff `plugin/src/Caelestia/Blobs/**` old..new; port deltas into `WindowBend.qml`/`windowbend.frag`; or kill switch `{"enabled": false}` |
| `Caelestia.Shaders.passthrough` / QSB | used as vertex stage / Qt shader format changes | qmllint / shell log; recompile qsb; bundle a local passthrough if removed |
| `ContentWindow`/`Panels`/`Regions`/`Interactions` | upstream refactors conflict; `blobHost` assumes PanelBg are direct children | rebase conflicts; re-point `blobItem`/`frame`/`blobHost`, transforms, media region |
| Fork-only files | `Wrapper.qml` uses `qs.modules.dashboard.Media` + `Tokens.sizes.dashboard.mediaTabWidth`; upstream may move them (no git conflict!) | qmllint `Failed to import qs` / `was not found`; update imports |
| `daemons/Shortcuts.qml` | file moved in v2.6.0; `media` shortcut lives there | port the `CustomShortcut` block to the new location/API |
| `ScreenState.media` | property/IPC naming collision or State migration | rename property/IPC if upstream adds `media` |
| Hyprland API | `hyprctl -j getoption` JSON fields, toplevel fields (`at`, `size`, `activated`, ...), Lua `hl.*` API | re-check parsing in `WindowBend.qml` / `hypr-user.lua` |
| `quickshell-git` / Qt | rolling packages can change QML/ShaderEffect/qsb behaviour | test stock too; pin/roll back that package if stock breaks as well |

## One-time git setup (recommended before the next update)

Makes updates a `git rebase` instead of manual diffing. Run while the fork is **not** active
(no `~/.config/quickshell/caelestia` symlink). Needs `git user.name/email` (configured).

```sh
cd ~/Documents/CustomCaelestia
cp -a ~/Documents/CustomCaelestia ~/Documents/CustomCaelestia.pre-git-$(date +%F)
git init -b main
git add -A && git commit -m "snapshot: custom fork of caelestia-shell 2.6.0"
git branch snapshot
git remote add upstream https://github.com/caelestia-dots/shell.git
git remote set-url --push upstream DISABLED   # guard against accidental pushed to upstream
git fetch upstream --tags
git checkout -B main v2.6.0
git checkout snapshot -- \
  shell.qml components/ScreenState.qml daemons/Shortcuts.qml \
  modules/dashboard/Content.qml modules/drawers/ContentWindow.qml modules/drawers/Interactions.qml \
  modules/drawers/Panels.qml modules/drawers/Regions.qml \
  modules/nexus/pages/panels/DashboardPanel.qml \
  modules/drawers/WindowBend.qml modules/drawers/shaders modules/media/Wrapper.qml \
  modules/bar/Bar.qml modules/bar/components/Clock.qml \
  FORK.md activate.sh
git status --short   # check the list: add any other fork-only files you want tracked
git add -A && git commit -m "custom: window bend, standalone media page, clock->dashboard"
git update-ref refs/remotes/upstream/main 'v2.6.0^{commit}'   # makes `caelestia -v` report the truth
git tag -f fork-v2.6.0
git diff --stat v2.6.0 HEAD
```

`caelestia update` deploys the dotfiles from a remote repo, so `FORK.md`/`activate.sh` live only here;
that is fine.

This repo is also backed up to a private GitHub repository: `origin` =
`git@github.com:Mooshy-Swags/Mooshy-Caelestia.git` (`main` + tags). After a verified rebase:
`git push --force-with-lease origin main` and `git push origin --tags` (a rebase rewrites the custom commits, so main needs `--force-with-lease`; local `fork-before-*` safety tags can stay local).
`upstream`'s push URL is set to `DISABLED` so a typo cannot push to caelestia-dots/shell.

## Update routine (when a new upstream tag appears)

**Automated:** the `AutoUpdater` repo (`~/Documents/Updater/update-all-custom.sh`,
installed as `~/.local/bin/update-all-custom`) runs the regular system updater and then
all steps below (rebase, shader recompile, lint, push, shell restart). If anything needs a
human (rebase conflicts, or upstream changed the Blobs/Shaders sources) it stops without
leaving a half-done rebase, rolls back to the last verified state, exits `10` and prints
`CONFLICTS_NEED_MANUAL_RESOLUTION=yes` / `MANUAL_ACTION_REQUIRED=yes`. Use
`update-all-custom --check` beforehand to simulate the rebase read-only and see whether
conflicts will need manual resolution. The manual steps below are what to do when it asks,
and for updating by hand.

1. **Get on the stock shell first** (so a bad update can't take your UI with it; stock `/etc` QML
   always matches the installed plugins):

   ```sh
   caelestia shell -k          # stop the running shell (fork or stock)
   rm -f ~/.config/quickshell/caelestia   # fork inactive; stock takes over
   caelestia shell -d          # stock shell running
   ```

   (If the symlink was already changed while an instance was running, use `qs list --all -j` and
   `qs kill --pid <PID>` to get rid of extras.)

2. **Update packages** normally (`yay -Syu` or `caelestia update`). Confirm the session is fine on
   stock. Record versions: `pacman -Q caelestia-shell caelestia-cli quickshell-git hyprland`.

3. **Fetch and inspect the new tag**:

   ```sh
   cd ~/Documents/CustomCaelestia
   git fetch upstream --tags
   git tag --list 'v*' --sort=version:refname | tail -5
   new=v2.7.0            # newest tag
   git log --oneline v2.6.0.."$new"
   git diff --shortstat v2.6.0 "$new"
   echo '--- changed both upstream and by fork (likely conflicts) ---'
   comm -12 <(git diff --name-only v2.6.0 HEAD | sort) <(git diff --name-only v2.6.0 "$new" | sort)
   echo '--- renames/deletes/adds ---'
   git diff --name-status -M v2.6.0 "$new" | grep -E '^(R|D|A)'
   echo '--- blob engine changes (WindowBend depends on this math) ---'
   git diff v2.6.0 "$new" -- plugin/src/Caelestia/Blobs plugin/src/Caelestia/Shaders
   ```

4. **Rebase**:

   ```sh
   git tag -f "fork-before-$new"
   git rebase "$new"
   ```

   Resolve conflicts in our hunks (usually `ContentWindow.qml`, `Interactions.qml`,
   `dashboard/Content.qml`, `Shortcuts.qml`; rarely `Panels`/`Regions`/`ScreenState`/`DashboardPanel`).
   Keep `settings.watchFiles: false` in `shell.qml`. If upstream moved/renamed something a fork-only
   file references (e.g. `qs.modules.dashboard.Media`), update the import even though git didn't
   conflict. `git rebase --abort` undoes everything if needed.

   If the `Blobs`/`Shaders` diff is non-empty, port the changes into
   `WindowBend.qml` (`buildShapeInfo`/`buildPanelVecs`) and `windowbend.frag` (`popupSdf`), then
   recompile (step 5). As a temporary escape hatch, disable just the bend effect with
   `~/.config/caelestia/window-bend.json` → `{"enabled": false}` (live-reloaded, no restart).

5. **Recompile the shader** (only if `windowbend.frag` or Qt/qsb changed):

   ```sh
   /usr/lib/qt6/bin/qsb -b -O --glsl "300es,330" \
     -o modules/drawers/shaders/windowbend.frag.qsb \
     modules/drawers/shaders/windowbend.frag
   ```

   Keep the `.qsb` committed (Quickshell loads it at runtime; editing `.frag` alone does nothing).

6. **Bookkeeping**:

   ```sh
   git update-ref refs/remotes/upstream/main "$new^{commit}"
   git tag -f "fork-$new"
   git push --force-with-lease origin main && git push origin --tags
   ```

7. **Static check against the installed plugins** (always on a scratch copy; never write `qmldir`
   files into the live fork — the Qt6 tools are in `/usr/lib/qt6/bin`, not in `PATH`):

   ```sh
   tmp=$(mktemp -d); cp -a ~/Documents/CustomCaelestia "$tmp/shell"
   python3 -I /tmp/caelestia-scratch/fork-facts/synth_qmldir.py "$tmp/shell"   # mirror of Quickshell's synthesized qmldirs
   mkdir -p "$tmp/root" && ln -s "$tmp/shell" "$tmp/root/qs"
   cd "$tmp/shell"
   /usr/lib/qt6/bin/qmllint -I "$tmp/root" shell.qml
   /usr/lib/qt6/bin/qmllint -W 0 -I "$tmp/root" \
     components/ScreenState.qml daemons/Shortcuts.qml modules/dashboard/Content.qml \
     modules/drawers/ContentWindow.qml modules/drawers/Interactions.qml modules/drawers/Panels.qml \
     modules/drawers/Regions.qml modules/drawers/WindowBend.qml modules/media/Wrapper.qml \
     modules/bar/Bar.qml modules/bar/components/Clock.qml \
     modules/nexus/pages/panels/DashboardPanel.qml 2>&1 \
     | grep -E 'Error:|missing-property|not found on type|Failed to import qs|Syntax error|was not found\.' \
     | grep -v PostReloadHook || echo 'qmllint: no plugin/QML breakage signals'
   cd /; rm -rf "$tmp"
   ```

   Ignore the known baseline noise (`Caelestia.I18n` / `Tr.qml` / `Units.qml` qmldir warnings,
   `id-shadows-member`, `unqualified`).

8. **Switch back to the fork and smoke-test** (`activate.sh` links, stops old instances, starts,
   reloads Hyprland):

   ```sh
   ~/Documents/CustomCaelestia/activate.sh
   qs list --all -j
   caelestia shell drawers list | grep -qx media && echo 'media IPC present'
   caelestia shell drawers toggle media      # media page slides in top-left
   caelestia shell -l | grep -Ei 'windowbend|TypeError|ReferenceError|Unable to assign|missing' | tail
   ```

   Visually check a few popups (launcher, sidebar, dashboard, media page) over windows for the bend
   effect and the focus highlight, and click the clock to open the dashboard.

## Known limitations of the window-bend effect

- Window silhouettes use Hyprland's global `general:border_size` and `decoration:rounding`
  (circular corners, `rounding_power = 2`). Per-window `border_size` / `no_rounding` rules and
  superellipse rounding (`rounding_power != 2`) are not reflected in the bent outline/stroke.
- The ring and gap silhouettes mirror `blob.frag`: the popup union is inflated by the ring
  thickness (then the gap width) and smooth-unioned with the outer frame inner rounded rect using
  the group's `smoothing` radius, so the ring's base flare leaves the outer border tangentially
  with the stock blob's curvature. The frame's `sink` term is omitted: it is zero for panels
  resting flush against the inner edge, and only differs while a panel is animating across the
  border strip itself.
- The gap between the ring and the bent windows is filled by re-drawing the wallpaper
  (`Wallpapers.current` via the `Caelestia.Multimedia` `Visual` with `playing: false`). Video /
  animated wallpapers therefore show a still frame in that gap; static image wallpapers match the
  background pixel-for-pixel. If the wallpaper is a solid colour or the copy is unavailable the
  shader falls back to Hyprland's `misc:background_color`.
- Hyprland emits no IPC event for floating-window moves/resizes, so `WindowBend` polls
  `Hyprland.refreshToplevels()` every 50 ms while a popup is open; the bend can lag up to ~50 ms
  behind a dragged/resizing floating window, and Hyprland animates windows toward the reported
  `at`/`size` goal rects.
- Focus is taken from Hyprland's `focusHistoryID` (0 = most recently focused), falling back to
  Quickshell's `activated` only when no history id is reported: `activated` is event-driven and
  can be stale (true on unfocused windows, false on windows that existed before the shell started).
- Per-window rules and non-default `general:border_size`/`decoration:rounding` changes are picked
  up from `hyprctl getoption` at startup and on Hyprland config reload only.

## Rollback at any time

```sh
caelestia shell -k                 # stop fork (while symlink exists this targets the fork)
rm ~/.config/quickshell/caelestia  # fork inactive -> stock /etc shell
caelestia shell -d                 # start stock (always matches installed plugins)
```

If something is stuck: `qs list --all -j`, `qs kill --pid <PID>`, `rm -f ~/.config/quickshell/caelestia`,
`caelestia shell -d`. While stock runs, `SUPER+ALT+M` does nothing (stock only registers known
`caelestia:*` shortcuts).

Prefer stock fallback over pinning packages. If you really must postpone an update:
`yay -Syu --ignore caelestia-shell` (`caelestia update` has no ignore flag; `quickshell-git`,
`hyprland`, Qt still move regardless).

## General hygiene for future customisations

- Keep each customisation as its own small commit on top of upstream tags; rebase early and often.
- Prefer user-owned config (`~/.config/caelestia/hypr-user.lua`, `hypr-vars.lua`, `shell.json`,
  `window-bend.json`) over editing dots-managed files (`~/.config/hypr/*`, `/etc`, `/usr`).
- Never run `caelestia install`/`caelestia update` while an unverified fork is active.
- Test in an isolated compositor first; never point test shells at the live `WAYLAND_DISPLAY` and
  remember Caelestia's theme CLI writes terminal OSC sequences to `/dev/pts/*` (harness shim in
  `/tmp/caelestia-scratch/harness/pyshim` prevents that there).
