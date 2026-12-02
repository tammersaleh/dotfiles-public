# https://code.claude.com/docs/en/agent-teams
export CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1
export CLAUDE_CODE_HIDE_ACCOUNT_INFO=1
# Which agent `cl` starts: claude or codex.  Override for one launch with
# `CODING_AGENT=codex cl`.
export CODING_AGENT=${CODING_AGENT:-claude}

# The brain repo is not set up for Codex yet, so cb always starts Claude.
alias cb="cd ~/brain/* && CODING_AGENT=claude cl"
alias kb=cb

# Start $CODING_AGENT.  Inside nvim run it directly, otherwise open it in an
# nvim terminal.  Arguments pass through untranslated.
cl() {
  case "$CODING_AGENT" in
    claude|codex) ;;
    *) echo "cl: CODING_AGENT must be claude or codex, got '$CODING_AGENT'" >&2; return 1 ;;
  esac
  if [[ -v NVIM ]]; then
    "$CODING_AGENT" "$@"
  else
    nvim -c "terminal $CODING_AGENT $*"
  fi
}

# Codex, same shape as cl: inside nvim run it directly, otherwise open it in an nvim terminal.
cx() {
  if [[ -v NVIM ]]; then
    codex "$@"
  else
    nvim -c "terminal codex $*"
  fi
}
