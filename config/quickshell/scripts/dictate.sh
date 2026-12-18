#!/usr/bin/env bash
# Offline dictation for the Quickshell bar (whisper.cpp).
#
#   dictate.sh transcribe <file.wav> <language|auto> <model>   print the text
#   dictate.sh type <text>                                     type it into the focused app
#   dictate.sh download <model>                                fetch a model (~150-550 MB)
#   dictate.sh models                                          installed models, one per line
#
# Models live in ~/.local/share/whisper/ggml-<model>.bin (base, small, large-v3-turbo-q5_0, ...).
set -u
models_dir="$HOME/.local/share/whisper"

whisper_bin() {
    # ~/.local/bin holds the self-built whisper-cli (Fedora's package ships only the library)
    [ -x "$HOME/.local/bin/whisper-cli" ] && { echo "$HOME/.local/bin/whisper-cli"; return; }
    for b in whisper-cli whisper-cpp whisper; do
        command -v "$b" >/dev/null && { echo "$b"; return; }
    done
    return 1
}

case "${1:-}" in
    transcribe)
        wav="$2" lang="$3" model="$4"
        bin=$(whisper_bin) || { echo "whisper.cpp is not installed (sudo dnf install whisper-cpp)" >&2; exit 3; }
        [ -f "$models_dir/ggml-$model.bin" ] || { echo "Model $model is not downloaded yet" >&2; exit 4; }
        threads=$(( $(nproc) > 8 ? 8 : $(nproc) ))
        # GPU (Vulkan) build: use the NVIDIA card, not the integrated one (~30x faster than the CPU)
        nvidia=$(vulkaninfo --summary 2>/dev/null | awk '/^GPU[0-9]+:/ { gpu = $1 } /deviceName.*NVIDIA/ { sub("GPU", "", gpu); sub(":", "", gpu); print gpu; exit }')
        [ -n "$nvidia" ] && export GGML_VK_VISIBLE_DEVICES="$nvidia"
        "$bin" -m "$models_dir/ggml-$model.bin" -f "$wav" -l "$lang" -t "$threads" -nt -np 2>/dev/null |
            sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' |
            grep -v -E '^\[(BLANK_AUDIO|Music|MUSIC|silence|SILENCE)\]$|^\((music|silence)\)$' |
            tr '\n' ' ' | sed -e 's/  */ /g' -e 's/^ //' -e 's/ $//'
        ;;
    type)
        text="$2"
        if command -v wtype >/dev/null; then
            wtype -- "$text"
        else
            printf '%s' "$text" | wl-copy
            notify-send -a Dictation "Copied to clipboard" "Install wtype to type directly into apps"
        fi
        ;;
    download)
        model="$2"
        mkdir -p "$models_dir"
        curl -fL --retry 3 -o "$models_dir/ggml-$model.bin.part" \
            "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-$model.bin" &&
            mv "$models_dir/ggml-$model.bin.part" "$models_dir/ggml-$model.bin"
        ;;
    models)
        ls "$models_dir" 2>/dev/null | sed -n 's/^ggml-\(.*\)\.bin$/\1/p'
        ;;
    *)
        echo "usage: dictate.sh transcribe|type|download|models ..." >&2
        exit 2
        ;;
esac
