#!/usr/bin/env bash
# Screenshots and screen recordings for the Quickshell bar.
#
#   capture.sh shot   <area|window|screen|all> [delay-seconds] [edit]
#   capture.sh record <area|screen> <none|mic|system|both>
#   capture.sh pick                                   (colour under the click → clipboard)
#
# Screenshots go to ~/Pictures/Screenshots and the clipboard; recordings to ~/Videos/Recordings.
# A recording runs until this process gets SIGTERM/SIGINT (the bar's stop button), then the
# video and audio tracks are merged. Needs grim, slurp, wf-recorder, wl-copy; optional satty
# (annotation).
set -u

pictures="$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Pictures")/Screenshots"
videos="$(xdg-user-dir VIDEOS 2>/dev/null || echo "$HOME/Videos")/Recordings"
stamp="$(date +%Y-%m-%d_%H-%M-%S)"

# Selection look: dim around it, a border in the theme colour, and nothing over the selection
# itself (a tint there would end up in the screenshot)
accent=$(python3 -c 'import json,os; print(json.load(open(os.path.expanduser("~/.config/fuji/settings.json")))["theme"]["accent"].lstrip("#")[-6:])' 2>/dev/null)
slurp_style=(-b 00000066 -c "${accent:-33ccff}ff" -s 00000000 -w 2 -B 00000000)

focused_output() {
    hyprctl monitors -j | python3 -c 'import json,sys; print(next(m["name"] for m in json.load(sys.stdin) if m["focused"]))'
}

# Is this "x,y wxh" exactly one whole monitor?
whole_output() {
    hyprctl -j monitors | python3 -c '
import json, sys
geo = sys.argv[1]
for m in json.load(sys.stdin):
    w, h = round(m["width"] / m["scale"]), round(m["height"] / m["scale"])
    if m["transform"] % 2: w, h = h, w
    if geo == f"{m["x"]},{m["y"]} {w}x{h}": sys.exit(0)
sys.exit(1)' "$1"
}

# Boxes of the visible windows ("x,y wxh" per line) for slurp to snap to
window_boxes() {
    hyprctl -j monitors | python3 -c '
import json, subprocess, sys
mons = json.load(sys.stdin)
visible = {m["activeWorkspace"]["id"] for m in mons} | {m["specialWorkspace"]["id"] for m in mons if m["specialWorkspace"]["id"]}
for c in json.loads(subprocess.check_output(["hyprctl", "-j", "clients"])):
    if c["mapped"] and not c["hidden"] and c["workspace"]["id"] in visible:
        x, y = c["at"]; w, h = c["size"]
        print(f"{x},{y} {w}x{h}")'
}

# What the toast's buttons (and the notification fallback) do with a capture
act() { # open|edit|folder, file
    local file="$2" q float="$HOME/.config/fuji/system/fuji-float"
    q=$(printf '%q' "$file")
    case "$1" in
        open)
            # images in an image viewer (the system default for PNG may be a browser). Windows float.
            if [[ "$file" == *.png ]]; then
                viewer=$(command -v gwenview || command -v loupe || echo xdg-open)
                "$float" --size 1100x720 "$viewer $q"
            else
                "$float" --size 1100x680 "mpv --force-window=yes $q"
            fi ;;
        edit) satty --filename "$file" --output-filename "$file" --copy-command wl-copy --early-exit ;;
        folder) "$float" --size 1100x700 "dolphin --select $q" ;;
    esac
}

notify_file() { # title, file, kind (image|video)
    # A small toast from the bar (thumbnail + Edit / Folder); a normal notification if the bar isn't there
    local title="$1" file="$2" kind="$3"
    qs ipc call capture toast "$kind" "$file" >/dev/null 2>&1 && return
    (
        action=$(timeout 3600 notify-send -a "Screenshot" -i "$file" -A default=Open -A edit=Edit -A folder="Show in folder" "$title" "$(basename "$file")")
        case "$action" in default) act open "$file" ;; edit | folder) act "$action" "$file" ;; esac
    ) >/dev/null 2>&1 &
}

shot() {
    local mode="$1" delay="${2:-0}" edit="${3:-}" geo="" file
    mkdir -p "$pictures"
    file="$pictures/Screenshot_$stamp.png"
    # Delay (capture panel): a visible countdown, so it never looks like nothing happened
    if [ "$delay" -gt 0 ] 2>/dev/null; then
        local id
        id=$(notify-send -p -a Screenshot -u low -t 1100 "Screenshot in $delay…" "Get the screen ready" 2>/dev/null)
        for ((left = delay - 1; left > 0; left--)); do
            sleep 1
            id=$(notify-send -p -r "${id:-0}" -a Screenshot -u low -t 1100 "Screenshot in $left…" "Get the screen ready" 2>/dev/null)
        done
        sleep 1
        [ -n "$id" ] && notify-send -r "$id" -a Screenshot -u low -t 1 " " 2>/dev/null
        sleep 0.2 # let the countdown disappear before the capture
    fi

    case "$mode" in
        area)
            geo=$(slurp "${slurp_style[@]}" </dev/null) || exit 1
            # a plain click (no drag) comes back as the whole monitor: treat it as "cancel"
            # (the whole screen is Shift+Print / the Screen button)
            if whole_output "$geo"; then exit 1; fi
            ;;
        window)
            geo=$(window_boxes | slurp -r "${slurp_style[@]}") || exit 1
            ;;
    esac

    # let the selection layer go away before the capture
    case "$mode" in area | window) sleep 0.05 ;; esac
    case "$mode" in
        area | window) grim -g "$geo" "$file" ;;
        screen) grim -o "$(focused_output)" "$file" ;;
        all) grim "$file" ;;
        *) echo "unknown mode $mode" >&2; exit 2 ;;
    esac
    local status=$?
    [ $status -eq 0 ] && [ -s "$file" ] || { notify-send -a Screenshot -u critical "Screenshot failed" "Couldn't capture the screen"; exit 1; }

    wl-copy --type image/png <"$file" >/dev/null 2>&1 # (wl-copy stays around to serve the clipboard)
    if [ "$edit" = edit ] && command -v satty >/dev/null; then
        satty --filename "$file" --output-filename "$file" --copy-command wl-copy --early-exit
    fi
    notify_file "Screenshot saved" "$file" image
    echo "$file"
}

# Pick a colour anywhere on screen; its hex code goes to the clipboard
pick() {
    command -v hyprpicker >/dev/null || { notify-send -a "Color picker" -u critical "Color picker missing" "Install hyprpicker"; exit 1; }
    local hex swatch
    hex=$(hyprpicker -f hex 2>/dev/null | tail -n 1) || exit 1
    [ -n "$hex" ] || exit 1
    printf '%s' "$hex" | wl-copy
    swatch="${XDG_RUNTIME_DIR:-/tmp}/fuji-color.png"
    magick -size 64x64 "xc:$hex" "$swatch" 2>/dev/null
    notify-send -a "Color picker" -i "$swatch" -h "string:image-path:$swatch" "$hex" "Copied to clipboard"
    echo "$hex"
}

record() {
    local mode="$1" audio="$2" geo="" target=()
    mkdir -p "$videos"
    local file="$videos/Recording_$stamp.mp4"
    local tmp
    tmp=$(mktemp -d)

    case "$mode" in
        area) geo=$(slurp "${slurp_style[@]}" </dev/null) || exit 1; target=(-g "$geo") ;;
        screen) target=(-o "$(focused_output)") ;;
    esac

    # GPU encoding on NVIDIA when available, otherwise x264
    local codec=(-c libx264 -p preset=veryfast -p crf=23)
    if ffmpeg -hide_banner -encoders 2>/dev/null | grep -q h264_nvenc; then
        codec=(-c h264_nvenc -p preset=p4 -p cq=23)
    fi

    # Recorded in segments so it can pause: SIGUSR1 = pause / resume (a segment ends, the next one
    # starts on resume), SIGTERM = finish. Each segment gets its sound, then they're joined.
    local seg=0 video_pid="" mic_pid="" sys_pid="" paused=0 want_stop=0 toggle=0
    start_seg() {
        seg=$((seg + 1))
        local d="$tmp/seg$seg"
        mkdir -p "$d"
        wf-recorder "${target[@]}" "${codec[@]}" -f "$d/video.mp4" >"$d/wf.log" 2>&1 &
        video_pid=$!
        mic_pid="" sys_pid=""
        if [ "$audio" = mic ] || [ "$audio" = both ]; then
            pw-record "$d/mic.wav" &
            mic_pid=$!
        fi
        if [ "$audio" = system ] || [ "$audio" = both ]; then
            pw-record -P stream.capture.sink=true --target "$(pactl get-default-sink)" "$d/system.wav" &
            sys_pid=$!
        fi
    }
    # SIGTERM, not SIGINT: programs started in the background by a script ignore SIGINT.
    # wf-recorder and pw-record both finish their files cleanly on SIGTERM.
    stop_seg() {
        kill -TERM "$video_pid" 2>/dev/null
        [ -n "$mic_pid" ] && kill -TERM "$mic_pid" 2>/dev/null
        [ -n "$sys_pid" ] && kill -TERM "$sys_pid" 2>/dev/null
        wait "$video_pid" $mic_pid $sys_pid 2>/dev/null
    }
    trap 'want_stop=1' INT TERM HUP
    trap 'toggle=1' USR1

    start_seg
    echo "recording"
    while :; do
        if [ $want_stop -eq 1 ]; then
            [ $paused -eq 0 ] && stop_seg
            break
        fi
        if [ $toggle -eq 1 ]; then
            toggle=0
            if [ $paused -eq 0 ]; then stop_seg; paused=1; echo "paused"
            else start_seg; paused=0; echo "resumed"; fi
        fi
        # the recorder died on its own (e.g. the screen went away): finish
        if [ $paused -eq 0 ] && ! kill -0 "$video_pid" 2>/dev/null; then
            want_stop=1
            continue
        fi
        sleep 0.2 & wait $! 2>/dev/null
    done
    wait 2>/dev/null

    # Each segment: video + its sound
    local parts=() i d out
    for ((i = 1; i <= seg; i++)); do
        d="$tmp/seg$i"
        [ -s "$d/video.mp4" ] || continue
        out="$d/out.mp4"
        case "$audio" in
            mic) ffmpeg -loglevel error -y -i "$d/video.mp4" -i "$d/mic.wav" -map 0:v -map 1:a -c:v copy -c:a aac -b:a 160k -shortest "$out" ;;
            system) ffmpeg -loglevel error -y -i "$d/video.mp4" -i "$d/system.wav" -map 0:v -map 1:a -c:v copy -c:a aac -b:a 160k -shortest "$out" ;;
            both) ffmpeg -loglevel error -y -i "$d/video.mp4" -i "$d/mic.wav" -i "$d/system.wav" \
                -filter_complex "[1:a][2:a]amix=inputs=2:duration=longest:normalize=0[a]" \
                -map 0:v -map "[a]" -c:v copy -c:a aac -b:a 160k -shortest "$out" ;;
            *) mv "$d/video.mp4" "$out" ;;
        esac
        [ -s "$out" ] && parts+=("$out")
    done

    if [ ${#parts[@]} -eq 0 ]; then
        notify-send -a "Screen recording" -u critical "Recording failed" "$(tail -n 3 "$tmp/seg1/wf.log" 2>/dev/null)"
        rm -rf "$tmp"
        exit 1
    elif [ ${#parts[@]} -eq 1 ]; then
        mv "${parts[0]}" "$file"
    else # joined without re-encoding (all segments have the same format)
        for out in "${parts[@]}"; do printf "file '%s'\n" "$out"; done >"$tmp/list.txt"
        ffmpeg -loglevel error -y -f concat -safe 0 -i "$tmp/list.txt" -c copy "$file"
    fi
    rm -rf "$tmp"
    notify_file "Recording saved" "$file" video
    echo "$file"
}

case "${1:-}" in
    shot) shift; shot "$@" ;;
    record) shift; record "$@" ;;
    pick) pick ;;
    act) shift; act "$@" ;;
    *) echo "usage: capture.sh shot <area|window|screen|all> [delay] [edit] | record <area|screen> <none|mic|system|both> | pick" >&2; exit 2 ;;
esac
