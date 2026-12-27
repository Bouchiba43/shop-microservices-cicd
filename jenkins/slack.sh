#!/usr/bin/env bash
# Connects Jenkins to Slack: checks the token, sends a test message, then keeps
# the token in jenkins/.env. The token is never displayed.
set -euo pipefail
cd "$(dirname "$0")"

fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

[ -f .env ] || fail "Run this first: make setup"

read -r -p "Slack channel [ci]: " channel
channel=${channel:-ci}
channel=${channel#\#}
[[ $channel =~ ^[a-z0-9_-]+$ ]] || fail "This is not a channel name."
read -r -s -p "Bot User OAuth Token (hidden, starts with xoxb-): " token
echo
[[ $token =~ ^xoxb-[A-Za-z0-9-]+$ ]] || fail "The token must start with xoxb-."

# The token goes through a pipe, so that it is not visible in the list of processes.
answer=$(curl -sS -m 15 -K <(printf 'header = "Authorization: Bearer %s"\n' "$token") \
  --data-urlencode "channel=#$channel" \
  --data-urlencode "text=Jenkins is connected to this channel." \
  https://slack.com/api/chat.postMessage)

case $answer in
  *'"ok":true'*) echo "Test message sent to #$channel" ;;
  *not_in_channel*) fail "Type this in #$channel, then run the command again: /invite @jenkins" ;;
  *channel_not_found*) fail "There is no public channel #$channel in this workspace." ;;
  *invalid_auth* | *token_revoked* | *account_inactive*) fail "Slack refuses this token." ;;
  *missing_scope*) fail "The app needs the permission chat:write." ;;
  *) fail "Slack did not accept the message: $(sed -n 's/.*"error":"\([a-z_]*\)".*/\1/p' <<< "$answer")" ;;
esac

# Replace the two settings and leave the others as they are.
umask 077
new=$(mktemp .env.XXXXXX)
trap 'rm -f "$new"' EXIT
grep -vE '^SLACK_(TOKEN|CHANNEL)=' .env > "$new" || true
printf 'SLACK_CHANNEL=%s\nSLACK_TOKEN=%s\n' "$channel" "$token" >> "$new"
mv "$new" .env
echo "Saved in jenkins/.env. To use it in Jenkins: make setup"
