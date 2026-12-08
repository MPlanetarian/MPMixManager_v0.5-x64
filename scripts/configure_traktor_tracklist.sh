#!/usr/bin/env bash
# Ask whether Traktor tracklist search and create should be turned on, and
# when the answer is yes, find the History folder for whichever Traktor
# version is installed and save it.
#
# macOS and Linux keep that folder under ~/Documents/Native Instruments/.
# Windows 10 and 11 use the same layout, and also OneDrive\Documents when
# Documents has been redirected. The version is part of the folder name
# (Traktor 3.11.1, Traktor Pro 3, Traktor 4, ...), so the scan accepts any
# of them.
#
#   scripts/configure_traktor_tracklist.sh --config PATH [--config PATH ...]
#       [--choice ask|always|never] [--python PATH] [--home PATH]
#
# ask (the default) prompts on a terminal. Without a terminal it saves the
# folder only when one is found, and leaves an existing setting alone when
# none is found. never turns the feature off and does not write a folder.
# always turns it on and writes the folder when one is found.
set -euo pipefail

CONFIGS=()
CHOICE="ask"
PY_BIN=""
SCAN_HOME="${HOME:-}"

# config.env is sourced by bash, where a backslash is an escape, and it is
# also opened by Windows Python, which does not understand /c/Users. Store
# one form both accept: C:/Users/...
normalize_saved_dir() {
    local dir="$1" os letter
    dir="${dir//\\//}"
    os="$(uname -s 2>/dev/null || true)"
    case "$os" in
        CYGWIN*|MINGW*|MSYS*)
            if [[ "$dir" =~ ^/([a-zA-Z])/(.*)$ ]]; then
                letter="$(printf '%s' "${BASH_REMATCH[1]}" | tr '[:lower:]' '[:upper:]')"
                dir="${letter}:/${BASH_REMATCH[2]}"
            fi
            ;;
    esac
    printf '%s' "$dir"
}

while [ $# -gt 0 ]; do
    case "$1" in
        --config)
            [ $# -ge 2 ] || { echo "--config needs a path" >&2; exit 2; }
            CONFIGS+=("$2")
            shift 2
            ;;
        --choice)
            [ $# -ge 2 ] || { echo "--choice needs ask, always, or never" >&2; exit 2; }
            CHOICE="$2"
            shift 2
            ;;
        --python)
            [ $# -ge 2 ] || { echo "--python needs a path" >&2; exit 2; }
            PY_BIN="$2"
            shift 2
            ;;
        --home)
            [ $# -ge 2 ] || { echo "--home needs a path" >&2; exit 2; }
            SCAN_HOME="$2"
            shift 2
            ;;
        --normalize-dir)
            [ $# -ge 2 ] || { echo "--normalize-dir needs a path" >&2; exit 2; }
            normalize_saved_dir "$2"
            printf '\n'
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            exit 2
            ;;
    esac
done

case "$(printf '%s' "$CHOICE" | tr '[:upper:]' '[:lower:]')" in
    always|yes|y|on|true|1) CHOICE="always" ;;
    never|no|n|off|false|0) CHOICE="never" ;;
    *) CHOICE="ask" ;;
esac

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HELPER="$SCRIPT_DIR/traktor_history.py"

upsert_env() {
    local file="$1" key="$2" value="$3"
    local newline=$'\n' line found=0 out=""
    mkdir -p "$(dirname "$file")" 2>/dev/null || true
    if [ ! -f "$file" ]; then
        ( umask 077; : > "$file" )
    fi
    grep -q $'\r' "$file" 2>/dev/null && newline=$'\r\n'
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%$'\r'}"
        if [[ "$line" =~ ^[[:space:]]*(export[[:space:]]+)?${key}= ]]; then
            out+="${key}=\"${value}\"${newline}"
            found=1
        else
            out+="${line}${newline}"
        fi
    done < "$file"
    if [ "$found" -eq 0 ]; then
        out+="${key}=\"${value}\"${newline}"
    fi
    printf '%s' "$out" > "$file"
    chmod 600 "$file" 2>/dev/null || true
}

save_key() {
    local key="$1" value="$2" file
    if [ ${#CONFIGS[@]} -eq 0 ]; then
        return 0
    fi
    for file in "${CONFIGS[@]}"; do
        upsert_env "$file" "$key" "$value"
    done
}

find_history_dir() {
    local found=""
    if [ -z "$PY_BIN" ]; then
        if command -v python3 >/dev/null 2>&1 && ! command -v python3 | grep -qi WindowsApps; then
            PY_BIN="$(command -v python3)"
        elif command -v python >/dev/null 2>&1 && ! command -v python | grep -qi WindowsApps; then
            PY_BIN="$(command -v python)"
        fi
    fi
    if [ -n "$PY_BIN" ] && [ -f "$HELPER" ]; then
        found="$("$PY_BIN" "$HELPER" --best --home "$SCAN_HOME" 2>/dev/null | tr -d '\r' | head -n 1 || true)"
    fi
    if [ -n "$found" ] && [ -d "$found" ]; then
        printf '%s' "$found"
        return 0
    fi
    return 1
}

enable_with_dir() {
    local dir count parent
    dir="$(normalize_saved_dir "$1")"
    save_key TRAKTOR_TRACKLIST_ENABLED true
    save_key DJ_HISTORY_DIR "$dir"
    count="$(find "$dir" -maxdepth 1 -name 'history_*.nml' 2>/dev/null | wc -l | tr -d '[:space:]')"
    parent="$(basename "$(dirname "$dir")")"
    echo "      Traktor tracklist search and create: on"
    echo "      Using ${parent} history (${count:-0} file(s)):"
    echo "      $dir"
}

WANT="ask"
case "$CHOICE" in
    never)
        WANT="no"
        ;;
    always)
        WANT="yes"
        ;;
    ask)
        if [ ! -t 0 ]; then
            # A scripted install cannot ask. Take the folder when Traktor is
            # already on this machine, and do not erase a setting when it is not.
            if dir="$(find_history_dir)"; then
                enable_with_dir "$dir"
            else
                echo "      Traktor history folder not found. Existing tracklist setting left unchanged."
            fi
            exit 0
        fi
        echo "      Traktor can fill in a mix tracklist from its History folder while a mix is converted."
        echo "      This looks for any Traktor version on this Mac, Linux PC, or Windows 10 / 11 PC."
        read -r -p "      Enable Traktor Tracklist Search and Create Features? [Y/n] " answer || answer=""
        case "${answer:-y}" in
            n|N|no|NO) WANT="no" ;;
            *) WANT="yes" ;;
        esac
        ;;
esac

if [ "$WANT" = "no" ]; then
    save_key TRAKTOR_TRACKLIST_ENABLED false
    echo "      Traktor tracklist search and create: off"
    echo "      No History folder was saved. Run the installer again to turn it on."
    exit 0
fi

if dir="$(find_history_dir)"; then
    enable_with_dir "$dir"
    exit 0
fi

echo "      No Traktor History folder was found under ${SCAN_HOME:-this home}."
if [ "$CHOICE" = "always" ] || [ ! -t 0 ]; then
    save_key TRAKTOR_TRACKLIST_ENABLED true
    echo "      The feature is on, and the History folder can be set in config.env as DJ_HISTORY_DIR."
    exit 0
fi

read -r -p "      Enter the full path to the Traktor History folder (or press Enter to skip): " typed || typed=""
typed="$(printf '%s' "$typed" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e 's/^["'\'']//' -e 's/["'\'']$//')"
typed_saved="$(normalize_saved_dir "$typed")"
if [ -n "$typed" ] && { [ -d "$typed" ] || [ -d "$typed_saved" ]; }; then
    enable_with_dir "$typed_saved"
    exit 0
fi
if [ -n "$typed" ]; then
    echo "      That folder does not exist: $typed"
fi
save_key TRAKTOR_TRACKLIST_ENABLED true
echo "      The feature is on. Set DJ_HISTORY_DIR in config.env when the History folder is available."
exit 0
