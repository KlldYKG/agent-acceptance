#!/usr/bin/env bash
# Upsert the report comment: one comment per PR, edited in place via a hidden marker.
# Uses documented GitHub REST APIs via gh; falls back to a new comment if the
# patch is rejected (e.g. token write scope issues), so report delivery never
# silently dies. Emits one diagnostic line per decision point.
set -euo pipefail
REPORT="$1"; NUMBER="$2"; REPO="$3"
MARKER="<!-- agent-acceptance:report -->"

log() { echo "[agent-acceptance] post_comment: $*"; }

log "repo=$REPO pr=$NUMBER report=$REPORT token=${GH_TOKEN:+set} gh=$(gh --version | head -n 1)"

COMMENT_ID="$(gh api "repos/$REPO/issues/$NUMBER/comments" \
  --jq ".[] | select(.body | contains(\"$MARKER\")) | .id" | head -n 1 || true)"

if [ -n "$COMMENT_ID" ]; then
  log "found existing comment $COMMENT_ID; patching in place"
  # NOTE: the update-issue-comment endpoint has NO issue-number segment:
  # PATCH /repos/{owner}/{repo}/issues/comments/{comment_id}
  # (observed 2026-12-02: 'issues/<n>/comments/<id>' returns 404 even though
  # POST to 'issues/<n>/comments' succeeds — runs #15/#16 all fell back.)
  if gh api -X PATCH "repos/$REPO/issues/comments/$COMMENT_ID" \
      -F body="@$REPORT" >/dev/null 2>/tmp/aa_patch_err; then
    log "updated existing comment $COMMENT_ID"
  else
    log "PATCH failed: $(cat /tmp/aa_patch_err) — falling back to a new comment"
    gh pr comment "$NUMBER" --repo "$REPO" --body-file "$REPORT" >/dev/null
    log "posted new comment (fallback)"
  fi
else
  log "no existing marker comment; posting new"
  gh pr comment "$NUMBER" --repo "$REPO" --body-file "$REPORT" >/dev/null
  log "posted new comment"
fi
