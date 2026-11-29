#!/usr/bin/env bash
# Put the Cloudflare credentials CI needs into this repository's GitHub secrets:
#   CLOUDFLARE_ACCOUNT_ID  - taken from `wrangler whoami`
#   CLOUDFLARE_API_TOKEN   - a token that can deploy Workers on that account
#
# Run it on your machine, from anywhere inside the repository:
#   deploy/cloudflare/setup-secrets.sh
#
# Needs: wrangler (logged in, or it will ask you to log in), gh (logged in to
# GitHub), curl and python3. Set WRANGLER="npx wrangler" if wrangler is not on
# your PATH.
#
# The API token cannot be created from wrangler's own login (that OAuth login
# has no right to make API tokens, and its token expires within hours). So:
#   - if CF_BOOTSTRAP_TOKEN is set to a token made from Cloudflare's
#     "Create Additional Tokens" template, this script makes a new token that
#     can only deploy Workers on your account and stores that;
#   - otherwise it opens the API tokens page, you create one from the
#     "Edit Cloudflare Workers" template and paste it (input is hidden).
# The Worker is served on the custom domain(s) in wrangler.jsonc, so the token
# also needs Workers Routes on that zone; the script checks it can see it.
# Tokens never go on the command line or into a file.
set -euo pipefail

WRANGLER=${WRANGLER:-wrangler}
API=https://api.cloudflare.com/client/v4
TOKEN_NAME=${TOKEN_NAME:-"sudoku-game CI deploy"}

die() { echo "error: $*" >&2; exit 1; }
say() { printf '\n==> %s\n' "$*"; }

for tool in gh curl python3; do
  command -v "$tool" >/dev/null 2>&1 || die "$tool is not installed"
done
$WRANGLER --version >/dev/null 2>&1 || die "wrangler not found (set WRANGLER=\"npx wrangler\" to use npx)"

# --- which GitHub repository ----------------------------------------------
cd "$(dirname "$0")"
REPO=${REPO:-$(gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null || true)}
[ -n "$REPO" ] || die "could not tell the GitHub repository; run inside the clone or set REPO=owner/name"
gh auth status >/dev/null 2>&1 || die "gh is not logged in: run 'gh auth login' first"
say "GitHub repository: $REPO"

# --- Cloudflare account -----------------------------------------------------
if ! $WRANGLER whoami >/dev/null 2>&1 || $WRANGLER whoami 2>&1 | grep -qi "not authenticated"; then
  say "Logging in to Cloudflare (a browser window opens)"
  $WRANGLER login
fi
WHOAMI=$($WRANGLER whoami 2>&1)
ACCOUNTS=$(printf '%s\n' "$WHOAMI" | python3 -c '
import re, sys
seen = []
for line in sys.stdin:
    m = re.search(r"([0-9a-f]{32})", line)
    if not m or m.group(1) in [s[1] for s in seen]:
        continue
    name = line.split("│")[1].strip() if "│" in line else line.split(m.group(1))[0].strip(" |")
    seen.append((name or "account", m.group(1)))
for name, aid in seen:
    print(aid + "\t" + name)
')
[ -n "$ACCOUNTS" ] || die "no account id in 'wrangler whoami' output:
$WHOAMI"

if [ -n "${CLOUDFLARE_ACCOUNT_ID:-}" ]; then
  ACCOUNT_ID=$CLOUDFLARE_ACCOUNT_ID
elif [ "$(printf '%s\n' "$ACCOUNTS" | wc -l | tr -d ' ')" = "1" ]; then
  ACCOUNT_ID=$(printf '%s\n' "$ACCOUNTS" | cut -f1)
else
  say "Several Cloudflare accounts:"
  printf '%s\n' "$ACCOUNTS" | awk -F'\t' '{printf "  %d) %s  %s\n", NR, $2, $1}'
  printf 'Which one deploys the game? [1] '
  read -r pick
  pick=${pick:-1}
  ACCOUNT_ID=$(printf '%s\n' "$ACCOUNTS" | sed -n "${pick}p" | cut -f1)
  [ -n "$ACCOUNT_ID" ] || die "no account number $pick"
fi
say "Cloudflare account: $ACCOUNT_ID"

# --- API token ----------------------------------------------------------------
cf() {  # cf METHOD PATH TOKEN [JSON BODY]
  local args=(-sS -X "$1" "$API$2" -H "Authorization: Bearer $3" -H "Content-Type: application/json")
  [ $# -ge 4 ] && args+=(--data "$4")
  curl "${args[@]}"
}
json() { python3 -c "import json,sys; d=json.load(sys.stdin); $1"; }

# custom domains from wrangler.jsonc, e.g. sudoku.iante.xyz
DOMAINS=$(python3 -c '
import re
src = open("wrangler.jsonc").read()
for m in re.finditer(r"\"pattern\"\s*:\s*\"([^\"]+)\"[^}]*\"custom_domain\"\s*:\s*true", src):
    print(m.group(1))
')
DOMAIN_LIST=$(printf '%s' "$DOMAINS" | tr '\n' ' ')
if [ -n "$DOMAINS" ]; then
  say "Custom domain(s): $DOMAIN_LIST"
fi

TOKEN=""
if [ -n "${CF_BOOTSTRAP_TOKEN:-}" ]; then
  say "Creating a Workers-only token with your bootstrap token"
  PGROUPS=$(cf GET /user/tokens/permission_groups "$CF_BOOTSTRAP_TOKEN")
  printf '%s' "$PGROUPS" | json 'sys.exit(0 if d.get("success") else 1)' \
    || die "the bootstrap token cannot list permissions (make it from the 'Create Additional Tokens' template)"
  BODY=$(printf '%s' "$PGROUPS" | ACCOUNT_ID="$ACCOUNT_ID" TOKEN_NAME="$TOKEN_NAME" python3 -c '
import json, os, sys
account_perms = ["Workers Scripts Write", "Account Settings Read"]
zone_perms = ["Workers Routes Write", "Zone Read"]   # for the custom domain
groups = {g["name"]: g["id"] for g in json.load(sys.stdin)["result"]}
missing = [w for w in account_perms + zone_perms if w not in groups]
if missing:
    sys.exit("permission groups not found: " + ", ".join(missing))
acct = "com.cloudflare.api.account." + os.environ["ACCOUNT_ID"]
print(json.dumps({
    "name": os.environ["TOKEN_NAME"],
    "policies": [
        {"effect": "allow", "resources": {acct: "*"},
         "permission_groups": [{"id": groups[w]} for w in account_perms]},
        {"effect": "allow", "resources": {acct: {"com.cloudflare.api.account.zone.*": "*"}},
         "permission_groups": [{"id": groups[w]} for w in zone_perms]},
    ],
}))')
  MADE=$(cf POST /user/tokens "$CF_BOOTSTRAP_TOKEN" "$BODY")
  TOKEN=$(printf '%s' "$MADE" | json 'print(d["result"]["value"] if d.get("success") else "")')
  [ -n "$TOKEN" ] || die "Cloudflare refused to create the token: $(printf '%s' "$MADE" | json 'print(d.get("errors"))')"
else
  URL=https://dash.cloudflare.com/profile/api-tokens
  say "Create the token in the Cloudflare dashboard"
  echo "  1. On $URL press 'Create Token'"
  echo "  2. Use the 'Edit Cloudflare Workers' template"
  echo "  3. Account Resources: Include -> your account"
  echo "     Zone Resources: Include -> Specific zone -> the zone of your domain (${DOMAIN_LIST% }) or All zones"
  echo "  4. Continue to summary -> Create Token -> copy it"
  if command -v open >/dev/null 2>&1; then open "$URL" || true
  elif command -v xdg-open >/dev/null 2>&1; then xdg-open "$URL" >/dev/null 2>&1 || true
  fi
  printf 'Paste the token (hidden): '
  read -rs TOKEN
  echo
  [ -n "$TOKEN" ] || die "no token given"
fi

# --- check it works before storing it ---------------------------------------
say "Checking the token"
VERIFY=$(cf GET /user/tokens/verify "$TOKEN")
printf '%s' "$VERIFY" | json 'sys.exit(0 if d.get("success") and d["result"]["status"] == "active" else 1)' \
  || die "the token is not active: $(printf '%s' "$VERIFY" | json 'print(d.get("errors"))')"
SCRIPTS=$(cf GET "/accounts/$ACCOUNT_ID/workers/scripts" "$TOKEN")
printf '%s' "$SCRIPTS" | json 'sys.exit(0 if d.get("success") else 1)' \
  || die "the token cannot see Workers on account $ACCOUNT_ID: $(printf '%s' "$SCRIPTS" | json 'print(d.get("errors"))')"
echo "  token is active and can manage Workers on the account"
for d in $DOMAINS; do
  # the zone is the shortest suffix of the name that Cloudflare knows
  zone=""
  rest=$d
  while [ "${rest#*.}" != "$rest" ]; do
    found=$(cf GET "/zones?name=$rest&account.id=$ACCOUNT_ID" "$TOKEN" | json 'print(d["result"][0]["name"] if d.get("success") and d.get("result") else "")')
    [ -n "$found" ] && zone=$found
    rest=${rest#*.}
  done
  if [ -n "$zone" ]; then
    echo "  $d: zone $zone is on the account and the token can see it"
  else
    echo "  warning: the token cannot see a Cloudflare zone for $d on account $ACCOUNT_ID." >&2
    echo "  Deploys will fail on the custom domain until the zone is on this account and" >&2
    echo "  the token has Zone > Workers Routes > Edit on it." >&2
  fi
done

# --- store both as GitHub secrets ------------------------------------------
say "Saving the GitHub secrets on $REPO"
printf '%s' "$ACCOUNT_ID" | gh secret set CLOUDFLARE_ACCOUNT_ID --repo "$REPO"
printf '%s' "$TOKEN" | gh secret set CLOUDFLARE_API_TOKEN --repo "$REPO"
TOKEN=""

say "Done. Every push to main now deploys the web build to Cloudflare."
for d in $DOMAINS; do echo "  it will be served at https://$d"; done
printf 'Run the build and deploy for main right now? [y/N] '
read -r now
case "$now" in
  y|Y|yes|д|Д|да)
    gh workflow run build.yml --repo "$REPO" --ref main
    echo "  started: gh run watch --repo $REPO   (or the Actions tab)"
    ;;
esac
