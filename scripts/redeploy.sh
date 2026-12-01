#!/usr/bin/env bash
# Pull the latest code and redeploy Learn Chants (Hosting + Firestore rules).
#
#   ./scripts/redeploy.sh <admin-google-email>
#
# Safe to re-run. Stops on the first error, so an old build is never deployed.
set -euo pipefail

EMAIL="${1:-}"
if [[ "$EMAIL" != *@* ]]; then
  echo "usage: $0 <admin-google-email>" >&2
  exit 1
fi
EMAIL="$(printf '%s' "$EMAIL" | tr '[:upper:]' '[:lower:]')"
cd "$(dirname "$0")/.."
PROJECT="$(node -e 'console.log(JSON.parse(require("fs").readFileSync(".firebaserc","utf8")).projects.default)')"

echo "▶ Tools"
command -v pnpm >/dev/null || npm i -g pnpm@10
command -v firebase >/dev/null || npm i -g firebase-tools

echo "▶ Latest code"
git checkout firestore.rules
git pull --ff-only
git log -1 --oneline

echo "▶ Admin email in the rules: $EMAIL"
sed -i -E "s/return '[^']*@[^']*';/return '$EMAIL';/" firestore.rules
grep -q "return '$EMAIL';" firestore.rules

echo "▶ Build (takes 1-3 minutes, please wait)"
pnpm install
rm -rf apps/web/dist
pnpm --filter web build
test -f apps/web/dist/index.html

echo "▶ Deploy to $PROJECT"
export FIREBASE_HOSTING_UPLOAD_CONCURRENCY="${FIREBASE_HOSTING_UPLOAD_CONCURRENCY:-4}"
for attempt in 1 2 3; do
  if firebase deploy --only hosting,firestore --project "$PROJECT"; then break; fi
  [[ $attempt == 3 ]] && { echo "Deploy failed 3 times. Run this script again." >&2; exit 1; }
  echo "  retrying in 15s…"; sleep 15
done

cat <<EOF

✅ Done: https://$PROJECT.web.app
   Close and reopen the site (or Ctrl+Shift+R) to see the new version.
EOF
