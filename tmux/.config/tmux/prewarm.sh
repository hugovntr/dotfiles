#!/bin/sh
#
# tmux pre-warm — runs at login via the com.user.tmux-prewarm LaunchAgent.
#
# Goal: have the saved tmux sessions restored as soon as you log in, without
# depending on tmux-continuum's background auto-restore.
#
# Why not just rely on continuum: its auto-restore is gated by an
# "is another tmux server already running?" heuristic that counts tmux
# *processes*. Two things make that unreliable at login:
#   1. The check runs in the tmux server's own config-load context, whose
#      environment has no $TMUX — so the server fails to exclude itself from
#      the count, and any co-tenant tips it over the threshold.
#   2. Ghostty's command.sh runs `tmux attach` at login (because the _boot
#      server makes `has-session` true). That extra client usually trips the
#      gate, silently skipping the restore. Whether it trips depends on whether
#      Ghostty attaches before continuum's ~1s check — hence intermittent.
#
# So we restore explicitly here instead: deterministic, and idempotent (safe
# even if continuum's own auto-restore also fires).
#
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export TERM="xterm-256color"

RESURRECT_RESTORE="$HOME/.config/tmux/plugins/tmux-resurrect/scripts/restore.sh"

# If a tmux server is already up, leave it alone.
if tmux has-session 2>/dev/null; then
  exit 0
fi

# Start a detached server so tmux.conf (TPM + resurrect/continuum) loads.
tmux new-session -d -s _boot || exit 0

# Let the server finish sourcing its config and plugins before restoring.
sleep 2

# Restore explicitly. `tmux run-shell` runs the script in the server context
# with a valid $TMUX, so resurrect's `tmux -S` calls succeed (they fail when
# $TMUX is empty). Idempotent: existing panes are detected and left alone.
tmux run-shell "$RESURRECT_RESTORE" >/dev/null 2>&1

# Wait up to ~10s for sessions to come up, then drop the _boot helper if real
# sessions exist; otherwise keep it so the server stays alive as a fallback.
i=0
while [ "$i" -lt 10 ]; do
  tmux list-sessions -F '#{session_name}' 2>/dev/null | grep -qv '^_boot$' && break
  sleep 1
  i=$((i + 1))
done
tmux list-sessions -F '#{session_name}' 2>/dev/null | grep -qv '^_boot$' &&
  tmux kill-session -t _boot 2>/dev/null