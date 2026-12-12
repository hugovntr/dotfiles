#!/bin/sh
export PATH="/opt/homebrew/bin:$PATH"

# Attach to most recently used session; if server isn't up yet, create/attach main
if tmux has-session 2>/dev/null; then
  exec tmux attach
else
  exec tmux new-session -A -s main
fi
