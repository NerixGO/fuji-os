pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Weather from Open-Meteo (free, no account). The location is chosen in the weather panel and
// saved in ~/.config/quickshell/weather.json.
Singleton {
    id: root

    property var location: null // { name, region, country, lat, lon }
    property var current: null  // { temp, feels, humidity, wind, windDir, gusts, code, isDay, pressure, uv, visibility, clouds }
    property var hourly: []     // next 12 hours: [{ time, temp, code, rain }]
    property var hours: []      // all 7 days, hour by hour: [{ date, time, hour, temp, feels, code, rain, mm, isDay, wind }]
    property var daily: []      // 7 days: [{ date, max, min, code, rain, sum, sunrise, sunset, uv, windMax, windDir }]
    property var aqi: null      // { value, pm25 } (European air quality index)
    property date updated: new Date()
    property var results: []    // location search results
    // Fuji Settings → Weather: off = no weather anywhere and nothing fetched
    readonly property bool enabled: Settings.weather.enabled
    readonly property bool imperial: Settings.weather.units === "imperial"
    readonly property string windUnit: imperial ? "mph" : "km/h"
    onEnabledChanged: if (enabled) refresh()
    onImperialChanged: refresh()
    property bool loading: false
    property string error: ""

    function describe(code) {
        if (code === 0) return "Clear";
        if (code <= 2) return "Partly cloudy";
        if (code === 3) return "Cloudy";
        if (code <= 48) return "Fog";
        if (code <= 57) return "Drizzle";
        if (code <= 67) return "Rain";
        if (code <= 77) return "Snow";
        if (code <= 82) return "Showers";
        if (code <= 86) return "Snow showers";
        return "Thunderstorm";
    }

    function icon(code, isDay) {
        if (code === 0) return isDay ? "sunny" : "clear_night";
        if (code <= 2) return isDay ? "partly_cloudy_day" : "partly_cloudy_night";
        if (code === 3) return "cloud";
        if (code <= 48) return "foggy";
        if (code <= 57) return "rainy_light";
        if (code <= 67) return "rainy";
        if (code <= 77) return "weather_snowy";
        if (code <= 82) return "rainy_heavy";
        if (code <= 86) return "weather_snowy";
        return "thunderstorm";
    }

    function color(code, isDay) {
        if (code <= 1) return isDay ? Theme.yellow : "#b4befe";
        if (code <= 48) return Theme.subtext;
        if (code >= 95) return "#cba6f7";
        if (code >= 71 && code <= 86 && !(code >= 80 && code <= 82)) return "#ffffff";
        return Theme.accent;
    }

    function windName(deg) {
        return ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][Math.round(((deg % 360) + 360) % 360 / 45) % 8];
    }
    function uvLevel(uv) {
        return uv < 3 ? "Low" : uv < 6 ? "Moderate" : uv < 8 ? "High" : uv < 11 ? "Very high" : "Extreme";
    }
    function uvColor(uv) {
        return uv < 3 ? "#a6e3a1" : uv < 6 ? Theme.yellow : uv < 8 ? "#fab387" : uv < 11 ? Theme.red : "#cba6f7";
    }
    function aqiLevel(v) {
        return v <= 20 ? "Good" : v <= 40 ? "Fair" : v <= 60 ? "Moderate" : v <= 80 ? "Poor" : v <= 100 ? "Very poor" : "Extremely poor";
    }
    function aqiColor(v) {
        return v <= 20 ? "#a6e3a1" : v <= 40 ? "#94e2d5" : v <= 60 ? Theme.yellow : v <= 80 ? "#fab387" : Theme.red;
    }
    // Sky colors for the big card: [top, bottom]
    function sky(code, isDay) {
        if (!isDay)
            return code >= 51 ? ["#28305a", "#141a33"] : ["#2b2f63", "#161936"];
        if (code <= 1)
            return ["#ffa94d", "#ff6b6b"];
        if (code <= 2)
            return ["#5c9cff", "#8fbaff"];
        if (code <= 48)
            return ["#7d8799", "#4c5466"];
        if (code >= 95)
            return ["#7b5cc4", "#3a2a66"];
        if (code >= 71 && code <= 86 && !(code >= 80 && code <= 82))
            return ["#a8c8f0", "#6d8fc0"];
        return ["#4a78c2", "#2a4677"];
    }
    // "Rain likely from 15:00" / "Dry for the next 12 hours" (from now on)
    function outlook() {
        const next = hours.filter(h => new Date(h.time) >= new Date(Date.now() - 3600000)).slice(0, 12);
        if (next.length === 0)
            return "";
        const wet = next.find(h => h.rain >= 50);
        if (wet)
            return (next.indexOf(wet) === 0 ? "Rain likely now" : "Rain likely from " + wet.time.slice(11, 16)) + "  ·  " + wet.rain + "%";
        const maybe = next.find(h => h.rain >= 25);
        if (maybe)
            return "Chance of rain around " + maybe.time.slice(11, 16) + "  ·  " + maybe.rain + "%";
        const warm = next.reduce((a, b) => b.temp > a.temp ? b : a);
        return "Dry for the next 12 hours" + (warm.temp > next[0].temp + 1 ? "  ·  up to " + Math.round(warm.temp) + "° at " + warm.time.slice(11, 16) : "");
    }

    function get(url, callback, quiet) { // quiet: a failure isn't shown (optional extras)
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return;
            if (xhr.status === 200) {
                try {
                    callback(JSON.parse(xhr.responseText));
                    return;
                } catch (e) {}
            }
            if (quiet)
                return;
            root.loading = false;
            root.error = "Couldn't reach the weather service";
        };
        xhr.open("GET", url);
        xhr.send();
    }

    function search(query) {
        if (query.trim().length < 2) {
            results = [];
            return;
        }
        get("https://geocoding-api.open-meteo.com/v1/search?count=6&language=en&name=" + encodeURIComponent(query.trim()), d => {
            results = (d.results || []).map(r => ({ name: r.name, region: r.admin1 || "", country: r.country || "", lat: r.latitude, lon: r.longitude }));
        });
    }

    function setLocation(loc) {
        location = loc;
        results = [];
        locationFile.setText(JSON.stringify(loc) + "\n");
        refresh();
    }

    function refresh() {
        if (!location || !enabled)
            return;
        loading = true;
        error = "";
        get("https://api.open-meteo.com/v1/forecast?timezone=auto&forecast_days=7" + (imperial ? "&temperature_unit=fahrenheit&wind_speed_unit=mph&precipitation_unit=inch" : "") +
            "&latitude=" + location.lat + "&longitude=" + location.lon +
            "&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,wind_direction_10m,wind_gusts_10m,weather_code,is_day,surface_pressure,uv_index,visibility,cloud_cover" +
            "&hourly=temperature_2m,apparent_temperature,weather_code,precipitation_probability,precipitation,is_day,wind_speed_10m" +
            "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,precipitation_sum,sunrise,sunset,uv_index_max,wind_speed_10m_max,wind_direction_10m_dominant", d => {
            const c = d.current;
            root.current = { temp: c.temperature_2m, feels: c.apparent_temperature, humidity: c.relative_humidity_2m, wind: c.wind_speed_10m,
                windDir: c.wind_direction_10m, gusts: c.wind_gusts_10m, code: c.weather_code, isDay: c.is_day === 1, pressure: c.surface_pressure,
                uv: c.uv_index, visibility: c.visibility, clouds: c.cloud_cover };
            const H = d.hourly;
            root.hours = H.time.map((t, i) => ({ date: t.slice(0, 10), time: t, hour: parseInt(t.slice(11, 13)), temp: H.temperature_2m[i], feels: H.apparent_temperature[i],
                code: H.weather_code[i], rain: H.precipitation_probability[i] || 0, mm: H.precipitation[i] || 0, isDay: H.is_day[i] === 1, wind: H.wind_speed_10m[i] }));
            // Hourly from the current hour on
            const nowHour = c.time.slice(0, 13);
            const start = Math.max(0, d.hourly.time.findIndex(t => t.slice(0, 13) === nowHour));
            const hours = [];
            for (let i = start; i < Math.min(start + 12, d.hourly.time.length); i++)
                hours.push({ time: d.hourly.time[i].slice(11, 16), temp: d.hourly.temperature_2m[i], code: d.hourly.weather_code[i], rain: d.hourly.precipitation_probability[i], isDay: d.hourly.is_day[i] === 1 });
            root.hourly = hours;
            const D = d.daily;
            root.daily = D.time.map((t, i) => ({ date: t, max: D.temperature_2m_max[i], min: D.temperature_2m_min[i], code: D.weather_code[i], rain: D.precipitation_probability_max[i] || 0,
                sum: D.precipitation_sum[i] || 0, sunrise: D.sunrise[i].slice(11, 16), sunset: D.sunset[i].slice(11, 16), uv: D.uv_index_max[i],
                windMax: D.wind_speed_10m_max[i], windDir: D.wind_direction_10m_dominant[i] }));
            root.updated = new Date();
            root.loading = false;
        });
        get("https://air-quality-api.open-meteo.com/v1/air-quality?current=european_aqi,pm2_5&latitude=" + location.lat + "&longitude=" + location.lon, a => {
            root.aqi = a.current ? { value: a.current.european_aqi, pm25: a.current.pm2_5 } : null;
        }, true);
    }

    FileView {
        id: locationFile
        path: Quickshell.env("HOME") + "/.config/quickshell/weather.json"
        onLoaded: {
            try {
                root.location = JSON.parse(text());
                root.refresh();
            } catch (e) {}
        }
    }

    Timer {
        running: root.location !== null && root.enabled
        repeat: true
        interval: 15 * 60 * 1000
        onTriggered: root.refresh()
    }
}
