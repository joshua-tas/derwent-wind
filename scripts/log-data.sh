#!/usr/bin/env bash
# Appends every reading we have to one CSV per day (Hobart local date): data/log/YYYY-MM-DD.csv
#   time_utc,source,id,name,lat,lon,kn,gust_kn,dir_deg
# sources:
#   bom       BOM station wind (kn, gust, direction wind blows FROM)
#   tpw       TasPorts wind (60 s average scaled to 10 m, 3 s gust, direction FROM)
#   tpc       TasPorts current, all depths (kn = speed, gust_kn empty, dir_deg = direction the water flows TOWARDS)
#   tpc1-3    same for the 0-4 m / 4-8 m / 8-12 m depth bands
#   tpt       TasPorts tide gauge (kn column = measured height in metres, gust_kn column = predicted height in metres)
#   holfuy    Holfuy station 617 Mary Ann Bay (kn, gust, direction FROM), only when the HOLFUY_KEY secret is set
#   openmeteo model wind, hourly
# Rows are de-duplicated on (time_utc, source, id), so re-running is safe and gaps backfill automatically.
# Also writes data/log/index.json (list of days) for the website.
set -u
cd "$(dirname "$0")/.."
export TZ=Australia/Hobart
mkdir -p data/log
NOW=$(date -u +%Y-%m-%dT%H:%M:%SZ)
: > /tmp/rows.txt

TO_ROWS='.[] | select(.[0] != null and .[6] != null)
  | ((.[0]|fromdateiso8601|strflocaltime("%Y-%m-%d")) + "|" + (map(if . == null then "" else tostring end) | join(",")))'

[ -s data/bom.json ] && jq -r '[.stations[] | . as $s | $s.h[] | [.[0],"bom",$s.id,$s.name,$s.lat,$s.lon,.[1],.[2],.[3]]] | '"$TO_ROWS" data/bom.json >> /tmp/rows.txt
[ -s data/holfuy.json ] && jq -r '[.stations[] | . as $s | $s.h[] | [.[0],"holfuy",$s.id,$s.name,$s.lat,$s.lon,.[1],.[2],.[3]]] | '"$TO_ROWS" data/holfuy.json >> /tmp/rows.txt
if [ -s data/tp.json ]; then
  jq -r '[.wind[] | . as $s | $s.h[] | [.[0],"tpw",$s.id,$s.name,$s.lat,$s.lon,.[1],.[2],.[3]]] | '"$TO_ROWS" data/tp.json >> /tmp/rows.txt
  jq -r '[.cur[] | . as $s | $s.h[] as $p | ([$p[0],"tpc",$s.id,$s.name,$s.lat,$s.lon,$p[1],null,$p[2]]),
          ([$p[0],"tpc1",$s.id,$s.name,$s.lat,$s.lon,$p[3],null,$p[4]]), ([$p[0],"tpc2",$s.id,$s.name,$s.lat,$s.lon,$p[5],null,$p[6]]),
          ([$p[0],"tpc3",$s.id,$s.name,$s.lat,$s.lon,$p[7],null,$p[8]])] | '"$TO_ROWS" data/tp.json >> /tmp/rows.txt
  jq -r '[.tide | . as $s | $s.h[] | [.[0],"tpt",$s.id,$s.name,$s.lat,$s.lon,.[1],.[2],null]] | '"$TO_ROWS" data/tp.json >> /tmp/rows.txt
fi

# Open-Meteo model (hourly, last ~24 h) for the same points as the map
POINTS="Derwent entrance (model)|-43.05|147.40
Storm Bay (model)|-43.15|147.55
Mid Derwent (model)|-42.98|147.33
Hobart (model)|-42.89|147.32
Upper Derwent (model)|-42.78|147.20
Frederick Henry Bay (model)|-42.88|147.65
D'Entrecasteaux Channel (model)|-43.20|147.25
Bruny Island north (model)|-43.10|147.38
Windfinder - Hobart|-42.8339|147.5033
Seabreeze - Derwent Park|-42.8328|147.2956
WillyWeather - Hobart|-42.8826|147.3334"
LATS=$(echo "$POINTS" | cut -d'|' -f2 | paste -sd, -); LONS=$(echo "$POINTS" | cut -d'|' -f3 | paste -sd, -)
if om=$(curl -sf -m 30 "https://api.open-meteo.com/v1/forecast?latitude=$LATS&longitude=$LONS&hourly=wind_speed_10m,wind_gusts_10m,wind_direction_10m&past_days=1&forecast_days=1&wind_speed_unit=kn&timezone=UTC"); then
  names=$(echo "$POINTS" | cut -d'|' -f1 | jq -R . | jq -s -c .)
  echo "$om" | jq -r --argjson names "$names" --arg now "$NOW" '
    (if type=="array" then . else [.] end) as $all
    | [range(0; $all|length) as $i | $all[$i] as $o
       | range(0; $o.hourly.time|length) as $j
       | [($o.hourly.time[$j] + ":00Z"), "openmeteo", ("om" + ($i|tostring)), $names[$i], $o.latitude, $o.longitude,
          $o.hourly.wind_speed_10m[$j], $o.hourly.wind_gusts_10m[$j], $o.hourly.wind_direction_10m[$j]]
       | select(.[0] <= $now)] | '"$TO_ROWS" >> /tmp/rows.txt
else
  echo "Open-Meteo fetch failed: model rows skipped" >&2
fi

HEADER="time_utc,source,id,name,lat,lon,kn,gust_kn,dir_deg"
for day in $(cut -d'|' -f1 /tmp/rows.txt | sort -u); do
  f="data/log/$day.csv"
  { [ -s "$f" ] && tail -n +2 "$f"; grep "^$day|" /tmp/rows.txt | cut -d'|' -f2-; } \
    | sort -t, -k1,1 -k2,2 -k3,3 -u > /tmp/day.body
  { echo "$HEADER"; cat /tmp/day.body; } > "$f"
  echo "$f: $(wc -l < /tmp/day.body) rows"
done
ls data/log/*.csv 2>/dev/null | sed 's#.*/##; s#\.csv$##' | sort | jq -R . | jq -s -c . > data/log/index.json
