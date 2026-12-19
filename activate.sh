#!/usr/bin/env bash
# Switch the live Caelestia shell from the packaged copy (/etc/xdg/quickshell/caelestia)
# to this fork. Run it when you are ready for the bar/panels to restart briefly.
# Rollback: rm ~/.config/quickshell/caelestia && (stop the fork shell) && caelestia shell -d
set -euo pipefail

FORK="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LINK="$HOME/.config/quickshell/caelestia"

if [ -L "$LINK" ] && [ "$(readlink -f "$LINK")" = "$FORK" ]; then
    echo "Symlink already points at this fork: $LINK -> $FORK"
else
    if [ -e "$LINK" ] && [ ! -L "$LINK" ]; then
        echo "Refusing: $LINK exists and is not a symlink; move it away first." >&2
        exit 1
    fi
    mkdir -p "$(dirname "$LINK")"
    ln -sfn "$FORK" "$LINK"
    echo "Linked $LINK -> $FORK"
fi

# Quickshell keys instances on the resolved config path, so the instance started
# from /etc/xdg/... is not found by `qs -c caelestia kill` once the symlink exists.
# Stop any running `qs -c caelestia` instance explicitly before starting the fork.
if pids=$(pgrep -f '(^|/)qs( |$).*-c caelestia' || true) && [ -n "$pids" ]; then
    echo "Stopping running caelestia shell instance(s): $pids"
    kill $pids 2>/dev/null || true
    for _ in $(seq 1 30); do
        pgrep -f '(^|/)qs( |$).*-c caelestia' >/dev/null || break
        sleep 0.2
    done
    pkill -9 -f '(^|/)qs( |$).*-c caelestia' 2>/dev/null || true
fi

# Start the fork (Hyprland's autostart also does this on the next login).
caelestia shell -d
sleep 1
echo "Started shell: $(pgrep -a -f '(^|/)qs( |$).*-c caelestia' || echo 'NOT RUNNING')"

# Reload Hyprland's Lua config so the new keybinds in ~/.config/caelestia/hypr-user.lua
# (e.g. SUPER + ALT + M for the media page, caelestia:media) are registered.
if hyprctl reload >/dev/null 2>&1; then
    echo "Reloaded Hyprland config (new keybinds active)."
else
    echo "Note: 'hyprctl reload' failed; reload Hyprland manually to pick up the new keybinds." >&2
fi
