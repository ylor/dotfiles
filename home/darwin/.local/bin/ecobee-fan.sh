#!/bin/sh
# Run the Ecobee fan for <minutes>. Credentials: ~/.config/ecobee/env
set -eu

[ $# -ge 1 ] || { echo "Usage: ${0##*/} <minutes>" >&2; exit 1; }
command -v jq >/dev/null || { echo "Error: jq is not installed." >&2; exit 1; }

. "${XDG_CONFIG_HOME:-$HOME/.config}/ecobee/env"

token=$(curl -fsS https://api.ecobee.com/token \
  -d grant_type=refresh_token \
  -d client_id="$ECOBEE_API_KEY" \
  -d refresh_token="$ECOBEE_REFRESH_TOKEN" | jq -er .access_token)

payload=$(jq -n --arg d "$(date +%Y-%m-%d)" --arg t "$(date -v+"$1"M +%H:%M:%S)" '{
  selection: {selectionType: "registered"},
  functions: [{type: "setHold", params: {holdType: "dateTime", fan: "on", endDate: $d, endTime: $t}}]
}')

curl -fsS https://api.ecobee.com/1/thermostat \
  -H "Authorization: Bearer $token" \
  -H "Content-Type: application/json" \
  -d "$payload"
