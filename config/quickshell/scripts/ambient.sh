#!/usr/bin/env bash
# Nature sounds for the media panel (Ambient.qml).
#
#   ambient.sh fetch <id> <youtube search> <folder>
#
# Saves the sound for offline use as <folder>/<id>.opus: the first YouTube match that's 5–25
# minutes long and not a countdown timer or set to music. (A whole short video downloads in
# seconds; cutting a piece out of a 10-hour one goes at playback speed.)
set -u
[ "${1:-}" = fetch ] || { echo "usage: ambient.sh fetch <id> <search> <folder>" >&2; exit 2; }
id="$2" query="$3" dir="$4"
mkdir -p "$dir"
cd "$dir" || exit 1
exec 9>".$id.lock"
flock -n 9 || exit 1 # already being saved
rm -f ".$id.part".*

yt-dlp --quiet --no-warnings -f bestaudio \
    --match-filter "duration > 300 & duration < 1500 & !is_live & title !~= (?i)(timer|countdown|music|piano)" --max-downloads 1 \
    -x --audio-format opus --audio-quality 96K \
    -o ".$id.part.%(ext)s" "ytsearch15:$query 10 minutes"
# (--max-downloads ends with code 101 once it has its one song)

if [ -s ".$id.part.opus" ]; then
    # every sound as loud as the others (recordings differ a lot)
    ffmpeg -hide_banner -loglevel error -y -i ".$id.part.opus" -af "loudnorm=I=-16:LRA=11:TP=-1.5" -c:a libopus -b:a 96k ".$id.part.norm.opus" &&
        mv ".$id.part.norm.opus" ".$id.part.opus"
    mv ".$id.part.opus" "$id.opus"
    rm -f ".$id.lock"
    exit 0
fi
rm -f ".$id.part".* ".$id.lock"
exit 1
