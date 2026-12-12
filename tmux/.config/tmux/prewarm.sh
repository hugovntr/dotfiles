#!/bin/sh
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export TERM="xterm-256color"

# Only run if no tmux server is active yet
if tmux has-session 2>/dev/null; then
  exit 0
fi

# Start server detached so continuum triggers restore
tmux new-session -d -s _boot

# Give resurrect/continuum time to populate sessions and panes
sleep 3

# Remove _boot if other sessions exist, otherwise keep it as a fallback
if [ "$(tmux list-sessions -F '#{session_name}' 2>/dev/null | grep -v '^_boot$' | wc -l)" -gt 0 ]; then
  tmux kill-session -t _boot 2>/dev/null
fi
