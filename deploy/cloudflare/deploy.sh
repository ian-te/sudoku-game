#!/usr/bin/env bash
# Deploy the web build to Cloudflare Workers with your local wrangler.
#   ./deploy.sh [web-build-dir]   (default: ../../build/web)
# Log in once with `wrangler login`, or set CLOUDFLARE_API_TOKEN and
# CLOUDFLARE_ACCOUNT_ID. Set WRANGLER to use another command (e.g. "npx wrangler").
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
"$HERE/prepare.sh" "${1:-$HERE/../../build/web}"
cd "$HERE"
${WRANGLER:-wrangler} deploy
