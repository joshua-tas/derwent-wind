#!/usr/bin/env bash
# BOM Hobart-area stations -> data/bom.json (latest reading + last ~24 h of half-hourly readings in h).
# BOM blocks browsers (no CORS), so the GitHub Action fetches it. Needs: curl, jq.
set -u
cd "$(dirname "$0")/.."
mkdir -p data
UA="Mozilla/5.0 (derwent-wind-dashboard)"
NOW=$(date -u +%Y-%m-%dT%H:%M:%SZ)

# id|name|lat|lon  (BOM feed IDT60901.<id>.json; coordinates from BOM station lists, a few approximate)
STATIONS="94970|Hobart (Ellerslie Road)|-42.8897|147.3278
94619|Hobart Airport|-42.8339|147.5033
94988|Dennes Point (Bruny Island)|-43.0655|147.3475
95977|Grove|-43.0|147.07
95979|Kunanyi / Mount Wellington (1270 m)|-42.8956|147.2358
95967|Cape Bruny|-43.4933|147.1472
94951|Dunalley|-42.89|147.81
95972|Campania|-42.7|147.4
94964|Bushy Park|-42.7|146.9
94961|Dover|-43.3|147.0
95988|Maria Island|-42.69|148.03"

read -r -d '' PROG <<'JQ'
def iso: if (.|length)==14 then "\(.[0:4])-\(.[4:6])-\(.[6:8])T\(.[8:10]):\(.[10:12]):\(.[12:14])Z" else null end;
def deg: ({"N":0,"NNE":22.5,"NE":45,"ENE":67.5,"E":90,"ESE":112.5,"SE":135,"SSE":157.5,"S":180,"SSW":202.5,"SW":225,"WSW":247.5,"W":270,"WNW":292.5,"NW":315,"NNW":337.5}[.] // null);
.observations.data as $all
| ($all | map(select(.wind_spd_kt != null))) as $d
| if ($d|length)==0 then empty else
  $d[0] as $l
  | {id:$id, name:$name, lat:$lat, lon:$lon,
     dir:($l.wind_dir|deg), kn:$l.wind_spd_kt, gust:$l.gust_kt, time:($l.aifstime_utc|iso),
     h:($d[0:48] | reverse | map([(.aifstime_utc|iso), .wind_spd_kt, .gust_kt, (.wind_dir|deg)]))} end
JQ

echo '[]' > /tmp/bom_stations.json
while IFS='|' read -r id name lat lon; do
  j=$(curl -sf -m 25 -A "$UA" "https://www.bom.gov.au/fwo/IDT60901/IDT60901.$id.json") || { echo "BOM $id failed" >&2; continue; }
  echo "$j" | jq -c --arg id "$id" --arg name "$name" --argjson lat "$lat" --argjson lon "$lon" "$PROG" > /tmp/bom_one.json || continue
  [ -s /tmp/bom_one.json ] || { echo "BOM $id: no wind data" >&2; continue; }
  jq -s --slurpfile acc /tmp/bom_stations.json '$acc[0] + .' /tmp/bom_one.json > /tmp/bom_next.json && mv /tmp/bom_next.json /tmp/bom_stations.json
done <<< "$STATIONS"
if [ "$(jq length /tmp/bom_stations.json)" -gt 0 ]; then
  jq -c --arg now "$NOW" '{updated:$now,stations:.}' /tmp/bom_stations.json > data/bom.json
  echo "bom.json: $(jq '.stations|length' data/bom.json) stations"
else echo "BOM: nothing fetched, keeping previous data/bom.json"; fi
