#!/usr/bin/env bash
# Bottom line of the lock screen: battery · now playing
parts=()
if [ -r /sys/class/power_supply/BAT1/capacity ]; then
    cap=$(cat /sys/class/power_supply/BAT1/capacity)
    status=$(cat /sys/class/power_supply/BAT1/status)
    [ "$status" = Charging ] && parts+=("⚡ $cap%") || parts+=("$cap% battery")
fi
if command -v playerctl >/dev/null && [ "$(playerctl status 2>/dev/null)" = Playing ]; then
    song=$(playerctl metadata --format '{{title}}' 2>/dev/null | cut -c1-48)
    [ -n "$song" ] && parts+=("♪ $song")
fi
( IFS='|'; echo "${parts[*]}" | sed 's/|/   ·   /g' )
