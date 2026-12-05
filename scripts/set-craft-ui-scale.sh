#!/usr/bin/env bash

set -euo pipefail

config_home="${XDG_CONFIG_HOME:-${HOME}/.config}"
data_home="${XDG_DATA_HOME:-${HOME}/.local/share}"
search_roots=(
    "$config_home"
    "${HOME}/.var/app"
    "${data_home}/filmcraft"
    "${data_home}/ai.storyteller.artcraft-launcher"
    "${data_home}/ai.storyteller.craft-anything"
)
updated=0
failed=0
found=0

update_json_scale() {
    local preferences="$1"
    local format="$2"
    local temporary_file

    found=1
    if ! jq -e 'type == "object"' "$preferences" >/dev/null; then
        printf 'Error: %s is not a valid JSON object; leaving it unchanged.\n' "$preferences" >&2
        failed=1
        return
    fi

    temporary_file="$(mktemp "${preferences}.XXXXXX")"
    case "$format" in
        photocraft)
            if ! jq '.interface = ((.interface | if type == "object" then . else {} end) + {"uiScale": "200"})' \
                "$preferences" > "$temporary_file"; then
                rm -f "$temporary_file"
                printf 'Error: could not update %s.\n' "$preferences" >&2
                failed=1
                return
            fi
            ;;
        vectorcraft)
            if ! jq '.engine_prefs = ((.engine_prefs | if type == "object" then . else {} end) + {"uiScaling": 2})' \
                "$preferences" > "$temporary_file"; then
                rm -f "$temporary_file"
                printf 'Error: could not update %s.\n' "$preferences" >&2
                failed=1
                return
            fi
            ;;
        filmcraft)
            if ! jq '.appearance = ((.appearance | if type == "object" then . else {} end) + {"uiScale": "200"})' \
                "$preferences" > "$temporary_file"; then
                rm -f "$temporary_file"
                printf 'Error: could not update %s.\n' "$preferences" >&2
                failed=1
                return
            fi
            ;;
        soundcraft)
            if ! jq '.ui_scale = 2' "$preferences" > "$temporary_file"; then
                rm -f "$temporary_file"
                printf 'Error: could not update %s.\n' "$preferences" >&2
                failed=1
                return
            fi
            ;;
        anicraft)
            if ! jq '.ui_scale = 2' "$preferences" > "$temporary_file"; then
                rm -f "$temporary_file"
                printf 'Error: could not update %s.\n' "$preferences" >&2
                failed=1
                return
            fi
            ;;
    esac

    if ! chmod --reference="$preferences" "$temporary_file"; then
        rm -f "$temporary_file"
        printf 'Error: could not preserve permissions for %s.\n' "$preferences" >&2
        failed=1
        return
    fi
    if ! mv -f "$temporary_file" "$preferences"; then
        rm -f "$temporary_file"
        printf 'Error: could not replace %s.\n' "$preferences" >&2
        failed=1
        return
    fi

    printf 'Set UI scale to 200%%: %s\n' "$preferences"
    ((updated += 1))
}

update_egui_zoom() {
    local preferences="$1"
    local temporary_file

    found=1
    temporary_file="$(mktemp "${preferences}.XXXXXX")"
    if ! python3 - "$preferences" > "$temporary_file" <<'PY'
import pathlib
import re
import sys

path = pathlib.Path(sys.argv[1])
text = path.read_bytes().decode("utf-8")
pattern = re.compile(r"(zoom_factor\s*:\s*)(?:\d+(?:\.\d*)?|\.\d+)")
updated, count = pattern.subn(lambda match: match.group(1) + "2.0", text)
if count != 1:
    raise SystemExit(f"Error: expected one saved egui zoom factor in {path}, found {count}; leaving it unchanged.")
sys.stdout.buffer.write(updated.encode("utf-8"))
PY
    then
        rm -f "$temporary_file"
        failed=1
        return
    fi

    if ! chmod --reference="$preferences" "$temporary_file"; then
        rm -f "$temporary_file"
        printf 'Error: could not preserve permissions for %s.\n' "$preferences" >&2
        failed=1
        return
    fi
    if ! mv -f "$temporary_file" "$preferences"; then
        rm -f "$temporary_file"
        printf 'Error: could not replace %s.\n' "$preferences" >&2
        failed=1
        return
    fi

    printf 'Set UI scale to 200%%: %s\n' "$preferences"
    ((updated += 1))
}

launcher_apps="${data_home}/artcraft-launcher/apps"
if [[ -d "$launcher_apps" ]]; then
    while IFS= read -r -d '' app_home; do
        search_roots+=("${app_home}/.config" "${app_home}/.local/share")
    done < <(find "$launcher_apps" -mindepth 2 -maxdepth 2 -type d -name home -print0)
fi

declare -A searched_roots=()
for root in "${search_roots[@]}"; do
    [[ -d "$root" ]] || continue
    [[ -n "${searched_roots["$root"]:-}" ]] && continue
    searched_roots["$root"]=1

    while IFS= read -r -d '' preferences; do
        lower_path="${preferences,,}"
        case "$lower_path" in
            */photocraft/preferences.json) update_json_scale "$preferences" photocraft ;;
            */vectorcraft/ui.json) update_json_scale "$preferences" vectorcraft ;;
            */filmcraft/preferences.json) update_json_scale "$preferences" filmcraft ;;
            */soundcraft/ui.json) update_json_scale "$preferences" soundcraft ;;
            */anicraft/prefs.json) update_json_scale "$preferences" anicraft ;;
            */pdfcraft/app.ron | */ai.storyteller.artcraft-launcher/app.ron | */ai.storyteller.craft-anything/app.ron)
                update_egui_zoom "$preferences"
                ;;
        esac
    done < <(find "$root" -type f \( \
        -iname 'preferences.json' -o -iname 'ui.json' -o -iname 'prefs.json' -o -iname 'app.ron' \
    \) -print0)
done

if (( ! found )); then
    printf 'No supported Craft app scale settings files were found in the standard config/data locations or ArtCraft Launcher app homes.\n'
fi

if (( failed )); then
    exit 1
fi

if (( updated )); then
    printf 'Updated %d Craft app preference file(s).\n' "$updated"
fi
