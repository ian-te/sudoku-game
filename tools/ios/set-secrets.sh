#!/usr/bin/env bash
# Ask for the Apple secrets the TestFlight job needs and store them as GitHub
# Actions secrets with the gh CLI (gh auth login first). Nothing is written to disk.
set -euo pipefail
REPO=${REPO:-ian-te/sudoku-game}

command -v gh >/dev/null || { echo "error: install the GitHub CLI (gh) and run: gh auth login" >&2; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "error: run: gh auth login" >&2; exit 1; }

read -r -p "Team ID (developer.apple.com > Membership details): " TEAM
read -r -p "API key ID (App Store Connect > Integrations): " KEYID
read -r -p "Issuer ID (same page, top): " ISSUER
read -r -p "Path to AuthKey_XXXX.p8 (drag the file here): " P8
P8=${P8//\\ / }; P8=${P8%\"}; P8=${P8#\"}; P8=${P8%\'}; P8=${P8#\'}; P8=${P8/#\~/$HOME}
[ -f "$P8" ] || { echo "error: no such file: $P8" >&2; exit 1; }
grep -q "BEGIN PRIVATE KEY" "$P8" || { echo "error: that does not look like a .p8 key" >&2; exit 1; }

printf '%s' "$TEAM"   | gh secret set APPLE_TEAM_ID --repo "$REPO"
printf '%s' "$KEYID"  | gh secret set ASC_KEY_ID    --repo "$REPO"
printf '%s' "$ISSUER" | gh secret set ASC_ISSUER_ID --repo "$REPO"
gh secret set ASC_KEY_P8 --repo "$REPO" < "$P8"
echo "Done. Secrets in $REPO:"
gh secret list --repo "$REPO"
