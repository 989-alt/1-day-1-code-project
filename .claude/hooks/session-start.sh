#!/usr/bin/env bash
# Session start hook for 1-day-1-code-project daily auto-trigger.
# Installs gh CLI and authenticates from $GH_PAT so the daily workflow
# can list / create repos under 989-alt and push generated projects.
#
# Required env var (set in Claude Code Web Routines / Project Secrets):
#   GH_PAT - GitHub Personal Access Token (or GITHUB_TOKEN as fallback)
#
# Optional fallback for local development:
#   .env.local in repo root with GH_PAT=... (chmod 600, gitignored)
set -euo pipefail

log() { printf '[session-start] %s\n' "$*" >&2; }

# Only run inside Claude Code remote sessions (skip local dev).
if [ "${CLAUDE_CODE_REMOTE:-}" != "true" ]; then
  log "skip: not a remote session"
  exit 0
fi

# 1. Install gh CLI if missing (idempotent).
if ! command -v gh >/dev/null 2>&1; then
  log "installing gh CLI via apt-get..."
  if ! DEBIAN_FRONTEND=noninteractive apt-get install -y -qq gh >/dev/null 2>&1; then
    log "ERROR: apt-get install gh failed"
    exit 0
  fi
  log "gh installed: $(gh --version | head -1)"
fi

# 2. Resolve PAT from env, else from .env.local fallback.
PAT="${GH_PAT:-${GITHUB_TOKEN:-}}"
if [ -z "$PAT" ] && [ -n "${CLAUDE_PROJECT_DIR:-}" ] && [ -f "$CLAUDE_PROJECT_DIR/.env.local" ]; then
  # shellcheck disable=SC1091
  set -a; . "$CLAUDE_PROJECT_DIR/.env.local"; set +a
  PAT="${GH_PAT:-${GITHUB_TOKEN:-}}"
  [ -n "$PAT" ] && log "loaded PAT from .env.local fallback"
fi

# 3. Authenticate gh.
if gh auth status >/dev/null 2>&1; then
  log "gh already authenticated, skipping login"
elif [ -n "$PAT" ]; then
  if printf '%s' "$PAT" | gh auth login --with-token >/dev/null 2>&1; then
    log "gh authenticated via PAT"
  else
    log "ERROR: gh auth login rejected the token (expired or wrong scopes?)"
    exit 0
  fi
else
  log "WARN: no GH_PAT / GITHUB_TOKEN found and no .env.local fallback"
  log "      Routines triggers: add GH_PAT in routine env vars"
  log "      Project-wide:      add GH_PAT in Project Settings -> Secrets"
  exit 0
fi

# 4. Quick verification (visible in session-start logs).
ACCOUNT=$(gh api user --jq .login 2>/dev/null || echo "<api-call-failed>")
log "gh auth ok, active account: $ACCOUNT"

# 5. Export GH_PAT to subsequent bash steps via CLAUDE_ENV_FILE.
if [ -n "${CLAUDE_ENV_FILE:-}" ] && [ -n "$PAT" ]; then
  printf 'export GH_PAT=%q\n' "$PAT" >> "$CLAUDE_ENV_FILE"
fi

exit 0
