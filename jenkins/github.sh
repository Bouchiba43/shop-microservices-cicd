#!/usr/bin/env bash
# Lets Jenkins test the branches and pull requests: checks the GitHub token, then
# keeps it in jenkins/.env. The token is never displayed.
set -euo pipefail
cd "$(dirname "$0")"

API=${GITHUB_API:-https://api.github.com}

fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
setting() { sed -n "s/^$1=//p" .env; }

[ -f .env ] || fail "Run this first: make setup"

repo=$(setting PIPELINE_REPO)
repo=${repo:-https://github.com/Bouchiba43/shop-microservices-cicd.git}
repo=${repo%.git}
repo=${repo#https://github.com/}

echo "Repository: $repo"
read -r -s -p "Fine-grained token (hidden, starts with github_pat_): " token
echo
[[ $token =~ ^github_pat_[A-Za-z0-9_]+$ ]] || fail "The token must start with github_pat_."

# Status code of a request. The token goes through a pipe, so that it is not
# visible in the list of processes.
call() {
  curl -sS -m 15 -o /dev/null -w '%{http_code}' -K <(printf 'header = "Authorization: Bearer %s"\n' "$token") "$@"
}

case $(call "$API/repos/$repo/pulls") in
  200) ;;
  401) fail "GitHub refuses this token." ;;
  403 | 404) fail "The token needs access to $repo, with Pull requests: Read-only." ;;
  *) fail "GitHub does not answer correctly. Try again." ;;
esac

# A commit that does not exist: 422 means that the token may write a status, and
# nothing is written.
case $(call -d '{"state":"success"}' "$API/repos/$repo/statuses/0000000000000000000000000000000000000000") in
  422) ;;
  403 | 404) fail "The token needs the permission Commit statuses: Read and write." ;;
  *) fail "GitHub does not answer correctly. Try again." ;;
esac
echo "The token works"

# Replace this setting and leave the others as they are.
umask 077
new=$(mktemp .env.XXXXXX)
trap 'rm -f "$new"' EXIT
grep -v '^GITHUB_TOKEN=' .env > "$new" || true
printf 'GITHUB_TOKEN=%s\n' "$token" >> "$new"
mv "$new" .env
echo "Saved in jenkins/.env. To use it in Jenkins: make setup"
