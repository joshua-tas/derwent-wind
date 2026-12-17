# Derwent wind

**Live site: <https://joshua-tas.github.io/derwent-wind/>**

Live wind map for the Derwent River and Hobart, Tasmania: an arrow for every station pointing downwind, the speed in knots above it, coloured white → blue (14 kn) → red (28+ kn).
Tap a station for the average, gust and direction with a 24-hour and a last-hour graph. Layers can be switched on and off from the **Layers** button.
It also shows live **current meters** (thin black arrows pointing the way the water flows, with a speed per depth band) and the **Hobart tide gauge** (measured against predicted height).

On an iPhone: open the link in Safari → Share → **Add to Home Screen** for a full-screen app.

## Data sources

| Layer | Source | Access | Update |
|---|---|---|---|
| TasPorts wind – Hobart Beacon (Newtown), Tasman Bridge North and South, Port Tower, John Garrow Light | [TasPorts Hobart](https://metocean.tasports.com.au/hobart-standby) (REMS API) | live in the browser | ~1 min |
| Currents – Risdon, Tasman Bridge North and South | TasPorts Hobart | live in the browser | ~1 min |
| Tide gauge – Hobart Mac 6 | TasPorts Hobart | live in the browser | ~10 min |
| Holfuy – Mary Ann Bay (station 617, THPA) | [Holfuy](https://holfuy.com/en/weather/617), data shared by the station owner (THPA) | fetched by the Action with a Holfuy API key kept as the `HOLFUY_KEY` repository secret; until the key is added it shows as a link-only spot | every ~5 min |
| BOM stations (11: Hobart, Hobart Airport, Dennes Point, Grove, Kunanyi, Cape Bruny, Dunalley, Campania, Bushy Park, Dover, Maria Island) | [Bureau of Meteorology](https://www.bom.gov.au/tas/observations/tasall.shtml) | fetched by the Action | half-hourly |
| Open-Meteo wind model grid (8 points) and 3 link-only sites (Windfinder, Seabreeze, WillyWeather) | [Open-Meteo](https://open-meteo.com/) | live in the browser | hourly (model) |

Not included: the CSIRO Battery Point anemometer (its page stopped updating in 2020). TasPorts station positions were read from the TasPorts Hobart map page; BOM positions are approximate.

Readings are the property of the organisations above; this project only displays them. Model layers are estimates, not measurements.

## How it works

- Static site (`index.html`, no server). Everything specific to this place is in `index.html`: stations, positions, map centre, time zone; the Action scripts are in `scripts/`.
- A GitHub Action ([`update-wind.yml`](.github/workflows/update-wind.yml)) samples the sources about every 5 minutes. It runs for ~55 minutes and then starts itself again; the 30-minute cron line is only a safety net.
- Sources that block browsers (e.g. BOM) are fetched by the Action into `data/*.json`; sources with open access are read live in the browser.

## Historical data

Every reading is stored in [`data/log/`](data/log/) as one CSV per local day (`YYYY-MM-DD.csv`, time zone Australia/Hobart for the day boundary):

`time_utc,source,id,name,lat,lon,kn,gust_kn,dir_deg`

Direction is where the wind blows **from**, in degrees. Sources: `bom`, `tpw` (TasPorts wind), `tpc` (current, all depths; `kn` is the speed and `dir_deg` is the direction the water flows **towards**) with `tpc1`–`tpc3` for the 0–4 m, 4–8 m and 8–12 m bands, `tpt` (tide: the `kn` column holds the measured height in metres and `gust_kn` the predicted height), `holfuy` (Mary Ann Bay, when the key is set), `openmeteo` (model). Rows are de-duplicated, so gaps fill in when a source catches up. The Layers panel on the site lists the days and links to each file.

## Run locally

```
python3 -m http.server 8000      # then open http://127.0.0.1:8000
bash scripts/fetch-bom.sh && bash scripts/fetch-tp.sh && bash scripts/log-data.sh   # fetch + log once (needs curl and jq)
```

## Other sites in this family

- [Corio Bay wind](https://joshua-tas.github.io/corio-bay-wind/) – Geelong, Victoria
- [Port Dalrymple wind](https://joshua-tas.github.io/port-dalrymple-wind/) – Tamar River, Tasmania
- [Port Phillip wind](https://joshua-tas.github.io/port-phillip-wind/) – Port Phillip Bay, Victoria
