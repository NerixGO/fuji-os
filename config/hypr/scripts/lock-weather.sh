#!/usr/bin/env bash
# Lock screen weather line, e.g. "☀ 21°  San Terenzo" (location from the Quickshell weather panel)
# Nothing when weather is off in Fuji Settings → Weather; °F when imperial units are chosen
f="$HOME/.config/quickshell/weather.json"
[ -f "$f" ] || exit 0
units=$(python3 -c "
import json
try: w = json.load(open('$HOME/.config/fuji/settings.json')).get('weather', {})
except Exception: w = {}
print('off' if w.get('enabled') is False else w.get('units', 'metric'))" 2>/dev/null)
[ "$units" = off ] && exit 0
extra=""; [ "$units" = imperial ] && extra="&temperature_unit=fahrenheit"
read -r lat lon name < <(python3 -c "import json; d=json.load(open('$f')); print(d['lat'], d['lon'], d['name'])")
curl -sf -m 3 "https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon&current=temperature_2m,weather_code,is_day$extra" |
python3 -c "
import json,sys
c=json.load(sys.stdin)['current']; w=c['weather_code']; day=c['is_day']==1
icon='☀' if w==0 and day else '☾' if w==0 else '⛅' if w<=2 else '☁' if w<=48 else '🌧' if w<=67 or 80<=w<=82 else '❄' if w<=86 else '⛈'
print(f\"{icon}  {round(c['temperature_2m'])}°   $name\")" 2>/dev/null
