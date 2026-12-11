#!/usr/bin/env bash
# ==============================================================================
# MP Mix Manager - Shared configuration helpers
#
# Sourced by the manager and by standalone tools. Keeps the one piece of logic
# that every feature depends on - "where is the archive, and what other folders
# belong to it" - in exactly one place.
#
# Why this file exists:
#   * EXTRA_MIX_ARCHIVE_DIRS was split with IFS=':,;' in two places. A Windows
#     entry such as `D:/Mixes` became `D` + `/Mixes`, so every extra folder on
#     Windows silently disappeared. The splitter below is drive-letter aware.
#   * Seven different scripts searched for config.env in seven different orders,
#     one of which included $PWD. That made the active configuration depend on
#     the directory a tool happened to be launched from.
#
# Sourcing this file is safe: it defines functions only.
# ==============================================================================

# Guard against double-sourcing.
[ -n "${_MP_CONFIG_SH_LOADED:-}" ] && return 0
_MP_CONFIG_SH_LOADED=1

# ------------------------------------------------------------------------------
# CONFIGURATION FILE DISCOVERY
# ------------------------------------------------------------------------------

# Print the config.env that should be used, or nothing when none exists.
# Precedence: $MP_CONFIG, then the per-user copy, then the install tree.
# $PWD is deliberately absent: a tool run from inside an archive must not pick
# up a different configuration just because a file happened to be there.
mp_config_path() {
    local script_dir="${1:-${SCRIPT_DIR:-}}"
    local candidate
    if [ -n "${MP_CONFIG:-}" ] && [ -f "$MP_CONFIG" ]; then
        printf '%s\n' "$MP_CONFIG"
        return 0
    fi
    for candidate in \
        "${XDG_CONFIG_HOME:-$HOME/.config}/mix-manager/config.env" \
        "$script_dir/config.env"
    do
        [ -f "$candidate" ] && { printf '%s\n' "$candidate"; return 0; }
    done
    return 1
}

_MP_READY_DRIVES=""
_MP_READY_DRIVES_AT=0
_mp_ready_drives_refresh() {
    local now="${EPOCHSECONDS:-$(date +%s 2>/dev/null || echo 0)}"
    [ $((now - _MP_READY_DRIVES_AT)) -lt 10 ] && return 0
    command -v powershell.exe >/dev/null 2>&1 || return 1
    _MP_READY_DRIVES="$(powershell.exe -NoProfile -Command \
        '[System.IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady } | ForEach-Object { $_.Name.Substring(0,2) }' \
        2>/dev/null | tr -d '\r' | tr 'A-Z' 'a-z' | tr '\n' ' ')"
    _MP_READY_DRIVES_AT="$now"
    return 0
}

# A disconnected Windows mapped drive can make `test -d W:/` block for the
# full SMB timeout. Check the ready-drive list first, then only touch a path on
# a drive that Windows says is ready.
mp_dir_ready() {
    local path="${1:-}" test_bin="" drive=""
    [ -n "$path" ] || return 1
    case "$path" in
        [A-Za-z]:|\\\\*|[A-Za-z]:/*) ;;
        *) [ -d "$path" ]; return $? ;;
    esac
    if [[ "$path" =~ ^([A-Za-z]): ]]; then
        drive="${BASH_REMATCH[1],,}:"
        if _mp_ready_drives_refresh; then
            case " ${_MP_READY_DRIVES} " in
                *" ${drive} "*) [ -d "$path" ]; return $? ;;
                *) return 1 ;;
            esac
        fi
    fi
    test_bin="$(type -P test 2>/dev/null || true)"
    if [ -n "$test_bin" ] && command -v timeout >/dev/null 2>&1; then
        timeout 1s "$test_bin" -d "$path" 2>/dev/null
        return $?
    fi
    [ -d "$path" ]
}

# Source a config file without tripping over the encodings a Windows editor
# writes. Notepad and PowerShell save UTF-8 with a BOM and/or CRLF; `source`
# then treats the BOM as part of the first command name:
#   config.env: line 1: ﻿EXTRA_MIX_ARCHIVE_DIRS=...: No such file or directory
# A cleaned temporary copy keeps the caller's `set -euo pipefail` behaviour
# without rewriting the user's file.
mp_source_config() {
    local file="${1:-}" cleaned="" rc=0
    [ -n "$file" ] && [ -f "$file" ] || return 1
    local has_bom=0 has_cr=0
    if [ "$(head -c 3 "$file" 2>/dev/null | od -An -tx1 2>/dev/null | tr -d ' \n')" = "efbbbf" ]; then
        has_bom=1
    fi
    if grep -q $'\r' "$file" 2>/dev/null; then
        has_cr=1
    fi
    if [ "$has_bom" -eq 1 ] || [ "$has_cr" -eq 1 ]; then
        cleaned="$(mktemp "${TMPDIR:-/tmp}/mp-config.XXXXXX" 2>/dev/null)" || return 1
        if ! sed '1s/^\xEF\xBB\xBF//; s/\r$//' "$file" > "$cleaned" 2>/dev/null; then
            rm -f "$cleaned"
            return 1
        fi
        # shellcheck disable=SC1090
        source "$cleaned" || rc=$?
        rm -f "$cleaned"
        return "$rc"
    fi
    # shellcheck disable=SC1090
    source "$file"
}

# The file save_config_setting should write. The per-user copy wins because a
# per-machine Program Files install is not writable by a standard user, and
# because every helper already reads the per-user copy first.
mp_config_write_path() {
    local script_dir="${1:-${SCRIPT_DIR:-}}"
    if [ -n "${MP_CONFIG:-}" ] && [ -f "$MP_CONFIG" ]; then
        printf '%s\n' "$MP_CONFIG"
        return 0
    fi
    local user_config="${XDG_CONFIG_HOME:-$HOME/.config}/mix-manager/config.env"
    if [ -f "$user_config" ]; then
        printf '%s\n' "$user_config"
        return 0
    fi
    if [ -n "$script_dir" ] && [ -f "$script_dir/config.env" ] && [ -w "$script_dir/config.env" ]; then
        printf '%s\n' "$script_dir/config.env"
        return 0
    fi
    printf '%s\n' "$user_config"
}

# Create the per-user config on a fresh install. A clean MSI no longer ships
# config.env, so the first run copies the documented example. A developer tree
# that already has config.env is left alone.
mp_ensure_config() {
    local script_dir="${1:-${SCRIPT_DIR:-}}"
    local user_dir="${XDG_CONFIG_HOME:-$HOME/.config}/mix-manager"
    local user_config="$user_dir/config.env"
    [ -f "$user_config" ] && return 0
    [ -n "$script_dir" ] && [ -f "$script_dir/config.env" ] && return 0
    [ -n "$script_dir" ] && [ -f "$script_dir/config.env.example" ] || return 0
    mkdir -p "$user_dir" 2>/dev/null || return 0
    cp "$script_dir/config.env.example" "$user_config" 2>/dev/null || return 0
    chmod 600 "$user_config" 2>/dev/null || true
    return 0
}

# Read one KEY from a config file without executing it. `source` on a
# user-editable file runs any `$(...)` it contains, which turns a stray edit
# (or a crafted path) into code execution.
mp_config_get() {
    local key="$1" file="${2:-}" default="${3:-}"
    [ -n "$file" ] && [ -f "$file" ] || return 1
    local line value
    line="$(grep -m1 -E "^[[:space:]]*${key}=" "$file" 2>/dev/null || true)"
    [ -n "$line" ] || { printf '%s' "$default"; return 1; }
    # A BOM before the first key is invisible in an editor but part of the
    # value here; drop it so the first setting behaves like every other line.
    line="${line#$'\xEF\xBB\xBF'}"
    value="${line#*=}"
    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"
    value="${value%\"}"; value="${value#\"}"
    value="${value%\'}"; value="${value#\'}"
    printf '%s' "${value:-$default}"
    return 0
}

# ------------------------------------------------------------------------------
# ARCHIVE DIRECTORY LIST
# ------------------------------------------------------------------------------

# Split EXTRA_MIX_ARCHIVE_DIRS (or the legacy MIX_ARCHIVE_DIRS) into one entry
# per line, preserving Windows drive letters.
#
# The separator is inferred, because a `:` is both a list separator on Unix and
# part of `D:\Mixes` on Windows:
#   * `;`, `,` or a newline present  -> split on those (the documented form)
#   * `:[A-Z]:` anywhere             -> split on `;` only, after repairing the
#                                       joined form back to `;`
#   * a single drive letter and more than one `:` -> split on `:`
#   * otherwise                      -> one entry
mp_split_extra_dirs() {
    local raw="${1:-}"
    [ -n "$raw" ] || return 0

    local -a parts=()
    if [[ "$raw" == *";"* || "$raw" == *","* || "$raw" == *$'\n'* ]]; then
        IFS=';,'$'\n' read -ra parts <<< "$raw"
    elif [[ "$raw" =~ :[a-zA-Z]: ]]; then
        # Two Windows drives separated by the wrong character: repair it.
        local repaired
        repaired="$(printf '%s' "$raw" | sed -E 's/:([a-zA-Z]:)/;\1/g')"
        IFS=';' read -ra parts <<< "$repaired"
    elif [[ ! "$raw" =~ ^[a-zA-Z]: && "$raw" == *":"* ]]; then
        IFS=':' read -ra parts <<< "$raw"
    else
        parts=("$raw")
    fi

    local part
    for part in "${parts[@]+"${parts[@]}"}"; do
        # Trim surrounding whitespace and quotes.
        part="${part#"${part%%[![:space:]]*}"}"
        part="${part%"${part##*[![:space:]]}"}"
        part="${part%\"}"; part="${part#\"}"
        part="${part%\'}"; part="${part#\'}"
        [ -n "$part" ] || continue
        # Normalise Windows separators, but keep the drive colon.
        part="${part//\\//}"
        # Drop a trailing slash unless it is a bare drive root or `/`.
        if [[ ! "$part" =~ ^[a-zA-Z]:/$ && "$part" != "/" ]]; then
            part="${part%/}"
        fi
        [ -n "$part" ] && printf '%s\n' "$part"
    done
}

# Print every configured archive folder, one per line, primary first.
# Empty results are dropped so a caller can `while IFS= read -r`.
mp_all_archive_dirs() {
    local base="${1:-${SCRIPT_DIR:-}}"
    local primary="${MIX_ARCHIVE_DIR:-}"
    local extras="${EXTRA_MIX_ARCHIVE_DIRS:-${MIX_ARCHIVE_DIRS:-}}"

    if [ -z "$primary" ] && [ -n "$base" ]; then
        primary="$base/MIX_ARCHIVE"
    fi
    [ -n "$primary" ] && printf '%s\n' "${primary//\\//}"

    mp_split_extra_dirs "$extras"
    return 0
}

# ------------------------------------------------------------------------------
# SAFETY
# ------------------------------------------------------------------------------

# Create a config file that only the owner can read. Called after writing a
# credential so a path is never world-readable even for a moment.
mp_secure_config() {
    local file="$1"
    [ -f "$file" ] || return 0
    chmod 600 "$file" 2>/dev/null || true
}

# Quote a value for a `KEY="value"` config line. A password that contains a
# quote, a `$` or a backtick otherwise corrupts the file or (on the next
# `source`) executes.
mp_config_quote() {
    local value="${1:-}"
    value="${value//\\/\\\\}"
    value="${value//\"/\\\"}"
    value="${value//\$/\\\$}"
    value="${value//\`/\\\`}"
    printf '"%s"' "$value"
}
