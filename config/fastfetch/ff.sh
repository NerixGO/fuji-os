#!/usr/bin/env bash
# fastfetch with the logo picked in Fuji Settings → About (brand.json "logo": random / fuji / angel / hat):
# Mount Fuji, your profile picture, or (once unlocked) the rice bowl.
# `ff fuji` / `ff angel` force one. In a narrow terminal (e.g. half of the laptop screen) the logo goes above the info instead.
#
# Easter egg: the red-hat rice bowl is a secret. Click the FUJI title in Fuji Settings → About 7 times to
# unlock it (brand.json "rice": true). Until then it only shows up once in a while (1 in 30), or with
# `ff itadakimasu`.
dir="$HOME/.config/fastfetch"
rice=$(grep -q '"rice": *true' "$dir/brand.json" 2>/dev/null && echo 1)
secret=""

configs=()
[ -f "$dir/config-fuji.jsonc" ] && configs+=("$dir/config-fuji.jsonc")
[ -f "$dir/config-angel.jsonc" ] && configs+=("$dir/config-angel.jsonc")
[ -n "$rice" ] && configs+=("$dir/config.jsonc")
[ ${#configs[@]} -eq 0 ] && configs=("$dir/config.jsonc")
config="${configs[RANDOM % ${#configs[@]}]}"

mode=$(grep -o '"logo": *"[a-z]*"' "$dir/brand.json" 2>/dev/null | grep -o '[a-z]*"$' | tr -d '"')
[ -z "$mode" ] && mode=fuji # default: Mount Fuji only (Fuji Settings → About → Logo changes it)
[ "$mode" = hat ] && [ -n "$rice" ] && config="$dir/config.jsonc"
[ "$mode" = fuji ] && [ -f "$dir/config-fuji.jsonc" ] && config="$dir/config-fuji.jsonc"
[ "$mode" = angel ] && [ -f "$dir/config-angel.jsonc" ] && config="$dir/config-angel.jsonc"

# A rare visit from the rice bowl while it's still locked
[ -z "$rice" ] && [ $((RANDOM % 30)) -eq 0 ] && { config="$dir/config.jsonc"; secret=1; }

case "${1:-}" in
    angel) config="$dir/config-angel.jsonc"; shift ;;
    fuji) config="$dir/config-fuji.jsonc"; shift ;;
    hat) [ -n "$rice" ] && config="$dir/config.jsonc"; shift ;;
    itadakimasu) config="$dir/config.jsonc"; secret=1; shift ;;
esac

# The secret visit gets its own tagline
if [ -n "$secret" ]; then
    tagline=$(grep -o '"tagline": *"[^"]*"' "$dir/brand.json" | sed 's/.*: *"//; s/"$//')
    content=$(<"$dir/config.jsonc")
    [ -n "$tagline" ] && content="${content//$tagline/psst… you found the secret rice bowl 🍚}"
    config="${XDG_RUNTIME_DIR:-/tmp}/ff-itadakimasu.jsonc"
    printf '%s\n' "$content" >"$config"
fi

echo # one empty line above the logo
cols=$(tput cols 2>/dev/null || echo 200)
if [ "$cols" -ge 98 ]; then
    exec fastfetch -c "$config" "$@"
elif [ "$cols" -ge 50 ]; then
    exec fastfetch -c "$config" --logo-position top "$@"
else
    exec fastfetch -c "$config" --logo none "$@"
fi
