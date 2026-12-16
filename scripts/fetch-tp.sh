#!/usr/bin/env bash
# TasPorts Hobart (REMS, metoceanapi.tasports.com.au) -> data/tp.json: 5 wind stations, 3 current meters, tide gauge,
# each with the last 24 h at 10-minute resolution. The website reads the same API live; this file feeds the daily logs.
# Views: 17 wind, 61/127/128 currents (Risdon / Tasman Bridge North / South), 38 tide.
set -u
cd "$(dirname "$0")/.."
mkdir -p data
NOW=$(date -u +%Y-%m-%dT%H:%M:%SZ)
rems(){ # view duration_ms minInterval
  local P; P=$(jq -nc --argjson v "$1" --arg ts "$(date -u +%Y-%m-%dT%H:%M:%S.000Z)" --argjson d "$2" --arg mi "$3" \
    '{viewid:$v,timestamp:$ts,duration:$d,retrieveLatest:false,timeOffset:-11,minInterval:$mi,decimateData:false,padMissingValues:false}')
  curl -sf -m 60 -G --data-urlencode "Parameters=$P" "https://metoceanapi.tasports.com.au/Rems"; }
W=$(rems 17 86400000 00:10:00) || { echo "TasPorts wind failed" >&2; exit 0; }
C1=$(rems 61 86400000 00:10:00) || C1='{"Models":[]}'
C2=$(rems 127 86400000 00:10:00) || C2='{"Models":[]}'
C3=$(rems 128 86400000 00:10:00) || C3='{"Models":[]}'
T=$(rems 38 86400000 00:10:00) || T='{"Models":[]}'
jq -n -c --arg now "$NOW" --argjson W "$W" --argjson C1 "$C1" --argjson C2 "$C2" --argjson C3 "$C3" --argjson T "$T" '
def num: (try tonumber catch null) | if . != . then null else . end;
def iso: (./1000|floor|todate);
def ser(m; f): [(m // []) | reverse[] | .Timestamp as $t | .FieldsJson as $x | [($t|iso)] + (f|map($x[.]|num))];
def wind($e;$n;$la;$lo): ser($W.Models; [$e+".WS60s10m",$e+".WS3s10m",$e+".WD60s"]) as $h
  | {id:("tpw"+$e),name:$n,lat:$la,lon:$lo,h:$h} | . + (if ($h|length)>0 then {time:$h[-1][0],kn:$h[-1][1],gust:$h[-1][2],dir:$h[-1][3]} else {} end);
def cur($e;$n;$la;$lo;$M): ser($M.Models; [$e+".Speed0",$e+".Direction0",$e+".Speed1",$e+".Direction1",$e+".Speed2",$e+".Direction2",$e+".Speed3",$e+".Direction3"]) as $h
  | {id:("tpc"+$e),name:$n,lat:$la,lon:$lo,h:$h} | . + (if ($h|length)>0 then {time:$h[-1][0],kn:$h[-1][1],dir:$h[-1][2],bands:$h[-1][3:]} else {} end);
{updated:$now,
 wind:[wind("612";"Hobart Beacon (Newtown)";-42.8432;147.3312), wind("601";"Tasman Bridge North";-42.8658;147.3457),
       wind("607";"Tasman Bridge South";-42.8660;147.3475), wind("602";"Hobart Port Tower";-42.8831;147.3398),
       wind("613";"John Garrow Light";-42.9162;147.3682)] | map(select(.kn != null)),
 cur:[cur("619";"Risdon";-42.8349;147.3267;$C1), cur("603";"Tasman Bridge North";-42.8629;147.3467;$C2), cur("604";"Tasman Bridge South";-42.8673;147.3469;$C3)] | map(select(.kn != null)),
 tide:(ser($T.Models; ["617.Tide1","617.PredTide1","617.ResidTideHt"]) as $h
   | {id:"tpt617",name:"Hobart Mac 6 tide gauge",lat:-42.8775,lon:147.3428,h:$h} | . + (if ($h|length)>0 then {time:$h[-1][0],m:$h[-1][1],p:$h[-1][2],r:$h[-1][3]} else {} end))}' > /tmp/tp_new.json \
 && [ "$(jq '.wind|length' /tmp/tp_new.json)" -gt 0 ] && mv /tmp/tp_new.json data/tp.json
echo "tp.json: $(jq -c "[(.wind|length),(.cur|length),(.tide.h|length)]" data/tp.json 2>/dev/null)"
