#!/usr/bin/env bash
# Holfuy station 617 (Mary Ann Bay, Tasmanian Hang gliding/Paragliding Association) -> data/holfuy.json (latest + rolling 24 h).
# Holfuy's data API needs a per-station API password that the station owner (THPA) has to approve and give us.
# It is read from the HOLFUY_KEY repository secret. Never put it in a file: the site is public.
# Live API: https://api.holfuy.com/live/?s=<station>&pw=<password>&m=JSON&tu=C&su=knots   (dateTime is UTC)
set -u
cd "$(dirname "$0")/.."
mkdir -p data
if [ -z "${HOLFUY_KEY:-}" ]; then echo "HOLFUY_KEY not set: skipping Holfuy"; exit 0; fi
ID=617; NAME="Mary Ann Bay (Holfuy, THPA)"; LAT=-42.97635; LON=147.39341
NOW=$(date -u +%Y-%m-%dT%H:%M:%SZ)
BASE="${HOLFUY_URL:-https://api.holfuy.com/live/}"
j=$(curl -sf -m 25 -G "$BASE" --data-urlencode "s=$ID" --data-urlencode "pw=$HOLFUY_KEY" -d "m=JSON&tu=C&su=knots") \
  || { echo "Holfuy request failed" >&2; exit 0; }
echo "$j" | jq -e '.wind.speed != null and .dateTime != null' >/dev/null 2>&1 \
  || { echo "Holfuy: no wind reading ($(echo "$j" | jq -r '.error // "unexpected reply"' 2>/dev/null))" >&2; exit 0; }
cur=$(echo "$j" | jq -c --arg id "$ID" --arg name "$NAME" --argjson lat "$LAT" --argjson lon "$LON" '
  {id:$id,name:$name,lat:$lat,lon:$lon,kn:.wind.speed,gust:.wind.gust,dir:.wind.direction,
   time:((.dateTime|sub(" ";"T")|sub("Z$";""))+"Z")}')
[ -s data/holfuy.json ] || echo '{"stations":[]}' > data/holfuy.json
jq -c -n --argjson cur "$cur" --slurpfile prev data/holfuy.json --arg now "$NOW" '
  ($prev[0].stations // [] | map(select(.id==$cur.id)) | .[0].h // []) as $h
  | {updated:$now, stations:[$cur + {h: (($h + [[$cur.time,$cur.kn,$cur.gust,$cur.dir]]) | unique_by(.[0])
      | map(select(.[0] > (($now|fromdateiso8601) - 90000 | todateiso8601))))}]}' > /tmp/holfuy_next.json \
  && mv /tmp/holfuy_next.json data/holfuy.json
echo "holfuy.json: $(jq -r '.stations[0]|"\(.kn) kn gust \(.gust) dir \(.dir) at \(.time), \(.h|length) points"' data/holfuy.json)"
