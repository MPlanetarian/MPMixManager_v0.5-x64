#!/usr/bin/env bash
if [[ "$OSTYPE" == "darwin"* && "${BASH_VERSINFO[0]:-0}" -lt 4 && "${BASH_SOURCE[0]}" == "$0" ]]; then for bash in /opt/homebrew/bin/bash /usr/local/bin/bash; do [[ -x "$bash" ]] && exec "$bash" "${BASH_SOURCE[0]}" "$@"; done; fi; _mp_self="${BASH_SOURCE[0]}"; while [ -h "$_mp_self" ]; do _mp_dir="$(cd -P "$(dirname "$_mp_self")" >/dev/null 2>&1 && pwd)"; _mp_self="$(readlink "$_mp_self")"; case "$_mp_self" in /*) ;; *) _mp_self="$_mp_dir/$_mp_self" ;; esac; done; SCRIPT_DIR="$(cd -P "$(dirname "$_mp_self")" >/dev/null 2>&1 && pwd)"; if [ "$(basename "$SCRIPT_DIR")" = "scripts" ]; then SCRIPT_DIR="$(cd -P "$SCRIPT_DIR/.." >/dev/null 2>&1 && pwd)"; fi; unset _mp_self _mp_dir; MANAGER_START_EPOCH="${MANAGER_START_EPOCH:-${EPOCHSECONDS:-$(date +%s 2>/dev/null || echo 0)}}"; export MANAGER_START_EPOCH; shopt -s checkwinsize 2>/dev/null || true; export PYTHONIOENCODING="utf-8" PYTHONUTF8=1; if [ -z "${UNAME_S:-}" ] || [ -z "${UNAME_M:-}" ]; then IFS=' ' read -r _us _um < <(uname -sm 2>/dev/null) || true; UNAME_S="${UNAME_S:-$_us}"; UNAME_M="${UNAME_M:-$_um}"; unset _us _um; fi; _TERM_LINES=""; _TERM_COLS=""; _TERM_RESIZED=1; _on_winch() { _TERM_RESIZED=1; }; trap '_on_winch' WINCH; S70="======================================================================"; D70="----------------------------------------------------------------------"; if [ -z "${VERSION:-}" ]; then if [ -f "$SCRIPT_DIR/VERSION" ]; then IFS= read -r VERSION < "$SCRIPT_DIR/VERSION" 2>/dev/null || true; VERSION="${VERSION//$'\r'/}"; VERSION="${VERSION//$'\n'/}"; fi; [ -z "${VERSION:-}" ] && VERSION="0.5.5 Stable (Sensorium Interface)"; fi; export VERSION
# One-shot calls (-v/--version, --update, --help, --beszel-status, ...) print a
# few lines and exit. They must never repaint the console with the saved theme
# pane, so remember whether this launch has any argument at all. Only a plain
# `./scripts/Mix_Archive_Manager.sh` with none loads the menu and owns the background.
# A sourced copy is a function library, not a launch: it keeps the old
# behaviour and paints for whatever the caller passes.
_MP_LAUNCHED=0; [ "${BASH_SOURCE[0]}" = "$0" ] && _MP_LAUNCHED=1
if [ "$_MP_LAUNCHED" = "1" ] && [ "$#" -gt 0 ]; then _MP_CLI_ARGS_PRESENT=1; else _MP_CLI_ARGS_PRESENT=0; fi
# A recycled pid must not open the portrait window from the previous MP Gui.
if [ "${MP_GUI_SESSION:-0}" = "1" ]; then rm -f "${HOME}/.config/mix-manager/gui_window_shape.$$" 2>/dev/null || true; fi
_has_flatpak() { [[ -d "/var/lib/flatpak/app/$1" || -d "$HOME/.local/share/flatpak/app/$1" ]] && return 0; command -v flatpak &>/dev/null || return 1; [[ -z "${_FP_LIST_CACHE+x}" ]] && _FP_LIST_CACHE="$(flatpak list --columns=application 2>/dev/null)"; [[ "$_FP_LIST_CACHE" == *"$1"* ]]; }
_fmt_sec() { local t=${1:-0}; ((t<0)) && t=0; ((t>=3600)) && printf "%02d:%02d:%02d" $((t/3600)) $(((t%3600)/60)) $((t%60)) || printf "%02d:%02d" $(((t%3600)/60)) $((t%60)); }
format_seconds_aud() { _fmt_sec "$1"; }
format_seconds_straw() { _fmt_sec "$1"; }
format_seconds_cliamp() { _fmt_sec "$1"; }
# --- MP Harmony Agent presence ----------------------------------------------
# MP Harmony is an optional project that lives outside this tree
# (~/OpenAI/MP_Harmony_Agent, installed by scripts/install_harmony_agent.sh).
# Nothing in the menu system may depend on it: when it is missing, every entry
# point asks these helpers first, prints one short notice and returns without
# starting Ollama, downloading a model, clearing the screen or changing the
# terminal modes. mp_harmony_agent_dir caches the resolved directory because the
# menu header is rebuilt often.
_MP_HARMONY_DIR_CACHE=""
mp_harmony_agent_dir() {
    # A cached hit is re-verified, so installing the agent while the manager is
    # open is picked up on the next key press instead of needing a restart.
    local _hd
    if [ -n "${_MP_HARMONY_DIR_CACHE:-}" ] \
        && { [ -f "${_MP_HARMONY_DIR_CACHE}/MP_Harmony_Agent.py" ] || [ -f "${_MP_HARMONY_DIR_CACHE}/HA.py" ]; }; then
        printf '%s\n' "$_MP_HARMONY_DIR_CACHE"
        return 0
    fi
    _hd=""
    if [ -n "${HARMONY_DIR:-}" ] \
        && { [ -f "${HARMONY_DIR}/MP_Harmony_Agent.py" ] || [ -f "${HARMONY_DIR}/HA.py" ]; }; then
        _hd="$HARMONY_DIR"
    else
        local _cand
        for _cand in "$HOME/OpenAI/MP_Harmony_Agent" "$HOME/OpenAI/Harmony_Agent"; do
            if [ -f "$_cand/MP_Harmony_Agent.py" ] || [ -f "$_cand/HA.py" ]; then
                _hd="$_cand"
                break
            fi
        done
    fi
    _MP_HARMONY_DIR_CACHE="$_hd"
    [ -n "$_hd" ] || return 1
    printf '%s\n' "$_hd"
}
mp_harmony_agent_installed() {
    mp_harmony_agent_dir >/dev/null 2>&1
}
mp_harmony_agent_notice() {
    local _ndir=""
    _ndir="$(mp_harmony_agent_dir 2>/dev/null || true)"
    [ -n "$_ndir" ] || _ndir="${HARMONY_DIR:-$HOME/OpenAI/MP_Harmony_Agent}"
    printf '\n%s\n' "${YELLOW}MP Harmony Agent is not installed, so this option is unavailable.${NC}"
    # %s, not printf %b: a Windows path such as X:\... contains backslash
    # sequences that %b would expand into control characters.
    printf '  It is an optional, separate project (expected in %s).\n' "$_ndir"
    printf '%s\n' "  Install it with: ${BOLD}scripts/install_harmony_agent.sh install${NC}"
    printf '%s\n' "  Or re-run ${BOLD}./scripts/install.sh${NC} and accept the optional agent."
    printf '%s\n' "  The rest of MP Mix Manager is unaffected."
}
mp_harmony_menu_gate() {
    # 0 when the assistant can be opened. Otherwise one notice, then 1. The
    # notice pauses for a key press only on an interactive terminal, so a
    # scripted or piped call (--harmony ...) still exits immediately.
    mp_harmony_agent_installed && return 0
    mp_harmony_agent_notice
    if [ -t 0 ] || [ -t 1 ]; then
        press_enter "Press [Enter] to return to the menu..."
    fi
    return 1
}
# -----------------------------------------------------------------------------
generate_favorites_tracklist() {
local title="${1:-Favorites}" dest="${2:-}" now="" line="" width=2 i=1
local -a labels=()
while IFS= read -r line || [ -n "$line" ]; do
[ -z "$line" ] && continue
labels+=("$line")
done
local count="${#labels[@]}"
[ "$count" -ge 100 ] && width=3
now="$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || printf '%s' "")"
printf '%s\n' \
"==================================================" \
"RELEASE INFO & SOURCE MANIFEST" \
"==================================================" \
"Artist:        MPlanetarian" \
"Album:         Stream of Frequency" \
"Title:         ${title}" \
"Export Date:   ${now}" \
"Source:        MP Audio Player Favorites Playlist" \
"Generator:     Mix_Archive_Manager.sh generate_favorites_tracklist" \
"Total Tracks:  ${count}" \
"Destination:   ${dest}" \
"--------------------------------------------------" \
"==================================================" \
"TRACKLIST" \
"=================================================="
local label
for label in "${labels[@]}"; do
printf "%0${width}d. %s\n" "$i" "$label"
i=$((i + 1))
done
printf '\n'
}
if [ "${1:-}" = "--favorites-tracklist" ]; then
shift
generate_favorites_tracklist "$@"
exit $?
fi
clear_archive_dir_cache() { _CACHED_ARCHIVE_DIRS=(); _CACHED_ALL_FLAC_OUTPUT_DIRS=(); _CACHED_ALL_WAV_ARCHIVE_DIRS=(); }
parse_extra_mix_archive_dirs() { local d; while IFS= read -r d || [ -n "$d" ]; do [ -z "$d" ] && continue; _norm_path "$d"; [ -n "$REPLY" ] && printf '%s\n' "$REPLY"; done < <(mp_split_extra_dirs "${1:-}"); }
if command -v cygpath &>/dev/null; then if [[ -z "$HOME" || ! -d "$HOME" || "$HOME" = "/home/$USER" ]]; then export HOME="$(cygpath -u "$USERPROFILE" 2>/dev/null || true)"; fi; fi; if ! command -v pkill &>/dev/null; then
pkill() {
local sig="TERM" pattern=""; while [[ $# -gt 0 ]]; do case "$1" in -9|-KILL) sig="KILL" ;; -15|-TERM) sig="TERM" ;;
-f|-i|-x| -*) ;;
*) pattern="$1" ;; esac; shift; done; [[ -z "$pattern" ]] && return 1; pgrep -f "$pattern" | xargs -I{} kill -$sig {} 2>/dev/null || true
}
export -f pkill 2>/dev/null || true; fi
_win_console_size() {
local _rows_var="$1" _cols_var="$2" pid="${_WIN_CURSOR_HIDER_PID:-}"
# Checking the helper with `ps -W` costs ~50 ms on Git Bash, and this runs at
# the top of every menu frame (and on every key timeout). Re-check liveness at
# most every two seconds; the size file itself is still read on every call.
if [[ -n "$pid" ]]; then
    local _now_s="${SECONDS:-0}"
    if [[ -z "${_WIN_HIDER_CHECK_S:-}" || $((_now_s - _WIN_HIDER_CHECK_S)) -ge 2 ]]; then
        local _alive=1
        if [[ "$OS_TYPE" == "windows" ]] || [[ "$UNAME_S" =~ (MINGW|MSYS|CYGWIN) ]]; then
            # `ps -W` costs about 50 ms and used to run on the menu poll.
            # The helper's shell pid answers `kill -0` immediately. Fall
            # back to the process list only when that check cannot see it.
            if kill -0 "$pid" 2>/dev/null; then
                _alive=1
            elif ps -W 2>/dev/null | awk -v p="$pid" '$1 == p {found=1} END {exit !found}'; then
                _alive=1
            else
                _alive=0
            fi
        else
            kill -0 "$pid" 2>/dev/null || _alive=0
        fi
        _WIN_HIDER_ALIVE="$_alive"
        _WIN_HIDER_CHECK_S="$_now_s"
    fi
    [[ "${_WIN_HIDER_ALIVE:-1}" -eq 1 ]] || return 1
fi
local f="${HOME}/.config/mix-manager/console_size"
[[ -f "$f" ]] || return 1
local r c
IFS=$' \t' read -r r c < "$f" 2>/dev/null || return 1
[[ "$r" =~ ^[0-9]+$ && "$c" =~ ^[0-9]+$ && "$r" -ge 1 && "$c" -ge 1 ]] || return 1
printf -v "$_rows_var" '%s' "$r"
printf -v "$_cols_var" '%s' "$c"
}
_commit_terminal_geometry() {
    local _l="$1" _c="$2"
    _TERM_LINES="$_l"
    _TERM_COLS="$_c"
    _TERM_RESIZED=0
    # Update the terminal driver. LINES and COLUMNS stay shell-local.
    if [[ "$OS_TYPE" == "windows" ]] || [[ "$UNAME_S" =~ (MINGW|MSYS|CYGWIN) ]]; then
        stty cols "$_c" rows "$_l" 2>/dev/null || true
    fi
    LINES="$_l"
    COLUMNS="$_c"
    # Keep these in the shell only. An exported size freezes
    # Python's shutil.get_terminal_size, so the player cannot resize.
    export -n LINES COLUMNS 2>/dev/null || true
}
update_terminal_geometry() {
    local force="${1:-0}" win_l="" win_c=""
    local have_win=0 sz="" stty_l="" stty_c="" new_l="" new_c=""

    # The native helper is the grid the console is already showing, once
    # its file has moved. A SIGWINCH often arrives first, while that file
    # still names the old grid. Applying the stale file would clear the
    # signal and leave the menu small until the helper unblocked.
    if _win_console_size win_l win_c; then
        if [[ "$win_l" =~ ^[0-9]+$ && "$win_c" =~ ^[0-9]+$ && "$win_l" -ge 5 && "$win_c" -ge 15 ]]; then
            have_win=1
            if [[ "$win_l" != "${_TERM_LINES:-}" || "$win_c" != "${_TERM_COLS:-}" ]]; then
                _commit_terminal_geometry "$win_l" "$win_c"
                return 0
            fi
        fi
    fi

    if [[ "$force" -eq 1 || "${_TERM_RESIZED:-0}" -eq 1 ]]; then
        if sz="$(stty size 2>/dev/null)" && [[ -n "$sz" ]]; then
            read -r stty_l stty_c <<< "$sz"
        fi
        if [[ "$stty_l" =~ ^[0-9]+$ && "$stty_c" =~ ^[0-9]+$ && "$stty_l" -ge 5 && "$stty_c" -ge 15 ]]; then
            if [[ "$stty_l" != "${_TERM_LINES:-}" || "$stty_c" != "${_TERM_COLS:-}" ]]; then
                _commit_terminal_geometry "$stty_l" "$stty_c"
                return 0
            fi
        fi
    fi

    # A forced settle (the resize handler, or a WINCH with no helper file)
    # must clear the flag even when the size did not change, or the next
    # key stays RESIZE. A live helper that still matches the drawn grid
    # does not: the file can be the pre-maximize size.
    if [[ "$force" -eq 1 && "$have_win" -eq 1 ]]; then
        _commit_terminal_geometry "$win_l" "$win_c"
        return 0
    fi
    if [[ "${_TERM_RESIZED:-0}" -eq 1 && "$have_win" -eq 1 ]]; then
        return 1
    fi

    if [[ "$force" -eq 1 || "${_TERM_RESIZED:-0}" -eq 1 || -z "${_TERM_LINES:-}" || -z "${_TERM_COLS:-}" ]]; then
        if sz="$(stty size 2>/dev/null)" && [[ -n "$sz" ]]; then
            read -r new_l new_c <<< "$sz"
        fi
        [[ "$new_l" =~ ^[0-9]+$ && "$new_l" -ge 5 ]] || new_l="${LINES:-$(tput lines 2>/dev/null || echo 24)}"
        [[ "$new_c" =~ ^[0-9]+$ && "$new_c" -ge 15 ]] || new_c="${COLUMNS:-$(tput cols 2>/dev/null || echo 80)}"
        _commit_terminal_geometry "$new_l" "$new_c"
        return 0
    fi

    return 1
}
_set_menu_box_width() {
local _dest="$1" _cols="${2:-${_TERM_COLS:-80}}"; [[ "$_cols" =~ ^[0-9]+$ ]] || _cols=80; [[ "$_cols" -lt 1 ]] && _cols=1; local _w; if [[ "$_cols" -ge 8 ]]; then _w=$((_cols - 4)); elif [[ "$_cols" -ge 3 ]]; then _w=$((_cols - 2)); else _w=1; fi; printf -v "$_dest" '%s' "$_w"
}
# mp_player_state.json stores strings with JSON escapes (e.g. "\u2581").
# Bash counts those six bytes as six columns, so a five-band EQ reads as 30
# columns and the banner pads for a shorter row. Expand the escapes once, so
# every caller measures what the terminal actually paints.
_json_decode() {
  local _s="$1" _out="" _ch _hex _cp _lo
  [[ "$_s" == *\\* ]] || { printf '%s' "$_s"; return 0; }
  while [[ -n "$_s" ]]; do
    _ch="${_s:0:1}"
    if [[ "$_ch" != '\' ]]; then _out+="$_ch"; _s="${_s:1}"; continue; fi
    _s="${_s:1}"
    _ch="${_s:0:1}"
    case "$_ch" in
      u)
        _hex="${_s:1:4}"
        if [[ "$_hex" =~ ^[0-9a-fA-F]{4}$ ]]; then
          printf -v _cp '%d' "0x$_hex"
          _s="${_s:5}"
          # Join a UTF-16 surrogate pair before emitting the code point.
          if (( _cp >= 0xD800 && _cp <= 0xDBFF )) && [[ "${_s:0:2}" == '\u' ]]; then
            _hex="${_s:2:4}"
            if [[ "$_hex" =~ ^[0-9a-fA-F]{4}$ ]]; then
              printf -v _lo '%d' "0x$_hex"
              if (( _lo >= 0xDC00 && _lo <= 0xDFFF )); then
                _cp=$(( 0x10000 + ((_cp - 0xD800) << 10) + (_lo - 0xDC00) ))
                _s="${_s:6}"
              fi
            fi
          fi
          if (( _cp > 0x10FFFF || (_cp >= 0xD800 && _cp <= 0xDFFF) )); then
            _out+='?'
          elif (( _cp < 0x80 )); then
            printf -v _ch '\\x%02x' "$_cp"
            printf -v _ch '%b' "$_ch"
            _out+="$_ch"
          elif (( _cp < 0x800 )); then
            printf -v _ch '\\x%02x\\x%02x' $(( 0xC0 | (_cp >> 6) )) $(( 0x80 | (_cp & 0x3F) ))
            printf -v _ch '%b' "$_ch"
            _out+="$_ch"
          elif (( _cp < 0x10000 )); then
            printf -v _ch '\\x%02x\\x%02x\\x%02x' $(( 0xE0 | (_cp >> 12) )) $(( 0x80 | ((_cp >> 6) & 0x3F) )) $(( 0x80 | (_cp & 0x3F) ))
            printf -v _ch '%b' "$_ch"
            _out+="$_ch"
          else
            printf -v _ch '\\x%02x\\x%02x\\x%02x\\x%02x' $(( 0xF0 | (_cp >> 18) )) $(( 0x80 | ((_cp >> 12) & 0x3F) )) $(( 0x80 | ((_cp >> 6) & 0x3F) )) $(( 0x80 | (_cp & 0x3F) ))
            printf -v _ch '%b' "$_ch"
            _out+="$_ch"
          fi
        else
          _out+='\u'; _s="${_s:1}"
        fi ;;
      n) _out+=$'\n'; _s="${_s:1}" ;;
      t) _out+=$'\t'; _s="${_s:1}" ;;
      r) _out+=$'\r'; _s="${_s:1}" ;;
      '"'|'\'|'/') _out+="$_ch"; _s="${_s:1}" ;;
      '') _out+='\' ;;
      *) _out+="\\$_ch"; _s="${_s:1}" ;;
    esac
  done
  printf '%s' "$_out"
}
# The mini EQ owns a fixed 8-column slot in the player banner. Pad or clip to
# that width so the Controls text never shifts when the bars change.
MP_PLAYER_EQ_COLS=8
_mp_player_eq_field() {
  local _raw="$1" _text _out
  _text="$(_json_decode "${_raw}")"
  _out="${_text:0:MP_PLAYER_EQ_COLS}"
  while (( ${#_out} < MP_PLAYER_EQ_COLS )); do _out+=" "; done
  printf '%s' "$_out"
}
# Keep painted text on the header panel's right border. Wide glyphs take two
# columns and colour sequences take none. A │ row gives up columns from its
# widest field so the fields on the right stay visible.
# Terminal display width of one painted line. Mirrors the awk glyph table in
# _fit_block_to_panel: ANSI colour sequences take no columns, four-byte
# characters and the listed CJK/emoji ranges take two, combining joiners take
# none, everything else takes one. Used only to take the no-clip fast path.
_disp_width() {
  local s="$1" dest="$2" n="${#1}" i=0 ch cp w=0
  while (( i < n )); do
    ch="${s:i:1}"
    if [[ "$ch" == $'\e' ]]; then
      ((i++))
      if (( i < n )) && [[ "${s:i:1}" == '[' ]]; then
        ((i++))
        while (( i < n )); do
          ch="${s:i:1}"; ((i++))
          [[ "$ch" == [@-~] ]] && break
        done
      fi
      continue
    fi
    printf -v cp '%d' "'$ch" 2>/dev/null || cp=63
    ((i++))
    if (( cp >= 65536 )); then (( w += 2 ))
    elif (( cp >= 2048 )); then
      if (( cp == 65039 || cp == 65038 || cp == 8205 || cp == 8203 )); then :
      elif (( (cp >= 4352 && cp <= 4447) || (cp >= 11904 && cp <= 42191) || (cp >= 44032 && cp <= 55203) || (cp >= 63744 && cp <= 64255) || (cp >= 65072 && cp <= 65103) || (cp >= 65281 && cp <= 65376) || (cp >= 65504 && cp <= 65510) || cp == 9889 || cp == 9200 || cp == 8986 || cp == 8987 || cp == 11088 )); then (( w += 2 ))
      else (( w += 1 )); fi
    else (( w += 1 )); fi
  done
  printf -v "$dest" '%s' "$w"
}
_fit_block_to_panel() {
  local _dest="$1" _src="$2" _max="$3" _fitted="" _expanded="" _line _w _fits=1
  [[ "${_max}" =~ ^[0-9]+$ ]] || _max=118
  (( _max < 4 )) && _max=4
  if [ -z "${_src}" ]; then printf -v "${_dest}" '%s' ""; return 0; fi
  # Fast path: the awk filter only rewrites lines wider than max. If every
  # expanded line already fits, return the expansion untouched and skip the
  # awk process entirely (the common case for the main header every second).
  printf -v _expanded '%b' "${_src}"
  while [[ "$_expanded" == *$'\n' ]]; do _expanded="${_expanded%$'\n'}"; done
  while IFS= read -r _line; do
    _disp_width "$_line" _w
    (( _w > _max )) && { _fits=0; break; }
  done <<< "$_expanded"
  if (( _fits )); then printf -v "${_dest}" '%s' "${_expanded}"; return 0; fi
  _fitted=$(printf '%b\n' "${_src}" | LC_ALL=C awk -v max="${_max}" '
    # Fit each line to max display columns. LC_ALL=C so substr() is bytes.
    # A line with │ separators loses columns from its widest field, so the
    # fields on the right stay visible. Any other long line ends with "...".
    BEGIN {
        if (max == "" || max + 0 < 4) max = 4
        for (i = 0; i < 256; i++) ORD[sprintf("%c", i)] = i
    }
    function byte(s, i) { return ORD[substr(s, i, 1)] + 0 }
    function glyph_width(line, i,    b, cp, adv, w) {
        b = byte(line, i)
        adv = 1
        w = 1
        if (b >= 240 && i + 3 <= length(line)) { adv = 4; w = 2 }
        else if (b >= 224 && i + 2 <= length(line)) {
            cp = ((b % 16) * 4096) + ((byte(line, i + 1) % 64) * 64) + (byte(line, i + 2) % 64)
            adv = 3
            if (cp == 65039 || cp == 65038 || cp == 8205 || cp == 8203) w = 0
            else if ((cp >= 4352 && cp <= 4447) || (cp >= 11904 && cp <= 42191) || (cp >= 44032 && cp <= 55203) || (cp >= 63744 && cp <= 64255) || (cp >= 65072 && cp <= 65103) || (cp >= 65281 && cp <= 65376) || (cp >= 65504 && cp <= 65510) || cp == 9889 || cp == 9200 || cp == 8986 || cp == 8987 || cp == 11088) w = 2
            else w = 1
        } else if (b >= 192 && i + 1 <= length(line)) { adv = 2; w = 1 }
        return adv " " w
    }
    function fit_plain_tokens(text, limit,    n, i, b, j, seq, info, adv, w, col, out, cut) {
        # Returns text clipped to limit columns, with "..." if it was cut.
        n = length(text)
        col = 0
        i = 1
        cut = 0
        out = ""
        while (i <= n) {
            b = byte(text, i)
            if (b == 27) {
                j = i + 1
                seq = substr(text, i, 1)
                if (j <= n && byte(text, j) == 91) {
                    seq = seq substr(text, j, 1)
                    j++
                    while (j <= n) {
                        seq = seq substr(text, j, 1)
                        f = byte(text, j)
                        j++
                        if (f >= 64 && f <= 126) break
                    }
                }
                out = out seq
                i = j
                continue
            }
            split(glyph_width(text, i), info, " ")
            adv = info[1] + 0
            w = info[2] + 0
            if (col + w > limit) { cut = 1; break }
            out = out substr(text, i, adv)
            col += w
            i += adv
        }
        if (!cut && i > n) return out
        # Redo with room for the ellipsis. Trailing colour stays after it.
        limit = limit - 3
        if (limit < 1) limit = 1
        col = 0
        i = 1
        out = ""
        while (i <= n) {
            b = byte(text, i)
            if (b == 27) {
                j = i + 1
                seq = substr(text, i, 1)
                if (j <= n && byte(text, j) == 91) {
                    seq = seq substr(text, j, 1)
                    j++
                    while (j <= n) {
                        seq = seq substr(text, j, 1)
                        f = byte(text, j)
                        j++
                        if (f >= 64 && f <= 126) break
                    }
                }
                # Hold a colour sequence that sits at the cut so it is not lost,
                # but only once the visible budget is spent.
                if (col >= limit) break
                out = out seq
                i = j
                continue
            }
            split(glyph_width(text, i), info, " ")
            adv = info[1] + 0
            w = info[2] + 0
            if (col + w > limit) break
            out = out substr(text, i, adv)
            col += w
            i += adv
        }
        return out "...\033[0m"
    }
    function visible_width(text,    n, i, b, j, f, info, col) {
        n = length(text)
        col = 0
        i = 1
        while (i <= n) {
            b = byte(text, i)
            if (b == 27) {
                j = i + 1
                if (j <= n && byte(text, j) == 91) {
                    j++
                    while (j <= n) {
                        f = byte(text, j)
                        j++
                        if (f >= 64 && f <= 126) break
                    }
                    i = j
                    continue
                }
                i++
                continue
            }
            split(glyph_width(text, i), info, " ")
            col += info[2] + 0
            i += info[1] + 0
        }
        return col
    }
    {
        line = $0
        nseg = 0
        rest = line
        bars = 0
        while (1) {
            p = index(rest, "\342\224\202")
            if (p == 0) {
                nseg++
                seg[nseg] = rest
                break
            }
            nseg++
            seg[nseg] = substr(rest, 1, p - 1)
            bars++
            rest = substr(rest, p + 3)
        }
        total = bars
        widest = 1
        for (s = 1; s <= nseg; s++) {
            sw[s] = visible_width(seg[s])
            total += sw[s]
            if (sw[s] > sw[widest]) widest = s
        }
        if (total <= max) { print line; next }
        if (nseg == 1) {
            print fit_plain_tokens(line, max)
            next
        }
        # Shrink the widest field until the row lands on the panel edge.
        guard = 0
        while (total > max && guard < 8) {
            guard++
            widest = 1
            for (s = 1; s <= nseg; s++) if (sw[s] > sw[widest]) widest = s
            excess = total - max
            target = sw[widest] - excess
            if (target < 4) target = 4
            room = target
            pad = ""
            if (widest < nseg && target > 5) { room = target - 1; pad = " " }
            seg[widest] = fit_plain_tokens(seg[widest], room) pad
            neww = visible_width(seg[widest])
            total += neww - sw[widest]
            sw[widest] = neww
            if (neww <= 4) break
        }
        out = seg[1]
        for (s = 2; s <= nseg; s++) out = out "\342\224\202" seg[s]
        # Safety: a field that cannot shrink further is end-clipped.
        if (visible_width(out) > max) out = fit_plain_tokens(out, max)
        print out
    }
') || _fitted=""
  if [ -z "${_fitted}" ]; then printf -v "${_dest}" '%s' "${_src}"; else printf -v "${_dest}" '%s' "${_fitted}"; fi
}
_clip_plain_line() {
  local _s="$1" _max="$2" _keep
  [[ "${_max}" =~ ^[0-9]+$ ]] || _max=118
  (( ${#_s} <= _max )) && { printf '%s' "${_s}"; return 0; }
  _keep=$(( _max - 3 ))
  (( _keep < 1 )) && _keep=1
  printf '%s' "${_s:0:_keep}..."
}
# Menu descriptions are single-width. Drop the tail so the row ends on the
# same column as the header panel's right border.
_fit_menu_extra() {
  local _key="$1" _label="$2" _extra="$3" _edge="$4" _fmt _base _room _keep
  [ -n "${_extra}" ] || return 0
  printf -v _fmt '[%2s]' "${_key}"
  _base="     ${_fmt} ${_label}"
  _room=$(( _edge - ${#_base} - 2 ))
  (( _room >= ${#_extra} )) && { printf '%s' "${_extra}"; return 0; }
  (( _room < 4 )) && return 0
  _keep=$(( _room - 3 ))
  printf '%s' "${_extra:0:_keep}..."
}
_append_fitted_hint() {
  local _edge="$1" _body="$2" _line
  _line="$(_clip_plain_line "  ${_body}" "${_edge}")"
  # The navigate hint is menu text. On the glass it uses the same ink as the
  # Liquid Player's key hints (white, or black on The Whitest White).
  if [ "${MP_LIQUID_GLASS:-0}" = "1" ] || [ "${MP_GUI_SESSION:-0}" = "1" ]; then
    cached_header_block+="  ${MENU_INK:-${MENU_WHITE}}${_line#  }\033[K${NC}\n"
  else
    cached_header_block+="  ${DIM}${BLUE}${_line#  }\033[K${NC}\n"
  fi
}
# --- dynamic rainbow cycle ---
# Dynamic Liquid Glass is the one theme whose colours move. The player turns
# its palette on a 24-second clock (MP_Audio_Player rainbow_hue_at), and the
# glass behind MP Gui and MP Liquid Player turns with it. The manager used to
# paint that clock's t=0 frame and leave it there. These helpers walk the same
# clock: second 0 and second 24 are the set_theme_colors table, and every
# other second is the player's hue rotation. The pane stays the shared dark
# field. The ink, borders, numbers and the selected row move.
_rainbow_split() {
    local _s="$1" _dr="$2" _dg="$3" _db="$4"
    [[ "$_s" =~ 38\;2\;([0-9]+)\;([0-9]+)\;([0-9]+) ]] || return 1
    printf -v "$_dr" '%s' "${BASH_REMATCH[1]}"
    printf -v "$_dg" '%s' "${BASH_REMATCH[2]}"
    printf -v "$_db" '%s' "${BASH_REMATCH[3]}"
}
_rainbow_clear_nav() {
    unset _RAINBOW_NAV_R0 _RAINBOW_NAV_G0 _RAINBOW_NAV_B0 \
          _RAINBOW_NAV_R1 _RAINBOW_NAV_G1 _RAINBOW_NAV_B1 \
          _RAINBOW_NAV_R2 _RAINBOW_NAV_G2 _RAINBOW_NAV_B2 \
          _RAINBOW_NAV_R3 _RAINBOW_NAV_G3 _RAINBOW_NAV_B3 \
          _RAINBOW_NAV_PR _RAINBOW_NAV_PG _RAINBOW_NAV_PB
}
# A real interpreter for the hue table. The Windows Store's `python3` alias is
# not an interpreter: it prints "Python was not found" and exits non-zero, so
# `command -v python3` alone made _rainbow_arm_tables bail on Windows and the
# Dynamic Liquid Glass hue table stayed empty. With no table armed, the menu
# painted the frozen t=0 colours; that is why the rainbow only moved once a
# window that also runs the sweep (Option 1, the DJ players) took the screen.
# load_theme() runs before the manager's own resolver block, so this checks the
# environment first and only falls back to the resolver when it is not loaded.
_rainbow_python() {
    local _py="${MP_PY_BIN:-${MP_PYTHON:-}}"
    case "$_py" in
        ''|*[Ww]indows[Aa]pps*|python|python3) _py="" ;;
    esac
    if [ -z "$_py" ] && declare -F mp_python_bin >/dev/null 2>&1; then
        _py="$(mp_python_bin 2>/dev/null || true)"
        _py="${_py//$'\r'/}"
    fi
    case "$_py" in
        ''|*[Ww]indows[Aa]pps*|python|python3) _py="" ;;
    esac
    if [ -z "$_py" ]; then
        # SCRIPT_DIR is set by the manager's header, but a sourced copy (the
        # tests eval this block on its own) may not have it. Fall back to the
        # directory holding this file, then to the working tree.
        local _root="" _c
        for _root in "${SCRIPT_DIR:-}" "$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd)" "$PWD"; do
            [ -n "$_root" ] || continue
            for _c in "$_root/venv/Scripts/python.exe" "$_root/venv/bin/python3"; do
                [ -f "$_c" ] && { _py="$_c"; break 2; }
            done
        done
    fi
    [ -n "$_py" ] && [ -f "$_py" ] || return 1
    printf '%s\n' "$_py"
}
_rainbow_arm_tables() {
    _RAINBOW_ARMED=0
    _RAINBOW_BUCKET=""
    _RAINBOW_FRAME=()
    _rainbow_clear_nav
    [ "${CURRENT_THEME:-}" = "dynamic_rainbow_liquid_glass" ] || return 0
    local _rb_py=""
    _rb_py="$(_rainbow_python 2>/dev/null || true)"
    [ -n "$_rb_py" ] || return 0
    local _rr _rg _rb _gr _gg _gb _yr _yg _yb _br _bg _bb _mar _mag _mab _cr _cg _cb
    _rainbow_split "$RED" _rr _rg _rb || return 0
    _rainbow_split "$GREEN" _gr _gg _gb || return 0
    _rainbow_split "$YELLOW" _yr _yg _yb || return 0
    _rainbow_split "$BLUE" _br _bg _bb || return 0
    _rainbow_split "$MAGENTA" _mar _mag _mab || return 0
    _rainbow_split "$CYAN" _cr _cg _cb || return 0
    local _out=""
    _out="$(
        MP_RB="$_rr $_rg $_rb $_gr $_gg $_gb $_yr $_yg $_yb $_br $_bg $_bb $_mar $_mag $_mab $_cr $_cg $_cb" \
        MP_NB="${MENU_NUM_R:-0} ${MENU_NUM_G:-0} ${MENU_NUM_B:-0} ${MENU_INK_R:-0} ${MENU_INK_G:-0} ${MENU_INK_B:-0} ${SEL_BAR_R:-0} ${SEL_BAR_G:-0} ${SEL_BAR_B:-0}" \
        "$_rb_py" - <<'PY'
import colorsys
import os

def triples(text):
    nums = [int(part) for part in text.split()]
    return [tuple(nums[i:i + 3]) for i in range(0, len(nums), 3)]

bases = triples(os.environ.get("MP_RB", "")) + triples(os.environ.get("MP_NB", ""))
# Selected-row rotation (pink, cyan, orange, grey) and the grey pointer.
bases += [(247, 37, 133), (0, 229, 255), (255, 140, 0), (88, 98, 118), (160, 175, 205)]

def rot(rgb, shift):
    if shift == 0.0:
        return rgb
    red, green, blue = (channel / 255.0 for channel in rgb)
    hue, light, sat = colorsys.rgb_to_hls(red, green, blue)
    red, green, blue = colorsys.hls_to_rgb((hue + shift) % 1.0, light, sat)
    return tuple(int(round(channel * 255.0)) for channel in (red, green, blue))

for slot in range(24):
    shift = slot / 24.0
    parts = []
    for rgb in bases:
        parts.extend(rot(rgb, shift))
    print(" ".join(str(value) for value in parts))
PY
    )" || return 0
    local _line=""
    while IFS= read -r _line; do
        [ -n "$_line" ] || continue
        _RAINBOW_FRAME+=("$_line")
    done <<< "$_out"
    [ "${#_RAINBOW_FRAME[@]}" -eq 24 ] || { _RAINBOW_FRAME=(); return 0; }
    _RAINBOW_ARMED=1
}
_rainbow_put_fg() {
    printf -v "$1" '\033[38;2;%s;%s;%sm' "$2" "$3" "$4"
}
_apply_dynamic_rainbow_frame() {
    _RAINBOW_FRAME_CHANGED=0
    [ "${_RAINBOW_ARMED:-0}" = "1" ] || return 0
    [ "${CURRENT_THEME:-}" = "dynamic_rainbow_liquid_glass" ] || return 0
    local _now="" _bucket="" _slot=0 _line=""
    if [ -n "${MP_RAINBOW_AT:-}" ]; then
        _now="$MP_RAINBOW_AT"
    else
        _now="${EPOCHREALTIME:-${EPOCHSECONDS:-}}"
        [ -n "$_now" ] || _now="$(date +%s 2>/dev/null || printf '0')"
    fi
    _bucket="${_now%%[.,]*}"
    [[ "$_bucket" =~ ^-?[0-9]+$ ]] || return 0
    [ "$_bucket" = "${_RAINBOW_BUCKET:-}" ] && return 0
    _RAINBOW_BUCKET="$_bucket"
    _slot=$(( _bucket % 24 ))
    [ "$_slot" -lt 0 ] && _slot=$(( _slot + 24 ))
    _line="${_RAINBOW_FRAME[_slot]:-}"
    local -a _p=()
    local IFS=' '
    read -r -a _p <<< "$_line"
    # 14 colours: accents, menu number, menu ink, selection bar, four nav
    # fills and the grey pointer.
    [ "${#_p[@]}" -eq 42 ] || return 0
    _rainbow_put_fg RED "${_p[0]}" "${_p[1]}" "${_p[2]}"
    _rainbow_put_fg GREEN "${_p[3]}" "${_p[4]}" "${_p[5]}"
    _rainbow_put_fg YELLOW "${_p[6]}" "${_p[7]}" "${_p[8]}"
    _rainbow_put_fg BLUE "${_p[9]}" "${_p[10]}" "${_p[11]}"
    _rainbow_put_fg MAGENTA "${_p[12]}" "${_p[13]}" "${_p[14]}"
    _rainbow_put_fg CYAN "${_p[15]}" "${_p[16]}" "${_p[17]}"
    MENU_NUM_R="${_p[18]}"; MENU_NUM_G="${_p[19]}"; MENU_NUM_B="${_p[20]}"
    _rainbow_put_fg MENU_NUM "$MENU_NUM_R" "$MENU_NUM_G" "$MENU_NUM_B"
    MENU_INK_R="${_p[21]}"; MENU_INK_G="${_p[22]}"; MENU_INK_B="${_p[23]}"
    _rainbow_put_fg MENU_INK "$MENU_INK_R" "$MENU_INK_G" "$MENU_INK_B"
    SEL_BAR_R="${_p[24]}"; SEL_BAR_G="${_p[25]}"; SEL_BAR_B="${_p[26]}"
    printf -v SEL_BAR '\033[48;2;%s;%s;%sm' "$SEL_BAR_R" "$SEL_BAR_G" "$SEL_BAR_B"
    SEL_BAR_LUM=$(( (SEL_BAR_R * 299 + SEL_BAR_G * 587 + SEL_BAR_B * 114) / 1000 ))
    if [ "$SEL_BAR_LUM" -ge 140 ]; then
        SEL_BAR_FG=$'\033[1;38;2;0;0;0m'
    else
        SEL_BAR_FG=$'\033[1;38;2;255;255;255m'
    fi
    _RAINBOW_NAV_R0="${_p[27]}"; _RAINBOW_NAV_G0="${_p[28]}"; _RAINBOW_NAV_B0="${_p[29]}"
    _RAINBOW_NAV_R1="${_p[30]}"; _RAINBOW_NAV_G1="${_p[31]}"; _RAINBOW_NAV_B1="${_p[32]}"
    _RAINBOW_NAV_R2="${_p[33]}"; _RAINBOW_NAV_G2="${_p[34]}"; _RAINBOW_NAV_B2="${_p[35]}"
    _RAINBOW_NAV_R3="${_p[36]}"; _RAINBOW_NAV_G3="${_p[37]}"; _RAINBOW_NAV_B3="${_p[38]}"
    _RAINBOW_NAV_PR="${_p[39]}"; _RAINBOW_NAV_PG="${_p[40]}"; _RAINBOW_NAV_PB="${_p[41]}"
    _RAINBOW_FRAME_CHANGED=1
}
# Repaint the open menu when the 24-second clock steps. The menu already
# wakes about 20 times a second on Linux; this only rebuilds the frame on
# the seconds the hue actually changes.
_rainbow_tick_menu() {
    _apply_dynamic_rainbow_frame
    if [ "${_RAINBOW_FRAME_CHANGED:-0}" = "1" ] && declare -F build_header_block >/dev/null 2>&1; then
        build_header_block
        _last_menu_frame=""
        _MENU_FRAME_FRESH=0
    fi
    _sensorium_drift_tick
}
# Pearl paper first, then one stop of the Sensorium Interface cover every 48 seconds.
# The ink is chosen with the pane, so the menu stays readable on every stop.
_sensorium_apply_slot() {
    local slot="$1" br bg bb ir ig ib nr ng nb name=""
    case "$slot" in
        0) br=244; bg=232; bb=220; ir=36; ig=18; ib=16; nr=18; ng=48; nb=140; name="Pearl Paper" ;;
        1) br=236; bg=176; bb=198; ir=48; ig=12; ib=28; nr=48; ng=12; nb=28; name="Rose Quartz" ;;
        2) br=214; bg=228; bb=86; ir=28; ig=36; ib=8; nr=28; ng=36; nb=8; name="Chartreuse Field" ;;
        3) br=150; bg=220; bb=228; ir=8; ig=32; ib=40; nr=8; ng=32; nb=40; name="Cyan Glass" ;;
        4) br=22; bg=42; bb=110; ir=244; ig=236; ib=228; nr=244; ng=236; nb=228; name="Deep Azure" ;;
        5) br=230; bg=128; bb=36; ir=40; ig=16; ib=4; nr=40; ng=16; nb=4; name="Tangerine" ;;
        6) br=186; bg=36; bb=118; ir=255; ig=240; ib=246; nr=255; ng=240; nb=246; name="Hot Magenta" ;;
        *) br=118; bg=196; bb=64; ir=16; ig=32; ib=8; nr=16; ng=32; nb=8; name="Lime Leaf" ;;
    esac
    THEME_BG_R=$br; THEME_BG_G=$bg; THEME_BG_B=$bb
    THEME_FG_R=$ir; THEME_FG_G=$ig; THEME_FG_B=$ib
    MENU_INK_R=$ir; MENU_INK_G=$ig; MENU_INK_B=$ib
    MENU_NUM_R=$nr; MENU_NUM_G=$ng; MENU_NUM_B=$nb
    MENU_INK="$(printf '\033[38;2;%s;%s;%sm' "$ir" "$ig" "$ib")"
    MENU_NUM="$(printf '\033[38;2;%s;%s;%sm' "$nr" "$ng" "$nb")"
    MENU_WHITE="$MENU_INK"
    _SENSORIUM_STOP_NAME="$name"
    _apply_cli_theme_background
}
_sensorium_drift_tick() {
    [ "${CURRENT_THEME:-}" = "sensorium_reimagined" ] || return 0
    local hold="${HOME}/.config/mix-manager/sensorium_hold" slot=0
    if [ -f "$hold" ]; then
        IFS= read -r slot < "$hold" || slot=0
        [[ "$slot" =~ ^[0-7]$ ]] || slot=0
    else
        local epoch="${_SENSORIUM_EPOCH:-0}" now="${SECONDS:-0}" elapsed=0
        elapsed=$(( now - epoch ))
        [ "$elapsed" -lt 0 ] && elapsed=0
        slot=$(( (elapsed / 48) % 8 ))
    fi
    [ "$slot" = "${_SENSORIUM_SLOT:-}" ] && return 0
    _SENSORIUM_SLOT="$slot"
    _sensorium_apply_slot "$slot"
    if declare -F build_header_block >/dev/null 2>&1; then
        build_header_block
    fi
    _last_menu_frame=""
    _MENU_FRAME_FRESH=0
}
_sensorium_stop_name() {
    printf '%s' "${_SENSORIUM_STOP_NAME:-Pearl Paper}"
}
# --- end dynamic rainbow cycle ---
set_theme_colors() {
# WHITE is the header's data ink: the value after a label colon. It was never
# assigned here, so every ${WHITE} expanded to nothing and the value inherited
# the terminal's default foreground. A GNU/Linux or macOS terminal defaults to
# white, so the header read as white; a Windows console defaults to its own
# grey (~#cccccc), so every value looked washed-out next to the Mac and Linux
# screenshots. Pin it to true white for every theme, exactly like the glass
# hosts already do. The label, through the colon, keeps the theme's hue.
local theme_name="${1:-dynamic_rainbow_liquid_glass}"; NC='\033[0m' BOLD='\033[1m' DIM='\033[2m' WHITE='\033[38;2;255;255;255m'; case "$theme_name" in stream_of_frequency|stream|frequency|sof|frequency_stream|"Stream of Frequency"|"Stream of Frequency Theme"|"Stream of Frequency [Special Edition]"|"Stream of Frequency MP Mix Manager")
RED='\033[38;2;240;32;24m'; GREEN='\033[38;2;76;217;123m'; YELLOW='\033[38;2;245;237;106m'; BLUE='\033[38;2;48;49;131m'; MAGENTA='\033[38;2;151;79;249m'; CYAN='\033[38;2;0;242;255m'; CURRENT_THEME="stream_of_frequency" ;;
sensorium_reimagined|sensorium-reimagined|"mplanetarians sensorium interface [dreamworlds reimagined] (new theme)"|"MPlanetarians Sensorium Interface [Dreamworlds Reimagined] (New Theme)")
RED='\033[38;2;140;24;88m'; GREEN='\033[38;2;28;92;16m'; YELLOW='\033[38;2;120;92;0m'; BLUE='\033[38;2;18;48;140m'; MAGENTA='\033[38;2;140;24;88m'; CYAN='\033[38;2;0;96;104m'; CURRENT_THEME="sensorium_reimagined" ;;
sensorium|sensorium_interface|"Sensorium Interface"|"Sensorium Interface")
RED='\033[38;2;94;20;15m'; GREEN='\033[38;2;38;61;0m'; YELLOW='\033[38;2;74;52;0m'; BLUE='\033[38;2;11;47;107m'; MAGENTA='\033[38;2;92;36;0m'; CYAN='\033[38;2;10;58;72m'; CURRENT_THEME="sensorium" ;;
dreamworlds|mplanetarian_dreamworlds|mplanetarian) RED='\033[38;2;237;37;78m' GREEN='\033[38;2;0;229;255m' YELLOW='\033[38;2;255;170;0m'; BLUE='\033[38;2;155;89;182m' MAGENTA='\033[38;2;150;95;225m' CYAN='\033[38;2;0;193;228m'; CURRENT_THEME="dreamworlds" ;;
dynamic_rainbow_liquid_glass|dynamic_liquid_glass_rainbow|dynamic_rainbow|rainbow_liquid_glass|rainbow|default|"Dynamic Liquid Glass [Rainbow Colours] (New)"|"Dynamic Liquid Glass [Rainbow Colours]"|"Dynamic Liquid Glass")
RED='\033[38;2;255;45;142m'; GREEN='\033[38;2;0;242;254m'; YELLOW='\033[38;2;255;215;0m'; BLUE='\033[38;2;90;130;255m'; MAGENTA='\033[38;2;176;88;255m'; CYAN='\033[38;2;0;242;254m'; CURRENT_THEME="dynamic_rainbow_liquid_glass" ;;
dreamworlds_ultra|ultra|dreamworlds_ultra_mp_mix_manager|"Dreamworlds Ultra MP Mix Manager")
RED='\033[38;2;255;0;0m' GREEN='\033[38;2;0;255;0m' YELLOW='\033[38;2;255;153;51m'; BLUE='\033[38;2;102;102;255m' MAGENTA='\033[38;2;166;77;255m' CYAN='\033[38;2;153;153;255m'; CURRENT_THEME="dreamworlds_ultra" ;;
cosmic_supernova|supernova|cosmic|cosmic_supernova_mp_mix_manager|"Cosmic Supernova MP Mix Manager"|"Cosmic Supernova"|"Cosmic Supernova [Special]"|"Cosmic Supernova [Special Edition]")
RED='\033[38;2;255;51;102m'; GREEN='\033[38;2;0;245;212m'; YELLOW='\033[38;2;254;228;64m'; BLUE='\033[38;2;94;96;206m'; MAGENTA='\033[38;2;224;86;253m'; CYAN='\033[38;2;76;201;240m'; CURRENT_THEME="cosmic_supernova" ;;
retro_linux_memories|retro_linux|linux_memories|retro-linux-memories|retro-linux|linux|veracrypt|retrolinux|charcoal_vault|charcoal|veracrypt_dark|vault|dark_vault|"Retro Linux Memories"|"Retro Linux Memories [GTK / VeraCrypt Dark Slate]"|"Charcoal Vault"|"Charcoal Vault (VeraCrypt Dark)")
RED='\033[38;2;217;83;79m'; GREEN='\033[38;2;92;184;92m'; YELLOW='\033[38;2;240;173;78m'; BLUE='\033[38;2;21;83;158m'; MAGENTA='\033[38;2;145;145;144m'; CYAN='\033[38;2;91;134;187m'; CURRENT_THEME="retro_linux_memories" ;;
into_darkness_void_out|into_darkness|"Into Darkness (Void Out)"|"Into Darkness"|"Void Out")
RED='\033[38;2;200;200;200m'; GREEN='\033[38;2;200;200;200m'; YELLOW='\033[1;37m'; BLUE='\033[38;2;72;72;72m'; MAGENTA='\033[38;2;200;200;200m'; CYAN='\033[1;37m'; CURRENT_THEME="into_darkness_void_out" ;;
retro_terminal|unix_terminal|retro_unix|old_style_unix|unix_retro|white_on_black|retro|terminal|vt100|"Old Style Unix Terminal Retro Mode (White on Black)"|"Old Style Unix Terminal Retro Mode"|"Old Style Unix Terminal")
RED='\033[1;37m' GREEN='\033[1;37m' YELLOW='\033[1;37m'; BLUE='\033[0;37m' MAGENTA='\033[1;37m' CYAN='\033[1;37m'; CURRENT_THEME="retro_terminal" ;; the_whitest_white|whitest_white|whitest|white|"The Whitest White"|"The Whitest White Theme"|"The Whitest White MP Mix Manager") RED='\033[38;2;0;0;0m'; GREEN='\033[38;2;0;0;0m'; YELLOW='\033[38;2;0;0;0m'; BLUE='\033[38;2;0;0;0m'; MAGENTA='\033[38;2;0;0;0m'; CYAN='\033[38;2;0;0;0m'; CURRENT_THEME="the_whitest_white" ;; ms_windows_95_gui|ms_windows_95|"ms windows 95 gui"|"ms windows 95 gui (nostalgia theme)"|nostalgia|nostalgia_theme|win95|windows_95|windows95|"MS Windows 95 GUI"|"MS Windows 95 GUI (Nostalgia Theme)"|"MS Windows 95"|"Windows 95"|"Win95") RED='\033[38;2;128;0;0m'; GREEN='\033[38;2;0;90;0m'; YELLOW='\033[38;2;107;90;0m'; BLUE='\033[38;2;0;0;128m'; MAGENTA='\033[38;2;128;0;128m'; CYAN='\033[38;2;0;80;80m'; CURRENT_THEME="ms_windows_95_gui" ;; apple_macos_x_classic|macos_x_classic|"apple macos x classic"|"apple macos x classic liquid glass"|"apple macos x classic liquid glass (m)"|golden_gate|"golden gate"|"Apple MacOS X Classic Liquid Glass (M)") RED='\033[38;2;176;32;40m'; GREEN='\033[38;2;20;122;58m'; YELLOW='\033[38;2;120;78;0m'; BLUE='\033[38;2;0;79;158m'; MAGENTA='\033[38;2;18;104;204m'; CYAN='\033[38;2;0;96;148m'; CURRENT_THEME="apple_macos_x_classic" ;; dreamworlds_neon) RED='\033[38;5;212m' GREEN='\033[38;5;84m' YELLOW='\033[38;5;228m'; BLUE='\033[38;5;62m' MAGENTA='\033[38;5;141m' CYAN='\033[38;5;117m'; CURRENT_THEME="dreamworlds_neon" ;; ice_cold) RED='\033[38;5;167m' GREEN='\033[38;5;108m' YELLOW='\033[38;5;221m'; BLUE='\033[38;5;110m' MAGENTA='\033[38;5;139m' CYAN='\033[38;5;117m'; CURRENT_THEME="ice_cold" ;; phosphor) RED='\033[38;5;124m' GREEN='\033[38;5;46m' YELLOW='\033[38;5;138m'; BLUE='\033[38;5;29m' MAGENTA='\033[38;5;35m' CYAN='\033[38;5;120m'; CURRENT_THEME="phosphor" ;; solarized) RED='\033[38;5;166m' GREEN='\033[38;5;64m' YELLOW='\033[38;5;136m'; BLUE='\033[38;5;33m' MAGENTA='\033[38;5;125m' CYAN='\033[38;5;37m'; CURRENT_THEME="solarized" ;; tokyo) RED='\033[38;5;203m' GREEN='\033[38;5;114m' YELLOW='\033[38;5;222m'; BLUE='\033[38;5;111m' MAGENTA='\033[38;5;176m' CYAN='\033[38;5;73m'; CURRENT_THEME="tokyo" ;; monokai) RED='\033[38;5;197m' GREEN='\033[38;5;148m' YELLOW='\033[38;5;220m'; BLUE='\033[38;5;141m' MAGENTA='\033[38;5;208m' CYAN='\033[38;5;81m'; CURRENT_THEME="monokai" ;; retro_studio) RED='\033[38;5;167m' GREEN='\033[38;5;142m' YELLOW='\033[38;5;214m'; BLUE='\033[38;5;109m' MAGENTA='\033[38;5;175m' CYAN='\033[38;5;108m'; CURRENT_THEME="retro_studio" ;; emerald) RED='\033[38;5;204m' GREEN='\033[38;5;48m' YELLOW='\033[38;5;221m'; BLUE='\033[38;5;31m' MAGENTA='\033[38;5;78m' CYAN='\033[38;5;86m'; CURRENT_THEME="emerald" ;; classic) RED='\033[0;31m' GREEN='\033[0;32m' YELLOW='\033[0;33m'; BLUE='\033[0;34m' MAGENTA='\033[0;35m' CYAN='\033[0;36m'; CURRENT_THEME="classic" ;; cyber_neon) RED='\033[38;5;196m' GREEN='\033[38;5;48m' YELLOW='\033[38;5;226m'; BLUE='\033[38;5;45m' MAGENTA='\033[38;5;198m' CYAN='\033[38;5;51m'; CURRENT_THEME="cyber_neon" ;; *) RED='\033[38;2;255;45;142m' GREEN='\033[38;2;0;242;254m' YELLOW='\033[38;2;255;215;0m'; BLUE='\033[38;2;90;130;255m' MAGENTA='\033[38;2;176;88;255m' CYAN='\033[38;2;0;242;254m'; CURRENT_THEME="dynamic_rainbow_liquid_glass" ;; esac
# Bracketed menu numbers [ 0]. Each theme keeps its own hue. The shared
# light-blue cyan is not reused, so changing theme always changes this colour.
_menu_id="${theme_name}"
case "$_menu_id" in
stream|frequency|sof|frequency_stream|stream_of_frequency|"Stream of Frequency"|"Stream of Frequency Theme"|"Stream of Frequency [Special Edition]"|"Stream of Frequency MP Mix Manager") _menu_id=stream_of_frequency ;;
sensorium_reimagined|sensorium-reimagined|"mplanetarians sensorium interface [dreamworlds reimagined] (new theme)"|"MPlanetarians Sensorium Interface [Dreamworlds Reimagined] (New Theme)") _menu_id=sensorium_reimagined ;;
sensorium|sensorium_interface|"Sensorium Interface"|"Sensorium Interface") _menu_id=sensorium ;;
mplanetarian_dreamworlds|mplanetarian|dreamworlds) _menu_id=dreamworlds ;;
dynamic_liquid_glass_rainbow|dynamic_rainbow|rainbow_liquid_glass|rainbow|dynamic_rainbow_liquid_glass|default|"Dynamic Liquid Glass"|"Dynamic Liquid Glass [Rainbow Colours]"|"Dynamic Liquid Glass [Rainbow Colours] (New)") _menu_id=dynamic_rainbow_liquid_glass ;;
ultra|dreamworlds_ultra_mp_mix_manager|dreamworlds_ultra|"Dreamworlds Ultra MP Mix Manager") _menu_id=dreamworlds_ultra ;;
supernova|cosmic|cosmic_supernova_mp_mix_manager|cosmic_supernova|"Cosmic Supernova"|"Cosmic Supernova MP Mix Manager"|"Cosmic Supernova [Special]"|"Cosmic Supernova [Special Edition]") _menu_id=cosmic_supernova ;;
retro_linux|linux_memories|retro-linux-memories|retro-linux|linux|veracrypt|retrolinux|charcoal_vault|charcoal|veracrypt_dark|vault|dark_vault|retro_linux_memories|"Retro Linux Memories"|"Retro Linux Memories [GTK / VeraCrypt Dark Slate]"|"Charcoal Vault"|"Charcoal Vault (VeraCrypt Dark)") _menu_id=retro_linux_memories ;;
unix_terminal|retro_unix|old_style_unix|unix_retro|white_on_black|retro|terminal|vt100|retro_terminal|"Old Style Unix Terminal"|"Old Style Unix Terminal Retro Mode"|"Old Style Unix Terminal Retro Mode (White on Black)") _menu_id=retro_terminal ;;
into_darkness|void_out|into_darkness_void_out|"Into Darkness (Void Out)"|"Into Darkness"|"Void Out") _menu_id=into_darkness_void_out ;;
dreamworlds_neon) _menu_id=dreamworlds_neon ;;
ice_cold) _menu_id=ice_cold ;;
phosphor) _menu_id=phosphor ;;
retro_studio) _menu_id=retro_studio ;;
cyber_neon) _menu_id=cyber_neon ;;
solarized) _menu_id=solarized ;;
tokyo) _menu_id=tokyo ;;
monokai) _menu_id=monokai ;;
emerald) _menu_id=emerald ;;
classic) _menu_id=classic ;;
the_whitest_white|whitest_white|whitest|white|"The Whitest White"|"The Whitest White Theme"|"The Whitest White MP Mix Manager") _menu_id=the_whitest_white ;;
ms_windows_95_gui|ms_windows_95|"ms windows 95 gui"|"ms windows 95 gui (nostalgia theme)"|nostalgia|nostalgia_theme|win95|windows_95|windows95|"MS Windows 95 GUI"|"MS Windows 95 GUI (Nostalgia Theme)"|"MS Windows 95"|"Windows 95"|"Win95") _menu_id=ms_windows_95_gui ;;
apple_macos_x_classic|macos_x_classic|"apple macos x classic"|"apple macos x classic liquid glass"|"apple macos x classic liquid glass (m)"|golden_gate|"golden gate"|"Apple MacOS X Classic Liquid Glass (M)") _menu_id=apple_macos_x_classic ;;
*) _menu_id=dynamic_rainbow_liquid_glass ;;
esac
case "$_menu_id" in
stream_of_frequency) _mr=255; _mg=255; _mb=255 ;;
dreamworlds_ultra) _mr=80; _mg=67; _mb=95 ;;
dynamic_rainbow_liquid_glass) _mr=255; _mg=45; _mb=142 ;;
cosmic_supernova) _mr=224; _mg=86; _mb=253 ;;
dreamworlds_neon) _mr=129; _mg=12; _mb=151 ;;
retro_studio) _mr=99; _mg=77; _mb=11 ;;
cyber_neon) _mr=152; _mg=12; _mb=12 ;;
phosphor) _mr=61; _mg=95; _mb=7 ;;
ice_cold) _mr=11; _mg=83; _mb=145 ;;
retro_terminal) _mr=87; _mg=87; _mb=87 ;;
sensorium_reimagined) _mr=18; _mg=48; _mb=140 ;;
sensorium) _mr=92; _mg=36; _mb=0 ;;
retro_linux_memories) _mr=255; _mg=183; _mb=20 ;;
into_darkness_void_out) _mr=255; _mg=255; _mb=255 ;;
dreamworlds) _mr=150; _mg=95; _mb=225 ;;
solarized) _mr=253; _mg=246; _mb=227 ;;
tokyo) _mr=144; _mg=42; _mb=11 ;;
monokai) _mr=20; _mg=89; _mb=7 ;;
emerald) _mr=7; _mg=91; _mb=33 ;;
classic) _mr=99; _mg=86; _mb=35 ;;
the_whitest_white) _mr=0; _mg=0; _mb=0 ;;
ms_windows_95_gui) _mr=0; _mg=0; _mb=128 ;;
apple_macos_x_classic) _mr=0; _mg=79; _mb=158 ;;
esac
MENU_NUM="$(printf '\033[38;2;%s;%s;%sm' "$_mr" "$_mg" "$_mb")"
MENU_NUM_R="$_mr"; MENU_NUM_G="$_mg"; MENU_NUM_B="$_mb"
# Ink for the option text itself (the [number], the label and its hint). This
# is the theme's own hue, so switching theme recolours every menu row. 0.5
# pinned it to MENU_WHITE, which is what made every theme look white.
# The console pane is the pale still-water field, so each hue is pulled
# toward black until it clears 4.5:1 on that field. The hue stays; only the
# lightness moves. Into Darkness, Dreamworlds and The Matrix are the black
# void panes and keep white (The Matrix keeps its phosphor green); Nord and
# Solarized use dark fields of their own and keep white too. Stream of
# Frequency, Dynamic Liquid Glass, Cosmic Supernova and Dreamworlds Liquid sit
# on their native dark fields, so their hues are lightened instead.
# Dracula's rows stay the palette's soft lavender-gray, darkened onto the
# shared field. The [numbers] keep their own MENU_NUM accent above.
case "$_menu_id" in
# Stream of Frequency is a native dark console. White option text is the
# readable mapping; a green hue disappeared into the dark blue field.
stream_of_frequency) _ir=255; _ig=255; _ib=255 ;;
dreamworlds_ultra) _ir=80; _ig=67; _ib=95 ;;
dynamic_rainbow_liquid_glass) _ir=216; _ig=180; _ib=254 ;;
cosmic_supernova) _ir=224; _ig=86; _ib=253 ;;
dreamworlds_neon) _ir=129; _ig=12; _ib=151 ;;
retro_studio) _ir=99; _ig=77; _ib=11 ;;
cyber_neon) _ir=152; _ig=12; _ib=12 ;;
phosphor) _ir=61; _ig=95; _ib=5 ;;
ice_cold) _ir=11; _ig=83; _ib=145 ;;
retro_terminal) _ir=87; _ig=87; _ib=87 ;;
sensorium_reimagined) _ir=36; _ig=18; _ib=16 ;;
sensorium) _ir=43; _ig=10; _ib=16 ;;
retro_linux_memories) _ir=255; _ig=183; _ib=20 ;;
into_darkness_void_out) _ir=255; _ig=255; _ib=255 ;;
dreamworlds) _ir=255; _ig=255; _ib=255 ;;
solarized) _ir=255; _ig=255; _ib=255 ;;
tokyo) _ir=144; _ig=42; _ib=11 ;;
monokai) _ir=20; _ig=89; _ib=7 ;;
emerald) _ir=7; _ig=91; _ib=33 ;;
classic) _ir=99; _ig=86; _ib=35 ;;
the_whitest_white) _ir=0; _ig=0; _ib=0 ;;
ms_windows_95_gui) _ir=0; _ig=0; _ib=0 ;;
apple_macos_x_classic) _ir=29; _ig=29; _ib=31 ;;
*) _ir=80; _ig=67; _ib=95 ;;
esac
# MP Gui sits on the same glass as MP Liquid Player. The player's unselected
# playlist rows are white on that pane, and black on The Whitest White. A
# per-theme hue here made the menu text disagree with the player after C.
if [ "${MP_LIQUID_GLASS:-0}" = "1" ] || [ "${MP_GUI_SESSION:-0}" = "1" ]; then
    if [ "${_menu_id:-}" = "the_whitest_white" ]; then
        _ir=0; _ig=0; _ib=0
    elif [ "${_menu_id:-}" = "apple_macos_x_classic" ]; then
        # Golden Gate windows use graphite label ink on the light pane.
        _ir=29; _ig=29; _ib=31
    elif [ "${_menu_id:-}" = "sensorium_reimagined" ]; then
        # Pearl paper needs the cover's charcoal ink, including inside the glass.
        _ir=36; _ig=18; _ib=16
    else
        _ir=255; _ig=255; _ib=255
    fi
fi
MENU_INK="$(printf '\033[38;2;%s;%s;%sm' "$_ir" "$_ig" "$_ib")"
MENU_INK_R="$_ir"; MENU_INK_G="$_ig"; MENU_INK_B="$_ib"
# Navigation bar fill. MP Audio Player paints the selected playlist row with
# the theme's highlight hue (MP_Audio_Player._THEME_PALETTES), so the manager's
# selected menu row uses the very same RGB. One table and one colour: pressing
# C in either window lands on the same theme and the bar looks identical in
# both. The [numbers] keep their own MENU_NUM accent above.
case "$_menu_id" in
stream_of_frequency) SEL_BAR_R=0; SEL_BAR_G=242; SEL_BAR_B=255 ;;
the_whitest_white) SEL_BAR_R=255; SEL_BAR_G=255; SEL_BAR_B=255 ;;
dreamworlds_ultra) SEL_BAR_R=166; SEL_BAR_G=77; SEL_BAR_B=255 ;;
dynamic_rainbow_liquid_glass) SEL_BAR_R=176; SEL_BAR_G=88; SEL_BAR_B=255 ;;
cosmic_supernova) SEL_BAR_R=224; SEL_BAR_G=86; SEL_BAR_B=253 ;;
dreamworlds_neon) SEL_BAR_R=0; SEL_BAR_G=229; SEL_BAR_B=255 ;;
retro_studio) SEL_BAR_R=241; SEL_BAR_G=196; SEL_BAR_B=15 ;;
cyber_neon) SEL_BAR_R=76; SEL_BAR_G=201; SEL_BAR_B=240 ;;
phosphor) SEL_BAR_R=57; SEL_BAR_G=255; SEL_BAR_B=20 ;;
ice_cold) SEL_BAR_R=0; SEL_BAR_G=229; SEL_BAR_B=255 ;;
retro_terminal) SEL_BAR_R=255; SEL_BAR_G=255; SEL_BAR_B=255 ;;
sensorium_reimagined) SEL_BAR_R=200; SEL_BAR_G=255; SEL_BAR_B=61 ;;
sensorium) SEL_BAR_R=200; SEL_BAR_G=255; SEL_BAR_B=61 ;;
retro_linux_memories) SEL_BAR_R=91; SEL_BAR_G=134; SEL_BAR_B=187 ;;
into_darkness_void_out) SEL_BAR_R=255; SEL_BAR_G=255; SEL_BAR_B=255 ;;
dreamworlds) SEL_BAR_R=166; SEL_BAR_G=77; SEL_BAR_B=255 ;;
classic) SEL_BAR_R=255; SEL_BAR_G=255; SEL_BAR_B=255 ;;
ms_windows_95_gui) SEL_BAR_R=0; SEL_BAR_G=0; SEL_BAR_B=128 ;;
apple_macos_x_classic) SEL_BAR_R=26; SEL_BAR_G=100; SEL_BAR_B=196 ;;
*) SEL_BAR_R=166; SEL_BAR_G=77; SEL_BAR_B=255 ;;
esac
SEL_BAR="$(printf '\033[48;2;%s;%s;%sm' "$SEL_BAR_R" "$SEL_BAR_G" "$SEL_BAR_B")"
# Black text on light fills, white on dark, the same luminance rule the player
# uses. Computed from the unbreathing colour so idle breathing cannot flicker.
SEL_BAR_LUM=$(( (SEL_BAR_R * 299 + SEL_BAR_G * 587 + SEL_BAR_B * 114) / 1000 ))
if [ "$SEL_BAR_LUM" -ge 140 ]; then SEL_BAR_FG="\033[1;38;2;0;0;0m"; else SEL_BAR_FG="\033[1;38;2;255;255;255m"; fi
# Pane for the CLI console. Most themes use the still-water field MP Gui and
# MP Liquid Player paint (mix of rgb(194, 204, 222) with 22% of the theme).
# Aliases the glass collapses share that field. Into Darkness, Dreamworlds and
# The Matrix are the black void-out panes. Retro Linux Memories is the charcoal
# field #2d2d2d, Nord is its own #2e3440 slate, and Solarized is a deep amber,
# so white text stays readable on the yellow. Stream of Frequency, Dynamic
# Liquid Glass, Cosmic Supernova and Dreamworlds Liquid keep their native dark
# terminal fields instead, so their menu ink is lightened below.
# Keyed on _menu_id so the table stays aligned with
# scripts/mp_theme_palette.py THEME_BACKGROUNDS.
case "$_menu_id" in
stream_of_frequency) THEME_BG_R=12; THEME_BG_G=13; THEME_BG_B=23 ;;
the_whitest_white) THEME_BG_R=203; THEME_BG_G=211; THEME_BG_B=225; THEME_FG_R=0; THEME_FG_G=0; THEME_FG_B=0 ;;
dreamworlds_ultra) THEME_BG_R=186; THEME_BG_G=180; THEME_BG_B=220 ;;
dynamic_rainbow_liquid_glass) THEME_BG_R=20; THEME_BG_G=12; THEME_BG_B=32 ;;
cosmic_supernova) THEME_BG_R=10; THEME_BG_G=8; THEME_BG_B=20 ;;
dreamworlds_neon) THEME_BG_R=174; THEME_BG_G=190; THEME_BG_B=220 ;;
retro_studio) THEME_BG_R=203; THEME_BG_G=195; THEME_BG_B=178 ;;
cyber_neon) THEME_BG_R=185; THEME_BG_G=186; THEME_BG_B=215 ;;
phosphor) THEME_BG_R=169; THEME_BG_G=215; THEME_BG_B=180 ;;
ice_cold) THEME_BG_R=167; THEME_BG_G=204; THEME_BG_B=223 ;;
retro_terminal) THEME_BG_R=199; THEME_BG_G=207; THEME_BG_B=221 ;;
sensorium_reimagined) THEME_BG_R=244; THEME_BG_G=232; THEME_BG_B=220 ;;
sensorium) THEME_BG_R=195; THEME_BG_G=196; THEME_BG_B=191 ;;
retro_linux_memories) THEME_BG_R=45; THEME_BG_G=45; THEME_BG_B=45 ;;
into_darkness_void_out) THEME_BG_R=0; THEME_BG_G=0; THEME_BG_B=0 ;;
dreamworlds) THEME_BG_R=0; THEME_BG_G=0; THEME_BG_B=0 ;;
solarized) THEME_BG_R=140; THEME_BG_G=105; THEME_BG_B=0 ;;
tokyo) THEME_BG_R=194; THEME_BG_G=190; THEME_BG_B=217 ;;
monokai) THEME_BG_R=193; THEME_BG_G=189; THEME_BG_B=199 ;;
emerald) THEME_BG_R=158; THEME_BG_G=201; THEME_BG_B=202 ;;
classic) THEME_BG_R=199; THEME_BG_G=207; THEME_BG_B=221 ;;
ms_windows_95_gui) THEME_BG_R=192; THEME_BG_G=192; THEME_BG_B=192 ;;
apple_macos_x_classic) THEME_BG_R=228; THEME_BG_G=238; THEME_BG_B=248 ;;
*) THEME_BG_R=186; THEME_BG_G=180; THEME_BG_B=220 ;;
esac
# Neutral console ink for the Selection: line and the EQ line. The menu rows
# use MENU_INK, the theme hue. The still-water field is pale, so this neutral
# is the same dark foreground the glass terminal uses (24, 26, 34). Into
# Darkness and Dreamworlds are black, The Matrix is black, Retro Linux
# Memories is charcoal #2d2d2d, Nord is #2e3440, Solarized is a deep amber, and
# Stream of Frequency, Dynamic Liquid Glass, Cosmic Supernova and Dreamworlds
# Liquid use their dark native panes; all keep white. The Whitest White keeps
# black. Inside MP Gui and MP Liquid Player the status line stays white; those
# windows draw the field in the shader and do not take this OSC colour.
if [ "${_menu_id:-}" = "the_whitest_white" ]; then
    THEME_FG_R=0; THEME_FG_G=0; THEME_FG_B=0
    MENU_WHITE="\033[38;2;0;0;0m"
elif [ "${_menu_id:-}" = "sensorium_reimagined" ]; then
    THEME_FG_R=36; THEME_FG_G=18; THEME_FG_B=16
    MENU_WHITE="\033[38;2;36;18;16m"
elif [ "${MP_LIQUID_GLASS:-0}" != "1" ] && [ "${MP_GUI_SESSION:-0}" != "1" ]; then
    if [ "${_menu_id:-}" = "into_darkness_void_out" ] || [ "${_menu_id:-}" = "retro_linux_memories" ] \
        || [ "${_menu_id:-}" = "stream_of_frequency" ] || [ "${_menu_id:-}" = "dynamic_rainbow_liquid_glass" ] \
        || [ "${_menu_id:-}" = "cosmic_supernova" ] \
        || [ "${_menu_id:-}" = "dreamworlds" ] \
        || [ "${_menu_id:-}" = "solarized" ]; then
        THEME_FG_R=255; THEME_FG_G=255; THEME_FG_B=255
        MENU_WHITE="\033[38;2;255;255;255m"
    else
        THEME_FG_R=24; THEME_FG_G=26; THEME_FG_B=34
        MENU_WHITE="\033[38;2;24;26;34m"
    fi
else
    THEME_FG_R=226; THEME_FG_G=230; THEME_FG_B=238
    MENU_WHITE="\033[38;2;255;255;255m"
fi
# Arm the 24-second sweep after the resting colours are published. Tests that
# eval only this function leave the helper undefined and keep the t=0 table.
declare -F _rainbow_arm_tables >/dev/null 2>&1 && _rainbow_arm_tables || true
export CURRENT_THEME MENU_NUM MENU_NUM_R MENU_NUM_G MENU_NUM_B MENU_INK MENU_INK_R MENU_INK_G MENU_INK_B THEME_BG_R THEME_BG_G THEME_BG_B SEL_BAR SEL_BAR_R SEL_BAR_G SEL_BAR_B SEL_BAR_FG SEL_BAR_LUM
}

play_sound_effect() {
local sound_type="${1:-storage}" sound_file=""; if [[ "$sound_type" == "dreamworlds" || "$sound_type" == "theme" ]]; then for cand in /usr/share/sounds/Oxygen-Sys-Special.ogg /usr/share/sounds/oxygen/stereo/dialog-special.ogg /usr/share/sounds/ocean/stereo/theme-demo.oga /usr/share/sounds/ocean/stereo/desktop-login.oga /usr/share/sounds/freedesktop/stereo/service-login.oga; do [[ -f "$cand" ]] && { sound_file="$cand"; break; }; done; elif [[ "$sound_type" == "storage" ]]; then for cand in /usr/share/sounds/ocean/stereo/device-added.oga /usr/share/sounds/freedesktop/stereo/device-added.oga /usr/share/sounds/Oxygen-Sys-App-Positive.ogg /usr/share/sounds/ocean/stereo/completion-success.oga; do [[ -f "$cand" ]] && { sound_file="$cand"; break; }; done; fi; if [[ -n "$sound_file" ]]; then for player in pw-play paplay canberra-gtk-play aplay; do if command -v "$player" &>/dev/null; then "$player" "$sound_file" &>/dev/null & break; fi; done; fi
}
_resize_pending() {
local win_l win_c
if _win_console_size win_l win_c; then 
    if [[ "$win_l" != "${_TERM_LINES:-}" || "$win_c" != "${_TERM_COLS:-}" ]]; then 
        [[ "${MP_MENU_TIMING:-0}" == "1" ]] && printf 'resize-mismatch win=%sx%s term=%sx%s\n' "$win_l" "$win_c" "${_TERM_LINES:-}" "${_TERM_COLS:-}" >> "$HOME/.config/mix-manager/menu_timing.log"
        _TERM_RESIZED=1
        return 0
    fi
    # SIGWINCH can land before the helper rewrites console_size. The ioctl
    # size is often already the maximized grid. A file that still matches
    # the drawn menu must not swallow that signal; the geometry update
    # decides whether the ioctl or the file has the new grid.
    if [[ "${_TERM_RESIZED:-0}" -eq 1 ]]; then
        return 0
    fi
    return 1
fi
if [[ "${_TERM_RESIZED:-0}" -eq 1 ]]; then
    return 0
fi
local sz
if sz="$(stty size 2>/dev/null)" && [[ -n "$sz" ]]; then
    local cur_l cur_c
    read -r cur_l cur_c <<< "$sz"
    if [[ -n "$cur_l" && -n "$cur_c" ]]; then
        if [[ "$cur_l" != "${_TERM_LINES:-}" || "$cur_c" != "${_TERM_COLS:-}" ]]; then
            _TERM_RESIZED=1
            return 0
        fi
    fi
fi
return 1
}
_nav_pending=""; _NAV_WIN_CON=""; _NAV_ARROW_AT=""
_nav_just_arrowed() {
    # Windows console arrow-echo guard. conhost echoes a lone CR (or an A/B)
    # right after an arrow, and that byte must be swallowed instead of being
    # read as ENTER, which would activate whichever row is highlighted.
    # _NAV_ARROW_AT holds the EPOCHREALTIME stamp of the arrow just handled;
    # the echo arrives within ~150 ms, a real key press does not.
    [[ -n "${_NAV_ARROW_AT:-}" ]] || return 1

    local now="${EPOCHREALTIME:-}"
    [[ -n "$now" ]] || { _NAV_ARROW_AT=""; return 1; }

    # EPOCHREALTIME is "seconds.microseconds", but the separator is locale
    # dependent (a comma on some hosts), so accept either and keep the digits.
    local at="${_NAV_ARROW_AT//[.,]/}"
    now="${now//[.,]/}"

    # `10#` has to be followed by an *expansion*, never the bare variable name:
    # `10#now` is read as the literal digits "now" and fails with "value too
    # great for base". That silent failure disabled this guard on Windows, so
    # every arrow echoed an error over the menu and every echoed CR became an
    # ENTER. Validate the digits, then force base 10 so a leading zero is not
    # mistaken for octal.
    [[ "$now" =~ ^[0-9]+$ && "$at" =~ ^[0-9]+$ ]] || { _NAV_ARROW_AT=""; return 1; }
    (( 10#$at > 0 )) || { _NAV_ARROW_AT=""; return 1; }

    local _delta=$(( 10#$now - 10#$at ))
    if (( _delta >= 0 && _delta < 150000 )); then
        return 0
    fi

    _NAV_ARROW_AT=""
    return 1
}
_nav_mark_console() {
[[ -n "${_NAV_WIN_CON:-}" ]] && return 0; if [[ "${OS_TYPE:-}" == "windows" || "${OS_TYPE:-}" == "wsl" || "${UNAME_S:-}" =~ (MINGW|MSYS|CYGWIN) ]]; then _NAV_WIN_CON=1; return 0; fi; case "$(tty 2>/dev/null)" in /dev/cons*) _NAV_WIN_CON=1 ;; *) _NAV_WIN_CON=0 ;; esac
}
_nav_take_ready() {
local _dest="$1" _ch; _nav_mark_console; if [[ -n "$_nav_pending" ]]; then _ch="${_nav_pending:0:1}"; _nav_pending="${_nav_pending:1}"; elif IFS= read -rsn1 -t 0.001 _ch; then [[ -z "$_ch" ]] && return 2; else return 1; fi; printf -v "$_dest" '%s' "$_ch"
}
_nav_push_front() { _nav_pending="${1}${_nav_pending}"; }
# Mouse support for the menu pages. SGR reporting (1006) gives us a clean
# "ESC [ < button ; column ; row M" report instead of raw bytes, so a click can
# be mapped straight onto a painted option row. Set MP_MANAGER_MOUSE=0 to keep
# the terminal's native text selection.
_NAV_MOUSE_ON=0
_nav_mouse_supported() {
    # MP_MANAGER_MOUSE accepts 1/true/yes/on as "enabled" (the default).
    case "${MP_MANAGER_MOUSE:-1}" in
        0|false|FALSE|no|NO|off|OFF) return 1 ;;
    esac
    [ -t 0 ] && [ -t 1 ] || return 1
    return 0
}
_nav_mouse_enable() {
    _nav_mouse_supported || return 0
    [ "${_NAV_MOUSE_ON:-0}" -eq 1 ] && return 0
    # 1000: clicks and the wheel as mouse reports. 1006: SGR digits instead of
    # raw bytes. 1007: if tracking drops, the wheel becomes Up/Down on the
    # alternate screen instead of scrolling the buffer or injecting X10 bytes.
    printf '\033[?1000h\033[?1006h\033[?1007h' 2>/dev/null || true
    _NAV_MOUSE_ON=1
    return 0
}
_nav_mouse_apply() {
    # Entering the alternate screen drops tracking that was turned on first.
    # Send it again so a wheel stays a mouse report after the theme paint.
    _nav_mouse_supported || return 0
    printf '\033[?1000h\033[?1006h\033[?1007h' 2>/dev/null || true
    _NAV_MOUSE_ON=1
    return 0
}
_nav_mouse_disable() {
    [ "${_NAV_MOUSE_ON:-0}" -eq 1 ] || { _NAV_MOUSE_ON=0; return 0; }
    printf '\033[?1000l\033[?1006l\033[?1007l' 2>/dev/null || true
    _NAV_MOUSE_ON=0
    return 0
}
# Bash turns echo back on between each `read -s`. An arrow that arrives in
# that gap is printed by the terminal as "^[[A" or "^[[B" on the row the
# cursor was left on, which is the highlighted row. Hold echo off for the
# whole menu and put the previous modes back when the menu leaves.
_menu_apply_noecho() {
    stty -echo -echoctl 2>/dev/null || stty -echo 2>/dev/null || true
}
_menu_quiet_input() {
    [ -t 0 ] || return 0
    [ "${_MENU_INPUT_QUIET:-0}" -eq 1 ] && return 0
    _MENU_STTY_SAVED="$(stty -g 2>/dev/null || true)"
    _menu_apply_noecho
    _MENU_INPUT_QUIET=1
}
_menu_restore_input() {
    [ "${_MENU_INPUT_QUIET:-0}" -eq 1 ] || return 0
    if [ -n "${_MENU_STTY_SAVED:-}" ]; then
        stty "$_MENU_STTY_SAVED" 2>/dev/null || stty echo 2>/dev/null || true
    else
        stty echo 2>/dev/null || true
    fi
    _MENU_STTY_SAVED=""
    _MENU_INPUT_QUIET=0
}
_nav_pull() {
local _to="$1" _dest="$2"; if [[ -n "$_nav_pending" ]]; then printf -v "$_dest" '%s' "${_nav_pending:0:1}"; _nav_pending="${_nav_pending:1}"; return 0; fi; local _ch="" _rc=0; IFS= read -rsn1 -t "$_to" _ch; _rc=$?; if [[ "$_rc" -eq 0 ]]; then printf -v "$_dest" '%s' "$_ch"; return 0; fi; printf -v "$_dest" '%s' ""; return "$_rc"
}
_defer_buffered_vertical_arrows() {
    # Hand a buffered vertical arrow back to read_nav_key instead of draining
    # it. The old drain hid a Windows echo character, but it also swallowed
    # every extra press when the user tapped Up/Down quickly, so a burst of
    # five presses moved the highlight only once. Echo is already suppressed
    # for the whole menu by _menu_quiet_input, and the lone A/B/CR echo bytes
    # are still discarded below.
    local b1="" b2="" b3="" b4="" seq="" cur="" guard=0 steps=0 empties=0 rc=0
    while (( guard < 200 )); do
        ((guard++))
        b1=""
        _nav_take_ready b1
        rc=$?
        if (( rc == 2 )); then
            if [[ "${_NAV_WIN_CON:-0}" -ne 1 ]]; then
                _nav_pending=$'\n'"${_nav_pending}"
                return 0
            fi
            ((empties++))
            (( empties >= 2 )) && return 0
            continue
        fi
        (( rc == 0 )) || return 0
        if [[ "${_NAV_WIN_CON:-0}" -eq 1 && ( "$b1" == "A" || "$b1" == "B" || "$b1" == $'\r' ) ]]; then
            continue
        fi
        if [[ "$b1" != $'\e' ]]; then
            _nav_push_front "$b1"
            return 0
        fi
        b2=""
        if ! _nav_take_ready b2 || [[ "$b2" != "[" && "$b2" != "O" ]]; then
            _nav_push_front "${b1}${b2}"
            return 0
        fi
        b3=""
        if ! _nav_take_ready b3; then
            _nav_push_front "${b1}${b2}"
            return 0
        fi
        if [[ "$b3" == "A" || "$b3" == "B" ]]; then
            _nav_push_front "${b1}${b2}${b3}"
            return 0
        fi
        if [[ "$b2" == "O" ]]; then
            _nav_push_front "${b1}${b2}${b3}"
            return 0
        fi
        if [[ "$b3" == "[" ]]; then
            b4=""
            _nav_take_ready b4 || true
            _nav_push_front "${b1}${b2}${b3}${b4}"
            return 0
        fi
        # Parameterised CSI such as ESC [ 1 ; 5 A. Consume to its terminator
        # so the tail is not read as text, then hand the sequence back.
        seq="${b1}${b2}${b3}"
        while (( steps < 16 )); do
            ((steps++))
            cur=""
            _nav_take_ready cur || break
            seq+="$cur"
            [[ "$cur" =~ [A-Za-z~] ]] && break
        done
        _nav_push_front "$seq"
        return 0
    done
}
_NAV_MOUSE_EVENT=""
_nav_parse_sgr_mouse() {
    # Reads the remainder of an SGR mouse report: "<btn>;<col>;<row>M|m".
    # Returns MOUSE:<btn>:<col>:<row> for a press, MOUSE_RELEASE for a lift.
    local seq="" ch="" guard=0 term=""
    while [ "$guard" -lt 32 ]; do
        ((guard++))
        ch=""
        if ! _nav_pull 0.02 ch; then break; fi
        [ -z "$ch" ] && continue
        seq+="$ch"
        case "$ch" in
            M|m) term="$ch"; break ;;
        esac
    done
    _NAV_MOUSE_EVENT=""
    [ -z "$term" ] && return 1
    seq="${seq%?}"
    local btn="" mx="" my=""
    IFS=';' read -r btn mx my <<< "$seq"
    [[ "$btn" =~ ^[0-9]+$ && "$mx" =~ ^[0-9]+$ && "$my" =~ ^[0-9]+$ ]] || return 1
    if [ "$term" = "M" ]; then
        _NAV_MOUSE_EVENT="MOUSE:${btn}:${mx}:${my}"
    else
        _NAV_MOUSE_EVENT="MOUSE_RELEASE"
    fi
    return 0
}
_nav_parse_x10_mouse() {
    # X10 reports are ESC [ M plus three raw bytes, each value plus 32.
    # Windows Terminal sends these when SGR tracking does not survive the
    # alternate-screen paint. A wheel-down is the letter "a", and the column
    # byte is often "q" or "l". Left unread, those bytes are typed into the
    # menu, and a lone q closes the window.
    local _had=0 _old="" b1="" b2="" b3="" o1=0 o2=0 o3=0 btn=0 mx=0 my=0
    local r1=1 r2=1 r3=1
    if [ -n "${LC_ALL+x}" ]; then _had=1; _old="$LC_ALL"; fi
    # C locale so read -n1 and ${var:0:1} are bytes. A column past 95 is a
    # byte >= 128, which a UTF-8 read would swallow as part of a character.
    LC_ALL=C
    _nav_pull 0.05 b1; r1=$?
    _nav_pull 0.05 b2; r2=$?
    _nav_pull 0.05 b3; r3=$?
    if [ "$_had" -eq 1 ]; then LC_ALL="$_old"; else unset LC_ALL; fi
    _NAV_MOUSE_EVENT=""
    [ "$r1" -eq 0 ] && [ "$r2" -eq 0 ] && [ "$r3" -eq 0 ] || return 1
    [ -n "$b1" ] && [ -n "$b2" ] && [ -n "$b3" ] || return 1
    printf -v o1 '%d' "'$b1"
    printf -v o2 '%d' "'$b2"
    printf -v o3 '%d' "'$b3"
    btn=$((o1 - 32)); mx=$((o2 - 32)); my=$((o3 - 32))
    (( btn >= 0 && btn <= 223 && mx >= 0 && my >= 0 )) || return 1
    # Button 3 (plus shift/meta/ctrl) is the release. A wheel is 64/65.
    if (( (btn & 64) == 0 && (btn & 3) == 3 )); then
        _NAV_MOUSE_EVENT="MOUSE_RELEASE"
    else
        _NAV_MOUSE_EVENT="MOUSE:${btn}:${mx}:${my}"
    fi
    return 0
}
# Game controllers (Xbox, PlayStation, Nintendo, Steam; Linux). gamepad_bridge.py
# sends each pad button as the key name read_nav_key returns, so every menu takes
# a pad without a controller-specific branch. MP_MANAGER_GAMEPAD=0 turns it off.
_gamepad_enabled() {
    case "${MP_MANAGER_GAMEPAD:-1}" in 0|false|FALSE|no|NO|off|OFF) return 1 ;; esac
    [ "$(uname -s 2>/dev/null)" = "Linux" ] && [ -d /dev/input ] && command -v python3 &>/dev/null
}
# The bridge is the coprocess's first process, so its pid is the coprocess pid.
# If it dies, the next key read starts a new one, but not more than once every two
# seconds, so a machine that cannot read /dev/input cannot spawn a process per
# keypress.
_gamepad_start() {
    [ "${_GAMEPAD_UP:-0}" -eq 1 ] && return 0
    _gamepad_enabled && [ -f "$SCRIPT_DIR/scripts/gamepad_bridge.py" ] || return 0
    coproc MP_GAMEPAD { exec python3 "$SCRIPT_DIR/scripts/gamepad_bridge.py" 2>/dev/null; }
    _GAMEPAD_UP=1
    _GAMEPAD_STARTED_AT="${EPOCHSECONDS:-0}"
}
_gamepad_stop() {
    [ "${_GAMEPAD_UP:-0}" -eq 1 ] || return 0
    kill "${MP_GAMEPAD_PID:-}" 2>/dev/null || true
    _GAMEPAD_UP=0
}
_gamepad_take() {
    # _gp_key must not share a name with the caller's variable: printf -v
    # writes to the nearest same-named local, not to the caller's.
    local _dest="$1" _gp_key=""
    [ "${_GAMEPAD_UP:-0}" -eq 1 ] || return 1
    if IFS= read -r -t 0.001 -u "${MP_GAMEPAD[0]:-0}" _gp_key 2>/dev/null; then
        printf -v "$_dest" '%s' "$_gp_key"
        return 0
    fi
    # Nothing to read, or the bridge has gone: restart it after the rate limit.
    if ! kill -0 "${MP_GAMEPAD_PID:-0}" 2>/dev/null; then
        _GAMEPAD_UP=0
        [ "$(( ${EPOCHSECONDS:-0} - ${_GAMEPAD_STARTED_AT:-0} ))" -ge 2 ] && _gamepad_start
    fi
    return 1
}
_gamepad_flush() {
    local _key="" _n=0
    while (( _n++ < 500 )) && _gamepad_take _key; do :; done
}
_gamepad_press_key() {
    local _dest="$1" _key=""
    _gamepad_take _key || return 1
    case "$_key" in
        ENTER) printf -v "$_dest" '%s' "" ;;
        SPACE) printf -v "$_dest" '%s' " " ;;
        ESC) printf -v "$_dest" '%s' $'\e' ;;
        *) return 1 ;;
    esac
}
read_nav_key() {
    local _out_var="$1" _k=""
    
    _emit_key() {
        if [[ -n "$_out_var" ]]; then
            printf -v "$_out_var" "%s" "$1"
        else
            echo "$1"
        fi
        return 0
    }

    _nav_mark_console
    local read_rc=0

    # A key from a game controller is taken before the keyboard.
    if _gamepad_take _k; then _emit_key "$_k"; return 0; fi
    # Bytes already decoded (an arrow the hold-drain handed back, or a whole
    # ESC sequence pushed to the front) must be consumed before touching the
    # console. The blocking Windows read below ignores _nav_pending on its own,
    # so the pending byte is taken here or it is lost and the queued presses of
    # a fast double-tap never reach the menu. read_rc stays 0 when a pending
    # byte was taken, so the read below is skipped.
    read_rc=1
    if [[ -n "${_nav_pending:-}" ]]; then
        _k="${_nav_pending:0:1}"
        _nav_pending="${_nav_pending:1}"
        read_rc=0
    fi
    # Initial read for the first byte. Use a short timeout on Windows as well
    # so window resizes (maximizing/restoring Windows Terminal) and header
    # ticks are picked up promptly without waiting for a keypress.
    if [[ "$read_rc" -ne 0 ]]; then
        if [[ "${_NAV_WIN_CON:-0}" -eq 1 ]]; then
            # Windows console input is polled; a long timeout is added to every
            # arrow because the console does not always wake the read. Match
            # the Linux cadence so navigation is instant and resize is still
            # detected within 50 ms.
            local _win_to="0.05"
            # -n, not -N. On the Windows console `read -N` takes the ESC of an
            # arrow on a different path than the `[A` / `[B` that follow. The
            # menu then sees Esc, or the leftover A/B, and leaves the screen:
            # Up opens Harmony and Down opens the Bash terminal. `read -n`
            # returns that ESC so the sequence is parsed as Up or Down.
            # Enter is the exception. Newline is the delimiter, so it is
            # success with an empty byte (handled below). A timed-out poll is
            # not success; its status is above 128. `||` keeps a timeout from
            # ending the shell when errexit is on.
            read_rc=0
            IFS= read -rsn1 -t "$_win_to" _k || read_rc=$?
        else
            _nav_pull 0.05 _k
            read_rc=$?
        fi
    fi

    # A failure that captured nothing is a poll tick (status above 128) or
    # a real end of input. A failure that still captured a byte has to be
    # parsed: dropping it turns the rest of an arrow into a plain A or B.
    if [[ "$read_rc" -ne 0 && -z "${_k:-}" ]]; then
        if _resize_pending; then
            [[ "${MP_MENU_TIMING:-0}" == "1" ]] && printf 'timeout-resize read_rc=%s\n' "$read_rc" >> "$HOME/.config/mix-manager/menu_timing.log"
            _emit_key "RESIZE"
            return 0
        fi
        [[ "${MP_MENU_TIMING:-0}" == "1" ]] && printf 'timeout-tick read_rc=%s\n' "$read_rc" >> "$HOME/.config/mix-manager/menu_timing.log"
        if [[ "$read_rc" -gt 128 ]]; then
            _emit_key "TICK"
            return 0
        fi
        [[ -n "$_out_var" ]] && printf -v "$_out_var" "%s" ""
        return 1
    fi

    # Handle standard single-character keys or line feeds
    if [[ -z "$_k" || "$_k" == $'\n' || "$_k" == $'\r' ]]; then
        if [[ "${_NAV_WIN_CON:-0}" -eq 1 ]] && _nav_just_arrowed; then
            _emit_key "TICK"
            return 0
        fi
        _NAV_ARROW_AT=""
        _emit_key "ENTER"
    elif [[ "$_k" == " " ]]; then
        _emit_key "SPACE"
    elif [[ "$_k" == $'\t' ]]; then
        _emit_key "TAB"
    elif [[ "$_k" == $'\x7f' || "$_k" == $'\x08' ]]; then
        _emit_key "BACKSPACE"
    elif [[ "$_k" == $'\x1b' || "$_k" == $'\e' ]]; then
        # Escape sequence handling (optimized to reduce cumulative timeout lags)
        local c2=""
        if _nav_pull 0.01 c2; then
            if [[ "$c2" == "[" ]]; then
                local c3=""
                if _nav_pull 0.01 c3; then
                    case "$c3" in
                        A) _emit_key "UP"    ; _NAV_ARROW_AT="${EPOCHREALTIME:-0}" ;;
                        B) _emit_key "DOWN"  ; _NAV_ARROW_AT="${EPOCHREALTIME:-0}" ;;
                        Z) _emit_key "BACKTAB" ;;
                        C) _emit_key "RIGHT" ;;
                        D) _emit_key "LEFT"  ;;
                        H) _emit_key "HOME"  ;;
                        F) _emit_key "END"   ;;
                        "[")
                            local c4=""
                            if _nav_pull 0.01 c4; then
                                case "$c4" in
                                    A) _emit_key "UP"   ; _NAV_ARROW_AT="${EPOCHREALTIME:-0}" ;;
                                    B) _emit_key "DOWN" ; _NAV_ARROW_AT="${EPOCHREALTIME:-0}" ;;
                                    C) _emit_key "RIGHT";;
                                    D) _emit_key "LEFT" ;;
                                    *) _emit_key "UNKNOWN" ;;
                                esac
                            fi
                            ;;
                        [0-9])
                            local c4=""
                            if _nav_pull 0.01 c4; then
                                case "${c3}${c4}" in
                                    5~) _emit_key "PAGE_UP" ;;
                                    6~) _emit_key "PAGE_DOWN" ;;
                                    1~|7~) _emit_key "HOME" ;;
                                    4~|8~) _emit_key "END" ;;
                                    2~) _emit_key "INSERT" ;;
                                    3~) _emit_key "DELETE" ;;
                                    23|24) 
                                        local c5=""
                                        _nav_pull 0.01 c5 || true
                                        _emit_key "TOGGLE_FULLSCREEN" 
                                        ;;
                                    *) 
                                        # Simplified non-regex fallback for speed
                                        _emit_key "UNKNOWN" 
                                        ;;
                                esac
                            fi
                            ;;
                        "<")
                            # SGR mouse report: ESC [ < btn ; col ; row M|m
                            if _nav_parse_sgr_mouse; then
                                if [ -n "$_NAV_MOUSE_EVENT" ]; then
                                    _emit_key "$_NAV_MOUSE_EVENT"
                                else
                                    _emit_key "UNKNOWN"
                                fi
                            else
                                _emit_key "UNKNOWN"
                            fi
                            ;;
                        M)
                            # X10 mouse: ESC [ M Cb Cx Cy. Consume the three
                            # payload bytes so they cannot become typed keys.
                            if _nav_parse_x10_mouse; then
                                if [ -n "$_NAV_MOUSE_EVENT" ]; then
                                    _emit_key "$_NAV_MOUSE_EVENT"
                                else
                                    _emit_key "UNKNOWN"
                                fi
                            else
                                _emit_key "UNKNOWN"
                            fi
                            ;;
                        *) _emit_key "UNKNOWN" ;;
                    esac
                fi
            elif [[ "$c2" == "O" ]]; then
                local c3=""
                if _nav_pull 0.01 c3; then
                    case "$c3" in
                        A) _emit_key "UP"    ; _NAV_ARROW_AT="${EPOCHREALTIME:-0}" ;;
                        B) _emit_key "DOWN"  ; _NAV_ARROW_AT="${EPOCHREALTIME:-0}" ;;
                        Z) _emit_key "BACKTAB" ;;
                        C) _emit_key "RIGHT" ;;
                        D) _emit_key "LEFT"  ;;
                        H) _emit_key "HOME"  ;;
                        F) _emit_key "END"   ;;
                        *) _emit_key "UNKNOWN" ;;
                    esac
                fi
            else
                _emit_key "UNKNOWN"
            fi
        else
            _emit_key "ESC"
        fi
    else
        _emit_key "CHAR:$_k"
    fi
    
    # REMOVED the artificial blocking sleep 0.01 here to eliminate navigation lag.
    return 0
}
highlight_menu_line() {
local key="$1" label="$2" extra="$3" color_idx="${4:-0}" _out_var="$5" box_width="${6:-74}" breath_factor="${7:-100}"; local c_mod=$(( (color_idx % 4 + 4) % 4 )); local base_r base_g base_b base_pr base_pg base_pb; local _glass=0; if [ "${MP_LIQUID_GLASS:-0}" = "1" ] || [ "${MP_GUI_SESSION:-0}" = "1" ]; then _glass=1; fi; if [ "$_glass" -eq 1 ]; then base_r="${SEL_BAR_R:-166}"; base_g="${SEL_BAR_G:-77}"; base_b="${SEL_BAR_B:-255}"; base_pr="$base_r"; base_pg="$base_g"; base_pb="$base_b"; elif [ "${CURRENT_THEME:-}" = "retro_terminal" ]; then base_r=255; base_g=255; base_b=255; base_pr=255; base_pg=255; base_pb=255; elif [ "${CURRENT_THEME:-}" = "apple_macos_x_classic" ]; then base_r=26; base_g=100; base_b=196; base_pr=255; base_pg=255; base_pb=255; elif [ "${CURRENT_THEME:-}" = "cosmic_supernova" ]; then case "$c_mod" in 0) base_r=224; base_g=86; base_b=253; base_pr=224; base_pg=86; base_pb=253 ;; 1) base_r=0; base_g=245; base_b=212; base_pr=0; base_pg=245; base_pb=212 ;; 2) base_r=254; base_g=228; base_b=64; base_pr=254; base_pg=228; base_pb=64 ;; 3) base_r=94; base_g=96; base_b=206; base_pr=140; base_pg=160; base_pb=255 ;; esac; elif [ "${CURRENT_THEME:-}" = "dynamic_rainbow_liquid_glass" ] && [ -n "${_RAINBOW_NAV_R0:-}" ]; then case "$c_mod" in 0) base_r="${_RAINBOW_NAV_R0}"; base_g="${_RAINBOW_NAV_G0}"; base_b="${_RAINBOW_NAV_B0}"; base_pr="$base_r"; base_pg="$base_g"; base_pb="$base_b" ;; 1) base_r="${_RAINBOW_NAV_R1}"; base_g="${_RAINBOW_NAV_G1}"; base_b="${_RAINBOW_NAV_B1}"; base_pr="$base_r"; base_pg="$base_g"; base_pb="$base_b" ;; 2) base_r="${_RAINBOW_NAV_R2}"; base_g="${_RAINBOW_NAV_G2}"; base_b="${_RAINBOW_NAV_B2}"; base_pr="$base_r"; base_pg="$base_g"; base_pb="$base_b" ;; 3) base_r="${_RAINBOW_NAV_R3}"; base_g="${_RAINBOW_NAV_G3}"; base_b="${_RAINBOW_NAV_B3}"; base_pr="${_RAINBOW_NAV_PR}"; base_pg="${_RAINBOW_NAV_PG}"; base_pb="${_RAINBOW_NAV_PB}" ;; esac; else case "$c_mod" in 0) base_r=247; base_g=37; base_b=133; base_pr=247; base_pg=37; base_pb=133 ;; 1) base_r=0; base_g=229; base_b=255; base_pr=0; base_pg=229; base_pb=255 ;; 2) base_r=255; base_g=140; base_b=0; base_pr=255; base_pg=140; base_pb=0 ;; 3) base_r=88; base_g=98; base_b=118; base_pr=160; base_pg=175; base_pb=205 ;; esac; fi; local bf="${breath_factor:-100}"; [ "$bf" -lt 15 ] && bf=15; [ "$bf" -gt 100 ] && bf=100; local r=$(( base_r * bf / 100 )) g=$(( base_g * bf / 100 )) b=$(( base_b * bf / 100 )) pr=$(( base_pr * bf / 100 )) pg=$(( base_pg * bf / 100 )) pb=$(( base_pb * bf / 100 )); local bg="\033[48;2;${r};${g};${b}m" ptr_col="\033[1;38;2;${pr};${pg};${pb}m" fg_key fg_lbl; fg_key="\033[1;38;2;255;255;255m"; fg_lbl="\033[1;38;2;255;255;255m"; local rst="\033[0m" ptr="${ptr_col} ▶ ❯${rst}"; printf -v formatted_key "[%2s]" "$key"; local line_content="${bg}${fg_key} ${formatted_key} ${fg_lbl}${label}${rst}"; local raw_len=$(( 1 + ${#formatted_key} + 1 + ${#label} )); local target_w=$(( box_width - 6 )); local pad_len=$(( target_w - raw_len )); [ "$pad_len" -lt 1 ] && pad_len=1; local pad_spaces; printf -v pad_spaces '%*s' "$pad_len" ''; local line_out="${ptr}${line_content}${pad_spaces} ${rst}\033[K"; if [ -n "$_out_var" ]; then printf -v "$_out_var" "%s" "$line_out"; else printf "%b\n" "$line_out"; fi
}

_start_win_cursor_hider() {
if [ -n "${_WIN_CURSOR_HIDER_PID:-}" ] && kill -0 "$_WIN_CURSOR_HIDER_PID" 2>/dev/null; then return 0; fi; local _os="${OS_TYPE:-}"; if [ -z "$_os" ]; then case "$UNAME_S" in CYGWIN*|MINGW*|MSYS*) _os="windows" ;; esac; fi; [ "$_os" != "windows" ] && return 0; local py="${MP_PY_BIN:-}"; if [ -z "$py" ]; then if command -v python3 &>/dev/null; then py="python3"; elif command -v python &>/dev/null; then py="python"; else return 0; fi; fi; local conf_dir="${HOME}/.config/mix-manager"; mkdir -p "$conf_dir" 2>/dev/null || true; rm -f "$conf_dir/console_size" 2>/dev/null || true; local hider_py="$conf_dir/win_cursor_hider.py"; 

cat <<'PY' > "$hider_py"
import ctypes, os, sys, time

# 1. Fast handle setup with minimal overhead
k = ctypes.WinDLL("kernel32", use_last_error=True)
GENERIC_RW = 0x80000000 | 0x40000000
h = k.CreateFileW("CONOUT$", GENERIC_RW, 0x1 | 0x2, None, 3, 0, None)
if not h or h == ctypes.c_void_p(-1).value:
    sys.exit(0)

# Configure argtypes/restypes once for max ctypes speed
k.GetConsoleCursorInfo.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
k.SetConsoleCursorInfo.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
k.GetConsoleScreenBufferInfo.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
k.SetConsoleScreenBufferSize.argtypes = [ctypes.c_void_p, ctypes.c_ulong]

class COORD(ctypes.Structure):
    _fields_ = [("X", ctypes.c_short), ("Y", ctypes.c_short)]
class SMALL_RECT(ctypes.Structure):
    _fields_ = [("Left", ctypes.c_short), ("Top", ctypes.c_short),
                ("Right", ctypes.c_short), ("Bottom", ctypes.c_short)]
class CSBI(ctypes.Structure):
    _fields_ = [
        ("dwSize", COORD),
        ("dwCursorPosition", ctypes.c_ulong),
        ("wAttributes", ctypes.c_ushort),
        ("srWindow", SMALL_RECT),
        ("dwMaximumWindowSize", ctypes.c_ulong),
    ]
class CCI(ctypes.Structure):
    _fields_ = [("dwSize", ctypes.c_ulong), ("bVisible", ctypes.c_int)]

def _native_path(p):
    if not p: return p
    if len(p) >= 4 and p[0] == "/" and p[2] == "/" and p[1].isalpha():
        return p[1].upper() + ":" + p[2:].replace("/", "\\")
    if p.startswith("/cygdrive/") and len(p) > 11 and p[10].isalpha() and p[11] == "/":
        return p[10].upper() + ":" + p[11:].replace("/", "\\")
    return p

info = CCI()
csbi = CSBI()
size_path = _native_path(os.environ.get("MP_WIN_SIZE_FILE") or "")
_scripts = os.environ.get("MP_SCRIPTS_DIR") or ""
if _scripts and _scripts not in sys.path:
    sys.path.insert(0, _scripts)
def _paint_manager_taskbar_icon():
    # The menu runs inside Windows Terminal, whose own icon is what the
    # taskbar shows until this window is given the shortcut image. The
    # handle is kept for the life of this process.
    try:
        from windows_taskbar_icon import apply_manager_taskbar_icon
        return bool(apply_manager_taskbar_icon())
    except Exception:
        return False
_taskbar_icon_tries = 0
if ctypes.sizeof(csbi) != 22:
    size_path = ""

last_dims = None
cursor_hidden_state = False

def update_console():
    global last_dims, cursor_hidden_state

    # Batch cursor check: only push update if cursor became visible externally
    if k.GetConsoleCursorInfo(h, ctypes.byref(info)):
        if info.bVisible:
            info.bVisible = 0
            k.SetConsoleCursorInfo(h, ctypes.byref(info))

    # Fetch screen buffer & window info efficiently
    if not k.GetConsoleScreenBufferInfo(h, ctypes.byref(csbi)):
        return

    rows = csbi.srWindow.Bottom - csbi.srWindow.Top + 1
    cols = csbi.srWindow.Right - csbi.srWindow.Left + 1
    if rows < 1 or cols < 1:
        return

    dims = (rows, cols)

    # Publish the visible grid as soon as it changes. The menu reflows from
    # this file. Windows Terminal sizes its own buffer, and calling
    # SetConsoleScreenBufferSize while it is maximizing can stall this
    # process for several seconds, which held the menu at the old size.
    if dims != last_dims:
        last_dims = dims
        if size_path:
            tmp = f"{size_path}.{os.getpid()}"
            try:
                with open(tmp, "w", encoding="ascii", newline="\n") as fh:
                    fh.write(f"{rows} {cols}\n")
                os.replace(tmp, size_path)
            except OSError:
                pass
        if not os.environ.get("WT_SESSION"):
            k.SetConsoleScreenBufferSize(h, (rows << 16) | (cols & 0xFFFF))

# Initial sync
update_console()
_paint_manager_taskbar_icon()

# A short poll so a maximize shows up on the next menu read. The file is
# rewritten only when the window size changes.
while True:
    update_console()
    # Windows Terminal can put its own icon back once the tab finishes
    # opening. Paint again at about one second and two seconds, then stop.
    if 0 <= _taskbar_icon_tries < 40:
        _taskbar_icon_tries += 1
        if _taskbar_icon_tries in (20, 40):
            _paint_manager_taskbar_icon()
        if _taskbar_icon_tries >= 40:
            _taskbar_icon_tries = -1
    time.sleep(0.05)
PY

MP_SCRIPTS_DIR="$SCRIPT_DIR/scripts" MP_WIN_SIZE_FILE="$conf_dir/console_size" "$py" -u "$hider_py" &>/dev/null &
_WIN_CURSOR_HIDER_PID=$!
# A new helper must be liveness-checked before the cache is trusted.
_WIN_HIDER_CHECK_S=""
_WIN_HIDER_ALIVE=1
}

_stop_win_cursor_hider() {
local pid="${_WIN_CURSOR_HIDER_PID:-}"; _WIN_CURSOR_HIDER_PID=""; if [ -n "$pid" ]; then if [[ "$UNAME_S" =~ (MINGW|MSYS|CYGWIN) ]]; then local _win_pid; _win_pid=$(ps -W 2>/dev/null | awk -v p="$pid" '$1 == p {print $4; exit}'); if [[ "$_win_pid" =~ ^[0-9]+$ ]]; then MSYS_NO_PATHCONV=1 taskkill.exe /PID "$_win_pid" /F &>/dev/null || true; fi; fi; kill -9 "$pid" 2>/dev/null || true; fi
}
enter_manager_bash_terminal() {
local _rcfile="" _bash _saved_int="" _monitor=0
[ -e /dev/tty ] || return 0
if [ -n "${BASH:-}" ] && [ -x "${BASH}" ]; then _bash="$BASH"; else _bash="$(command -v bash 2>/dev/null || printf '%s' bash)"; fi
_rcfile="$(mktemp "${TMPDIR:-/tmp}/mp-manager-bash.XXXXXX" 2>/dev/null)" || return 0
# The prompt only advertises Shift+A when the optional MP Harmony Agent is
# actually installed; otherwise an A at the empty prompt would leave the shell
# for a menu entry that cannot open anything.
if declare -F mp_harmony_agent_installed >/dev/null 2>&1 && mp_harmony_agent_installed; then
  export MP_MANAGER_HARMONY_AVAILABLE=1
  export MP_MANAGER_HARMONY_HINT=", or Shift+A for MP Harmony"
else
  export MP_MANAGER_HARMONY_AVAILABLE=0
  export MP_MANAGER_HARMONY_HINT=""
fi
cat > "$_rcfile" << 'MPBASH'
if [ "${MP_MANAGER_BASH_NORC:-0}" != 1 ] && [ -f "${HOME}/.bashrc" ]; then
  . "${HOME}/.bashrc"
fi
# Empty prompt: B leaves the shell. G opens MP Gui. A letter inside a command is inserted.
_mp_manager_bash_key() {
  local key="$1" line="${READLINE_LINE-}" trimmed point
  trimmed="${line#"${line%%[![:space:]]*}"}"
  trimmed="${trimmed%"${trimmed##*[![:space:]]}"}"
  if [ -z "$trimmed" ]; then
    case "$key" in
      A)
        if [ "${MP_MANAGER_HARMONY_AVAILABLE:-0}" = "1" ]; then
          exit 42
        fi
        printf '\033[0mMP Harmony Agent is not installed, so Shift+A has nothing to open.\n'
        printf '  Install it with: scripts/install_harmony_agent.sh install\n'
        return 0
        ;;
      g|G)
        if [ -n "${MP_GUI_LAUNCHER:-}" ] && [ -f "$MP_GUI_LAUNCHER" ]; then
          mkdir -p "${HOME}/.config/mix-manager" 2>/dev/null || true
          if command -v setsid >/dev/null 2>&1; then
            setsid bash "$MP_GUI_LAUNCHER" >>"${MP_GUI_LOG:-/dev/null}" 2>&1 </dev/null &
          else
            nohup bash "$MP_GUI_LAUNCHER" >>"${MP_GUI_LOG:-/dev/null}" 2>&1 </dev/null &
          fi
          disown 2>/dev/null || true
          if [ -n "${MP_GUI_FOCUS:-}" ] && [ -f "$MP_GUI_FOCUS" ]; then
            # shellcheck disable=SC1090
            . "$MP_GUI_FOCUS"
            _mp_gui_raise_try=0
            while [ "$_mp_gui_raise_try" -lt 8 ]; do
              _mp_gui_raise_try=$((_mp_gui_raise_try + 1))
              sleep 0.2
              mp_gui_raise_host || true
            done
            mp_gui_raise_host || true
          fi
          printf '\033[0mOpened MP Gui\n'
        else
          printf '\033[0mMP Gui launcher was not found\n'
        fi
        return 0
        ;;
    esac
    exit 0
  fi
  point="${READLINE_POINT:-0}"
  READLINE_LINE="${line:0:point}${key}${line:point}"
  READLINE_POINT=$(( point + ${#key} ))
}
if [ "$(bind -v 2>/dev/null | sed -n 's/^set editing-mode //p')" = "vi" ]; then
  bind -m vi-insert -x '"b": _mp_manager_bash_key b'
  bind -m vi-insert -x '"B": _mp_manager_bash_key B'
  bind -m vi-insert -x '"g": _mp_manager_bash_key g'
  bind -m vi-insert -x '"G": _mp_manager_bash_key G'
  bind -m vi-insert -x '"A": _mp_manager_bash_key A'
else
  bind -x '"b": _mp_manager_bash_key b'
  bind -x '"B": _mp_manager_bash_key B'
  bind -x '"g": _mp_manager_bash_key g'
  bind -x '"G": _mp_manager_bash_key G'
  bind -x '"A": _mp_manager_bash_key A'
fi
printf '\033[0mpress B to return to MP Manager, or G for MP Gui%s\n' "${MP_MANAGER_HARMONY_HINT:-}"
MPBASH
export MP_GUI_LAUNCHER="$SCRIPT_DIR/scripts/MP_Gui.sh"
export MP_GUI_LOG="${HOME}/.config/mix-manager/mp_gui.log"
export MP_GUI_FOCUS="${SCRIPT_DIR}/scripts/mp_gui_focus.sh"
_saved_int="$(trap -p INT || true)"
case $- in *m*) _monitor=1 ;; esac
_MENU_CURSOR_LOCK=0
printf '\033[?25h\033[?12h\033[?7h\033[0m\033[H\033[2J\033[3J' >/dev/tty
stty sane </dev/tty >/dev/tty 2>&1 || true
trap '' INT
set -m
local _bash_rc=0
while true; do
  _bash_rc=0
  MP_MANAGER_BASH=1 "$_bash" --rcfile "$_rcfile" -i </dev/tty >/dev/tty 2>&1 || _bash_rc=$?
  if jobs -l 2>/dev/null | grep -q Stopped; then
    fg >/dev/tty 2>&1 || break
    continue
  fi
  break
done
if [ "$_monitor" -eq 0 ]; then set +m; fi
if [ -n "$_saved_int" ]; then eval "$_saved_int"; else trap - INT; fi
rm -f "$_rcfile"
_MENU_CURSOR_LOCK=1
printf '\033[?25l\033[?12l\033[?7l\033[0m\033[H\033[2J' >/dev/tty
if [ "${_bash_rc:-0}" -eq 42 ]; then
  launch_mp_harmony_from_menu
fi
# stty sane above turned echo back on for the shell. The menu is still up.
_menu_apply_noecho
}
#!/usr/bin/env bash
# ==============================================================================
# MP Mix Archive Manager - Multi-screen console layout
# ------------------------------------------------------------------------------
# The console menu can use one, two or three displays side by side. The main
# menu is cut at its SECTION markers, so SECTION 1 lands on the left display,
# SECTION 2 on the middle display and SECTION 3 on the right display. Two
# displays keep SECTION 1 on the left and merge every later section on the
# right. One display keeps the classic single column.
#
# Dual and triple layouts only engage when the displays used for the layout all
# report the same width AND the manager window actually covers them. A console
# that sits on one display keeps the single column, including when other
# displays are connected. Two panels on one 1920 display would be unreadable.
# Any resolution is accepted as long as the displays agree.
#
# Overrides (config.env or environment):
#   MP_SCREEN_LAYOUT=auto|single|dual|triple
#   MP_SCREEN_ALIGN_TERMINAL=true|false   span the window when detected
#   MP_SCREEN_HEADER_LINES=6              max shared header rows
#   MP_SCREEN_PIXEL_PROBE=auto|off|on     window pixel size probe
# ==============================================================================
MP_SCREEN_LAYOUT="${MP_SCREEN_LAYOUT:-auto}"
MP_SCREEN_ALIGN_TERMINAL="${MP_SCREEN_ALIGN_TERMINAL:-true}"
MP_SCREEN_HEADER_LINES="${MP_SCREEN_HEADER_LINES:-6}"
MP_SCREEN_PIXEL_PROBE="${MP_SCREEN_PIXEL_PROBE:-auto}"

_MS_ON=0                 # 1 when the menu should use the multi-column layout
_MS_N=0                  # panels in use (1..3)
_MS_WIDTHS=()            # logical pixel width of each display in the chosen group
_MS_TOTAL_PX=0
_MS_TERM_PX=0            # window width in pixels, 0 when unknown
_MS_TERM_PY=0
_MS_SPANS=0              # 1 when the window covers every display
_MS_REASON=""            # why the layout is single when it could be multi
_MS_X=()
_MS_W=()
_MS_GN=0
_MS_GSTART=()
_MS_VT=()
_MS_MAXVIS=()
_MS_ROW_IDX=()
_MS_FRAME=""
_MS_STATUS_ROW=0
_MS_LAYOUT_TS=0
_MS_PROBE_TS=0
_MS_PROBE_KEY=""
_MS_TOO_NARROW=0
_MS_WANT=1                  # panels the displays allow, even when the window is too narrow
_MS_COMMIT_N=0              # panel count actually being drawn; 0 until the first decision
_MS_PENDING_N=0             # a new count has to agree twice before it replaces the drawing
_MS_TERM_X=0
_MS_TERM_Y=0
_MS_TERM_POS=0              # 1 when the window's screen position is known
_MS_GROUP_W=0
_MS_REQ=1                   # panel cap from the saved layout or the equal-width group
_MS_LAYOUT_COLS=0
_MS_MON_W=()
_MS_MON_H=()
_MS_MON_X=()
_MS_MON_Y=()
_MS_SPAN_X=0
_MS_SPAN_Y=0
_MS_SPAN_W=0
_MS_SPAN_H=0

_ms_now() { printf '%s' "${EPOCHSECONDS:-$(date +%s 2>/dev/null || echo 0)}"; }
_ms_cache_dir() { printf '%s' "${HOME:-/tmp}/.config/mix-manager"; }

# ------------------------------------------------------------------------------
# Window size in pixels. TIOCGWINSZ carries the text-area pixel size and does
# not touch the input stream, so a probe can never swallow a keystroke.
# ------------------------------------------------------------------------------
mp_screen_terminal_pixels() {
    # TIOCGWINSZ reports the text area in pixels and never touches the input
    # stream. A CSI 14t query would also work, but reading its reply eats the
    # next keystroke on a terminal that does not answer, which broke typing in
    # the menu, so there is deliberately no escape-sequence fallback here.
    _MS_TERM_PX=0
    _MS_TERM_PY=0
    _MS_TERM_X=0
    _MS_TERM_Y=0
    _MS_TERM_POS=0
    case "${MP_SCREEN_PIXEL_PROBE:-auto}" in
        off|OFF|0|false|FALSE|no|NO) return 1 ;;
    esac
    [ -t 0 ] || return 1
    # Windows Terminal and conhost do not answer TIOCGWINSZ. Ask Win32 for the
    # console/foreground window rectangle instead; the menu layout uses this to
    # decide whether the window really spans the detected displays.
    case "${OS_TYPE:-}" in
        windows|wsl)
            if command -v powershell.exe >/dev/null 2>&1 \
               && [ -f "$SCRIPT_DIR/scripts/windows_screen_geometry.ps1" ]; then
                _raw="$(powershell.exe -NoProfile -ExecutionPolicy Bypass \
                    -File "$SCRIPT_DIR/scripts/windows_screen_geometry.ps1" -Mode pixels 2>/dev/null \
                    | tr -d '\r' | tail -n 1)"
                if [[ "$_raw" =~ ^[0-9]+[[:space:]]+[0-9]+([[:space:]]+-?[0-9]+[[:space:]]+-?[0-9]+)?$ ]]; then
                    _MS_TERM_X=0
                    _MS_TERM_Y=0
                    _MS_TERM_POS=0
                    read -r _MS_TERM_PX _MS_TERM_PY _MS_TERM_X _MS_TERM_Y <<< "$_raw"
                    if [[ "${_MS_TERM_X:-}" =~ ^-?[0-9]+$ && "${_MS_TERM_Y:-}" =~ ^-?[0-9]+$ && "$_raw" == *" "*" "*" "* ]]; then
                        _MS_TERM_POS=1
                    fi
                    [ "${_MS_TERM_PX:-0}" -ge 200 ] && return 0
                fi
                _MS_TERM_PX=0
                _MS_TERM_PY=0
            fi
            ;;
    esac
    local _py="" _raw=""
    for _py in "${MP_PY_BIN:-}" python3 python; do
        [ -n "$_py" ] || continue
        command -v "$_py" >/dev/null 2>&1 || continue
        _raw="$("$_py" -c 'import fcntl,struct,termios,sys
try:
    d=fcntl.ioctl(0,termios.TIOCGWINSZ,b"\0"*8)
except Exception:
    sys.exit(1)
r,c,x,y=struct.unpack("HHHH",d)
if x>0 and y>0: print(x,y)' 2>/dev/null)" || continue
        [ -n "$_raw" ] && break
    done
    [ -n "$_raw" ] || return 1
    read -r _MS_TERM_PX _MS_TERM_PY <<< "$_raw"
    [[ "$_MS_TERM_PX" =~ ^[0-9]+$ ]] || _MS_TERM_PX=0
    [[ "$_MS_TERM_PY" =~ ^[0-9]+$ ]] || _MS_TERM_PY=0
    [ "$_MS_TERM_PX" -ge 200 ] || { _MS_TERM_PX=0; _MS_TERM_PY=0; return 1; }
    return 0
}

# ------------------------------------------------------------------------------
# Read the logical width of every enabled display. Echoes one width per line.
# ------------------------------------------------------------------------------
mp_screen_query_widths() {
    local _os="${OS_TYPE:-}"
    if [ -z "$_os" ]; then
        case "${UNAME_S:-$(uname -s 2>/dev/null)}" in
            Darwin) _os="macos" ;;
            MINGW*|MSYS*|CYGWIN*) _os="windows" ;;
            FreeBSD) _os="freebsd" ;;
            *) _os="linux" ;;
        esac
    fi
    case "$_os" in
        linux|freebsd)
            if command -v kscreen-doctor >/dev/null 2>&1 && [ -n "${WAYLAND_DISPLAY:-}" ]; then
                local _out=""
                _out="$(kscreen-doctor -o 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g')"
                if [ -n "$_out" ]; then
                    printf '%s\n' "$_out" | awk '
                        function flush() { if (on && w > 0) print w; w = 0; h = 0; on = 0 }
                        /^Output: / { flush(); next }
                        /^[[:space:]]*enabled[[:space:]]*$/ { on = 1; next }
                        /^[[:space:]]*Geometry:/ {
                            if (on && match($0, /[0-9]+x[0-9]+/)) {
                                g = substr($0, RSTART, RLENGTH)
                                split(g, a, "x")
                                w = a[1] + 0
                                h = a[2] + 0
                            }
                            next
                        }
                        END { flush() }
                    '
                    return 0
                fi
            fi
            if command -v xrandr >/dev/null 2>&1; then
                local _mon=""
                _mon="$(xrandr --listmonitors 2>/dev/null)"
                if [ -n "$_mon" ]; then
                    printf '%s\n' "$_mon" | awk '
                        /^Monitors:/ { next }
                        {
                            w = 0
                            for (i = 1; i <= NF; i++) {
                                if ($i ~ /^[0-9]+\//) {
                                    split($i, a, "/")
                                    w = a[1] + 0
                                    break
                                }
                            }
                            if (w > 0) print w
                        }
                    '
                    return 0
                fi
                xrandr --query 2>/dev/null | awk '
                    / connected/ {
                        for (i = 1; i <= NF; i++) {
                            if ($i ~ /^[0-9]+x[0-9]+\+/) {
                                split($i, a, "x")
                                print a[1] + 0
                                break
                            }
                        }
                    }
                '
                return 0
            fi
            ;;
        macos)
            if command -v system_profiler >/dev/null 2>&1; then
                system_profiler SPDisplaysDataType 2>/dev/null | awk '
                    /Resolution:/ {
                        line = $0
                        sub(/^.*Resolution:[[:space:]]*/, "", line)
                        if (match(line, /[0-9]+[[:space:]]*x[[:space:]]*[0-9]+/)) {
                            g = substr(line, RSTART, RLENGTH)
                            gsub(/[[:space:]]/, "", g)
                            split(g, a, "x")
                            if (a[1] + 0 > 0) print a[1] + 0
                        }
                    }
                '
                return 0
            fi
            ;;
        windows|wsl)
            if command -v powershell.exe >/dev/null 2>&1; then
                powershell.exe -NoProfile -ExecutionPolicy Bypass \
                    -File "$SCRIPT_DIR/scripts/windows_screen_geometry.ps1" -Mode monitors 2>/dev/null \
                    | tr -d '\r' | awk '/^[0-9]+ [0-9]+/ { print $1 }'
                return 0
            fi
            ;;
    esac
    return 1
}

# ------------------------------------------------------------------------------
# Height of the displays in the chosen group. Used only when spanning the
# console, so a 3 x 1920 desktop becomes 5760 x (their height).
# ------------------------------------------------------------------------------
mp_screen_query_heights() {
    local _os="${OS_TYPE:-}"
    if [ -z "$_os" ]; then
        case "${UNAME_S:-$(uname -s 2>/dev/null)}" in
            Darwin) _os="macos" ;;
            MINGW*|MSYS*|CYGWIN*) _os="windows" ;;
            FreeBSD) _os="freebsd" ;;
            *) _os="linux" ;;
        esac
    fi
    case "$_os" in
        linux|freebsd)
            if command -v kscreen-doctor >/dev/null 2>&1 && [ -n "${WAYLAND_DISPLAY:-}" ]; then
                local _out=""
                _out="$(kscreen-doctor -o 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g')"
                if [ -n "$_out" ]; then
                    printf '%s\n' "$_out" | awk '
                        function flush() { if (on && w > 0) print w " " h; w = 0; h = 0; on = 0 }
                        /^Output: / { flush(); next }
                        /^[[:space:]]*enabled[[:space:]]*$/ { on = 1; next }
                        /^[[:space:]]*Geometry:/ {
                            if (on && match($0, /[0-9]+x[0-9]+/)) {
                                g = substr($0, RSTART, RLENGTH)
                                split(g, a, "x")
                                w = a[1] + 0
                                h = a[2] + 0
                            }
                            next
                        }
                        END { flush() }
                    '
                    return 0
                fi
            fi
            if command -v xrandr >/dev/null 2>&1; then
                xrandr --query 2>/dev/null | awk '
                    / connected/ {
                        for (i = 1; i <= NF; i++) {
                            if ($i ~ /^[0-9]+x[0-9]+\+/) {
                                split($i, a, "x")
                                b = a[2]; sub(/\+.*/, "", b)
                                print a[1] + 0 " " b + 0
                                break
                            }
                        }
                    }
                '
                return 0
            fi
            ;;
        windows|wsl)
            if command -v powershell.exe >/dev/null 2>&1; then
                powershell.exe -NoProfile -ExecutionPolicy Bypass \
                    -File "$SCRIPT_DIR/scripts/windows_screen_geometry.ps1" -Mode monitors 2>/dev/null \
                    | tr -d '\r' | awk '/^[0-9]+ [0-9]+/ { print $1, $2 }'
                return 0
            fi
            ;;
    esac
    return 1
}

# ------------------------------------------------------------------------------
# Pick the widest group of displays that share one width. A rig with three
# 1920 panels and a 4K TV therefore lays out the three panels and leaves the
# TV alone. Echoes "width count".
# ------------------------------------------------------------------------------
mp_screen_pick_group() {
    local -a _in=("$@")
    [ "${#_in[@]}" -eq 0 ] && return 1
    local _i _j _w _c _best_w=0 _best_c=0
    for ((_i = 0; _i < ${#_in[@]}; _i++)); do
        _w="${_in[_i]}"
        _c=0
        for ((_j = 0; _j < ${#_in[@]}; _j++)); do
            [ "${_in[_j]}" = "$_w" ] && _c=$((_c + 1))
        done
        if [ "$_c" -gt "$_best_c" ] || { [ "$_c" -eq "$_best_c" ] && [ "$_w" -gt "$_best_w" ]; }; then
            _best_c="$_c"
            _best_w="$_w"
        fi
    done
    [ "$_best_c" -gt 3 ] && _best_c=3
    printf '%s %s' "$_best_w" "$_best_c"
}

# ------------------------------------------------------------------------------
# One "width height x y" line per display. Windows reports position so a
# window can be matched to the displays it actually covers. Other systems
# keep the width probe.
# ------------------------------------------------------------------------------
mp_screen_query_monitors() {
    local _os="${OS_TYPE:-}"
    if [ -z "$_os" ]; then
        case "${UNAME_S:-$(uname -s 2>/dev/null)}" in
            MINGW*|MSYS*|CYGWIN*) _os="windows" ;;
            *) return 1 ;;
        esac
    fi
    case "$_os" in
        windows|wsl)
            if command -v powershell.exe >/dev/null 2>&1 \
               && [ -f "$SCRIPT_DIR/scripts/windows_screen_geometry.ps1" ]; then
                powershell.exe -NoProfile -ExecutionPolicy Bypass \
                    -File "$SCRIPT_DIR/scripts/windows_screen_geometry.ps1" -Mode monitors 2>/dev/null \
                    | tr -d '\r'
                return 0
            fi
            ;;
    esac
    return 1
}

# How many equal-width displays the window covers by a real overlap.
# A few pixels of border on the next display do not count.
_ms_covered_count() {
    local _gw="$1" _i _n=0
    local _ax1 _ay1 _ax2 _ay2 _bx1 _by1 _bx2 _by2
    local _ix1 _iy1 _ix2 _iy2 _ow _oh _mw _mh
    _MS_COVERED=0
    [ "${_MS_TERM_POS:-0}" -eq 1 ] || return 0
    [[ "${_MS_TERM_PX:-0}" =~ ^[0-9]+$ && "${_MS_TERM_PY:-0}" =~ ^[0-9]+$ ]] || return 0
    _ax1="${_MS_TERM_X:-0}"
    _ay1="${_MS_TERM_Y:-0}"
    _ax2=$((_ax1 + _MS_TERM_PX))
    _ay2=$((_ay1 + _MS_TERM_PY))
    for ((_i = 0; _i < ${#_MS_MON_W[@]}; _i++)); do
        _mw="${_MS_MON_W[_i]}"
        _mh="${_MS_MON_H[_i]}"
        [ "$_mw" = "$_gw" ] || continue
        _bx1="${_MS_MON_X[_i]}"
        _by1="${_MS_MON_Y[_i]}"
        _bx2=$((_bx1 + _mw))
        _by2=$((_by1 + _mh))
        _ix1="$_ax1"; [ "$_bx1" -gt "$_ix1" ] && _ix1="$_bx1"
        _iy1="$_ay1"; [ "$_by1" -gt "$_iy1" ] && _iy1="$_by1"
        _ix2="$_ax2"; [ "$_bx2" -lt "$_ix2" ] && _ix2="$_bx2"
        _iy2="$_ay2"; [ "$_by2" -lt "$_iy2" ] && _iy2="$_by2"
        _ow=$((_ix2 - _ix1))
        _oh=$((_iy2 - _iy1))
        [ "$_ow" -gt 0 ] && [ "$_oh" -gt 0 ] || continue
        [ $((_ow * 100)) -ge $((_mw * 60)) ] || continue
        [ $((_oh * 100)) -ge $((_mh * 40)) ] || continue
        _n=$((_n + 1))
    done
    [ "$_n" -gt 3 ] && _n=3
    _MS_COVERED="$_n"
}

# A one-screen reading is applied at once. Dual and triple replace the
# drawing only after the same count comes back twice, so a probe that
# alternates cannot swap the menu every frame.
_ms_commit_count() {
    local _c="${1:-1}"
    [[ "$_c" =~ ^[0-9]+$ ]] || _c=1
    [ "$_c" -gt 3 ] && _c=3
    [ "$_c" -lt 1 ] && _c=1
    if [ "${_MS_COMMIT_N:-0}" -eq 0 ]; then
        _MS_COMMIT_N="$_c"
        _MS_PENDING_N="$_c"
        _MS_STABLE="$_c"
        return 0
    fi
    if [ "$_c" -le 1 ]; then
        _MS_COMMIT_N=1
        _MS_PENDING_N=1
        _MS_STABLE=1
        return 0
    fi
    if [ "$_c" = "${_MS_COMMIT_N}" ]; then
        _MS_PENDING_N="$_c"
        _MS_STABLE="$_c"
        return 0
    fi
    if [ "$_c" = "${_MS_PENDING_N}" ]; then
        _MS_COMMIT_N="$_c"
        _MS_STABLE="$_c"
        return 0
    fi
    _MS_PENDING_N="$_c"
    _MS_STABLE="${_MS_COMMIT_N}"
}

# Rectangle that holds the equal-width row, from its left edge. Used when
# the user asks the console to span. The origin is not always (0, 0).
_ms_store_span_rect() {
    local _gw="$1" _i _y _x _w _h _min_y="" _min_x="" _max_r="" _max_b="" _any=0
    _MS_SPAN_W=0
    for ((_i = 0; _i < ${#_MS_MON_W[@]}; _i++)); do
        [ "${_MS_MON_W[_i]}" = "$_gw" ] || continue
        _y="${_MS_MON_Y[_i]}"
        if [ -z "$_min_y" ] || [ "$_y" -lt "$_min_y" ]; then _min_y="$_y"; fi
    done
    [ -n "$_min_y" ] || return 0
    for ((_i = 0; _i < ${#_MS_MON_W[@]}; _i++)); do
        [ "${_MS_MON_W[_i]}" = "$_gw" ] || continue
        _y="${_MS_MON_Y[_i]}"
        [ $((_y - _min_y)) -lt 80 ] || continue
        _x="${_MS_MON_X[_i]}"
        _w="${_MS_MON_W[_i]}"
        _h="${_MS_MON_H[_i]}"
        _any=1
        if [ -z "$_min_x" ] || [ "$_x" -lt "$_min_x" ]; then _min_x="$_x"; fi
        if [ -z "$_max_r" ] || [ $((_x + _w)) -gt "$_max_r" ]; then _max_r=$((_x + _w)); fi
        if [ -z "$_max_b" ] || [ $((_y + _h)) -gt "$_max_b" ]; then _max_b=$((_y + _h)); fi
    done
    [ "$_any" -eq 1 ] || return 0
    _MS_SPAN_X="$_min_x"
    _MS_SPAN_Y="$_min_y"
    _MS_SPAN_W=$((_max_r - _min_x))
    _MS_SPAN_H=$((_max_b - _min_y))
    local _cap=$((_gw * 3))
    [ "$_MS_SPAN_W" -gt "$_cap" ] && _MS_SPAN_W="$_cap"
    _MS_GROUP_H="$_MS_SPAN_H"
}

# Paint `_stable` columns for this window. `_req` is the most the layout
# setting allows. One covered display always paints the single column.
_ms_apply_window_coverage() {
    local _gw="$1" _req="$2" _covered _stable _paint
    [[ "$_gw" =~ ^[0-9]+$ ]] || return 0
    [[ "$_req" =~ ^[0-9]+$ ]] || _req=1
    _ms_covered_count "$_gw"
    _paint="${_MS_COVERED:-0}"
    [ "$_req" -ge 1 ] && [ "$_paint" -gt "$_req" ] && _paint="$_req"
    [ "$_paint" -lt 1 ] && _paint=1
    _ms_commit_count "$_paint"
    _stable="${_MS_STABLE:-1}"
    _ms_store_span_rect "$_gw"
    if [ "$_stable" -le 1 ]; then
        _MS_ON=0
        _MS_N=1
        _MS_WANT=1
        _MS_SPANS=0
        _MS_REASON="window is a single screen"
        return 0
    fi
    _MS_WANT="$_stable"
    _MS_WIDTHS=()
    _MS_TOTAL_PX=0
    _MS_X=()
    _MS_W=()
    local _i
    for ((_i = 0; _i < _stable; _i++)); do
        _MS_WIDTHS[_i]="$_gw"
        _MS_TOTAL_PX=$((_MS_TOTAL_PX + _gw))
    done
    _MS_SPANS=1
    _MS_N="$_stable"
    _MS_ON=1
    _MS_REASON=""
    mp_screen_apply_terminal_columns || { _MS_ON=0; _MS_N=1; }
    return 0
}

# ------------------------------------------------------------------------------
# Refresh display geometry and decide whether the multi-column layout applies.
# Results are cached for a few seconds so the per-frame menu redraw is cheap.
# ------------------------------------------------------------------------------
mp_screen_layout_refresh() {
    local _force="${1:-0}" _now _stamp_file _cached="" _pw="" _have_pos=0
    _now="$(_ms_now)"
    # The display list is reused for a few seconds. A one-column wobble must
    # not ask Windows for the monitor list again: that list was changing
    # between two and three matches and the menu followed it. A real resize
    # still remeasures the window against the monitors already known.
    local _size_key="${_TERM_COLS:-0}x${_TERM_LINES:-0}"
    if [ "$_force" -eq 0 ] && [ "${_MS_LAYOUT_TS:-0}" -gt 0 ] && [ "$((_now - _MS_LAYOUT_TS))" -lt 10 ]; then
        if [ "$_size_key" = "${_MS_LAYOUT_SIZE:-}" ]; then
            return 0
        fi
        _MS_LAYOUT_SIZE="$_size_key"
        local _delta=$(( ${_TERM_COLS:-0} - ${_MS_LAYOUT_COLS:-0} ))
        [ "$_delta" -lt 0 ] && _delta=$((-_delta))
        _MS_LAYOUT_COLS="${_TERM_COLS:-0}"
        if [ "$_delta" -ge 8 ] && [ "${#_MS_MON_W[@]}" -gt 0 ] && [ "${_MS_GROUP_W:-0}" -gt 0 ]; then
            if mp_screen_terminal_pixels; then
                _ms_apply_window_coverage "${_MS_GROUP_W}" "${_MS_REQ:-1}"
                return 0
            fi
        fi
        if [ "${_MS_ON:-0}" -eq 1 ]; then
            mp_screen_apply_terminal_columns || { _MS_ON=0; _MS_N=1; }
        fi
        return 0
    fi
    _MS_LAYOUT_TS="$_now"
    _MS_LAYOUT_SIZE="$_size_key"
    _MS_LAYOUT_COLS="${_TERM_COLS:-0}"
    # A normal window is one screen wide. kscreen-doctor is only needed once
    # the console is already wide enough for two panels, or when a caller
    # forces a probe (the background span request). Doing it on every launch
    # held the first frame for a few tenths of a second and learned nothing
    # the single-column draw did not already know.
    if [ "$_force" -eq 0 ] && [[ "${_TERM_COLS:-0}" =~ ^[0-9]+$ ]] && [ "${_TERM_COLS:-0}" -lt 180 ] && [ "${#_MS_WIDTHS[@]}" -eq 0 ]; then
        _MS_ON=0
        _MS_N=1
        _MS_WANT=1
        _MS_REASON="window is a single screen"
        return 0
    fi
    local -a _all=()
    local _w="" _line="" _mw="" _mh="" _mx="" _my="" _pos_ok=1
    _MS_MON_W=()
    _MS_MON_H=()
    _MS_MON_X=()
    _MS_MON_Y=()
    while IFS= read -r _line; do
        [ -n "$_line" ] || continue
        _mx=""
        _my=""
        read -r _mw _mh _mx _my <<< "$_line"
        [[ "$_mw" =~ ^[0-9]+$ && "$_mh" =~ ^[0-9]+$ && "$_mw" -gt 0 ]] || continue
        if [[ "$_mx" =~ ^-?[0-9]+$ && "$_my" =~ ^-?[0-9]+$ ]]; then
            _MS_MON_W+=("$_mw")
            _MS_MON_H+=("$_mh")
            _MS_MON_X+=("$_mx")
            _MS_MON_Y+=("$_my")
        else
            _pos_ok=0
        fi
    done < <(mp_screen_query_monitors 2>/dev/null)
    if [ "${#_MS_MON_W[@]}" -gt 0 ] && [ "$_pos_ok" -eq 1 ]; then
        _have_pos=1
        _all=("${_MS_MON_W[@]}")
    else
        _MS_MON_W=()
        _MS_MON_H=()
        _MS_MON_X=()
        _MS_MON_Y=()
        # A failed Windows probe must not revive a saved multi-monitor list.
        # That list was what kept flipping a one-window session.
        case "${OS_TYPE:-}" in
            windows|wsl)
                if [ "${_MS_COMMIT_N:-0}" -ge 2 ] && [ "${_MS_ON:-0}" -eq 1 ]; then
                    return 0
                fi
                _MS_ON=0
                _MS_N=1
                _MS_WANT=1
                _MS_REASON="window is a single screen"
                return 0
                ;;
        esac
        while IFS= read -r _w; do
            [[ "$_w" =~ ^[0-9]+$ ]] && [ "$_w" -gt 0 ] && _all+=("$_w")
        done < <(mp_screen_query_widths 2>/dev/null)
    fi

    # A remembered list keeps dual/triple working on terminals that cannot
    # report display geometry (a bare TTY, a remote session).
    _stamp_file="$(_ms_cache_dir)/screen_layout.cache"
    if [ "${#_all[@]}" -eq 0 ] && [ -f "$_stamp_file" ]; then
        _cached="$(sed -n 's/^widths=//p' "$_stamp_file" 2>/dev/null | head -n 1)"
        for _w in $_cached; do
            [[ "$_w" =~ ^[0-9]+$ ]] && _all+=("$_w")
        done
    elif [ "${#_all[@]}" -gt 0 ]; then
        mkdir -p "$(_ms_cache_dir)" 2>/dev/null || true
        printf 'widths=%s\nstamp=%s\n' "${_all[*]}" "$_now" > "$_stamp_file.tmp.$$" 2>/dev/null \
            && mv -f "$_stamp_file.tmp.$$" "$_stamp_file" 2>/dev/null || rm -f "$_stamp_file.tmp.$$" 2>/dev/null || true
    fi

    _MS_TOTAL_PX=0
    _MS_WIDTHS=()
    _MS_N=1
    _MS_ON=0
    _MS_REASON=""
    _MS_X=()
    _MS_W=()
    _MS_SPANS=0
    _MS_GN=0
    _MS_GSTART=()
    _MS_WANT=1
    if [ "${#_all[@]}" -eq 0 ]; then
        _MS_REASON="no display information available"
        return 0
    fi
    local _group="" _gw=0 _gc=1
    _group="$(mp_screen_pick_group "${_all[@]}")"
    if [ -n "$_group" ]; then
        _gw="${_group% *}"
        _gc="${_group#* }"
        [[ "$_gc" =~ ^[0-9]+$ ]] || _gc=1
    fi
    [ -n "$_gw" ] || _gw="${_all[0]}"

    # Remember the height of the chosen group so a span request can fill the
    # desktop instead of keeping Konsole's small windowed height.
    # Positioned monitors already carry that height, so Windows does not
    # launch PowerShell a second time.
    _MS_GROUP_H=0
    if [ "$_have_pos" -eq 1 ]; then
        _ms_store_span_rect "$_gw"
    else
        local _gm="" _gmw="" _gmh=""
        while IFS= read -r _gm; do
            _gmw="${_gm%% *}"
            _gmh="${_gm##* }"
            [[ "$_gmw" =~ ^[0-9]+$ && "$_gmh" =~ ^[0-9]+$ ]] || continue
            if [ "$_gmw" = "$_gw" ] && [ "$_gmh" -gt "${_MS_GROUP_H:-0}" ]; then
                _MS_GROUP_H="$_gmh"
            fi
        done < <(mp_screen_query_heights 2>/dev/null)
    fi

    # How many panels does the user want?
    local _want=0
    case "${MP_SCREEN_LAYOUT:-auto}" in
        single|one|1|off|no) _want=1 ;;
        dual|two|2)          _want=2 ;;
        triple|three|3)      _want=3 ;;
        *)                   _want=0 ;;
    esac
    [ "$_want" -eq 0 ] && _want="$_gc"
    [ "$_want" -lt 1 ] && _want=1
    [ "$_want" -gt 3 ] && _want=3
    [ "$_want" -gt "$_gc" ] && _want="$_gc"
    [ "$_want" -gt "${#_all[@]}" ] && _want="${#_all[@]}"
    # _MS_WANT is how many panels the displays allow. _MS_N stays 1 unless the
    # console window really covers them, so a menu never draws columns into one
    # screen. Keeping the two apart lets the startup span ask for a window wide
    # enough for the panels it is about to use.
    _MS_WANT="$_want"
    _MS_GROUP_W="$_gw"
    _MS_REQ="$_want"

    local _i
    for ((_i = 0; _i < _want; _i++)); do
        _MS_WIDTHS[_i]="$_gw"
        _MS_TOTAL_PX=$((_MS_TOTAL_PX + _gw))
    done

    if [ "$_want" -le 1 ]; then
        if [ "${#_all[@]}" -gt 1 ] && [ "$_gc" -le 1 ]; then
            _MS_REASON="displays differ in width (${_all[*]}); match them for dual or triple"
        fi
        _MS_COMMIT_N=1
        _MS_PENDING_N=1
        _MS_N=1
        _MS_ON=0
        return 0
    fi

    # The window has to cover the displays, or the panels would be squeezed
    # into one screen. Probe again only when the terminal size changed.
    local _probe_key="${_TERM_COLS:-0}x${TERM:-}"
    if [ "$_probe_key" != "${_MS_PROBE_KEY:-}" ] || [ "$_force" -eq 1 ] \
        || [ "$((_now - _MS_PROBE_TS))" -ge 30 ]; then
        _MS_PROBE_KEY="$_probe_key"
        _MS_PROBE_TS="$_now"
        mp_screen_terminal_pixels || true
    fi

    # The window's own rectangle decides the columns. Connected displays that
    # the window does not cover stay out of the menu, and a count that
    # alternates between two and three has to agree with itself before the
    # drawing changes.
    if [ "$_have_pos" -eq 1 ]; then
        if [ "${_MS_TERM_POS:-0}" -eq 1 ]; then
            _ms_apply_window_coverage "$_gw" "$_want"
            return 0
        fi
        if [ "${_MS_COMMIT_N:-0}" -ge 2 ] && [ "${_MS_ON:-0}" -eq 1 ]; then
            return 0
        fi
        _MS_ON=0
        _MS_N=1
        _MS_WANT=1
        _MS_REASON="window is a single screen"
        return 0
    fi

    _MS_SPANS=0
    if [ "${_MS_TERM_PX:-0}" -gt 0 ]; then
        # 90 % of the desktop width counts as spanning: a maximised window with
        # decorations and a dock still covers every panel.
        if [ "$((_MS_TERM_PX * 100))" -ge "$((_MS_TOTAL_PX * 90))" ]; then
            _MS_SPANS=1
        fi
    else
        case "${MP_SCREEN_LAYOUT:-auto}" in
            dual|two|2|triple|three|3) _MS_SPANS=1 ;;
        esac
    fi
    if [ "$_MS_SPANS" -ne 1 ]; then
        _MS_ON=0
        _MS_N=1
        if [ "${_MS_TERM_PX:-0}" -gt 0 ]; then
            _MS_REASON="console window covers ${_MS_TERM_PX}px of ${_MS_TOTAL_PX}px (maximise it across all displays)"
        else
            _MS_REASON="console window span unknown (set MP_SCREEN_LAYOUT=triple to force)"
        fi
        return 0
    fi

    _MS_N="$_want"
    _MS_ON=1
    mp_screen_apply_terminal_columns || { _MS_ON=0; _MS_N=1; }
    return 0
}

# ------------------------------------------------------------------------------
# Split the terminal's character columns between the displays, using the real
# pixel size so any font size and any equal resolution works.
# ------------------------------------------------------------------------------
mp_screen_apply_terminal_columns() {
    [ "${_MS_N:-0}" -ge 2 ] || { _MS_X=(); _MS_W=(); return 0; }
    local _cols="${_TERM_COLS:-80}"
    [[ "$_cols" =~ ^[0-9]+$ ]] || _cols=80
    local _i _cum=0 _x=0 _w=0
    # Columns come from the terminal's font, so a panel's slice is its pixel
    # range as a fraction of the pixels the window actually covers. When the
    # window spans every display this is exactly an equal split. A panel that
    # the window does not reach is rejected so no section is squeezed.
    local _basis="${_MS_TERM_PX:-0}"
    # Once the window is accepted as spanning, split the desktop evenly. The
    # few pixels a window border or dock hides must not shrink the last section.
    [ "${_MS_SPANS:-0}" -eq 1 ] && _basis="${_MS_TOTAL_PX:-0}"
    [ "$_basis" -le 0 ] && _basis="${_MS_TOTAL_PX:-0}"
    [ "$_basis" -le 0 ] && return 1
    _MS_X=()
    _MS_W=()
    for ((_i = 0; _i < _MS_N; _i++)); do
        local _start="$_cum"
        local _end=$((_cum + _MS_WIDTHS[_i]))
        _cum="$_end"
        [ "$_end" -gt "$_basis" ] && _end="$_basis"
        [ "$_start" -ge "$_basis" ] && return 1
        _x=$((_start * _cols / _basis))
        _w=$(((_end - _start) * _cols / _basis))
        _MS_X[_i]=$((_x + 1))
        _MS_W[_i]="$_w"
    done
    # The last panel owns every remaining column so rounding cannot leave a
    # ragged right edge.
    local _last=$((_MS_N - 1))
    _MS_W[_last]=$((_cols - _MS_X[_last] + 1))
    # A panel narrower than 30 columns cannot show a menu row. Report the split
    # anyway so callers can explain it, then let them decide.
    for ((_i = 0; _i < _MS_N; _i++)); do
        _MS_TOO_NARROW=0
        [ "${_MS_W[_i]}" -lt 30 ] && { _MS_TOO_NARROW=1; break; }
    done
    return 0
}

# ------------------------------------------------------------------------------
# Cut the option list into one range per display at its SECTION markers.
# Returns 1 when the menu does not have enough sections for the layout.
# ------------------------------------------------------------------------------
mp_menu_section_groups() {
    local -n _msg_opts="$1"
    local _want="$2" _total="${#_msg_opts[@]}" _i _key
    local -a _sects=()
    for ((_i = 0; _i < _total; _i++)); do
        _key="${_msg_opts[_i]%%|*}"
        [ "$_key" = "SECTION" ] && _sects+=("$_i")
    done
    [ "${#_sects[@]}" -lt "$_want" ] && return 1
    _MS_GSTART=()
    for ((_i = 0; _i < _want; _i++)); do
        _MS_GSTART[_i]="${_sects[_i]}"
    done
    _MS_GN="$_want"
    return 0
}

# ------------------------------------------------------------------------------
# Human readable summary for the display settings page.
# ------------------------------------------------------------------------------
mp_screen_layout_summary() {
    local _i
    if [ "${_MS_ON:-0}" -eq 1 ]; then
        printf 'Multi-screen: %s panels x %spx' "$_MS_N" "${_MS_WIDTHS[0]}"
        for ((_i = 0; _i < _MS_N; _i++)); do
            printf ' | panel %s cols %s-%s' "$((_i + 1))" "${_MS_X[_i]}" "$((_MS_X[_i] + _MS_W[_i] - 1))"
        done
        return 0
    fi
    local -a _all=()
    local _w=""
    while IFS= read -r _w; do
        [[ "$_w" =~ ^[0-9]+$ ]] && _all+=("$_w")
    done < <(mp_screen_query_widths 2>/dev/null)
    if [ "${#_all[@]}" -eq 0 ]; then
        printf 'Single screen (no display information available)'
        return 0
    fi
    printf 'Single screen (%s display%s: %s' "${#_all[@]}" \
        "$([ "${#_all[@]}" -eq 1 ] || echo s)" "${_all[*]}"
    [ -n "${_MS_REASON:-}" ] && printf ' - %s' "$_MS_REASON"
    printf ')'
}

# ------------------------------------------------------------------------------
# Span the manager console window across every display. Best effort: KWin
# scripting on Wayland, wmctrl or xdotool on X11. Never fatal.
# ------------------------------------------------------------------------------
mp_screen_span_console() {
    [ "${_MS_TOTAL_PX:-0}" -gt 0 ] || mp_screen_layout_refresh 1
    local _w="${_MS_TOTAL_PX:-0}"
    [ "$_w" -gt 0 ] || return 1
    # Size the window to the tallest display in the chosen group, not to the
    # current text area: a windowed Konsole is often only 20 rows high, and a
    # 17-row console cannot hold three menu columns.
    local _h="${_MS_GROUP_H:-0}"
    if [ "$_h" -le 0 ]; then _h="${_MS_TERM_PY:-0}"; fi
    if [ "$_h" -le 0 ]; then _h=1080; fi
    case "${OS_TYPE:-}" in
        windows|wsl)
            # Windows Terminal/conhost: resize the manager window to the
            # combined display rectangle. Title lookup finds the right window
            # even when the console handle is a hidden ConPTY window.
            if command -v powershell.exe >/dev/null 2>&1; then
                local _sx="${_MS_SPAN_X:-0}" _sy="${_MS_SPAN_Y:-0}"
                [ "${_MS_SPAN_W:-0}" -gt 0 ] && _w="${_MS_SPAN_W}"
                [ "${_MS_SPAN_H:-0}" -gt 0 ] && _h="${_MS_SPAN_H}"
                powershell.exe -NoProfile -ExecutionPolicy Bypass \
                    -File "$SCRIPT_DIR/scripts/windows_screen_geometry.ps1" \
                    -Mode span -X "$_sx" -Y "$_sy" -Width "$_w" -Height "$_h" \
                    -Title "MP Mix Archive Manager" >/dev/null 2>&1 && return 0
            fi
            ;;
    esac
    local _title="MP Mix Archive Manager"
    # Match the window that holds this shell. Konsole's PID is the manager's
    # parent, so the KWin script can ask for the exact window instead of
    # guessing from a caption that the app may not have set yet.
    local _konsole_pid="${KONSOLE_PID:-}"
    if [ -z "$_konsole_pid" ]; then
        local _p="${PPID:-0}" _depth=0 _cmd=""
        while [ "$_p" -gt 1 ] && [ "$_depth" -lt 6 ]; do
            _cmd="$(ps -o comm= -p "$_p" 2>/dev/null | tr -d '[:space:]')"
            case "$_cmd" in
                konsole|konsole.exe|*konsole*) _konsole_pid="$_p"; break ;;
            esac
            _p="$(ps -o ppid= -p "$_p" 2>/dev/null | tr -d '[:space:]')"
            [[ "$_p" =~ ^[0-9]+$ ]] || break
            _depth=$((_depth + 1))
        done
    fi
    [[ "$_konsole_pid" =~ ^[0-9]+$ ]] || _konsole_pid=0

    if [ "${XDG_SESSION_TYPE:-}" = "wayland" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; then
        local _qdbus=""
        if command -v qdbus6 >/dev/null 2>&1; then _qdbus="qdbus6"
        elif command -v qdbus >/dev/null 2>&1; then _qdbus="qdbus"; fi
        if [ -n "$_qdbus" ]; then
            local _dir _js _name="mp-span-console" _id=""
            _dir="$(_ms_cache_dir)"
            _js="$_dir/span_console.js"
            mkdir -p "$_dir" 2>/dev/null || true
            cat > "$_js" <<JSEOF
(function () {
    var W = $_w, H = $_h, PID = $_konsole_pid;
    var wins = workspace.windowList ? workspace.windowList() : workspace.clientList();
    var best = null, fallback = null;
    for (var i = 0; i < wins.length; i++) {
        var w = wins[i];
        if (String(w.resourceClass || "").indexOf("konsole") === -1) { continue; }
        if (PID > 0 && w.pid === PID) { best = w; break; }
        var cap = String(w.caption || "");
        if (!fallback &&
            (cap.indexOf("MP Mix Archive Manager") !== -1 ||
             cap.indexOf("MP Mix Manager") !== -1 ||
             cap.indexOf("Mix Archive") !== -1)) {
            fallback = w;
        }
    }
    if (!best) { best = fallback; }
    if (!best) { return; }
    if (best.setMaximize) { best.setMaximize(false, false); }
    best.frameGeometry = { x: 0, y: 0, width: W, height: H };
    console.info("MPSPAN pid=" + best.pid + " -> " + W + "x" + H);
})();
JSEOF
            if [ -f "$_js" ]; then
                "$_qdbus" org.kde.KWin /Scripting org.kde.kwin.Scripting.unloadScript "$_name" >/dev/null 2>&1 || true
                # loadScript always answers 0 on Plasma 6: the script id is the
                # slot number, and 0 is a valid script. Do not treat it as empty.
                local _id=""
                _id="$("$_qdbus" org.kde.KWin /Scripting org.kde.kwin.Scripting.loadScript "$_js" "$_name" 2>/dev/null | tr -dc '0-9')"
                if [ -z "$_id" ]; then _id=0; fi
                if "$_qdbus" org.kde.KWin "/Scripting/Script$_id" org.kde.kwin.Script.run >/dev/null 2>&1 || \
                   "$_qdbus" org.kde.KWin /Scripting org.kde.kwin.Scripting.start >/dev/null 2>&1; then
                    # KWin runs the script asynchronously. A short settle is
                    # enough for it to act; the caller polls the real window
                    # size afterwards and knows when the resize has landed.
                    # Do not wait for an exact pixel match here: a decorated
                    # window is a few pixels narrower than the desktop, so the
                    # request is never met literally and the wait would always
                    # run to its cap.
                    sleep 0.1
                    "$_qdbus" org.kde.KWin "/Scripting/Script$_id" org.kde.kwin.Script.stop >/dev/null 2>&1 || true
                    "$_qdbus" org.kde.KWin /Scripting org.kde.kwin.Scripting.unloadScript "$_name" >/dev/null 2>&1 || true
                    return 0
                fi
                "$_qdbus" org.kde.KWin /Scripting org.kde.kwin.Scripting.unloadScript "$_name" >/dev/null 2>&1 || true
            fi
        fi
    fi
    if command -v wmctrl >/dev/null 2>&1; then
        local _wid=""
        if [ "${_konsole_pid:-0}" -gt 0 ]; then
            _wid="$(wmctrl -lp 2>/dev/null | awk -v p="$_konsole_pid" '$3 == p {print $1; exit}')"
        fi
        [ -z "$_wid" ] && _wid="${WINDOWID:-}"
        if [ -n "$_wid" ]; then
            if wmctrl -i -r "$_wid" -e "0,0,0,$_w,$_h" 2>/dev/null; then return 0; fi
        fi
        if wmctrl -r "$_title" -e "0,0,0,$_w,$_h" 2>/dev/null; then return 0; fi
    fi
    if command -v xdotool >/dev/null 2>&1; then
        local _wid=""
        _wid="$(xdotool search --name "MP Mix Archive Manager" 2>/dev/null | tail -n 1)"
        if [ -z "$_wid" ] && [ "${WINDOWID:-}" != "" ]; then _wid="$WINDOWID"; fi
        if [ -n "$_wid" ]; then
            xdotool windowmove "$_wid" 0 0 2>/dev/null || true
            xdotool windowsize "$_wid" "$_w" "$_h" 2>/dev/null || true
            return 0
        fi
    fi
    return 1
}

_menu_jump_section() {
    # Tab steps to the next section's first row. Shift+Tab steps to the
    # previous section's first row. A menu with no SECTION markers stays put.
    # Defined here, outside the menu function, so it exists as soon as the
    # script is sourced. It still sees the menu's cur_idx, total_opts and
    # _opts_ref, because bash looks those up in the caller.
    local dir="$1" i="$cur_idx" hops=0 _k="" seen=0
    [ "${total_opts:-0}" -le 0 ] && return 0
    if [ "$dir" -lt 0 ]; then
        local header=-1
        while [ "$hops" -lt "$total_opts" ]; do
            i=$(( (i - 1 + total_opts) % total_opts ))
            hops=$((hops + 1))
            IFS='|' read -r _k _ _ <<< "${_opts_ref[$i]}"
            if [ "$_k" = "SECTION" ]; then
                if [ "$seen" -eq 1 ]; then header="$i"; break; fi
                seen=1
            fi
        done
        [ "$header" -ge 0 ] || return 0
        i="$header"
        hops=0
        while [ "$hops" -lt "$total_opts" ]; do
            i=$(( (i + 1) % total_opts ))
            hops=$((hops + 1))
            IFS='|' read -r _k _ _ <<< "${_opts_ref[$i]}"
            if [ "$_k" != "SECTION" ] && [ "$_k" != "SEP" ]; then
                cur_idx="$i"
                typed_buffer=""
                return 0
            fi
        done
        return 0
    fi
    while [ "$hops" -lt "$total_opts" ]; do
        i=$(( (i + 1) % total_opts ))
        hops=$((hops + 1))
        IFS='|' read -r _k _ _ <<< "${_opts_ref[$i]}"
        if [ "$_k" = "SECTION" ]; then
            seen=1
            continue
        fi
        if [ "$seen" -eq 1 ] && [ "$_k" != "SEP" ]; then
            cur_idx="$i"
            typed_buffer=""
            return 0
        fi
    done
}

run_interactive_submenu() {
_gamepad_flush
# A menu is really on screen now, so a flagged invocation gets the saved theme
# pane here rather than while its one-shot arguments were still being parsed.
declare -F _paint_theme_background_on_load >/dev/null 2>&1 && _paint_theme_background_on_load
[ -z "${_LAST_SET_TITLE:-}" ] && ensure_manager_windowed
local _menu_exit_hint="q to exit"; [ "${MP_GUI_SESSION:-0}" = "1" ] && _menu_exit_hint="q or Esc to close"; local menu_title="$1"; local menu_header="$2"; local -n _opts_ref="$3"; local cur_idx="${4:-0}"; local total_opts="${#_opts_ref[@]}"; command -v update_mp_bridge_menu &>/dev/null && update_mp_bridge_menu "${menu_title:-Main Console / Workstation Menu}" "true"; if [ "$total_opts" -eq 0 ]; then REPLY="0"; return 0; fi; local start_attempts=0; while [ "$start_attempts" -lt "$total_opts" ]; do IFS='|' read -r k_chk _ _ <<< "${_opts_ref[$cur_idx]}"; if [ "$k_chk" != "SECTION" ] && [ "$k_chk" != "SEP" ]; then break; fi; cur_idx=$(( (cur_idx + 1) % total_opts )); ((start_attempts++)); done; local -a selectable_map=(); local s_count=0; local i; for (( i=0; i<total_opts; i++ )); do IFS='|' read -r k_chk _ _ <<< "${_opts_ref[$i]}"; if [ "$k_chk" != "SECTION" ] && [ "$k_chk" != "SEP" ]; then selectable_map[i]=$s_count; ((s_count++)); else selectable_map[i]=-1; fi; done; _find_menu_search_match() { local q="${1,,}" start="${2:-0}" dir="${3:-1}"; [ -z "$q" ] && return 0; local step=0 idx="$start"; while [ "$step" -lt "$total_opts" ]; do local ok="" ol="" oe=""; IFS='|' read -r ok ol oe <<< "${_opts_ref[$idx]}"; if [ "$ok" != "SECTION" ] && [ "$ok" != "SEP" ]; then local haystack="${ok} ${ol} ${oe}"; haystack="${haystack,,}"; if [[ "$haystack" == *"$q"* ]]; then cur_idx=$idx; return 0; fi; fi; idx=$(( (idx + dir + total_opts) % total_opts )); ((step++)); done; return 1; }; if [ ! -t 0 ]; then clear; if [ -n "$menu_title" ]; then echo -e "${BOLD}${MAGENTA}${S70}${NC}\n${BOLD}${MAGENTA}       $menu_title${NC}\n${BOLD}${MAGENTA}${S70}${NC}"; elif [ -z "$menu_title" ] && [ -z "$menu_header" ] && command -v render_main_header &>/dev/null; then update_terminal_geometry 0; render_main_header "$(( _TERM_COLS - 4 ))" >/dev/null; menu_header="${_RENDERED_MAIN_HEADER:-}"; fi; [ -n "$menu_header" ] && echo -e "$menu_header"; if get_mp_audio_player_track_info 2>/dev/null; then local st_sym="${BOLD}${GREEN}▶ PLAYING${NC}"; [ "$MP_PLAYER_STATE" = "paused" ] && st_sym="${BOLD}${YELLOW}⏸ PAUSED${NC}"; local disp_title="$MP_PLAYER_TITLE"; [ ${#disp_title} -gt 40 ] && disp_title="${disp_title:0:37}..."; local p_hdr="♫ MP AUDIO PLAYER"; [ "$MP_PLAYER_MODE" = "MUSIC" ] && p_hdr="♫ MP AUDIO PLAYER [MUSIC MODE - TRACKS]"; local p_dashes=$(( 74 - ${#p_hdr} - 4 )); [ "$p_dashes" -lt 0 ] && p_dashes=0; local p_dash_str; printf -v p_dash_str '%*s' "$p_dashes" ''; p_dash_str="${p_dash_str// /─}"; echo -e "  ${BOLD}${MAGENTA}╭── ${p_hdr} ${p_dash_str}╮${NC}"; printf "  ${BOLD}${MAGENTA}│${NC} %b  ${BOLD}${YELLOW}%-40s${NC}  ${CYAN}%s/%s${NC} ${DIM}(%2s%%)${NC} ${BOLD}${MAGENTA}│\n" "$st_sym" "$disp_title" "$MP_PLAYER_POS_FMT" "$MP_PLAYER_DUR_FMT" "${MP_PLAYER_PROGRESS_PCT%.*}"; printf "  ${BOLD}${MAGENTA}│${NC}   %b %b  %b %b\n" "${MENU_WHITE}EQ:" "${MENU_WHITE}${MP_PLAYER_MINI_EQ:-        }" "${MENU_WHITE}Controls: [Space] Toggle [L] Liquid [C] Theme [n] Next [</>] Track [p] UI [f] FM" "${NC}${BOLD}${MAGENTA}│"; echo -e "  ${BOLD}${MAGENTA}╰──────────────────────────────────────────────────────────────────────────╯${NC}"; fi; for opt_entry in "${_opts_ref[@]}"; do IFS='|' read -r o_key o_label o_extra <<< "$opt_entry"; case "$o_key" in SECTION) echo -e "\n  ${BOLD}${BLUE}─── [ $o_label ] ─────────${NC}" ;; SEP) echo -e "  ${BOLD}${BLUE}──────────────────────────────────────────────────────────────────────────${NC}" ;; *) echo -e "  ${MENU_INK}${BOLD}$o_key)${NC}${MENU_INK} $o_label $o_extra${NC}" ;; esac; done; echo ""; run_deferred_startup; read -r -p "Enter choice: " REPLY; return 0; fi; update_terminal_geometry 0; local box_w; _set_menu_box_width box_w "${_TERM_COLS:-80}"; _CURRENT_BOX_W="$box_w"; _MENU_CURSOR_LOCK=1; local header_count=0; local cached_header_block=""; local cached_header_lines=0; local overhead=4
build_header_block() {
header_count=0; cached_header_block=""; cached_header_lines=0; local inner_w=$(( box_w - 2 )); local text_w=$(( box_w - 4 )); local banner_right=$(( box_w + 2 )); local h_border; printf -v h_border '%*s' "$inner_w" ''; h_border="${h_border// /─}"; if [ -n "$menu_title" ]; then cached_header_block+="  ${BOLD}${MAGENTA}╭${h_border}╮\033[K${NC}\n"; local title_line; printf -v title_line "  ${BOLD}${MAGENTA}│ %-${text_w}s │\033[K${NC}\n" "  ${menu_title}"; cached_header_block+="$title_line"; cached_header_block+="  ${BOLD}${MAGENTA}╰${h_border}╯\033[K${NC}\n"; cached_header_lines=$((cached_header_lines + 3)); fi; if [ -z "$menu_title" ] && command -v render_main_header &>/dev/null; then render_main_header "$box_w" >/dev/null; menu_header="${_RENDERED_MAIN_HEADER:-}"; fi; if [ -n "$menu_header" ]; then local exp_hdr=""; printf -v exp_hdr "%b" "$menu_header"; exp_hdr="${exp_hdr%$'\n'}"; while IFS= read -r h_line; do cached_header_block+="${h_line}\033[K\n"; ((header_count++)); done <<< "$exp_hdr"; cached_header_lines=$((cached_header_lines + header_count)); fi; # The [Shift+A] hint is only advertised when the optional MP Harmony Agent
# is installed, so no menu points at a key that cannot open anything.
local _harmony_hint=""; if declare -F mp_harmony_agent_installed >/dev/null 2>&1 && mp_harmony_agent_installed; then _harmony_hint=", [Shift+A] MP Harmony"; fi; if [ -n "$menu_title" ]; then _append_fitted_hint "$(( box_w + 2 ))" "Use [↑/↓] Arrows to navigate, [/] to search, [Enter] to select, [G] MP Gui, [B] Bash${_harmony_hint}, [Esc] to return immediately"; else _append_fitted_hint "$(( box_w + 2 ))" "Use [↑/↓] Arrows to navigate, [/] to search, [Enter] to select, [G] MP Gui, [B] Bash${_harmony_hint}, [C] Theme, [V] Visualizer, ${_menu_exit_hint}"; fi; ((cached_header_lines++)); overhead=$((cached_header_lines + 4))
}
# --- Multi-screen section columns -------------------------------------------
# One SECTION group per display. Everything here is nested inside
# run_interactive_submenu so it can read _opts_ref, cur_idx and box_w.
#
# The shared colour variables hold literal "\033[..m" sequences that the
# single-column frame expands with printf '%b' as it prints. A column has to
# know its exact width, so these helpers expand once into real escape bytes and
# then measure and print with '%s'.
local _MS_ROWS=() _MS_PL_W=() _MS_PL_ROWS=()
local _MS_IDX_ROW=() _MS_IDX_PANEL=() _MS_IDX_J=() _MS_IDX_COL=() _MS_IDX_COL_W=()
local _MS_PS=() _MS_PE=() _MS_BLANK=()
local -A _MS_PL=() _MS_PLIDX=()
local _MS_PANEL_N=0 _MS_PANEL_TOP=0 _MS_HDR_BLOCK="" _MS_BREATH=100
local _MS_E_HDR="" _MS_E_DIV="" _MS_E_RULE=""
local _MS_DETECTED_N=0

# Expand the theme colours the column helpers use, once per frame.
_ms_prepare_paint() {
    printf -v _MS_P_INK '%b' "${MENU_INK:-}"
    printf -v _MS_P_NC '%b' "${NC:-}"
    printf -v _MS_P_BOLD '%b' "${BOLD:-}"
    printf -v _MS_P_BLUE '%b' "${BLUE:-}"
}

# Clip a single-width string to max columns, adding an ellipsis.
_ms_fit_text() {
    local _src="$1" _max="$2"
    [[ "$_max" =~ ^[0-9]+$ ]] || _max=0
    [ "$_max" -le 0 ] && return 0
    if [ "${#_src}" -le "$_max" ]; then printf '%s' "$_src"; return 0; fi
    if [ "$_max" -le 3 ]; then printf '%s' "${_src:0:_max}"; return 0; fi
    printf '%s' "${_src:0:$((_max - 3))}..."
}

# "  ─── [ SECTION 1: ... ] ─────────" sized to the panel.
_ms_panel_title() {
    local _label="$1" _cw="$2" _dest="$3"
    local _reserved=11 _keep _lbl _dashes _d=""
    _keep=$((_cw - _reserved))
    [ "$_keep" -lt 4 ] && _keep=4
    _lbl="$(_ms_fit_text "$_label" "$_keep")"
    _dashes=$((_cw - _reserved - ${#_lbl}))
    if [ "$_dashes" -gt 0 ]; then
        printf -v _d '%*s' "$_dashes" ''
        _d="${_d// /─}"
    fi
    printf -v "$_dest" '%s' "  ${_MS_P_BOLD}${_MS_P_BLUE}─── [ ${_lbl} ] ${_d}${_MS_P_NC}"
}

# "──────" rule sized to the panel.
_ms_panel_rule() {
    local _cw="$1" _dest="$2" _d=""
    [ "$_cw" -gt 0 ] && printf -v _d '%*s' "$_cw" ''
    printf -v "$_dest" '%s' "${_MS_P_BOLD}${_MS_P_BLUE}${_d// /─}${_MS_P_NC}"
}

# Fill any cell up to width with spaces, counting only visible columns. The
# header rows and the status line come from helpers sized for one column.
_ms_pad_visible() {
    local _cell="$1" _cw="$2" _dest="$3" _w=0 _sp=""
    _disp_width "$_cell" _w
    if [ "$_w" -lt "$_cw" ]; then
        printf -v _sp '%*s' "$((_cw - _w))" ''
    elif [ "$_w" -gt "$_cw" ]; then
        # Clip the plain overflow: these rows are ASCII plus a few emoji.
        _cell="$(_ms_fit_text "$_cell" "$_cw")"
        _sp=""
    fi
    printf -v "$_dest" '%s%s' "$_cell" "$_sp"
}

# One unselected option row: the same "     [ n] label  (hint)" shape as the
# single-column menu, fitted to the panel and padded to its column.
_ms_item_cell() {
    local _idx="$1" _cw="$2" _dest="$3"
    local _k="" _lbl="" _ex=""
    IFS='|' read -r _k _lbl _ex <<< "${_opts_ref[_idx]}"
    local _kf="" _lead="     "
    printf -v _kf '[%2s]' "$_k"
    local _plain="${_lead}${_kf} ${_lbl}"
    if [ -n "$_ex" ]; then
        local _room=$((_cw - ${#_plain} - 2))
        if [ "$_room" -gt 4 ]; then
            _plain+="  $(_ms_fit_text "$_ex" "$_room")"
        fi
    fi
    if [ "${#_plain}" -gt "$_cw" ]; then
        _plain="$(_ms_fit_text "$_plain" "$_cw")"
    fi
    local _w="${#_plain}" _sp=""
    [ "$_w" -gt "$_cw" ] && _w="$_cw"
    [ "$_w" -lt "$_cw" ] && printf -v _sp '%*s' "$((_cw - _w))" ''
    # Paint only the "[ n]" key, like the single-column rows do.
    local _body="${_plain:${#_lead}}"
    local _kf2="${_body:0:${#_kf}}"
    local _rest="${_body:${#_kf}}"
    printf -v "$_dest" '%s' "${_MS_P_INK}${_lead}${_MS_P_BOLD}${_kf2}${_MS_P_NC}${_MS_P_INK}${_rest}${_MS_P_NC}${_sp}"
}

# The selected row keeps the themed pointer bar from highlight_menu_line.
# Its label is fitted to the panel first: highlight_menu_line only truncates
# the padding, so a long label would overflow the column.
_ms_sel_cell() {
    local _idx="$1" _cw="$2" _dest="$3"
    local _k="" _lbl="" _ex="" _line=""
    IFS='|' read -r _k _lbl _ex <<< "${_opts_ref[_idx]}"
    local _kf=""
    printf -v _kf '[%2s]' "$_k"
    # highlight_menu_line pads to (box_width - 6) plus the pointer and a
    # trailing space, so the label gets the column minus those 12 cells.
    local _room=$((_cw - 12))
    [ "$_room" -lt 1 ] && _room=1
    local _fit="$(_ms_fit_text "$_lbl" "$_room")"
    highlight_menu_line "$_k" "$_fit" "" "${selectable_map[$_idx]:-0}" _line "$((_cw + 1))" "${_MS_BREATH:-100}"
    # highlight_menu_line ends with "\033[K" (erase to end of line). In a
    # multi-column frame that would wipe the panels to its right, so the cell
    # carries its own padding instead.
    printf -v _line '%b' "$_line"
    local _ek=$'\033[K'
    while [[ "$_line" == *"$_ek" ]]; do _line="${_line%"$_ek"}"; done
    printf -v "$_dest" '%s' "$_line"
}

# Decide the panel split for this menu: how many displays, which options land
# on each, and whether the tallest panel fits on screen.
_ms_layout_panels() {
    _MS_ON=0
    _MS_PANEL_N=0
    _MS_PS=() _MS_PE=() _MS_PL=() _MS_PLIDX=() _MS_PL_W=() _MS_PL_ROWS=()
    local _saved_n="${_MS_N:-1}"
    mp_screen_layout_refresh 0
    _MS_DETECTED_N="${_MS_N:-1}"
    [ "${_MS_N:-0}" -ge 2 ] || { _MS_N="$_saved_n"; return 1; }
    local _n="$_MS_N" _sects=0 _k _kk
    for ((_k = 0; _k < total_opts; _k++)); do
        _kk="${_opts_ref[_k]%%|*}"
        [ "$_kk" = "SECTION" ] && ((_sects++))
    done
    [ "$_sects" -lt 2 ] && { _MS_N="$_saved_n"; return 1; }
    [ "$_n" -gt "$_sects" ] && _n="$_sects"
    # A submenu with fewer sections than displays (for example two groups on a
    # three-screen desktop) spreads its panels evenly over the console instead
    # of squeezing them against the left edge.
    if [ "$_n" -ne "${#_MS_WIDTHS[@]}" ]; then
        local _pw="${_MS_WIDTHS[0]}" _wi
        _MS_WIDTHS=()
        _MS_TOTAL_PX=0
        for ((_wi = 0; _wi < _n; _wi++)); do
            _MS_WIDTHS[_wi]="$_pw"
            _MS_TOTAL_PX=$((_MS_TOTAL_PX + _pw))
        done
    fi
    _MS_N="$_n"
    if ! mp_screen_apply_terminal_columns; then
        _MS_N="$_saved_n"
        return 1
    fi
    # A panel narrower than 30 columns cannot show a menu row.
    local _i
    if [ "${_MS_TOO_NARROW:-0}" -eq 1 ]; then
        _MS_N="$_saved_n"
        return 1
    fi
    for ((_i = 0; _i < _n; _i++)); do
        [ "${_MS_W[_i]:-0}" -lt 30 ] && { _MS_N="$_saved_n"; return 1; }
    done
    if ! mp_menu_section_groups _opts_ref "$_n"; then
        _MS_N="$_saved_n"
        return 1
    fi
    # Options above the first SECTION marker belong to the first panel.
    [ "${_MS_GSTART[0]}" -gt 0 ] && _MS_GSTART[0]=0
    for ((_i = 0; _i < _n; _i++)); do
        _MS_PS[_i]="${_MS_GSTART[_i]}"
        if [ "$_i" -lt $((_n - 1)) ]; then
            _MS_PE[_i]=$((_MS_GSTART[_i + 1] - 1))
        else
            _MS_PE[_i]=$((total_opts - 1))
        fi
        [ "${_MS_PE[_i]}" -lt "${_MS_PS[_i]}" ] && _MS_PE[_i]="${_MS_PS[_i]}"
    done
    # Count exactly the rows a panel paints: one title row, then one row per
    # entry that follows it. The range opens on its own SECTION row, which
    # becomes that title and is not repeated.
    local _need=0 _rows _k2 _kk2 _pstart _pend
    for ((_i = 0; _i < _n; _i++)); do
        _pstart="${_MS_PS[_i]}"
        _pend="${_MS_PE[_i]}"
        _rows=1
        for ((_k2 = _pstart; _k2 <= _pend; _k2++)); do
            if [ "$_k2" -eq "$_pstart" ]; then
                _kk2="${_opts_ref[_k2]%%|*}"
                [ "$_kk2" = "SECTION" ] && continue
            fi
            _rows=$((_rows + 1))
        done
        [ "$_rows" -gt "$_need" ] && _need="$_rows"
    done
    # _ms_render_frame paints exactly: every header row, one blank, the tallest
    # panel, one blank, the rule and the status line, which is header + need + 3.
    # Keep that at or under the terminal height or the top of the frame scrolls
    # away, and the header with it.
    local _hdr="${cached_header_lines:-0}"
    local _avail=$((_TERM_LINES - _hdr - 3))
    _MS_LAST_NEED="$_need"
    if [ "$_need" -gt "$_avail" ]; then
        # A short terminal cannot hold the full banner beside three columns.
        # Try the configured cap, then shrink a row at a time down to the title
        # panel, so a 29-row console still gets three columns.
        local _cap="${MP_SCREEN_HEADER_LINES:-6}"
        [[ "$_cap" =~ ^[0-9]+$ ]] || _cap=6
        [ "$_cap" -lt 3 ] && _cap=3
        [ "$_cap" -gt "$_hdr" ] && _cap="$_hdr"
        while [ "$_cap" -ge 3 ]; do
            if [ "$_need" -le $((_TERM_LINES - _cap - 3)) ]; then
                # cached_header_block holds literal "\033[K\n" sequences, so it
                # is one long line in the shell. Expand it before trimming, or
                # head -n would see a single row.
                _MS_HDR_BLOCK="$(printf '%b' "${cached_header_block%$'\n'}" | head -n "$_cap")"
                _hdr="$_cap"
                _avail=$((_TERM_LINES - _hdr - 3))
                break
            fi
            _cap=$((_cap - 1))
        done
        if [ "$_need" -gt "$_avail" ]; then
            _MS_N="$_saved_n"
            return 1
        fi
    fi
    _MS_PANEL_N="$_n"
    _MS_ON=1
    return 0
}

# Fill one panel's cells and remember where every option landed.
_ms_build_panel() {
    local _i="$1" _start="${_MS_PS[$1]}" _end="${_MS_PE[$1]}"
    local _cw="${_MS_W[$1]}" _j=0 _idx _key _lbl _ex _cell=""
    # Panels after the first surrender two cells to the "│ " divider so the
    # divider lands inside their own column range and every panel ends on its
    # display's right edge.
    [ "$_i" -gt 0 ] && _cw=$((_cw - 2))
    _MS_PL_W[_i]="$_cw"
    local _blank=""
    printf -v _blank '%*s' "$_cw" ''
    _MS_BLANK[_i]="$_blank"

    _j=1
    IFS='|' read -r _key _lbl _ex <<< "${_opts_ref[_start]}"
    if [ "$_key" = "SECTION" ]; then
        _ms_panel_title "$_lbl" "$_cw" _cell
        _idx=$((_start + 1))
    else
        _ms_panel_title "${menu_title:-OPTIONS}" "$_cw" _cell
        _idx="$_start"
    fi
    _MS_PL[$_i,$_j]="$_cell"
    while [ "$_idx" -le "$_end" ] && [ "$_idx" -lt "$total_opts" ]; do
        IFS='|' read -r _key _lbl _ex <<< "${_opts_ref[_idx]}"
        _j=$((_j + 1))
        case "$_key" in
            SECTION)
                _ms_panel_title "$_lbl" "$_cw" _cell
                ;;
            SEP)
                _ms_panel_rule "$_cw" _cell
                ;;
            *)
                if [ "$_idx" -eq "$cur_idx" ]; then
                    _ms_sel_cell "$_idx" "$_cw" _cell
                else
                    _ms_item_cell "$_idx" "$_cw" _cell
                fi
                _MS_PLIDX[$_i,$_j]="$_idx"
                _MS_IDX_PANEL[_idx]="$_i"
                _MS_IDX_J[_idx]="$_j"
                _MS_IDX_COL[_idx]="${_MS_X[$_i]}"
                _MS_IDX_COL_W[_idx]="${_MS_W[$_i]}"
                ;;
        esac
        _MS_PL[$_i,$_j]="$_cell"
        _idx=$((_idx + 1))
    done
    _MS_PL_ROWS[_i]="$_j"
}

# Rebuild one stored row from the panel cells.
_ms_compose_row() {
    local _r="$1" _j=$(( $1 - _MS_PANEL_TOP + 1 )) _i _line=""
    for ((_i = 0; _i < _MS_PANEL_N; _i++)); do
        [ "$_i" -gt 0 ] && _line+="${_MS_E_DIV}"
        _line+="${_MS_PL[$_i,$_j]:-${_MS_BLANK[_i]}}"
    done
    _MS_ROWS[_r]="$_line"
}

# Repaint a single option row in place (arrow keys, wheel, breathing).
_ms_repaint_index() {
    local _idx="$1" _r="${_MS_IDX_ROW[$1]:-0}" _p="${_MS_IDX_PANEL[$1]:-0}"
    local _j="${_MS_IDX_J[$1]:-0}" _cell=""
    [ "$_r" -ge 1 ] && [ "$_j" -ge 1 ] || return 1
    if [ "$_idx" -eq "$cur_idx" ]; then
        _ms_sel_cell "$_idx" "${_MS_PL_W[_p]}" _cell
    else
        _ms_item_cell "$_idx" "${_MS_PL_W[_p]}" _cell
    fi
    _MS_PL[$_p,$_j]="$_cell"
    _ms_compose_row "$_r"
    printf '\033[?25l\033[%s;1H%s\033[K\r\033[?25l' "$_r" "${_MS_ROWS[$_r]}"
}

# Arrow-key fast path: repaint the deselected row and the selected row without
# redrawing the whole frame.
_ms_fast_paint_selection() {
    local _old="$1" _ro _rn
    _ro="${_MS_IDX_ROW[$_old]:-0}"
    _rn="${_MS_IDX_ROW[$cur_idx]:-0}"
    [ "$_ro" -ge 1 ] && [ "$_rn" -ge 1 ] || return 1
    _ms_repaint_index "$_old"   || return 1
    _ms_repaint_index "$cur_idx" || return 1
    return 0
}

# Draw the whole multi-screen frame: shared header, one section per display,
# then the usual rule and status line.
_ms_render_frame() {
    _ms_prepare_paint
    printf -v _MS_E_DIV '%b' "${BOLD}${BLUE}│${NC} "
    printf -v _MS_E_RULE '%b' "  ${BOLD}${BLUE}${_MENU_RULE_HINT:-}${NC}"
    local _i _j _r=0 _line
    _MS_ROWS=()
    _MS_IDX_ROW=()

    local _hdr="${_MS_HDR_BLOCK:-${cached_header_block%$'\n'}}"
    if [ -n "$_hdr" ]; then
        local _padded="" _expanded=""
        # cached_header_block carries literal "\033[K\n" sequences that the
        # single-column frame expands at print time. Expand once here so each
        # banner row can be padded to the full console width.
        printf -v _expanded '%b' "$_hdr"
        while IFS= read -r _line; do
            _r=$((_r + 1))
            _padded="$_line"
            _ms_pad_visible "$_padded" "${_TERM_COLS:-0}" _padded
            _MS_ROWS[_r]="$_padded"
        done <<< "$_expanded"
    fi
    _MS_PANEL_TOP=$((_r + 2))
    _MS_ROWS[$((_r + 1))]=""

    local _maxrows=0 _rows=0
    for ((_i = 0; _i < _MS_PANEL_N; _i++)); do
        _ms_build_panel "$_i"
        _rows="${_MS_PL_ROWS[_i]}"
        [ "$_rows" -gt "$_maxrows" ] && _maxrows="$_rows"
    done
    for ((_j = 1; _j <= _maxrows; _j++)); do
        _r=$((_MS_PANEL_TOP + _j - 1))
        _ms_compose_row "$_r"
        for ((_i = 0; _i < _MS_PANEL_N; _i++)); do
            local _mi="${_MS_PLIDX[$_i,$_j]:-}"
            [ -n "$_mi" ] && _MS_IDX_ROW[_mi]="$_r"
        done
    done
    _r=$((_MS_PANEL_TOP + _maxrows))
    _MS_ROWS[_r]=""
    _r=$((_r + 1))
    # Footer rule spans the whole console, like the single-column frame.
    local _d=""
    if [ "${_TERM_COLS:-0}" -gt 0 ]; then
        printf -v _d '%*s' "$((_TERM_COLS - 2))" ''
        _MS_ROWS[_r]="  ${_MS_P_BOLD}${_MS_P_BLUE}${_d// /─}${_MS_P_NC}"
    else
        _MS_ROWS[_r]=""
    fi
    _r=$((_r + 1))
    local _st=""
    _compose_menu_status _st
    local _stp=""
    printf -v _stp '%b' "$_st"
    _ms_pad_visible "$_stp" "${_TERM_COLS:-0}" _stp
    _MS_ROWS[_r]="$_stp"
    _menu_status_row="$_r"

    # Hard guard: a frame taller than the terminal scrolls its own header off
    # the top. Drop the blank separators, then the wide rule, until it fits.
    # The status line and every option row are never dropped.
    local _max_rows="${_TERM_LINES:-0}"
    if [[ "$_max_rows" =~ ^[0-9]+$ ]] && [ "$_max_rows" -gt 3 ]; then
        _max_rows=$((_max_rows - 1))
        while [ "$_r" -gt "$_max_rows" ]; do
            local _drop_row=0 _j3
            for ((_j3 = 1; _j3 <= _r; _j3++)); do
                [ -z "${_MS_ROWS[_j3]}" ] && { _drop_row="$_j3"; break; }
            done
            [ "$_drop_row" -eq 0 ] && break
            local _nr=0 _nj
            local -a _tmp=()
            for ((_nj = 1; _nj <= _r; _nj++)); do
                [ "$_nj" -eq "$_drop_row" ] && continue
                _nr=$((_nr + 1))
                _tmp[_nr]="${_MS_ROWS[_nj]}"
            done
            _MS_ROWS=()
            for ((_nj = 1; _nj <= _nr; _nj++)); do _MS_ROWS[_nj]="${_tmp[_nj]}"; done
            _r="$_nr"
            # Row numbers shifted, so recompute where every option now sits.
            for _nj in "${!_MS_IDX_ROW[@]}"; do
                [ "${_MS_IDX_ROW[_nj]:-0}" -gt "$_drop_row" ] && _MS_IDX_ROW[_nj]=$((_MS_IDX_ROW[_nj] - 1))
            done
            [ "$_menu_status_row" -gt "$_drop_row" ] && _menu_status_row=$((_menu_status_row - 1))
            _MS_PANEL_TOP=$((_MS_PANEL_TOP - 1))
        done
    fi

    local _frame="" _j2
    for ((_j = 1; _j <= _r; _j++)); do
        [ "$_j" -gt 1 ] && _frame+=$'\n'
        _frame+="${_MS_ROWS[_j]}"
    done
    if [ "$_frame" != "$_last_menu_frame" ]; then
        _last_menu_frame="$_frame"
        printf '\033[?25l\033[?12l\033[?7l\033[H%s\033[J\r\033[?25l' "$_frame"
    else
        printf '\033[?25l\033[?12l\033[?7l'
    fi
    _menu_fast_ok=1
}
# --- end multi-screen section columns ---------------------------------------
_apply_dynamic_rainbow_frame
build_header_block
_compose_menu_status() {
local _out="$1"; local cur_key="" cur_lbl="" cur_ext=""; local line=""; IFS='|' read -r cur_key cur_lbl cur_ext <<< "${_opts_ref[$cur_idx]}"; if [ "${search_mode:-0}" -eq 1 ] || [ -n "${search_query:-}" ]; then line="  ${BOLD}${CYAN}Filter / Search:${NC} ${MENU_WHITE}${BOLD}[${search_query}█]${NC} ▏ [Option ${cur_key}: ${cur_lbl}] ▏ (Type to search, ↑/↓ Navigate, Enter: Select, Esc: Clear)\033[K"; elif [ -n "$typed_buffer" ]; then if [ -n "$menu_title" ]; then line="  ${BOLD}${CYAN}Selection:${NC}${MENU_WHITE} ${BOLD}${typed_buffer} ▏ (Press Enter to confirm, Esc to return)\033[K"; else line="  ${BOLD}${CYAN}Selection:${NC}${MENU_WHITE} ${BOLD}${typed_buffer} ▏ (Press Enter to confirm, 'q' to exit)\033[K"; fi; else if [ -n "$menu_title" ]; then line="  ${BOLD}${CYAN}Selection:${NC}${MENU_WHITE} [Option ${cur_key}: ${cur_lbl}] ▏ [↑/↓ move, Tab section, / search, Enter, Esc back]\033[K"; else line="  ${BOLD}${CYAN}Selection:${NC}${MENU_WHITE} [Option ${cur_key}: ${cur_lbl}] ▏ [↑/↓ move, Tab section, / search, Enter, . again, ${_menu_exit_hint}]\033[K"; fi; fi; printf -v "$_out" '%s' "$line"
}
_menu_line_plain() {
local idx="$1"; local _out="$2"; local o_key="" o_label="" o_extra=""; IFS='|' read -r o_key o_label o_extra <<< "${_opts_ref[$idx]}"; local key_formatted=""; printf -v key_formatted "[%2s]" "$o_key"; local extra_display=""; printf -v "$_out" '%s' "     ${MENU_INK}${BOLD}${key_formatted}${NC}${MENU_INK} ${o_label}${extra_display}\033[K"
}
_menu_fast_paint_selection_impl() {
local old_idx="$1"; [ "${_menu_fast_ok:-0}" -eq 1 ] || return 1; if [ "${_MS_ON:-0}" -eq 1 ]; then _ms_fast_paint_selection "$old_idx" && return 0; return 1; fi; [[ "${_TERM_LINES:-}" =~ ^[0-9]+$ ]] || return 1; [ "$_menu_status_row" -ge 1 ] && [ "$_menu_status_row" -le "$_TERM_LINES" ] || return 1; [ "${_menu_item_row[$old_idx]:-0}" -ge 1 ] && [ "${_menu_item_row[$old_idx]}" -le "$_TERM_LINES" ] || return 1; [ "${_menu_item_row[$cur_idx]:-0}" -ge 1 ] && [ "${_menu_item_row[$cur_idx]}" -le "$_TERM_LINES" ] || return 1; [[ "${view_top:-}" =~ ^[0-9]+$ && "${view_end:-}" =~ ^[0-9]+$ ]] || return 1; [ -n "${_menu_item_row[$old_idx]:-}" ] || return 1; [ -n "${_menu_item_row[$cur_idx]:-}" ] || return 1; [ "$cur_idx" -ge "$view_top" ] && [ "$cur_idx" -le "$view_end" ] || return 1; [ "$old_idx" -ge "$view_top" ] && [ "$old_idx" -le "$view_end" ] || return 1; local plain sel status; _menu_line_plain "$old_idx" plain
IFS='|' read -r o_key o_label o_extra <<< "${_opts_ref[$cur_idx]}"; highlight_menu_line "$o_key" "$o_label" "$o_extra" "${selectable_map[$cur_idx]:-0}" sel "$box_w"; _compose_menu_status status; printf '\033[?25l\033[?12l\033[?7l\033[0m\033[%s;1H%b\033[0m\033[%s;1H%b\033[0m\033[%s;1H%b\r\033[?25l' "${_menu_item_row[$old_idx]}" "$plain" "${_menu_item_row[$cur_idx]}" "$sel" "${_menu_status_row}" "$status"; return 0
}
_menu_fast_paint_selection() {
    local _mt0="" _mrc=0
    [[ "${MP_MENU_TIMING:-0}" == "1" ]] && _mt0="$(date +%s%N)"
    _menu_fast_paint_selection_impl "$@" || _mrc=$?
    [[ "${MP_MENU_TIMING:-0}" == "1" ]] && printf 'paint %s rc=%s\n' "$(( ($(date +%s%N) - _mt0) / 1000000 ))" "$_mrc" >> "$HOME/.config/mix-manager/menu_timing.log"
    return "$_mrc"
}
_menu_mouse_row_to_idx() {
    local _row="$1" _dest="$2" i
    if [ "${_MS_ON:-0}" -eq 1 ]; then
        # A click lands on one option in one panel: match the row first, then
        # pick the panel whose column range contains the click.
        local _col="${3:-1}" _mi
        for _mi in "${!_MS_IDX_ROW[@]}"; do
            [ "${_MS_IDX_ROW[_mi]:-0}" -eq "$_row" ] || continue
            local _mc="${_MS_IDX_COL[${_mi}]:-1}" _mw="${_MS_IDX_COL_W[${_mi}]:-0}"
            if [ "$_col" -ge "$_mc" ] && [ "$_col" -lt "$((_mc + _mw))" ]; then
                printf -v "$_dest" '%s' "$_mi"
                return 0
            fi
        done
        return 1
    fi
    for (( i=view_top; i<=view_end; i++ )); do
        if [ "${_menu_item_row[$i]:-0}" -eq "$_row" ]; then
            printf -v "$_dest" '%s' "$i"
            return 0
        fi
    done
    return 1
}

_menu_nudge_selection() {
    # Wheel scrolling: step one selectable row up (-1) or down (+1).
    local dir="$1" hops=0
    [ "$total_opts" -le 0 ] && return 0
    while [ "$hops" -lt "$total_opts" ]; do
        cur_idx=$(( (cur_idx + dir + total_opts) % total_opts ))
        local _k=""; IFS='|' read -r _k _ _ <<< "${_opts_ref[$cur_idx]}"
        if [ "$_k" != "SECTION" ] && [ "$_k" != "SEP" ]; then break; fi
        ((hops++))
    done
    typed_buffer=""
}
_menu_handle_mouse() {
    # Single left click moves the highlight; a second click on the same row
    # within 600 ms activates it. The wheel steps the highlight.
    local ev="$1" _tag="" btn="" col="" row="" idx=""
    _MENU_MOUSE_ACTIVATE=0
    _MENU_MOUSE_SELECTED=0
    IFS=':' read -r _tag btn col row <<< "$ev"
    case "$btn" in
        64) _menu_nudge_selection -1; _MENU_MOUSE_SELECTED=1; return 0 ;;
        65) _menu_nudge_selection 1;  _MENU_MOUSE_SELECTED=1; return 0 ;;
        0)  ;;
        *)
            # Shift, meta, and ctrl add 4, 8, and 16 to the wheel button.
            # 64) and 65) above are the unmodified notches. A modified notch
            # must still move the highlight. Horizontal wheel (66/67) and
            # drag reports (bit 32) do not.
            if [[ "$btn" =~ ^[0-9]+$ ]] && (( (10#$btn & 64) && !(10#$btn & 32) )); then
                case $((10#$btn & 3)) in
                    0) _menu_nudge_selection -1; _MENU_MOUSE_SELECTED=1 ;;
                    1) _menu_nudge_selection 1;  _MENU_MOUSE_SELECTED=1 ;;
                esac
            fi
            return 0
            ;;
    esac
    # The Visualization chip in the player banner is a button, not an option
    # row: a click on its span toggles the background window immediately.
    if [ "${_mp_gui_vis_row:-0}" -gt 0 ] && [ "$row" -eq "${_mp_gui_vis_row:-0}" ] \
        && [ "$col" -ge "${_mp_gui_vis_span_c1:-0}" ] && [ "$col" -le "${_mp_gui_vis_span_c2:-0}" ]; then
        _toggle_mp_gui_visualizer
        _MENU_MOUSE_SELECTED=1
        return 0
    fi
    _menu_mouse_row_to_idx "$row" idx "$col" || return 0
    [ "${selectable_map[$idx]:--1}" -lt 0 ] 2>/dev/null && return 0
    local now="${EPOCHREALTIME:-0}"
    now="${now//[.,]/}"
    local prev="${_LAST_MOUSE_AT:-0}"
    if [ "$idx" = "${_LAST_MOUSE_IDX:-}" ] && [ "$prev" -gt 0 ] 2>/dev/null; then
        if [ $(( now - prev )) -lt 600000 ] 2>/dev/null; then
            cur_idx="$idx"
            _LAST_MOUSE_AT=0; _LAST_MOUSE_IDX=""
            _MENU_MOUSE_ACTIVATE=1
            _MENU_MOUSE_SELECTED=1
            return 0
        fi
    fi
    cur_idx="$idx"
    _LAST_MOUSE_AT="$now"
    _LAST_MOUSE_IDX="$idx"
    typed_buffer=""
    _MENU_MOUSE_SELECTED=1
    return 0
}
cleanup_submenu_screen() {
_menu_restore_input; _MENU_CURSOR_LOCK=0; _stop_win_cursor_hider; _nav_mouse_disable; printf '\033[?7h\033[?12h\033[?25h\033[?2026l'
}                                            
_MENU_CURSOR_LOCK=1; _start_win_cursor_hider; _nav_mouse_enable; _CLI_THEME_BG_HEX=""; _apply_cli_theme_background; _nav_mouse_apply; printf '\033[?25l\033[?12l\033[?7l'; local _mp_gui_vis_row=0 _mp_gui_vis_span_c1=0 _mp_gui_vis_span_c2=0; local _last_menu_frame=""; local typed_buffer=""; local search_mode=0; local search_query=""; local view_top=0; local last_term_lines="$_TERM_LINES"; local _MENU_FRAME_FRESH=0; local _LAST_MENU_TICK_S="${SECONDS:-0}"; local -a _menu_item_row=(); local _menu_status_row=0; local _menu_fast_ok=0; local _ARROW_HOLD=0; local _LAST_NAV_TIME="${SECONDS:-0}" _BREATH_STEP=0 _BREATH_TICK_DIV=0 _IS_BREATHING=0; local _LAST_MOUSE_AT=0 _LAST_MOUSE_IDX="" _MENU_MOUSE_ACTIVATE=0 _MENU_MOUSE_SELECTED=0; local -a _BREATH_FACTORS=(100 98 94 88 82 74 66 58 50 42 35 30 26 24 22 20 20 22 24 26 30 35 42 50 58 66 74 82 88 94 98 100); while true; do _rainbow_tick_menu; _menu_quiet_input; update_terminal_geometry 0; local cur_box_w; _set_menu_box_width cur_box_w "${_TERM_COLS:-80}"; local _draw=1; if [ "$cur_box_w" -eq "$box_w" ] && [ "$_TERM_LINES" -eq "$last_term_lines" ] && [ -n "$_last_menu_frame" ] && [ "${_MENU_FRAME_FRESH:-0}" -eq 1 ]; then _draw=0; fi; if [ "$_draw" -eq 0 ]; then printf '\033[?25l\033[?12l\033[?7l'; else if [ "$cur_box_w" -ne "$box_w" ] || [ "$_TERM_LINES" -ne "$last_term_lines" ]; then box_w="$cur_box_w"; last_term_lines="$_TERM_LINES"; _CURRENT_BOX_W="$box_w"; build_header_block; fi; if _ms_layout_panels; then _ms_render_frame; if [ "${STARTUP_AUTOPLAY_EXECUTED:-0}" -eq 0 ]; then run_deferred_startup; fi; _MENU_FRAME_FRESH=1; else local inner_w=$(( box_w - 2 )); local text_w=$(( box_w - 4 )); local banner_right=$(( box_w + 2 )); local h_border; printf -v h_border '%*s' "$inner_w" ''; h_border="${h_border// /─}"; local menu_rule; printf -v menu_rule '%*s' "$((inner_w + 1))" ''; menu_rule="${menu_rule// /─}"; local player_banner=""; local banner_lines=0; if get_mp_audio_player_track_info 2>/dev/null; then local st_color="$GREEN"; local st_icon=">"; if [ "$MP_PLAYER_STATE" = "paused" ]; then st_color="$YELLOW"; st_icon="||"; fi; local st_low="$(printf "%s" "$MP_PLAYER_STATE" | tr "A-Z" "a-z")"; local st_sym="${BOLD}${st_color}${st_icon} ${st_low}${NC}"; local st_raw="${st_icon} ${st_low}"; if [ "${MP_PLAYER_RECORDING:-false}" = "true" ]; then st_sym+=" ${BOLD}${RED}REC${NC}"; st_raw+=" REC"; fi; local p_mode_title="MP AUDIO PLAYER"; [ "$MP_PLAYER_MODE" = "MUSIC" ] && p_mode_title="MP AUDIO PLAYER [MUSIC MODE - TRACKS]"; local rem_dashes=$(( inner_w - ${#p_mode_title} - 4 )); [ "$rem_dashes" -lt 0 ] && rem_dashes=0; local p_top_dashes; printf -v p_top_dashes '%*s' "$rem_dashes" ''; p_top_dashes="${p_top_dashes// /─}"; player_banner+="  ${BOLD}${MAGENTA}╭── ${p_mode_title} ${p_top_dashes}\033[${banner_right}G╮\033[K${NC}\n"; local pos_pct_str="${MP_PLAYER_POS_FMT}/${MP_PLAYER_DUR_FMT} (${MP_PLAYER_PROGRESS_PCT%.*}%)"; local max_t_len=$(( text_w - ${#pos_pct_str} - ${#st_raw} - 4 )); [ "$max_t_len" -lt 4 ] && max_t_len=4; [ "$max_t_len" -gt "$text_w" ] && max_t_len="$text_w"; local disp_title="$MP_PLAYER_TITLE"; if [ ${#disp_title} -gt "$max_t_len" ]; then disp_title="${disp_title:0:$((max_t_len - 3))}..."; fi; local l1_left="${st_sym}  ${BOLD}${YELLOW}${disp_title}${NC}"; local l1_right="${CYAN}${MP_PLAYER_POS_FMT}/${MP_PLAYER_DUR_FMT}${NC} ${DIM}(${MP_PLAYER_PROGRESS_PCT%.*}%)${NC}"; local raw_l1_len=$(( ${#st_raw} + 2 + ${#disp_title} + ${#pos_pct_str} )); local l1_pad=$(( text_w - raw_l1_len )); if [ "$l1_pad" -lt 1 ]; then local _over=$((1 - l1_pad)); local _tlen=${#disp_title}; if [ $((_tlen - _over)) -gt 3 ]; then disp_title="${disp_title:0:$((_tlen - _over - 3))}..."; else disp_title="${disp_title:0:$(( _tlen > _over ? _tlen - _over : 0 ))}"; fi; l1_left="${st_sym}  ${BOLD}${YELLOW}${disp_title}${NC}"; raw_l1_len=$(( ${#st_raw} + 2 + ${#disp_title} + ${#pos_pct_str} )); l1_pad=$(( text_w - raw_l1_len )); [ "$l1_pad" -lt 1 ] && l1_pad=1; fi; local l1_sp
printf -v l1_sp '%*s' "$l1_pad" ''; player_banner+="  ${BOLD}${MAGENTA}│${NC} ${l1_left}${l1_sp}${l1_right} \033[${banner_right}G${BOLD}${MAGENTA}│\033[K${NC}\n"; local line2_ctrl="[Space] Toggle [M] Player [L] Liquid [G] MP Gui [X] Mixer [C] Theme [n] Next [</>] Track [p] UI [f] FM";
    # W opens an MP Black Glass pane at this window's size, but only inside
    # MP Gui: on a pure console W is a letter for type-to-select.
    [ "${MP_GUI_SESSION:-0}" = "1" ] && line2_ctrl="[Space] Toggle [M] Player [L] Liquid [G] MP Gui [X] Mixer [W] Black Glass [C] Theme [n] Next [</>] Track [p] UI [f] FM"; local eq_raw="$(_mp_player_eq_field "${MP_PLAYER_MINI_EQ:-}")"; eq_raw="${eq_raw//$'\u25ae'/#}"; eq_raw="${eq_raw//$'\u25af'/-}"; eq_raw="${eq_raw//$'\u25a0'/#}"; eq_raw="${eq_raw//$'\u25a1'/-}"; eq_raw="${eq_raw//$'\u25aa'/-}"; eq_raw="${eq_raw//$'\u2588'/#}"; eq_raw="${eq_raw//$'\u2591'/-}"; local eq_disp="${MENU_WHITE}${eq_raw}${NC}"; local l2_pad=$(( text_w - 16 - ${#eq_raw} - ${#line2_ctrl} )); if [ "$l2_pad" -lt 0 ]; then local _keep=$(( ${#line2_ctrl} + l2_pad )); [ "$_keep" -lt 0 ] && _keep=0; if [ "$_keep" -gt 3 ]; then line2_ctrl="${line2_ctrl:0:$((_keep - 3))}..."; else line2_ctrl="${line2_ctrl:0:$_keep}"; fi; l2_pad=0; fi; local l2_sp=""; [ "$l2_pad" -gt 0 ] && printf -v l2_sp '%*s' "$l2_pad" ''; player_banner+="  ${BOLD}${MAGENTA}│${NC}   ${MENU_WHITE}EQ: ${eq_raw}${l2_sp}Controls: ${line2_ctrl}${NC} \033[${banner_right}G${BOLD}${MAGENTA}│\033[K${NC}\n";
    # MP Gui's own Visualization button, the twin of the MP Liquid Player's
    # chip. The menu runs the same companion window behind itself, so this
    # turns that window off and back on without closing it. Only shown in
    # MP Gui, where a companion exists.
    if [ "${MP_GUI_SESSION:-0}" = "1" ]; then
        local _vis_on=0 _vis_chip="" _vis_hint="" _vis_face="  VISUALIZATION  "
        _mp_gui_visualizer_on && _vis_on=1
        local _vis_hint_plain=""
        if [ "$_vis_on" -eq 1 ]; then
            _vis_chip="${SEL_BAR}${MENU_WHITE}${BOLD}${_vis_face}${NC}"
            _vis_hint_plain="ON [V] hide"
            _vis_hint="${MENU_WHITE}ON${NC} ${DIM}${MENU_WHITE}[V] hide${NC}"
        else
            _vis_chip="${BOLD}${BLUE}${_vis_face}${NC}"
            _vis_hint_plain="OFF [V] show"
            _vis_hint="${MENU_WHITE}OFF${NC} ${DIM}${MENU_WHITE}[V] show${NC}"
        fi
        # Measure what the terminal paints, not the escape bytes: the chip's
        # colour codes counted as text would push the right border off the row.
        # Left bar plus the "   " indent and right bar sit outside the face.
        local _vis_pad=$(( inner_w + 2 - 1 - 3 - ${#_vis_face} - 2 - ${#_vis_hint_plain} - 1 ))
        # A pane too narrow for face and hint drops the hint, then the chip
        # itself: the button is still on V, so nothing becomes unreachable.
        local _vis_show_hint=1
        if [ "$_vis_pad" -lt 1 ]; then
            _vis_show_hint=0
            _vis_pad=$(( inner_w + 2 - 1 - 3 - ${#_vis_face} - 1 ))
        fi
        if [ "$_vis_pad" -lt 0 ]; then
            _vis_face="  VIS  "
            _vis_chip="${_vis_chip}"
            _vis_pad=$(( inner_w + 2 - 1 - 3 - ${#_vis_face} - 1 ))
        fi
        [ "$_vis_pad" -lt 1 ] && _vis_pad=1
        local _vis_sp=""
        printf -v _vis_sp '%*s' "$_vis_pad" ''
        local _vis_text="${_vis_chip}"
        [ "$_vis_show_hint" -eq 1 ] && _vis_text+="  ${_vis_hint}"
        player_banner+="  ${BOLD}${MAGENTA}│${NC}   ${_vis_text}${_vis_sp}\033[${banner_right}G${BOLD}${MAGENTA}│\033[K${NC}\n"
        # Row and column span of the chip, so a click can hit it like a key.
        _mp_gui_vis_row=$(( cached_header_lines + 4 ))
        _mp_gui_vis_span_c1=6
        _mp_gui_vis_span_c2=$(( 6 + ${#_vis_face} - 1 ))
        banner_lines=5
    else
        banner_lines=4
    fi; player_banner+="  ${BOLD}${MAGENTA}╰${h_border}\033[${banner_right}G╯\033[K${NC}\n"; fi; local effective_overhead=$(( overhead + banner_lines )); local max_visible=$(( _TERM_LINES - effective_overhead - 1 )); max_visible=$(( max_visible < 2 ? 2 : max_visible )); if [ "$max_visible" -ge "$total_opts" ]; then max_visible=$total_opts; view_top=0; else view_top=$(( cur_idx < view_top ? cur_idx : view_top )); view_top=$(( cur_idx >= view_top + max_visible ? cur_idx - max_visible + 1 : view_top )); view_top=$(( view_top > total_opts - max_visible ? total_opts - max_visible : view_top )); view_top=$(( view_top < 0 ? 0 : view_top )); fi; if [ "$cur_idx" -le 1 ]; then view_top=0; elif [ "$cur_idx" -gt 0 ]; then local _pk=""; IFS='|' read -r _pk _ _ <<< "${_opts_ref[$((cur_idx - 1))]}"; [ "$_pk" = "SECTION" ] && [ "$((cur_idx - 1))" -lt "$view_top" ] && view_top=$((cur_idx - 1)); fi; local view_end=$(( view_top + max_visible - 1 )); [ "$view_end" -ge "$total_opts" ] && view_end=$(( total_opts - 1 ));
    # MP Gui's portrait window is taller than this menu needs, so the footer
    # used to stop halfway down the glass and leave a strip of unused rows
    # under it. When every option already fits, the spare rows are shared out
    # between neighbouring options so the list runs the full height of the
    # window and the rule and the Selection line sit on the bottom rows.
    local _fill_rows=0 _fill_gaps_on=0
    local _fill_slots=0 _fill_idx
    if [ "$max_visible" -ge "$total_opts" ] && [ "$total_opts" -gt 1 ] \
        && [[ "${_TERM_LINES:-0}" =~ ^[0-9]+$ ]] \
        && declare -F _mp_gui_vertical_menu >/dev/null && _mp_gui_vertical_menu; then
        _fill_gaps_on=1
        for (( _fill_idx = view_top + 1; _fill_idx <= view_end; _fill_idx++ )); do
            [ "${_opts_ref[_fill_idx]%%|*}" = "SECTION" ] && continue
            [ "${_opts_ref[_fill_idx]%%|*}" = "SEP" ] && continue
            [ "${_opts_ref[_fill_idx - 1]%%|*}" = "SECTION" ] && continue
            [ "${_opts_ref[_fill_idx - 1]%%|*}" = "SEP" ] && continue
            _fill_slots=$(( _fill_slots + 1 ))
        done
    fi;
    # The split is decided below, after the blank separator row is emitted.
    local _fill_each=0 _fill_gap=0 _fill_spread=0
    local frame_buf="$cached_header_block"; [ -n "$player_banner" ] && frame_buf+="$player_banner"; _menu_item_row=(); _menu_fast_ok=0; local _menu_row=$(( cached_header_lines + banner_lines + 2 )); if [ "$view_top" -gt 0 ]; then frame_buf+="  ${BOLD}${YELLOW}▲  (${view_top} more option$([ "$view_top" -gt 1 ] && echo "s") above - press ↑ to scroll)\033[K${NC}\n"; else frame_buf+="\033[K\n"; fi;
    # The status line is composed before the option rows so its height can be
    # measured: on a narrow portrait window it wraps, and every wrapped row is
    # part of the frame. Composing it here has no side effects on the view.
    local _status_line=""
    _compose_menu_status _status_line
    local _status_w="" _status_rows=1
    _disp_width "$_status_line" _status_w
    if [ "${_TERM_COLS:-0}" -gt 0 ] && [ "$_status_w" -gt 0 ]; then
        _status_rows=$(( ( _status_w + _TERM_COLS - 1 ) / _TERM_COLS ))
        [ "$_status_rows" -lt 1 ] && _status_rows=1
    fi

    # Vertical only: the glass is taller than the list, so share the spare rows
    # between neighbouring options. The footer under the list is fixed: the
    # scroll marker (or a blank row), the rule, and the Selection line plus any
    # rows it wraps onto. Whatever is left after the header, the footer and one
    # row per option is the amount to distribute. Measuring finished buffers
    # avoids adding up header bookkeeping, where one miscounted banner row left
    # the footer a row short and put back the dead strip this fixes.
    if [ "$_fill_gaps_on" -eq 1 ] && [ "$_fill_slots" -gt 0 ]; then
        local _rows_hdr_stripped="${frame_buf//\\n/}"
        local _rows_hdr=$(( ( ${#frame_buf} - ${#_rows_hdr_stripped} ) / 2 ))
        local _rows_footer=$(( 2 + _status_rows ))
        local _rows_spare=$(( _TERM_LINES - _rows_hdr - _rows_footer - total_opts ))
        if [ "$_rows_spare" -gt 0 ]; then
            # Quotient and remainder give gaps that differ by at most one row,
            # so the spacing stays even from the first option to the last.
            _fill_each=$(( _rows_spare / _fill_slots ))
            _fill_spread=$(( _rows_spare - _fill_each * _fill_slots ))
        fi
    fi;
    _fill_gap="$_fill_each"
    local idx; for (( idx=view_top; idx<=view_end; idx++ )); do IFS='|' read -r o_key o_label o_extra <<< "${_opts_ref[$idx]}";
    # Spare rows are only ever inserted between two options, never under a
    # SECTION title or beside a SEP rule.
    if [ "$_fill_slots" -gt 0 ] && [ "$idx" -gt "$view_top" ] && [ "$o_key" != "SECTION" ] && [ "$o_key" != "SEP" ] \
        && [ "${_opts_ref[$((idx - 1))]%%|*}" != "SECTION" ] && [ "${_opts_ref[$((idx - 1))]%%|*}" != "SEP" ]; then
        local _gap_n="$_fill_gap"
        if [ "$_fill_spread" -gt 0 ]; then
            # The extra rows go out one per gap, so the wider spacing is
            # spread down the list instead of bunching at the top.
            _fill_spread=$(( _fill_spread - 1 ))
            _gap_n=$(( _gap_n + 1 ))
        fi
        while [ "$_gap_n" -gt 0 ]; do frame_buf+="\033[K\n"; _menu_row=$((_menu_row + 1)); _gap_n=$((_gap_n - 1)); done
    fi;
    _menu_item_row[$idx]=$((_menu_row++)); if [ "$o_key" = "SECTION" ]; then local sec_rem=$(( inner_w - ${#o_label} - 8 )); [ "$sec_rem" -lt 4 ] && sec_rem=4; local sec_dashes; printf -v sec_dashes '%*s' "$sec_rem" ''; sec_dashes="${sec_dashes// /─}"; frame_buf+="  ${BOLD}${BLUE}─── [ ${o_label} ] ${sec_dashes}\033[K${NC}\n"; continue; elif [ "$o_key" = "SEP" ]; then frame_buf+="  ${BOLD}${BLUE}${menu_rule}\033[K${NC}\n"; continue; fi; if [ "$idx" -eq "$cur_idx" ]; then local sel_color_idx="${selectable_map[$cur_idx]:-0}"; local h_line=""; highlight_menu_line "$o_key" "$o_label" "$o_extra" "$sel_color_idx" h_line "$box_w"; frame_buf+="${h_line}\n"; else local key_formatted; printf -v key_formatted "[%2s]" "$o_key"; local key_display="${MENU_INK}${BOLD}${key_formatted}${NC}"; local label_display="${MENU_INK}${o_label}"; local extra_display=""; local _fitted_extra=""; _fitted_extra="$(_fit_menu_extra "$o_key" "$o_label" "$o_extra" "$(( box_w + 2 ))")"; [ -n "$_fitted_extra" ] && extra_display="${MENU_INK}  ${_fitted_extra}"
frame_buf+="     ${key_display} ${label_display}${extra_display}\033[K\n"; fi; done; _menu_status_row=$((_menu_row + 2)); _menu_fast_ok=1; local remaining_below=$(( total_opts - 1 - view_end )); if [ "$remaining_below" -gt 0 ]; then frame_buf+="  ${BOLD}${YELLOW}▼  (${remaining_below} more option$([ "$remaining_below" -gt 1 ] && echo "s") below - press ↓ to scroll)\033[K${NC}\n"; else frame_buf+="\033[K\n"; fi; frame_buf+="  ${BOLD}${BLUE}${menu_rule}\033[K${NC}\n"; frame_buf+="$_status_line"; if [ "$frame_buf" != "$_last_menu_frame" ]; then _last_menu_frame="$frame_buf"; printf '\033[?25l\033[?12l\033[?7l\033[H%b\033[J\r\033[?25l' "$frame_buf"; else printf '\033[?25l\033[?12l\033[?7l'; fi; if [ "${STARTUP_AUTOPLAY_EXECUTED:-0}" -eq 0 ]; then run_deferred_startup; fi; _MENU_FRAME_FRESH=1; fi; fi; if [ "${_ARROW_HOLD:-0}" -eq 1 ]; then if [ "${_NAV_WIN_CON:-0}" -ne 1 ]; then _defer_buffered_vertical_arrows; fi; _ARROW_HOLD=0; fi; local key_action=""; local _mr0=""; [[ "${MP_MENU_TIMING:-0}" == "1" ]] && _mr0="$(date +%s%N)"; read_nav_key key_action; [[ "${MP_MENU_TIMING:-0}" == "1" ]] && printf 'read %s key=%s\n' "$(( ($(date +%s%N) - _mr0) / 1000000 ))" "$key_action" >> "$HOME/.config/mix-manager/menu_timing.log"; if [ "$key_action" != "TICK" ]; then _MENU_FRAME_FRESH=0; _LAST_NAV_TIME="${SECONDS:-0}"; if [ "$_IS_BREATHING" -eq 1 ]; then _IS_BREATHING=0; _BREATH_STEP=0; _BREATH_TICK_DIV=0; fi; fi; case "$key_action" in MOUSE:*) if _menu_handle_mouse "$key_action"; then if [ "${_MENU_MOUSE_ACTIVATE:-0}" -eq 1 ]; then cleanup_submenu_screen; clear; if [ "$search_mode" -eq 1 ] || [ -n "$search_query" ]; then IFS='|' read -r sel_key _ _ <<< "${_opts_ref[$cur_idx]}"; REPLY="$sel_key"; elif [ -n "$typed_buffer" ]; then REPLY="$typed_buffer"; else IFS='|' read -r sel_key _ _ <<< "${_opts_ref[$cur_idx]}"; REPLY="$sel_key"; fi; return 0; fi; _MENU_FRAME_FRESH=0; fi; continue ;; MOUSE_RELEASE) continue ;; TOGGLE_FULLSCREEN) toggle_manager_fullscreen; _TERM_RESIZED=1; last_term_lines=0; _last_menu_frame=""; printf '\033[?25l\033[?12l\033[?7l'; continue ;;

RESIZE) 
    update_terminal_geometry 1
    _TERM_RESIZED=0
    last_term_lines=0
    _last_menu_frame=""
    cached_header_block=""

    if declare -F _set_menu_box_width >/dev/null; then
        _set_menu_box_width box_w "${_TERM_COLS:-80}"
        _CURRENT_BOX_W="$box_w"
    fi
    if declare -F build_header_block >/dev/null; then
        build_header_block
    fi
    # Removed \033[2J to prevent screen flashing
    printf '\033[H\033[?25l\033[?12l\033[?7l'
    continue ;;
TICK) 
    local _now_s="${SECONDS:-0}"
    if _resize_pending; then
        update_terminal_geometry 1
        _TERM_RESIZED=0
        last_term_lines=0
        _last_menu_frame=""
        cached_header_block=""
        if declare -F _set_menu_box_width >/dev/null; then
            _set_menu_box_width box_w "${_TERM_COLS:-80}"
            _CURRENT_BOX_W="$box_w"
        fi
        if declare -F build_header_block >/dev/null; then
            build_header_block
        fi
        # Removed \033[2J here as well
        printf '\033[H\033[?25l\033[?12l\033[?7l'
    fi
    if [ "$_now_s" != "${_LAST_MENU_TICK_S:-}" ]; then 
        _LAST_MENU_TICK_S="$_now_s"
        # Follow a theme change made in MP Liquid Player. Its C key writes the
        # shared theme file; without this the open MP Gui kept its old palette
        # until the menu was reopened.
        local _now_stamp; _now_stamp="$(_theme_file_stamp)"
        if [ "$_now_stamp" != "${_LAST_THEME_STAMP:-}" ]; then
            _LAST_THEME_STAMP="$_now_stamp"
            if sync_theme_from_file; then
                last_term_lines=0
                _last_menu_frame=""
                _MENU_FRAME_FRESH=0
            fi
        fi
        update_terminal_geometry 0
        if [ -z "$menu_title" ]; then 
            load_header_cache 2>/dev/null || true
            build_header_block
            maybe_spawn_header_refresh
            _maybe_refresh_perf_cache
        fi
        _MENU_FRAME_FRESH=0
    fi ; local _idle_time=$(( _now_s - _LAST_NAV_TIME )); if [ "$_idle_time" -ge 10 ] && [ "${search_mode:-0}" -ne 1 ] && [ -z "${typed_buffer:-}" ]; then _IS_BREATHING=1; ((_BREATH_TICK_DIV++)); if [ "$_BREATH_TICK_DIV" -ge 2 ]; then _BREATH_TICK_DIV=0; _BREATH_STEP=$(( (_BREATH_STEP + 1) % 32 )); local cur_f="${_BREATH_FACTORS[_BREATH_STEP]}"; if [ "${_MS_ON:-0}" -eq 1 ]; then _MS_BREATH="$cur_f"; _ms_repaint_index "$cur_idx" || true; elif [ "${_menu_item_row[$cur_idx]:-0}" -ge 1 ] && [ "${_menu_item_row[$cur_idx]}" -le "$_TERM_LINES" ]; then local o_key="" o_label="" o_extra="" sel_breath=""; IFS='|' read -r o_key o_label o_extra <<< "${_opts_ref[$cur_idx]}"; highlight_menu_line "$o_key" "$o_label" "$o_extra" "${selectable_map[$cur_idx]:-0}" sel_breath "$box_w" "$cur_f"; printf '\033[?25l\033[%s;1H%b\r\033[?25l' "${_menu_item_row[$cur_idx]}" "$sel_breath"; fi; fi; elif [ "$_IS_BREATHING" -eq 1 ]; then _IS_BREATHING=0; _BREATH_STEP=0; _BREATH_TICK_DIV=0; if [ "${_MS_ON:-0}" -eq 1 ]; then _MS_BREATH=100; _ms_repaint_index "$cur_idx" || true; elif [ "${_menu_item_row[$cur_idx]:-0}" -ge 1 ] && [ "${_menu_item_row[$cur_idx]}" -le "$_TERM_LINES" ]; then local o_key="" o_label="" o_extra="" sel_restored=""; IFS='|' read -r o_key o_label o_extra <<< "${_opts_ref[$cur_idx]}"; highlight_menu_line "$o_key" "$o_label" "$o_extra" "${selectable_map[$cur_idx]:-0}" sel_restored "$box_w" 100; printf '\033[?25l\033[%s;1H%b\r\033[?25l' "${_menu_item_row[$cur_idx]}" "$sel_restored"; fi; fi; continue ;; CHAR:/) if [ "$search_mode" -eq 1 ]; then search_query+="/"; _find_menu_search_match "$search_query" 0 1; else search_mode=1; search_query=""; typed_buffer=""; fi; _MENU_FRAME_FRESH=0; continue ;; SPACE) if [ "$search_mode" -eq 1 ]; then search_query+=" "; _find_menu_search_match "$search_query" 0 1; _MENU_FRAME_FRESH=0; continue; fi; toggle_mp_audio_player; _MENU_FRAME_FRESH=0; continue ;; CHAR:m|CHAR:M) if [ "$search_mode" -eq 1 ]; then search_query+="${key_action#CHAR:}"; _find_menu_search_match "$search_query" 0 1; _MENU_FRAME_FRESH=0; continue; fi; _mp_key_m; _MENU_FRAME_FRESH=0; continue ;; CHAR:l|CHAR:L) if [ "$search_mode" -eq 1 ]; then search_query+="${key_action#CHAR:}"; _find_menu_search_match "$search_query" 0 1; _MENU_FRAME_FRESH=0; continue; fi; launch_mp_audio_player_liquid_glass >/dev/null 2>&1; _MENU_FRAME_FRESH=0; continue ;; CHAR:z|CHAR:Z) if [ "$search_mode" -eq 1 ]; then search_query+="${key_action#CHAR:}"; _find_menu_search_match "$search_query" 0 1; _MENU_FRAME_FRESH=0; continue; fi; launch_mp_liquid_visualizer >/dev/null 2>&1; _MENU_FRAME_FRESH=0; continue ;; CHAR:v|CHAR:V) if [ "$search_mode" -eq 1 ]; then search_query+="${key_action#CHAR:}"; _find_menu_search_match "$search_query" 0 1; _MENU_FRAME_FRESH=0; continue; fi; _toggle_mp_gui_visualizer; _MENU_FRAME_FRESH=0; continue ;;
CHAR:A) if [ "$search_mode" -eq 1 ]; then search_query+="A"; _find_menu_search_match "$search_query" 0 1; _MENU_FRAME_FRESH=0; continue; fi; if [ "${_NAV_WIN_CON:-0}" -eq 1 ] && _nav_just_arrowed; then continue; fi; if ! mp_harmony_agent_installed; then cleanup_submenu_screen; clear; mp_harmony_menu_gate; _MENU_CURSOR_LOCK=1; _start_win_cursor_hider; printf '\033[?25l\033[?12l\033[?7l'; typed_buffer=""; _last_menu_frame=""; _MENU_FRAME_FRESH=0; last_term_lines=0; continue; fi; cleanup_submenu_screen; launch_mp_harmony_from_menu; _MENU_CURSOR_LOCK=1; _start_win_cursor_hider; printf '\033[?25l\033[?12l\033[?7l'; clear; typed_buffer=""; _last_menu_frame=""; _MENU_FRAME_FRESH=0; last_term_lines=0; continue ;;
CHAR:g|CHAR:G) if [ "$search_mode" -eq 1 ]; then search_query+="${key_action#CHAR:}"; _find_menu_search_match "$search_query" 0 1; _MENU_FRAME_FRESH=0; continue; fi; launch_mp_gui_from_menu; _last_menu_frame=""; _MENU_FRAME_FRESH=0; continue ;;
CHAR:h|CHAR:H) if [ "$search_mode" -eq 1 ]; then search_query+="${key_action#CHAR:}"; _find_menu_search_match "$search_query" 0 1; _MENU_FRAME_FRESH=0; continue; fi; toggle_hidden_mode; typed_buffer=""; _last_menu_frame=""; _MENU_FRAME_FRESH=0; continue ;;
CHAR:K) if [ "$search_mode" -eq 1 ]; then search_query+="K"; _find_menu_search_match "$search_query" 0 1; _MENU_FRAME_FRESH=0; continue; fi; mp_stop_audio_players; _CACHED_PLAYER_CHECK_TIME=0; _CACHED_PLAYER_ACTIVE_RES=1; MP_PLAYER_RUNNING=0; MP_PLAYER_STATE="stopped"; typed_buffer=""; _last_menu_frame=""; _MENU_FRAME_FRESH=0; continue ;;
CHAR:n|CHAR:N|CHAR:\>|CHAR:\])
if [ "$search_mode" -eq 1 ]; then search_query+="${key_action#CHAR:}"; _find_menu_search_match "$search_query" 0 1; _MENU_FRAME_FRESH=0; continue; fi; local mp_py="$SCRIPT_DIR/scripts/MP_Audio_Player.py"; [ ! -f "$mp_py" ] && mp_py="$SCRIPT_DIR/MP_Audio_Player.py"; [ -f "$mp_py" ] && "${MP_PY_BIN:-python3}" "$mp_py" --next &>/dev/null &
;;
CHAR:\<|CHAR:\[)
if [ "$search_mode" -eq 1 ]; then search_query+="${key_action#CHAR:}"; _find_menu_search_match "$search_query" 0 1; _MENU_FRAME_FRESH=0; continue; fi; local mp_py="$SCRIPT_DIR/scripts/MP_Audio_Player.py"; [ ! -f "$mp_py" ] && mp_py="$SCRIPT_DIR/MP_Audio_Player.py"; [ -f "$mp_py" ] && "${MP_PY_BIN:-python3}" "$mp_py" --prev &>/dev/null &
;;
CHAR:+|CHAR:=)
if [ "$search_mode" -eq 1 ]; then search_query+="${key_action#CHAR:}"; _find_menu_search_match "$search_query" 0 1; _MENU_FRAME_FRESH=0; continue; fi; local mp_py="$SCRIPT_DIR/scripts/MP_Audio_Player.py"; [ ! -f "$mp_py" ] && mp_py="$SCRIPT_DIR/MP_Audio_Player.py"; [ -f "$mp_py" ] && "${MP_PY_BIN:-python3}" "$mp_py" --pitch-up &>/dev/null &
;; CHAR:-|CHAR:_) if [ "$search_mode" -eq 1 ]; then search_query+="${key_action#CHAR:}"; _find_menu_search_match "$search_query" 0 1; _MENU_FRAME_FRESH=0; continue; fi; local mp_py="$SCRIPT_DIR/scripts/MP_Audio_Player.py"; [ ! -f "$mp_py" ] && mp_py="$SCRIPT_DIR/MP_Audio_Player.py"; [ -f "$mp_py" ] && "${MP_PY_BIN:-python3}" "$mp_py" --pitch-down &>/dev/null &
;; CHAR:0) if [ "$search_mode" -eq 1 ]; then search_query+="0"; _find_menu_search_match "$search_query" 0 1; _MENU_FRAME_FRESH=0; continue; fi; local has_exact_0=0; for opt_entry in "${_opts_ref[@]}"; do IFS='|' read -r o_key _ _ <<< "$opt_entry"; if [ "$o_key" = "0" ]; then has_exact_0=1; break; fi; done; if [ "$has_exact_0" -eq 1 ]; then cleanup_submenu_screen; clear; REPLY="0"; return 0; fi; local mp_py="$SCRIPT_DIR/scripts/MP_Audio_Player.py"; [ ! -f "$mp_py" ] && mp_py="$SCRIPT_DIR/MP_Audio_Player.py"; [ -f "$mp_py" ] && "${MP_PY_BIN:-python3}" "$mp_py" --pitch-reset &>/dev/null &
;; TAB) _menu_jump_section 1; _MENU_FRAME_FRESH=0 ;; BACKTAB) _menu_jump_section -1; _MENU_FRAME_FRESH=0 ;; CHAR:.) if [ "$search_mode" -eq 1 ]; then search_query+="."; _find_menu_search_match "$search_query" 0 1; _MENU_FRAME_FRESH=0; continue; fi; if [ -z "${menu_title:-}" ]; then cleanup_submenu_screen; clear; REPLY="."; return 0; fi; typed_buffer="."; _MENU_FRAME_FRESH=0; continue ;; UP) if [ "$search_mode" -eq 1 ] && [ -n "$search_query" ]; then _find_menu_search_match "$search_query" $(( (cur_idx - 1 + total_opts) % total_opts )) -1; _MENU_FRAME_FRESH=0; continue; fi; local old_idx="$cur_idx"; local hops=0; while [ "$hops" -lt "$total_opts" ]; do cur_idx=$(( (cur_idx - 1 + total_opts) % total_opts )); IFS='|' read -r k_chk _ _ <<< "${_opts_ref[$cur_idx]}"; [ "$k_chk" != "SECTION" ] && [ "$k_chk" != "SEP" ] && break; ((hops++)); done; typed_buffer=""; if [ "$old_idx" -ne "$cur_idx" ] && _menu_fast_paint_selection "$old_idx"; then _MENU_FRAME_FRESH=1; fi; _ARROW_HOLD=1; _NAV_ARROW_AT="${EPOCHREALTIME:-0}"; ;; PAGE_UP) local hops=0; local target_step=$(( max_visible > 5 ? max_visible - 2 : 5 )); while [ "$hops" -lt "$target_step" ]; do cur_idx=$(( (cur_idx - 1 + total_opts) % total_opts )); IFS='|' read -r k_chk _ _ <<< "${_opts_ref[$cur_idx]}"; if [ "$k_chk" != "SECTION" ] && [ "$k_chk" != "SEP" ]; then ((hops++)); fi; done; typed_buffer=""; ;; DOWN) if [ "$search_mode" -eq 1 ] && [ -n "$search_query" ]; then _find_menu_search_match "$search_query" $(( (cur_idx + 1) % total_opts )) 1; _MENU_FRAME_FRESH=0; continue; fi; local old_idx="$cur_idx"; local hops=0; while [ "$hops" -lt "$total_opts" ]; do cur_idx=$(( (cur_idx + 1) % total_opts )); IFS='|' read -r k_chk _ _ <<< "${_opts_ref[$cur_idx]}"; [ "$k_chk" != "SECTION" ] && [ "$k_chk" != "SEP" ] && break; ((hops++)); done; typed_buffer=""; if [ "$old_idx" -ne "$cur_idx" ] && _menu_fast_paint_selection "$old_idx"; then _MENU_FRAME_FRESH=1; fi; _ARROW_HOLD=1; _NAV_ARROW_AT="${EPOCHREALTIME:-0}"; ;; PAGE_DOWN) local hops=0; local target_step=$(( max_visible > 5 ? max_visible - 2 : 5 )); while [ "$hops" -lt "$target_step" ]; do cur_idx=$(( (cur_idx + 1) % total_opts )); IFS='|' read -r k_chk _ _ <<< "${_opts_ref[$cur_idx]}"; if [ "$k_chk" != "SECTION" ] && [ "$k_chk" != "SEP" ]; then ((hops++)); fi; done; typed_buffer=""; ;; HOME) cur_idx=0; while [ "$cur_idx" -lt "$total_opts" ]; do IFS='|' read -r k_chk _ _ <<< "${_opts_ref[$cur_idx]}"; [ "$k_chk" != "SECTION" ] && [ "$k_chk" != "SEP" ] && break; ((cur_idx++)); done; typed_buffer="" ;; END) cur_idx=$(( total_opts - 1 )); while [ "$cur_idx" -ge 0 ]; do IFS='|' read -r k_chk _ _ <<< "${_opts_ref[$cur_idx]}"; [ "$k_chk" != "SECTION" ] && [ "$k_chk" != "SEP" ] && break; ((cur_idx--)); done; typed_buffer=""; ;; ENTER) cleanup_submenu_screen; clear; if [ "$search_mode" -eq 1 ] || [ -n "$search_query" ]; then IFS='|' read -r sel_key _ _ <<< "${_opts_ref[$cur_idx]}"; REPLY="$sel_key"; elif [ -n "$typed_buffer" ]; then REPLY="$typed_buffer"; else IFS='|' read -r sel_key _ _ <<< "${_opts_ref[$cur_idx]}"; REPLY="$sel_key"; fi; return 0 ;; ESC) if [ "$search_mode" -eq 1 ] || [ -n "$search_query" ]; then search_mode=0; search_query=""; _MENU_FRAME_FRESH=0; continue; fi; cleanup_submenu_screen; clear; REPLY="ESC"; return 0 ;; BACKSPACE) if [ "$search_mode" -eq 1 ]; then search_query="${search_query%?}"; if [ -n "$search_query" ]; then _find_menu_search_match "$search_query" 0 1; fi; _MENU_FRAME_FRESH=0; continue; fi; typed_buffer="${typed_buffer%?}"; ;; CHAR:*) local ch="${key_action#CHAR:}"; if [ "$search_mode" -eq 1 ]; then search_query+="$ch"; _find_menu_search_match "$search_query" 0 1; _MENU_FRAME_FRESH=0; continue; fi; if [ "$ch" = "c" ] || [ "$ch" = "C" ]; then local has_exact_c=0; for opt_entry in "${_opts_ref[@]}"; do IFS='|' read -r o_key _ _ <<< "$opt_entry"; if [ "$o_key" = "c" ] || [ "$o_key" = "C" ]; then has_exact_c=1; break; fi; done; if [ "$has_exact_c" -eq 0 ]; then cycle_menu_theme; typed_buffer=""; last_term_lines=0; _last_menu_frame=""; _MENU_FRAME_FRESH=0; continue; fi; fi; if [ "${_NAV_WIN_CON:-0}" -eq 1 ] && [[ "$ch" == "A" || "$ch" == "B" ]] && _nav_just_arrowed; then continue; fi; if [ -z "$typed_buffer" ] && { [ "$ch" = "b" ] || [ "$ch" = "B" ]; }; then local has_exact_b=0; for opt_entry in "${_opts_ref[@]}"; do IFS='|' read -r o_key _ _ <<< "$opt_entry"; if [ "$o_key" = "b" ] || [ "$o_key" = "B" ]; then has_exact_b=1; break; fi; done; if [ "$has_exact_b" -eq 0 ]; then cleanup_submenu_screen; enter_manager_bash_terminal; _MENU_CURSOR_LOCK=1; _start_win_cursor_hider; _nav_mouse_enable; _CLI_THEME_BG_HEX=""; _apply_cli_theme_background; _nav_mouse_apply; printf '\033[?25l\033[?12l\033[?7l'; typed_buffer=""; _last_menu_frame=""; _MENU_FRAME_FRESH=0; last_term_lines=0; continue; fi; fi; if [ -z "$typed_buffer" ] && ([ "$ch" = "p" ] || [ "$ch" = "P" ]); then local has_exact_p=0; for opt_entry in "${_opts_ref[@]}"; do IFS='|' read -r o_key _ _ <<< "$opt_entry"; if [ "$o_key" = "p" ] || [ "$o_key" = "P" ]; then has_exact_p=1; break; fi; done; if [ "$has_exact_p" -eq 0 ]; then cleanup_submenu_screen; manage_mp_audio_player; _MENU_CURSOR_LOCK=1; _start_win_cursor_hider; _CLI_THEME_BG_HEX=""; _CLI_ALT_SCREEN=0; _apply_cli_theme_background; printf '\033[?25l\033[?12l\033[?7l'; clear; continue; fi; fi; if [ -z "$typed_buffer" ] && ([ "$ch" = "f" ] || [ "$ch" = "F" ]) && [ "${MP_PLAYER_ACTIVE:-0}" -eq 1 ]; then local has_exact_f=0; for opt_entry in "${_opts_ref[@]}"; do IFS='|' read -r o_key _ _ <<< "$opt_entry"; if [ "$o_key" = "f" ] || [ "$o_key" = "F" ]; then has_exact_f=1; break; fi; done; if [ "$has_exact_f" -eq 0 ]; then local mp_py="$SCRIPT_DIR/scripts/MP_Audio_Player.py"; [ ! -f "$mp_py" ] && mp_py="$SCRIPT_DIR/MP_Audio_Player.py"; [ -f "$mp_py" ] && "${MP_PY_BIN:-python3}" "$mp_py" --open-file-manager &>/dev/null &
continue; fi; fi; if [ -z "$typed_buffer" ] && ([ "$ch" = "x" ] || [ "$ch" = "X" ]); then local has_exact_x=0; for opt_entry in "${_opts_ref[@]}"; do IFS='|' read -r o_key _ _ <<< "$opt_entry"; if [ "$o_key" = "x" ] || [ "$o_key" = "X" ]; then has_exact_x=1; break; fi; done; if [ "$has_exact_x" -eq 0 ]; then launch_mp_liquid_mixer --quiet; _MENU_FRAME_FRESH=0; continue; fi; fi; if [ -z "$typed_buffer" ] && ([ "$ch" = "w" ] || [ "$ch" = "W" ]) && [ "${MP_GUI_SESSION:-0}" = "1" ]; then local has_exact_w=0; for opt_entry in "${_opts_ref[@]}"; do IFS='|' read -r o_key _ _ <<< "$opt_entry"; if [ "$o_key" = "w" ] || [ "$o_key" = "W" ]; then has_exact_w=1; break; fi; done; if [ "$has_exact_w" -eq 0 ]; then mp_black_glass_open; _MENU_FRAME_FRESH=0; continue; fi; fi; typed_buffer+="$ch"; local m_idx=0; for opt_entry in "${_opts_ref[@]}"; do IFS='|' read -r o_key _ _ <<< "$opt_entry"; if [ "$o_key" = "$typed_buffer" ] || [ "${o_key,,}" = "${typed_buffer,,}" ]; then cur_idx=$m_idx; break; fi; ((m_idx++)); done; if [ "$typed_buffer" = "q" ] || [ "$typed_buffer" = "Q" ]; then cleanup_submenu_screen; clear; REPLY="$typed_buffer"; return 0; fi ;; esac; done
}
load_theme() {
local theme_file="$HOME/.config/mix-manager/theme" saved_theme=""
if [ -f "$theme_file" ]; then
    saved_theme="$(tr -d ' \t\n\r' < "$theme_file" 2>/dev/null)"
fi
[ -n "$saved_theme" ] || saved_theme="dynamic_rainbow_liquid_glass"
set_theme_colors "$saved_theme"
# Nothing has to be re-applied on the first menu tick: this is the value that
# is already on screen, and the stamp in the same moment keeps the watcher
# quiet until the file actually changes.
_LAST_THEME_APPLIED="$saved_theme"
_LAST_THEME_STAMP="$(_theme_file_stamp)"
# The Sensorium Interface walk is a wall-clock cycle shared by this menu, MP Gui and the
# Liquid Player. If the marker is missing, publish it once; if it exists, map
# the elapsed wall time onto this shell's SECONDS clock so the CLI resumes the
# same stop the glass windows are painting.
if [ "${CURRENT_THEME:-}" = "sensorium_reimagined" ]; then
    local _epoch_file="$HOME/.config/mix-manager/sensorium_epoch"
    local _epoch_wall="" _now_wall=""
    _now_wall="${EPOCHSECONDS:-$(date +%s)}"
    _epoch_wall="$(tr -d ' \t\r\n' < "$_epoch_file" 2>/dev/null || true)"
    _epoch_wall="${_epoch_wall%%.*}"
    if [[ "$_epoch_wall" =~ ^[0-9]+$ ]]; then
        _SENSORIUM_EPOCH=$(( ${SECONDS:-0} - (_now_wall - _epoch_wall) ))
    else
        mkdir -p "$HOME/.config/mix-manager" 2>/dev/null || true
        printf '%s\n' "$_now_wall" > "$_epoch_file" 2>/dev/null || true
        _SENSORIUM_EPOCH="${SECONDS:-0}"
    fi
    _SENSORIUM_SLOT=""
fi
# Konsole's scheme switch is what actually tints its pane, so the user's own
# default scheme is put back first. Then, on a plain launch, the saved theme
# pane is painted immediately.
#
# A flagged call does not touch the terminal at all. -v/--version, --update,
# --beszel-status and the rest print a few lines and exit, so repainting the
# window with Blood Moon (or any theme) before the version line is the flash
# that made `./scripts/Mix_Archive_Manager.sh -v` tint the console. Those runs leave the
# pane exactly as the user's shell left it. A flagged call that really loads a
# menu paints at menu time through _paint_theme_background_on_load().
if [ "${_MP_CLI_ARGS_PRESENT:-0}" != "1" ]; then
    # The face is switched before the theme scheme. setProfile reloads the
    # session profile, which would put the user's colours back on top of a
    # theme that had already been painted.
    declare -F _apply_cli_monospace_font >/dev/null 2>&1 && _apply_cli_monospace_font || true
    # Konsole's scheme reset clears OSC 11. Paint the theme pane after that.
    _ensure_konsole_default_scheme
    _CLI_THEME_BG_LOADED=1
    _apply_cli_theme_background
fi
}
# Called the first time an interactive menu is drawn, whichever flag (if any)
# led there. Plain launches already painted in load_theme(); this exists so a
# flagged menu invocation is themed at load time instead of at parse time.
_paint_theme_background_on_load() {
[ "${_CLI_THEME_BG_LOADED:-0}" = "1" ] && return 0
_CLI_THEME_BG_LOADED=1
[ "${MP_LIQUID_GLASS:-0}" = "1" ] && return 0
[ "${MP_GUI_SESSION:-0}" = "1" ] && return 0
# A piped run has no pane to paint; the OSC 50 scheme reset would end up in
# the captured output, so only a real terminal is touched.
[ -t 1 ] || return 0
# The face is switched before the theme scheme. setProfile reloads the
# session profile, which would put the user's colours back on top of a
# theme that had already been painted.
declare -F _apply_cli_monospace_font >/dev/null 2>&1 && _apply_cli_monospace_font || true
# Konsole's scheme reset clears OSC 11. Paint the theme pane after that.
_ensure_konsole_default_scheme
_apply_cli_theme_background
}
_konsole_default_scheme_name() {
    local def_prof="" def_scheme=""
    if [ -f "$HOME/.config/konsolerc" ]; then
        def_prof=$(grep -E "^DefaultProfile=" "$HOME/.config/konsolerc" 2>/dev/null | cut -d= -f2 | tr -d ' \r\n')
    fi
    if [ -n "$def_prof" ] && [ -f "$HOME/.local/share/konsole/$def_prof" ]; then
        def_scheme=$(grep -E "^ColorScheme=" "$HOME/.local/share/konsole/$def_prof" 2>/dev/null | cut -d= -f2 | tr -d ' \r\n')
    fi
    printf '%s' "${def_scheme:-WhiteOnBlack}"
}
_ensure_konsole_default_scheme() {
if [ -n "$KONSOLE_VERSION" ] || [ -n "$KONSOLE_DBUS_SERVICE" ]; then
    local def_scheme=""
    def_scheme="$(_konsole_default_scheme_name)"
    printf '\033]50;ColorScheme=%s\a\033]111\007\033]110\007' "${def_scheme:-WhiteOnBlack}" 2>/dev/null || true
fi
}
# Konsole ignores OSC 11 in the versions MP Mix Manager ships against, so its
# pane stayed black however many times the manager painted it. Konsole does
# honour its own OSC 50 colour-scheme switch. Generate one scheme per theme,
# derived from the user's default scheme so the ANSI palette is preserved, and
# switch to it. The scheme is removed/left in ~/.local/share/konsole and the
# default scheme is restored on exit.
_apply_konsole_theme_scheme() {
    [ -n "${KONSOLE_VERSION:-}${KONSOLE_DBUS_SERVICE:-}" ] || return 0
    [ -t 1 ] || return 0
    local id="${_menu_id:-${CURRENT_THEME:-dreamworlds_ultra}}"
    local r="${THEME_BG_R:-}" g="${THEME_BG_G:-}" b="${THEME_BG_B:-}"
    local fr="${THEME_FG_R:-226}" fg="${THEME_FG_G:-230}" fb="${THEME_FG_B:-238}"
    [[ "$r" =~ ^[0-9]+$ && "$g" =~ ^[0-9]+$ && "$b" =~ ^[0-9]+$ ]] || return 0
    local dir="$HOME/.local/share/konsole"
    mkdir -p "$dir" 2>/dev/null || return 0
    local name="MP_Theme_${id//[^A-Za-z0-9_]/_}"
    local dest="$dir/${name}.colorscheme"
    local base="$dir/$(_konsole_default_scheme_name).colorscheme"
    [ -f "$base" ] || base="$dir/WhiteOnBlack.colorscheme"
    [ -f "$base" ] || base="$dir/Breeze.colorscheme"
    [ -f "$base" ] || return 0
    local marker="# MP-THEME-BG: ${r},${g},${b} FG: ${fr},${fg},${fb}"
    if [ ! -f "$dest" ] || [ "$(head -n 1 "$dest" 2>/dev/null)" != "$marker" ]; then
        {
            printf '%s\n' "$marker"
            awk -v bg="${r},${g},${b}" -v fg="${fr},${fg},${fb}" -v desc="MP Theme ${id}" '
                BEGIN { sec = "" }
                /^\[/ { sec = $0; gsub(/[\[\]]/, "", sec) }
                sec == "Background"        && /^Color=/ { print "Color=" bg; next }
                sec == "BackgroundFaint"   && /^Color=/ { print "Color=" bg; next }
                sec == "BackgroundIntense" && /^Color=/ { print "Color=" bg; next }
                sec == "Foreground"        && /^Color=/ { print "Color=" fg; next }
                sec == "General"           && /^Description=/ { print "Description=" desc; next }
                { print }
            ' "$base"
        } > "$dest" 2>/dev/null || return 0
    fi
    printf '\033]50;ColorScheme=%s\a\033]50;ColorScheme=%s\033\\' "$name" "$name" 2>/dev/null || true
}
_restore_konsole_theme_scheme() {
    [ -n "${KONSOLE_VERSION:-}${KONSOLE_DBUS_SERVICE:-}" ] || return 0
    [ -t 1 ] || return 0
    local def_scheme=""
    def_scheme="$(_konsole_default_scheme_name)"
    printf '\033]50;ColorScheme=%s\a' "${def_scheme:-WhiteOnBlack}" 2>/dev/null || true
}
# The CLI is a Konsole window. Its shipped face is Monospace. The desktop
# launchers start the MP_Mix_Manager profile directly. A manager started
# inside a Konsole that already has that profile loaded asks the session to
# switch, and puts the previous profile back on the way out so the user's
# shell is not left on the manager face. MP Gui and MP Liquid Player draw
# with their own VTE font and are left alone. The point size stays the size
# already in the user's default Konsole profile.
_apply_cli_monospace_font() {
    [ "${MP_LIQUID_GLASS:-0}" = "1" ] && return 0
    [ "${MP_GUI_SESSION:-0}" = "1" ] && return 0
    [ -t 1 ] || return 0
    [ -n "${KONSOLE_DBUS_SERVICE:-}${KONSOLE_VERSION:-}" ] || return 0
    local lib="${SCRIPT_DIR:-}/scripts/mp_cli_font.sh"
    [ -f "$lib" ] || return 0
    # shellcheck disable=SC1090
    . "$lib"
    mp_ensure_cli_font_profile || return 0
    [ -n "${KONSOLE_DBUS_SERVICE:-}" ] || return 0
    [ -n "${KONSOLE_DBUS_SESSION:-}" ] || return 0
    local qdbus_bin="" cur=""
    if command -v qdbus-qt6 >/dev/null 2>&1; then
        qdbus_bin="qdbus-qt6"
    elif command -v qdbus >/dev/null 2>&1; then
        qdbus_bin="qdbus"
    else
        return 0
    fi
    cur="$("$qdbus_bin" "$KONSOLE_DBUS_SERVICE" "$KONSOLE_DBUS_SESSION" org.kde.konsole.Session.profile 2>/dev/null | tr -d ' \r\n')"
    [ "$cur" = "MP_Mix_Manager" ] && return 0
    [ -n "$cur" ] && _CLI_FONT_PROFILE_PREV="$cur"
    "$qdbus_bin" "$KONSOLE_DBUS_SERVICE" "$KONSOLE_DBUS_SESSION" org.kde.konsole.Session.setProfile "MP_Mix_Manager" >/dev/null 2>&1 || true
}
_restore_cli_monospace_font() {
    [ -n "${_CLI_FONT_PROFILE_PREV:-}" ] || return 0
    [ -n "${KONSOLE_DBUS_SERVICE:-}" ] || return 0
    [ -n "${KONSOLE_DBUS_SESSION:-}" ] || return 0
    local qdbus_bin="" prev="${_CLI_FONT_PROFILE_PREV}"
    _CLI_FONT_PROFILE_PREV=""
    if command -v qdbus-qt6 >/dev/null 2>&1; then
        qdbus_bin="qdbus-qt6"
    elif command -v qdbus >/dev/null 2>&1; then
        qdbus_bin="qdbus"
    else
        return 0
    fi
    "$qdbus_bin" "$KONSOLE_DBUS_SERVICE" "$KONSOLE_DBUS_SESSION" org.kde.konsole.Session.setProfile "$prev" >/dev/null 2>&1 || true
}
# MP Gui and MP Liquid Player share ~/.config/mix-manager/theme. Pressing C in
# either window rewrites it, and the other window has to follow without a
# restart. _theme_file_stamp checksums the file: mtime alone is not enough
# because two theme names of equal length written in the same second (for
# example dreamworlds_ultra and cosmic_supernova) share both size and mtime.
# cksum is one short POSIX process on a one-line file, run once per menu tick.
_theme_file_stamp() {
local _tf="$HOME/.config/mix-manager/theme"
[ -f "$_tf" ] || { printf '%s' ""; return 0; }
cksum < "$_tf" 2>/dev/null || printf '%s' ""
}
_theme_file_name() {
local _tf="$HOME/.config/mix-manager/theme"
[ -f "$_tf" ] && tr -d ' \t\n\r' < "$_tf" 2>/dev/null || printf '%s' ""
}
# The header, performance and stats caches store finished lines with the ANSI
# colours already expanded, so every one of them is wrong the moment the
# palette changes. Without this a theme switch repainted the menu chrome and
# left the banner above it in the previous theme until a refresh worker ran
# (30 s cache lock, 60 s spawn gate). Drop the files, blank the in-memory
# copies so the next frame is drawn in the new palette, and pull the refresh
# forward instead of waiting for the gate.
_invalidate_theme_caches() {
_CACHED_STATS_CORE=""; _CACHED_CLOUD_STATUS=""; _CACHED_WEATHER_DISPLAY=""
_CACHED_PLANETS_DISPLAY=""; _CACHED_AUDIO_IFACE_DISPLAY=""; _CACHED_ALARM_CLOCK_STATUS=""
_CACHED_OS_BADGE=""; _CACHED_OS_UPDATE_STATUS=""; _CACHED_TOP_5_BADGE=""
_CACHED_NOW_PLAYING=""; _CACHED_PERF_DISPLAY=""
# _CACHED_INTERNET_STATUS is a plain "online"/"offline" string, so it needs no
# repaint. Everything else above is either colour-bearing or derived from it.
# The throttles go to zero so the next tick re-probes instead of serving a
# cache that is now empty.
_LAST_STATS_CHECK=0; _LAST_CLOUD_CHECK=0; _LAST_WEATHER_CHECK=0; _LAST_PLANETS_CHECK=0
_LAST_AUDIO_IFACE_CHECK=0; _LAST_OS_UPDATE_CHECK=0; _LAST_INTERNET_CHECK=0
_LAST_ALARM_STATUS_CHECK=0; _LAST_TOP_5_CHECK=0; _LAST_PERF_CHECK=0; _LAST_HDR_REFRESH_SPAWN=0
local _d="$HOME/.config/mix-manager"
rm -f "$_d/header_cache.env" "$_d/perf_display.cache" "$_d/perf_display.stamp" \
      "$_d/.header_refresh_stamp" 2>/dev/null || true
}
sync_theme_from_file() {
# _LAST_THEME_APPLIED remembers the file value already on screen. The
# signature compares the palette that actually got painted (not the raw name),
# so an alias the other window wrote (dracula vs dreamworlds_neon) cannot cause
# a repaint on every tick while a real change always lands.
local _saved _before="${MENU_NUM:-}|${MENU_INK:-}|${SEL_BAR:-}|${THEME_BG_R:-},${THEME_BG_G:-},${THEME_BG_B:-}"
_saved="$(_theme_file_name)"
[ -n "$_saved" ] || return 1
[ "$_saved" = "${_LAST_THEME_APPLIED:-}" ] && return 1
_LAST_THEME_APPLIED="$_saved"
set_theme_colors "$_saved"
[ "$_before" = "${MENU_NUM:-}|${MENU_INK:-}|${SEL_BAR:-}|${THEME_BG_R:-},${THEME_BG_G:-},${THEME_BG_B:-}" ] && return 1
# The caches were painted in the palette we just left, so they have to go
# here too: this is the path a C press in MP Gui or the Liquid Player takes.
declare -F _invalidate_theme_caches >/dev/null 2>&1 && _invalidate_theme_caches
_apply_cli_theme_background
return 0
}
# OSC 11 is the common background control. Windows Terminal, iTerm, xterm,
# VTE, Konsole, and kitty honour it. Terminal.app does not, so macOS Terminal
# gets an AppleScript colour. Classic conhost ignores OSC 11, so that host
# recolours palette slot 0. Liquid glass and MP Gui paint their own pane.
_cli_theme_is_windows() {
    [ "${OS_TYPE:-}" = "windows" ] && return 0
    [[ "${UNAME_S:-$(uname -s 2>/dev/null)}" =~ (MINGW|MSYS|CYGWIN) ]]
}
_apply_windows_console_background() {
    _cli_theme_is_windows || return 0
    local _force="${5:-0}"
    # Windows Terminal already applied OSC 11. mintty does too. The glass
    # colour-key path passes force=1: it must write the palette slot even
    # under Windows Terminal, because the host punches that exact RGB out.
    if [ "$_force" != "1" ]; then
        [ -n "${WT_SESSION:-}" ] && return 0
        [ "${TERM_PROGRAM:-}" = "mintty" ] && return 0
    fi
    # The console palette is recoloured by a short Python helper. On Windows
    # 10 a bare `python3` is the Microsoft Store alias in WindowsApps: it is
    # not an interpreter, exits non-zero and prints "Python was not found".
    # The old guard only asked whether *a* python3 existed on PATH, which the
    # stub always satisfies, so the helper never ran, the exit status was
    # discarded by `|| return 0`, and every theme painted the same console
    # background. MP_PY_BIN is the interpreter the rest of the manager uses.
    local py="${MP_PY_BIN:-}"
    if [ -z "$py" ]; then
        py="$(mp_python_bin 2>/dev/null || true)"
    fi
    case "$py" in
        ''|*[Ww]indows[Aa]pps*)
            # No real interpreter was resolved yet. load_theme() runs before
            # the manager's own resolver block, so source the shared resolver
            # here on first use and ask it once.
            if ! declare -F resolve_mp_python >/dev/null 2>&1; then
                local resolver="${SCRIPT_DIR:-}/scripts/resolve_mp_python.sh"
                if [ -f "$resolver" ]; then
                    # shellcheck disable=SC1090
                    source "$resolver" >/dev/null 2>&1 || true
                fi
            fi
            if declare -F resolve_mp_python >/dev/null 2>&1; then
                py="$(resolve_mp_python 2>/dev/null | tail -n 1)"
                py="${py//$'\r'/}"
            fi
            ;;
    esac
    case "$py" in
        ''|*[Ww]indows[Aa]pps*)
            command -v python3 >/dev/null 2>&1 || return 0
            py="python3"
            ;;
    esac
    [ -n "$py" ] || return 0
    local r="$1" g="$2" b="$3" mode="${4:-set}" out=""
    # The helper must not be called inside $(...): that hands the child a
    # pipe for stdout, and the console palette write then has no console to
    # talk to. Run it directly and read the slot/orig reply from a temp file.
    local _WIN_BG_OUT=""
    if [ "${OS_TYPE:-}" = "windows" ] || _cli_theme_is_windows; then
        _WIN_BG_OUT="${TMPDIR:-${TEMP:-/tmp}}/mp_bg_$$.out"
        rm -f "$_WIN_BG_OUT" 2>/dev/null || true
    fi
    MP_BG_R="$r" MP_BG_G="$g" MP_BG_B="$b" MP_BG_MODE="$mode" \
        MP_BG_SLOT="${_WIN_CONSOLE_BG_SLOT:-}" MP_BG_ORIG="${_WIN_CONSOLE_BG_ORIG:-}" \
        MP_BG_OUT="$_WIN_BG_OUT" \
        "$py" -c '
import ctypes, os, sys
r = int(os.environ.get("MP_BG_R", "0"))
g = int(os.environ.get("MP_BG_G", "0"))
b = int(os.environ.get("MP_BG_B", "0"))
mode = os.environ.get("MP_BG_MODE", "set")
try:
    k = ctypes.windll.kernel32
except AttributeError:
    sys.exit(0)
k.GetStdHandle.restype = ctypes.c_void_p
k.GetConsoleScreenBufferInfoEx.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
k.GetConsoleScreenBufferInfoEx.restype = ctypes.c_int
k.SetConsoleScreenBufferInfoEx.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
k.SetConsoleScreenBufferInfoEx.restype = ctypes.c_int

class COORD(ctypes.Structure):
    _fields_ = [("X", ctypes.c_short), ("Y", ctypes.c_short)]

class SMALL_RECT(ctypes.Structure):
    _fields_ = [("Left", ctypes.c_short), ("Top", ctypes.c_short), ("Right", ctypes.c_short), ("Bottom", ctypes.c_short)]

class INFO(ctypes.Structure):
    _fields_ = [
        ("cbSize", ctypes.c_ulong),
        ("dwSize", COORD),
        ("dwCursorPosition", COORD),
        ("wAttributes", ctypes.c_ushort),
        ("srWindow", SMALL_RECT),
        ("dwMaximumWindowSize", COORD),
        ("wPopupAttributes", ctypes.c_ushort),
        ("bFullscreenSupported", ctypes.c_int),
        ("ColorTable", ctypes.c_ulong * 16),
    ]

# GetStdHandle(-11) is the console screen only when stdout is the console.
# The manager calls this inside $(...), and Git Bash/MSYS2 also hand the
# child a pipe, so the inherited handle is not a console: every call failed
# and every theme kept the terminal background unchanged. CONOUT$ is the real
# screen buffer whatever the shell did to stdout. windows_console_scroll.py
# opens it the same way for the same reason.
handle = 0
closed = False
try:
    from ctypes import wintypes
    k.CreateFileW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD,
                              ctypes.c_void_p, wintypes.DWORD, wintypes.DWORD,
                              wintypes.HANDLE]
    k.CreateFileW.restype = wintypes.HANDLE
    k.CloseHandle.argtypes = [wintypes.HANDLE]
    k.CloseHandle.restype = wintypes.BOOL
    handle = k.CreateFileW("CONOUT$", 0x80000000 | 0x40000000, 0x1 | 0x2,
                           None, 3, 0, None)
    if handle in (0, None, -1, 0xFFFFFFFF, 0xFFFFFFFFFFFFFFFF):
        handle = 0
    else:
        closed = True
except Exception:
    handle = 0
if not handle:
    handle = k.GetStdHandle(-11)
info = INFO()
info.cbSize = ctypes.sizeof(INFO)
ok = bool(handle) and bool(k.GetConsoleScreenBufferInfoEx(handle, ctypes.byref(info)))
if not ok:
    if closed:
        try:
            k.CloseHandle(handle)
        except Exception:
            pass
    sys.exit(0)
slot_env = os.environ.get("MP_BG_SLOT", "")
orig_env = os.environ.get("MP_BG_ORIG", "")
if slot_env.isdigit():
    slot = int(slot_env)
else:
    slot = (info.wAttributes >> 4) & 15
if orig_env.isdigit():
    orig = int(orig_env)
else:
    orig = int(info.ColorTable[slot])
if mode == "restore":
    info.ColorTable[slot] = orig & 0xFFFFFFFF
else:
    info.ColorTable[slot] = ((b & 255) << 16) | ((g & 255) << 8) | (r & 255)
# SetConsoleScreenBufferInfoEx treats the returned rect as inclusive and
# shrinks the window unless these two edges are pulled back in.
info.srWindow.Right = info.srWindow.Right - 1
info.srWindow.Bottom = info.srWindow.Bottom - 1
info.cbSize = ctypes.sizeof(INFO)
written = bool(k.SetConsoleScreenBufferInfoEx(handle, ctypes.byref(info)))
if closed:
    try:
        k.CloseHandle(handle)
    except Exception:
        pass
if written:
    # The caller reads this from a temp file: stdout may be a pipe here.
    out_path = os.environ.get("MP_BG_OUT", "")
    line = "%s %s\n" % (slot, orig)
    if out_path:
        try:
            with open(out_path, "w", encoding="utf-8") as fh:
                fh.write(line)
        except OSError:
            sys.stdout.write(line)
    else:
        sys.stdout.write(line)
' 2>/dev/null
    if [ -n "${_WIN_BG_OUT:-}" ] && [ -f "$_WIN_BG_OUT" ]; then
        out="$(cat "$_WIN_BG_OUT" 2>/dev/null)"
        rm -f "$_WIN_BG_OUT" 2>/dev/null || true
    fi
    if [ -n "$out" ]; then
        read -r _WIN_CONSOLE_BG_SLOT _WIN_CONSOLE_BG_ORIG <<< "$out"
    fi
}
_apply_macos_terminal_background() {
    [ "${OS_TYPE:-}" = "macos" ] || [[ "${UNAME_S:-$(uname -s 2>/dev/null)}" == Darwin* ]] || return 0
    [ "${TERM_PROGRAM:-}" = "Apple_Terminal" ] || return 0
    command -v osascript >/dev/null 2>&1 || return 0
    local r="$1" g="$2" b="$3" mode="${4:-set}" tty_dev=""
    tty_dev="$(tty 2>/dev/null || true)"
    if [ "$mode" = "set" ] && [ -z "${_MAC_TERM_BG_ORIG:-}" ]; then
        _MAC_TERM_BG_ORIG="$(osascript -e "tell application \"Terminal\"
set targetTTY to \"$tty_dev\"
repeat with w in windows
repeat with t in tabs of w
try
if tty of t is targetTTY then
return background color of t
end if
end try
end repeat
end repeat
return background color of selected tab of front window
end tell" 2>/dev/null || true)"
    fi
    if [ "$mode" = "restore" ]; then
        local saved="${_MAC_TERM_BG_ORIG//[^0-9,]/}"
        [ -n "$saved" ] || return 0
        osascript -e "tell application \"Terminal\"
set targetTTY to \"$tty_dev\"
set wanted to {$saved}
if targetTTY is \"\" then
set background color of selected tab of front window to wanted
return
end if
repeat with w in windows
repeat with t in tabs of w
try
if tty of t is targetTTY then
set background color of t to wanted
return
end if
end try
end repeat
end repeat
end tell" >/dev/null 2>&1 || true
        return 0
    fi
    local rr=$((r * 257)) gg=$((g * 257)) bb=$((b * 257))
    osascript -e "tell application \"Terminal\"
set targetTTY to \"$tty_dev\"
set wanted to {$rr, $gg, $bb}
if targetTTY is \"\" then
set background color of selected tab of front window to wanted
return
end if
repeat with w in windows
repeat with t in tabs of w
try
if tty of t is targetTTY then
set background color of t to wanted
return
end if
end try
end repeat
end repeat
end tell" >/dev/null 2>&1 || true
}
# Git bash swallows OSC 11 once it has printed ?1049h, so a C press left every
# pane in this window on the profile colour. Play DJ Mixes is native Python and
# writes the same bytes to CONOUT$, which Windows Terminal applies. Do that
# here. ?1049h goes out once: repeating it clears the screen.
_wt_theme_python() {
    local py="${MP_PY_BIN:-}"
    case "$py" in
        ''|*[Ww]indows[Aa]pps*) py="" ;;
    esac
    if [ -z "$py" ] && declare -F mp_python_bin >/dev/null 2>&1; then
        py="$(mp_python_bin 2>/dev/null || true)"
        case "$py" in
            ''|*[Ww]indows[Aa]pps*|python3) py="" ;;
        esac
    fi
    # load_theme() runs before MP_PY_BIN is assigned. The desktop shortcut's
    # first paint still has to reach CONOUT$, so use the venv directly.
    if [ -z "$py" ] && [ -n "${SCRIPT_DIR:-}" ] && [ -f "${SCRIPT_DIR}/venv/Scripts/python.exe" ]; then
        py="${SCRIPT_DIR}/venv/Scripts/python.exe"
    fi
    if [ -z "$py" ] && [ -n "${SCRIPT_DIR:-}" ] && [ -x "${SCRIPT_DIR}/venv/bin/python3" ]; then
        py="${SCRIPT_DIR}/venv/bin/python3"
    fi
    [ -n "$py" ] || return 1
    printf '%s' "$py"
}
_wt_paint_theme_osc() {
    local hex="$1" fhex="$2" seq="" py="" enter=0
    if [ "${_CLI_ALT_SCREEN:-0}" != "1" ]; then
        seq=$'\033[?1049h'
        enter=1
    fi
    printf -v seq '%s\033]11;#%s\007\033]11;#%s\033\\' "$seq" "$hex" "$hex"
    if [ -n "$fhex" ]; then
        printf -v seq '%s\033]10;#%s\007\033]10;#%s\033\\' "$seq" "$fhex" "$fhex"
    fi
    py="$(_wt_theme_python 2>/dev/null || true)"
    if [ -z "$py" ]; then
        # No native writer. OSC alone still recolours this host. Printing
        # ?1049h from bash is what stops the colour from changing.
        printf '\033]11;#%s\007\033]11;#%s\033\\' "$hex" "$hex"
        return
    fi
    # Stdin, not a temp path. Git bash's /tmp is an MSYS path the venv
    # interpreter cannot open, and a failed open used to exit 0 so the
    # colour was never sent and the alt-screen flag stuck on.
    if printf '%s' "$seq" | "$py" -c '
import sys, ctypes
from ctypes import wintypes
data = sys.stdin.buffer.read()
if not data:
    raise SystemExit(1)
k = ctypes.WinDLL("kernel32", use_last_error=True)
k.CreateFileW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD, ctypes.c_void_p, wintypes.DWORD, wintypes.DWORD, wintypes.HANDLE]
k.CreateFileW.restype = wintypes.HANDLE
k.WriteFile.argtypes = [wintypes.HANDLE, ctypes.c_void_p, wintypes.DWORD, ctypes.POINTER(wintypes.DWORD), ctypes.c_void_p]
k.WriteFile.restype = wintypes.BOOL
k.CloseHandle.argtypes = [wintypes.HANDLE]
h = k.CreateFileW("CONOUT$", 0x40000000, 1 | 2, None, 3, 0, None)
if h in (0, None, -1, 0xFFFFFFFF, 0xFFFFFFFFFFFFFFFF):
    raise SystemExit(1)
n = wintypes.DWORD()
ok = k.WriteFile(h, data, len(data), ctypes.byref(n), None)
k.CloseHandle(h)
if not ok or n.value != len(data):
    raise SystemExit(1)
' 2>/dev/null; then
        if [ "$enter" = "1" ]; then
            _CLI_ALT_SCREEN=1
        fi
    else
        printf '\033]11;#%s\007\033]11;#%s\033\\' "$hex" "$hex"
    fi
}
_wt_leave_alt_screen() {
    _CLI_ALT_SCREEN=0
    [ -n "${WT_SESSION:-}" ] && [ -t 1 ] || return 0
    local py=""
    py="$(_wt_theme_python 2>/dev/null || true)"
    [ -n "$py" ] || return 0
    "$py" -c '
import ctypes
from ctypes import wintypes
k = ctypes.WinDLL("kernel32", use_last_error=True)
k.CreateFileW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD, ctypes.c_void_p, wintypes.DWORD, wintypes.DWORD, wintypes.HANDLE]
k.CreateFileW.restype = wintypes.HANDLE
k.WriteFile.argtypes = [wintypes.HANDLE, ctypes.c_void_p, wintypes.DWORD, ctypes.POINTER(wintypes.DWORD), ctypes.c_void_p]
k.WriteFile.restype = wintypes.BOOL
k.CloseHandle.argtypes = [wintypes.HANDLE]
h = k.CreateFileW("CONOUT$", 0x40000000, 1 | 2, None, 3, 0, None)
if h in (0, None, -1, 0xFFFFFFFF, 0xFFFFFFFFFFFFFFFF):
    raise SystemExit(0)
data = b"\033]111\007\033[?1049l"
n = wintypes.DWORD()
k.WriteFile(h, data, len(data), ctypes.byref(n), None)
k.CloseHandle(h)
' 2>/dev/null || true
}
_apply_windows_glass_colorkey() {
    _cli_theme_is_windows || return 0
    local key="${MP_LIQUID_GLASS_COLORKEY:-}"
    key="${key#\#}"
    key="${key// /}"
    [[ "$key" =~ ^[0-9A-Fa-f]{6}$ ]] || return 0
    local r=$((16#${key:0:2})) g=$((16#${key:2:2})) b=$((16#${key:4:2}))
    # The host applies this once when the child console is created, but the
    # console can reset its palette to Windows Terminal's #0c0c0c while bash
    # starts up. Re-assert the key at menu/theme time; it is the RGB the
    # layered console window is currently punching out.
    _apply_windows_console_background "$r" "$g" "$b" set 1
}
_apply_cli_theme_background() {
    # The glass hosts draw their own pane. OSC 11 would paint over it. The
    # Windows console is a separate layered window, though, so its background
    # slot still has to carry the colour key or the pane shows up black.
    if [ "${MP_LIQUID_GLASS:-0}" = "1" ] || [ "${MP_GUI_SESSION:-0}" = "1" ]; then
        _apply_windows_glass_colorkey
        return 0
    fi
    local r="${THEME_BG_R:-}" g="${THEME_BG_G:-}" b="${THEME_BG_B:-}" hex=""
    [[ "$r" =~ ^[0-9]+$ && "$g" =~ ^[0-9]+$ && "$b" =~ ^[0-9]+$ ]] || return 0
    printf -v hex '%02x%02x%02x' "$r" "$g" "$b"
    if [ "$hex" = "${_CLI_THEME_BG_HEX:-}" ]; then
        return 0
    fi
    _CLI_THEME_BG_HEX="$hex"
    _CLI_THEME_BG_APPLIED=1
    # Also pin the foreground. A white pane with default (often light) text is
    # unreadable, so the theme publishes its ink colour alongside its pane.
    local fr="${THEME_FG_R:-}" fg="${THEME_FG_G:-}" fb="${THEME_FG_B:-}" fhex=""
    if [[ "$fr" =~ ^[0-9]+$ && "$fg" =~ ^[0-9]+$ && "$fb" =~ ^[0-9]+$ ]]; then
        printf -v fhex '%02x%02x%02x' "$fr" "$fg" "$fb"
    fi
    if [ -n "${WT_SESSION:-}" ] && [ -t 1 ]; then
        # Bash must not print ?1049h here. On Windows Terminal that sequence
        # from Git bash stops OSC 11 reaching the pane, so C changes the menu
        # ink and leaves every background where it was.
        _wt_paint_theme_osc "$hex" "$fhex"
    elif [ -t 1 ] || [ "${MP_CLI_THEME_BG_FORCE:-}" = "1" ]; then
        # BEL for xterm, VTE, Windows Terminal, iTerm. ST for Konsole and kitty.
        printf '\033[?1049h\033]11;#%s\007\033]11;#%s\033\\' "$hex" "$hex"
        if [ -n "$fhex" ]; then
            printf '\033]10;#%s\007\033]10;#%s\033\\' "$fhex" "$fhex"
        fi
    fi
    [ -t 1 ] || return 0
    _apply_konsole_theme_scheme
    _apply_windows_console_background "$r" "$g" "$b" set
    _apply_macos_terminal_background "$r" "$g" "$b" set
}
_restore_cli_theme_background() {
    [ "${_CLI_THEME_BG_APPLIED:-0}" = "1" ] || return 0
    if [ "${MP_LIQUID_GLASS:-0}" = "1" ] || [ "${MP_GUI_SESSION:-0}" = "1" ]; then
        return 0
    fi
    _CLI_THEME_BG_APPLIED=0
    _CLI_THEME_BG_HEX=""
    [ -t 1 ] || return 0
    _restore_konsole_theme_scheme
    _wt_leave_alt_screen
    printf '\033]111\007' 2>/dev/null || true
    _apply_windows_console_background 0 0 0 restore
    _apply_macos_terminal_background 0 0 0 restore
}
# Caches holding pre-painted lines are dropped by _invalidate_theme_caches,
# defined above next to sync_theme_from_file: both the C key here and a theme
# picked in another window have to clear them.
save_theme() {
local new_theme="$1"; mkdir -p "$HOME/.config/mix-manager" 2>/dev/null; echo "$new_theme" > "$HOME/.config/mix-manager/theme" 2>/dev/null; set_theme_colors "$new_theme"
_invalidate_theme_caches
# We just painted this value, so the watcher must not treat our own write as
# an external change on the next tick.
_LAST_THEME_APPLIED="$new_theme"
_LAST_THEME_STAMP="$(_theme_file_stamp)"
if [ "$new_theme" = "stream_of_frequency" ]; then echo "stream_of_frequency_eq" > "$HOME/.config/mix-manager/eq_style" 2>/dev/null || true; elif [ "$new_theme" = "sensorium" ]; then echo "sensorium_interface" > "$HOME/.config/mix-manager/visualizer_preset" 2>/dev/null || true; echo "Sensorium Interface" > "$HOME/.config/mix-manager/eq_preset" 2>/dev/null || true; elif [ "$new_theme" = "sensorium_reimagined" ]; then echo "sensorium_reimagined_eq" > "$HOME/.config/mix-manager/eq_style" 2>/dev/null || true; printf '%s\n' "${EPOCHSECONDS:-$(date +%s)}" > "$HOME/.config/mix-manager/sensorium_epoch" 2>/dev/null || true; rm -f "$HOME/.config/mix-manager/sensorium_hold" 2>/dev/null || true; _SENSORIUM_EPOCH="${SECONDS:-0}"; _SENSORIUM_SLOT=0; _SENSORIUM_STOP_NAME="Pearl Paper"; fi; _sync_btop_theme "$new_theme"; _apply_cli_theme_background
}
# Same order as MP Audio Player's C key. Names are the ones the liquid-glass
# window reads from ~/.config/mix-manager/theme. Manager names such as dracula
# are mapped back onto that list before the step.
cycle_menu_theme() {
local -a _cycle=(
    stream_of_frequency
    dreamworlds_ultra
    dynamic_rainbow_liquid_glass
    cosmic_supernova
    dreamworlds_neon
    retro_studio
    cyber_neon
    phosphor
    ice_cold
    retro_terminal
    sensorium
    sensorium_reimagined
    retro_linux_memories
    the_whitest_white
    into_darkness_void_out
    ms_windows_95_gui
    apple_macos_x_classic
)
local cur="${CURRENT_THEME:-}"
case "$cur" in
    dreamworlds|mplanetarian_dreamworlds|mplanetarian) cur="dreamworlds_ultra" ;;
    default) cur="dynamic_rainbow_liquid_glass" ;;
    classic) cur="retro_terminal" ;;
    ms_windows_95_gui|ms_windows_95|windows_95|windows95|win95|nostalgia) cur="ms_windows_95_gui" ;;
    apple_macos_x_classic|macos_x_classic|golden_gate) cur="apple_macos_x_classic" ;;
esac
local i n=${#_cycle[@]} next=0
for ((i=0; i<n; i++)); do
    if [ "${_cycle[$i]}" = "$cur" ]; then next=$(( (i + 1) % n )); break; fi
done
save_theme "${_cycle[$next]}"
}
# Point btop at this theme's palette. The old body used GNU `sed -i`, which
# BSD sed rejects ("invalid command code f"), so on macOS btop stayed on
# Default forever and the theme only ever landed in ~/.config/btop/themes.
# Rewrite through a temp file instead: that is portable, and it leaves no
# sed backup litter behind.
_sync_btop_theme() {
local th="${1:-$CURRENT_THEME}" tn="" bd="$HOME/.config/btop"
case "$th" in
    dreamworlds_ultra)     tn="Dreamworlds_Ultra_MP_Mix_Manager" ;;
    cosmic_supernova)      tn="Cosmic_Supernova_MP_Mix_Manager" ;;
    stream_of_frequency)   tn="Stream_of_Frequency_MP_Mix_Manager" ;;
    sensorium)             tn="Sensorium_MP_Mix_Manager" ;;
    sensorium_reimagined)  tn="Sensorium_Reimagined_MP_Mix_Manager" ;;
    retro_linux_memories)  tn="Retro_Linux_Memories_MP_Mix_Manager" ;;
    ms_windows_95_gui)     tn="MS_Windows_95_GUI_MP_Mix_Manager" ;;
    apple_macos_x_classic) tn="Apple_MacOS_X_Classic_Liquid_Glass_M_MP_Mix_Manager" ;;
    the_whitest_white)     tn="The_Whitest_White_MP_Mix_Manager" ;;
    *) return 0 ;;
esac
[ -d "$bd" ] || return 0
mkdir -p "$bd/themes" 2>/dev/null || true
[ -f "$SCRIPT_DIR/themes/${tn}.theme" ] && cp -p "$SCRIPT_DIR/themes/${tn}.theme" "$bd/themes/" 2>/dev/null
[ -f "$bd/btop.conf" ] || return 0
local tmp="$bd/btop.conf.$$.tmp"
sed "s|^color_theme = .*|color_theme = \"${tn}\"|" "$bd/btop.conf" > "$tmp" 2>/dev/null && mv -f "$tmp" "$bd/btop.conf" 2>/dev/null || rm -f "$tmp" 2>/dev/null || true
}
load_theme; _STOP_AUDIO_ON_EXIT=0; _MP_AUDIO_DAEMON_STOPPED=0
_mp_player_pid_alive() {
local pid="$1"; local comm=""; if [[ "$UNAME_S" =~ (MINGW|MSYS|CYGWIN) ]]; then comm=$(ps -W 2>/dev/null | awk -v pid="$pid" '$4 == pid {print $NF; found=1; exit} END {exit !found}') || return 1; else kill -0 "$pid" 2>/dev/null || return 1; return 0; fi; case "$comm" in *[Pp]ython*) return 0 ;; *) return 1 ;; esac
}
is_liquid_glass_open() {
    if pgrep -f "MP_Audio_Player_Liquid_Glass|MP_Liquid_Visualizer|mp_liquid_visualizer_vulkan" &>/dev/null; then
        return 0
    fi
    if command -v wmctrl &>/dev/null; then
        if wmctrl -l 2>/dev/null | grep -iE "Liquid Glass|MP_Liquid_Visualizer" &>/dev/null; then
            return 0
        fi
    fi
    return 1
}
is_liquid_glass_pid() {
    local check_pid="$1"
    [ -z "$check_pid" ] && return 1
    local cmdline=""
    cmdline="$(ps -p "$check_pid" -o command= 2>/dev/null || true)"
    case "$cmdline" in
        *MP_Audio_Player_Liquid_Glass*|*liquid_glass*|*liquid-glass*|*MP_Liquid_Visualizer*|*mp_liquid_visualizer_vulkan*)
            return 0
            ;;
    esac
    local lg_pids
    lg_pids="$(pgrep -f "MP_Audio_Player_Liquid_Glass|MP_Liquid_Visualizer|mp_liquid_visualizer_vulkan" 2>/dev/null || true)"
    if [ -n "$lg_pids" ]; then
        for lp in $lg_pids; do
            [ "$check_pid" -eq "$lp" ] && return 0
            if pgrep -P "$lp" 2>/dev/null | grep -q "^${check_pid}$"; then
                return 0
            fi
        done
    fi
    return 1
}
_stop_mp_audio_daemon() {
    local force=0
    [ "${1:-}" = "--force" ] && force=1
    if [ "$force" -eq 0 ] && type is_liquid_glass_open &>/dev/null && is_liquid_glass_open; then
        return 0
    fi
    save_playback_resume_state 2>/dev/null || true
    if [ -n "${_AUTOPLAY_PID:-}" ]; then
        if [[ "$UNAME_S" =~ (MINGW|MSYS|CYGWIN) ]]; then
            local _ap_win=""
            _ap_win=$(ps -W 2>/dev/null | awk -v pid="$_AUTOPLAY_PID" '$1 == pid {print $4; exit}')
            if [[ "$_ap_win" =~ ^[0-9]+$ ]]; then
                MSYS_NO_PATHCONV=1 taskkill.exe /PID "$_ap_win" /T /F &>/dev/null || true
            else
                kill "$_AUTOPLAY_PID" 2>/dev/null || true
            fi
        else
            kill -TERM "$_AUTOPLAY_PID" 2>/dev/null || true
            kill -KILL "$_AUTOPLAY_PID" 2>/dev/null || true
        fi
        _AUTOPLAY_PID=""
    fi
    local pid_file="${HOME}/.config/mix-manager/mp_player.pid"
    local port_file="${HOME}/.config/mix-manager/mp_audio_player.port"
    local sock_file="${HOME}/.config/mix-manager/mp_audio_player.sock"
    local state_file="${HOME}/.config/mix-manager/mp_player_state.json"
    local s4_pid_file="${HOME}/.config/mix-manager/dj_s4_midi.pid"
    local port=""
    [ -f "$port_file" ] && IFS= read -r port < "$port_file" 2>/dev/null || true
    local py=""
    if command -v python3 &>/dev/null; then py="python3"
    elif command -v python &>/dev/null; then py="python"; fi
    if [ -n "$py" ]; then
        MP_STOP_PORT="$port" MP_STOP_SOCK="$sock_file" "$py" - &>/dev/null << 'PY' || true
import os, socket
sent = False
sock_path = os.environ.get("MP_STOP_SOCK", "")
if sock_path and os.path.exists(sock_path) and hasattr(socket, "AF_UNIX"):
    try:
        s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        s.settimeout(0.5)
        s.connect(sock_path)
        s.sendall(b'{"cmd":"stop"}')
        try:
            s.recv(1024)
        except Exception:
            pass
        s.close()
        sent = True
    except Exception:
        pass
if not sent:
    try:
        port = int(os.environ.get("MP_STOP_PORT", "0"))
        if port > 0:
            sock = socket.create_connection(("127.0.0.1", port), 0.5)
            sock.settimeout(0.5)
            sock.sendall(b'{"cmd":"stop"}')
            try:
                sock.recv(1024)
            except Exception:
                pass
            sock.close()
    except Exception:
        pass
PY
    fi
    if [ -f "$pid_file" ]; then
        local pid=""
        IFS= read -r pid < "$pid_file" 2>/dev/null || true
        if [[ "$pid" =~ ^[0-9]+$ ]]; then
            if [[ "$UNAME_S" =~ (MINGW|MSYS|CYGWIN) ]]; then
                MSYS_NO_PATHCONV=1 taskkill.exe /PID "$pid" /F &>/dev/null || true
            else
                kill -TERM "$pid" 2>/dev/null || true
                kill -KILL "$pid" 2>/dev/null || true
            fi
        fi
    fi
    if [ -f "$s4_pid_file" ]; then
        local s4_pid=""
        IFS= read -r s4_pid < "$s4_pid_file" 2>/dev/null || true
        if [[ "$s4_pid" =~ ^[0-9]+$ ]]; then
            kill -TERM "$s4_pid" 2>/dev/null || true
            kill -KILL "$s4_pid" 2>/dev/null || true
        fi
        rm -f "$s4_pid_file" 2>/dev/null || true
    fi
    if [[ "$UNAME_S" =~ (MINGW|MSYS|CYGWIN) ]]; then
        powershell.exe -NoProfile -Command "Get-CimInstance Win32_Process | Where-Object { \$_.CommandLine -like '*MP_Audio_Player*' -or \$_.CommandLine -like '*mp_audio_player*' } | ForEach-Object { Stop-Process -Id \$_.ProcessId -Force }" &>/dev/null || true
        # No window-title sweep here: the player titles its console
        # "MP Audio Player", and it runs inside this manager's own terminal, so
        # `taskkill /FI "WINDOWTITLE eq MP Audio Player*"` matched the manager
        # and closed the window on the user. The command-line match above is
        # enough.
    else
        local cur_pid="$$" cur_bpid="${BASHPID:-$$}" mgr_pid="${MANAGER_MAIN_PID:-0}"
        local _pids_to_kill=()
        local _raw_pids=""
        _raw_pids="$(pgrep -i -f "MP_Audio_Player" 2>/dev/null; pgrep -i -f "mp_audio_player" 2>/dev/null; ps -eo pid,command 2>/dev/null | grep -iE '(MP_Audio_Player|mp_audio_player)' | grep -v grep | awk '{print $1}')"
        if [ -n "$_raw_pids" ]; then
            local _uniq_pids
            _uniq_pids=$(printf '%s\n' "$_raw_pids" | tr ' ' '\n' | grep -E '^[0-9]+$' | sort -u)
            for p in $_uniq_pids; do
                [ "$p" -le 1 ] && continue
                [ "$p" -eq "$cur_pid" ] && continue
                [ "$p" -eq "$cur_bpid" ] && continue
                [ "$p" -eq "$mgr_pid" ] && continue
                if [ "${MP_GUI_SESSION:-0}" = "1" ]; then
                    local _pcmd=""
                    _pcmd="$(ps -p "$p" -o command= 2>/dev/null || true)"
                    case "$_pcmd" in
                        *Liquid_Glass*|*MP_Gui.sh*|*liquid_glass*|*MP_Liquid_Visualizer*|*mp_liquid_visualizer*)
                            continue
                            ;;
                    esac
                fi
                _pids_to_kill+=("$p")
            done
        fi
        for p in "${_pids_to_kill[@]}"; do
            kill -TERM "$p" 2>/dev/null || true
        done
        # A GUI session must not pkill the Liquid Glass host. That host closes the visualizer.
        if [ "${MP_GUI_SESSION:-0}" != "1" ]; then
            pkill -i -f "MP_Audio_Player" 2>/dev/null || true
            pkill -i -f "mp_audio_player" 2>/dev/null || true
            pkill -f "pactl subscribe" 2>/dev/null || true
        fi
        sleep 0.1
        for p in "${_pids_to_kill[@]}"; do
            if kill -0 "$p" 2>/dev/null; then
                kill -KILL "$p" 2>/dev/null || true
            fi
        done
        if [ "${MP_GUI_SESSION:-0}" != "1" ]; then
            pkill -9 -i -f "MP_Audio_Player" 2>/dev/null || true
            pkill -9 -i -f "mp_audio_player" 2>/dev/null || true
            pkill -9 -f "pactl subscribe" 2>/dev/null || true
        fi
        if command -v wmctrl >/dev/null 2>&1; then
            wmctrl -lp 2>/dev/null | while read -r win_id desktop_num win_pid host win_title; do
                if [[ "$win_title" == *"MP Audio Player"* || "$win_title" == *"MP Mini Audio Player"* || "$win_title" == *"MP Micro Audio Player"* ]]; then
                    wmctrl -i -c "$win_id" 2>/dev/null || true
                fi
            done
        fi
    fi
    rm -f "$pid_file" "$port_file" "$sock_file" 2>/dev/null || true
    if [ -f "$state_file" ] && [ -n "$py" ]; then
        "$py" -c '
import json, sys
sf = sys.argv[1]
try:
    with open(sf, "r", encoding="utf-8") as f: d = json.load(f)
    if isinstance(d, dict):
        d["running"] = False
        d["state"] = "stopped"
        with open(sf, "w", encoding="utf-8") as f: json.dump(d, f)
except Exception:
    with open(sf, "w", encoding="utf-8") as f: f.write("{\"running\": false, \"state\": \"stopped\"}\n")
' "$state_file" 2>/dev/null || printf '%s\n' '{"running": false, "state": "stopped"}' > "$state_file" 2>/dev/null || true
    else
        printf '%s\n' '{"running": false, "state": "stopped"}' > "$state_file" 2>/dev/null || true
    fi
}
kill_all_mp_audio_players() {
    local force=0
    [ "${1:-}" = "--force" ] && force=1
    if [ "$force" -eq 0 ] && type is_liquid_glass_open &>/dev/null && is_liquid_glass_open; then
        return 0
    fi
    _stop_mp_audio_daemon "$@"
}
update_mp_bridge_menu() {
local cur_m="${1:-Main Console / Workstation Menu}" is_r="${2:-true}" br_sh="$SCRIPT_DIR/scripts/mp_software_bridge.sh" br_py="$SCRIPT_DIR/scripts/mp_software_bridge.py"
if [ -x "$br_sh" ]; then "$br_sh" update-menu --menu "$cur_m" --running "$is_r" --pid "$$" &>/dev/null &
elif [ -f "$br_py" ]; then ("${MP_PY_BIN:-python3}" "$br_py" update-menu --menu "$cur_m" --running "$is_r" --pid "$$" &>/dev/null &)
fi
}
update_mp_bridge_action() {
local act="$1" cat="${2:-operation}" br_sh="$SCRIPT_DIR/scripts/mp_software_bridge.sh" br_py="$SCRIPT_DIR/scripts/mp_software_bridge.py"
if [ -x "$br_sh" ]; then "$br_sh" update-action --action "$act" --category "$cat" &>/dev/null &
elif [ -f "$br_py" ]; then ("${MP_PY_BIN:-python3}" "$br_py" update-action --action "$act" --category "$cat" &>/dev/null &)
fi
}
_IN_EXIT_MIX_MANAGER=0
exit_mix_manager() {
    [ "${_IN_EXIT_MIX_MANAGER:-0}" -eq 1 ] && return 0
    _IN_EXIT_MIX_MANAGER=1
    trap - EXIT INT TERM HUP
    update_mp_bridge_menu "Stopped / Inactive" "false"
    save_playback_resume_state 2>/dev/null || true
    _STOP_AUDIO_ON_EXIT=1; _MENU_CURSOR_LOCK=0; _stop_win_cursor_hider
    local _lg_open=0
    if [ "${MP_GUI_SESSION:-0}" = "1" ]; then
        _lg_open=0
    elif type is_liquid_glass_open &>/dev/null && is_liquid_glass_open; then
        _lg_open=1
    fi
    if [ "$_lg_open" -eq 1 ]; then
        echo ""
        echo -e "${BOLD}${CYAN}♫ MP Liquid Glass Audio Player is open — leaving playback active.${NC}"
    elif [ "${MP_GUI_SESSION:-0}" = "1" ]; then
        _stop_mp_audio_daemon --force
        kill_all_mp_audio_players --force 2>/dev/null || true
    else
        _stop_mp_audio_daemon
    fi
    local _bg_jobs
    _bg_jobs="$(jobs -p 2>/dev/null || true)"
    if [ -n "$_bg_jobs" ]; then
        for _jp in $_bg_jobs; do
            if [ "$_lg_open" -eq 1 ] && type is_liquid_glass_pid &>/dev/null && is_liquid_glass_pid "$_jp"; then
                continue
            fi
            kill "$_jp" 2>/dev/null || true
        done
    fi
    # Hand the console back to the user's own profile colours, then the face
    # they had before the manager switched it to Monospace.
    _restore_cli_theme_background
    _restore_cli_monospace_font
    # TTY Audio Mode also puts the line discipline back. A crash path uses
    # the same restore so the console is not left raw or without a cursor.
    if type mp_tty_restore_terminal >/dev/null 2>&1 && { [ "${MP_TTY_ABNORMAL_EXIT:-0}" = "1" ] || { type mp_tty_audio_mode_active >/dev/null 2>&1 && mp_tty_audio_mode_active; }; }; then
        mp_tty_restore_terminal
    fi
    # The menu holds echo off. Put the user's line settings back before exit,
    # including Ctrl+C, so the shell prompt is not left silent.
    if type _menu_restore_input >/dev/null 2>&1; then
        _menu_restore_input
    fi
    # Switch back from alternate screen buffer and restore cursor/wrap
    printf '\033[?1000l\033[?1006l\033[?1049l\033[?7h\033[?12h\033[?25h\033[?2026l' 2>/dev/null || true
    if [ "${MP_TTY_ABNORMAL_EXIT:-0}" = "1" ]; then
        printf '\n[!] Application terminated.\n'
        exit 139
    fi
    echo ""
    echo -e "${BOLD}${GREEN}You are exiting the MP Mix Archive Manager.${NC}"
    if [ "$_lg_open" -eq 1 ]; then
        echo -e "${DIM}Your Liquid Glass Audio Player will continue running on your desktop.${NC}"
    fi
    echo ""
    exit 0
}
if [ -f "$SCRIPT_DIR/scripts/resolve_mp_python.sh" ]; then
    # shellcheck disable=SC1091
    source "$SCRIPT_DIR/scripts/resolve_mp_python.sh"
    # Windows keeps the plain resolver; the GTK hosts need PyGObject.
    # MP_PY_BIN is the absolute path for engines and background spawns.
    # A remembered interpreter is a file read. Importing gi and numpy here
    # used to start a Python process before the menu existed.
    MP_PY_BIN="$(mp_gui_python_bin 2>/dev/null || true)"
    if [ -z "$MP_PY_BIN" ]; then
        resolve_mp_python >/dev/null || true
        MP_PY_BIN="$(mp_python_bin 2>/dev/null || echo python3)"
    fi
    export MP_PY_BIN
    # The resolver runs in a command substitution, so the MP_PYTHON it set is
    # gone by the time this shell continues. Publish it again and install the
    # python3 shim here: `execute_startup_autoplay` and several menu actions
    # still call bare `python3`, which on Windows is the Microsoft Store stub.
    if [ -n "$MP_PY_BIN" ] && [ "$MP_PY_BIN" != "python3" ]; then
        MP_PYTHON="$MP_PY_BIN"
        export MP_PYTHON
        if type _mp_install_python3_shim >/dev/null 2>&1; then
            _mp_install_python3_shim
        fi
    fi
fi
OS_TYPE="linux"; case "$UNAME_S" in Darwin*) OS_TYPE="macos"; ;; CYGWIN*|MINGW*|MSYS*) OS_TYPE="windows" ;; FreeBSD*) OS_TYPE="freebsd"; ;; Linux*) if grep -qi microsoft /proc/version 2>/dev/null; then OS_TYPE="wsl"; else OS_TYPE="linux"; fi ;; *) case "${OSTYPE:-}" in msys*|cygwin*|win32*) OS_TYPE="windows" ;; darwin*) OS_TYPE="macos" ;; freebsd*) OS_TYPE="freebsd" ;; *) OS_TYPE="linux" ;; esac ;; esac; export OS_TYPE
if [ "$OS_TYPE" = "macos" ] && [ -f "$SCRIPT_DIR/scripts/ensure_mp_python_env.sh" ]; then
    if _mp_env_python="$(bash "$SCRIPT_DIR/scripts/ensure_mp_python_env.sh")"; then
        export MP_PYTHON="$_mp_env_python"
        export PATH="$(dirname "$_mp_env_python"):$PATH"
    else
        echo "Warning: MP Python audio environment setup failed; continuing with system Python." >&2
    fi
fi
if [ -d "$SCRIPT_DIR/venv/bin" ]; then
    export PATH="$SCRIPT_DIR/venv/bin:$PATH"
    export VIRTUAL_ENV="$SCRIPT_DIR/venv"
fi
open_path() {
local target="$1"; [ -z "$target" ] && return 0; if [ "$OS_TYPE" = "macos" ]; then open "$target" &>/dev/null &
elif [ "$OS_TYPE" = "windows" ]; then cmd.exe /c start "" "$(cygpath -w "$target" 2>/dev/null || echo "$target")" &>/dev/null &
elif [ "$OS_TYPE" = "wsl" ]; then explorer.exe "$(wslpath -w "$target" 2>/dev/null || echo "$target")" &>/dev/null &
elif command -v xdg-open &>/dev/null; then xdg-open "$target" &>/dev/null &
fi
}
ensure_bazzite_borderless_kwin_rule() {
[ ! -d "$HOME/.config" ] && return 0; local rc_path="$HOME/.config/kwinrulesrc"; if command -v python3 &>/dev/null; then
python3 -c "
import configparser, os, uuid, subprocess
rc_path = os.path.expanduser('~/.config/kwinrulesrc')
if not os.path.exists(rc_path):
    os.makedirs(os.path.dirname(rc_path), exist_ok=True)
    with open(rc_path, 'w') as f:
        f.write('[General]\ncount=0\nrules=\n')
cp = configparser.ConfigParser()
cp.read(rc_path)
rule_tl_desc = 'Mix Tracklist Viewer (Borderless)'
tl_found = False
for sec in cp.sections():
    if cp.has_option(sec, 'description') and cp.get(sec, 'description') == rule_tl_desc:
        tl_found = True
        cp.set(sec, 'above', 'true')
        cp.set(sec, 'aboverule', '2')
        break
if not tl_found:
    new_uuid = str(uuid.uuid4())
    cp.add_section(new_uuid)
    cp.set(new_uuid, 'description', rule_tl_desc)
    cp.set(new_uuid, 'wmclass', 'konsole')
    cp.set(new_uuid, 'wmclassmatch', '1')
    cp.set(new_uuid, 'title', 'Mix Tracklist Viewer')
    cp.set(new_uuid, 'titlematch', '1')
    cp.set(new_uuid, 'types', '1')
    cp.set(new_uuid, 'noborder', 'true')
    cp.set(new_uuid, 'noborderrule', '2')
    cp.set(new_uuid, 'above', 'true')
    cp.set(new_uuid, 'aboverule', '2')
    if not cp.has_section('General'):
        cp.add_section('General')
    count = int(cp.get('General', 'count', fallback='0')) + 1
    cp.set('General', 'count', str(count))
    existing_rules = cp.get('General', 'rules', fallback='')
    rules_list = [r.strip() for r in existing_rules.split(',') if r.strip()]
    rules_list.append(new_uuid)
    cp.set('General', 'rules', ','.join(rules_list))
rule_cov_desc = 'Mix Cover Art Viewer (Keep Above)'
cov_found = False
for sec in cp.sections():
    if cp.has_option(sec, 'description') and cp.get(sec, 'description') == rule_cov_desc:
        cov_found = True
        break
if not cov_found:
    new_uuid2 = str(uuid.uuid4())
    cp.add_section(new_uuid2)
    cp.set(new_uuid2, 'description', rule_cov_desc)
    cp.set(new_uuid2, 'wmclass', 'gwenview')
    cp.set(new_uuid2, 'wmclassmatch', '2')
    cp.set(new_uuid2, 'title', 'Cover')
    cp.set(new_uuid2, 'titlematch', '2')
    cp.set(new_uuid2, 'types', '1')
    cp.set(new_uuid2, 'above', 'true')
    cp.set(new_uuid2, 'aboverule', '2')
    if not cp.has_section('General'):
        cp.add_section('General')
    count = int(cp.get('General', 'count', fallback='0')) + 1
    cp.set('General', 'count', str(count))
    existing_rules = cp.get('General', 'rules', fallback='')
    rules_list = [r.strip() for r in existing_rules.split(',') if r.strip()]
    rules_list.append(new_uuid2)
    cp.set('General', 'rules', ','.join(rules_list))
with open(rc_path, 'w') as f:
    cp.write(f)
if os.path.exists('/usr/bin/qdbus'):
    subprocess.run(['/usr/bin/qdbus', 'org.kde.KWin', '/KWin', 'reconfigure'], capture_output=True)
" 2>/dev/null || true
fi
}
get_connected_displays_count() {
if command -v kscreen-doctor &>/dev/null; then kscreen-doctor -o 2>/dev/null | grep -c "Output: " || echo 1; elif command -v xrandr &>/dev/null; then xrandr --listmonitors 2>/dev/null | awk '/Monitors:/{print $2}' || echo 1; else echo 1; fi
}

_IS_FULLSCREEN=0
_LAST_SET_TITLE=""
_TAB_TITLE_LOCKED=""

# macOS Terminal treats OSC 0 as temporary and replaces it with the foreground
# process name. Write icon and title together, then lock Terminal's custom title
# once so later helpers cannot make the tab flicker.
apply_manager_console_tab_title() {
    local new_title="$1"
    [ -n "$new_title" ] || return 0
    if [ "$new_title" != "${_LAST_SET_TITLE:-}" ]; then
        printf '\033]0;%s\007\033]1;%s\007\033]2;%s\007' "$new_title" "$new_title" "$new_title" 2>/dev/null || true
        _LAST_SET_TITLE="$new_title"
        _TAB_TITLE_LOCKED=""
    fi
    if [ "${OS_TYPE:-}" = "macos" ] && [ "${_TAB_TITLE_LOCKED:-}" != "$new_title" ]; then
        _lock_macos_console_tab_title "$new_title"
    fi
}
_lock_macos_console_tab_title() {
    local new_title="$1" tty_dev esc
    _TAB_TITLE_LOCKED="$new_title"
    [ "${TERM_PROGRAM:-}" = "Apple_Terminal" ] || return 0
    tty_dev=$(tty 2>/dev/null) || return 0
    [[ "$tty_dev" == /dev/* ]] || return 0
    esc="${new_title//\\/\\\\}"
    esc="${esc//\"/\\\"}"
    if command -v python3 >/dev/null 2>&1; then
        MP_TAB_TTY="$tty_dev" MP_TAB_TITLE="$esc" python3 -c '
import os, subprocess, sys
try:
    os.setsid()
except OSError:
    pass
tty_dev = os.environ["MP_TAB_TTY"]
title = os.environ["MP_TAB_TITLE"]
script = """tell application "Terminal"
set targetTTY to "%s"
set wanted to "%s"
repeat with w in windows
repeat with t in tabs of w
try
if tty of t is targetTTY then
set custom title of t to wanted
return
end if
end try
end repeat
end repeat
end tell""" % (tty_dev, title)
subprocess.run(["osascript", "-e", script], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
' >/dev/null 2>&1 &
    else
        osascript -e "tell application \"Terminal\"
            set targetTTY to \"$tty_dev\"
            set wanted to \"$esc\"
            repeat with w in windows
                repeat with t in tabs of w
                    try
                        if tty of t is targetTTY then
                            set custom title of t to wanted
                            return
                        end if
                    end try
                end repeat
            end repeat
        end tell" >/dev/null 2>&1 &
    fi
    _TAB_TITLE_LOCK_PID=$!
    disown "$_TAB_TITLE_LOCK_PID" 2>/dev/null || true
}
toggle_manager_fullscreen() {
    local app_ver; app_ver="v${VERSION#v}"
    local new_title
    if [ "${_IS_FULLSCREEN:-0}" -eq 1 ]; then
        _IS_FULLSCREEN=0
        new_title="MP Mix Archive Manager [${app_ver}]"
        if [ "${OS_TYPE:-}" != "macos" ]; then
            printf '\033[10;0t\033[9;0t' 2>/dev/null || true
        fi
    else
        _IS_FULLSCREEN=1
        new_title="MP Mix Archive Manager [${app_ver}] (Fullscreen)"
        if [ "${OS_TYPE:-}" != "macos" ]; then
            printf '\033[10;1t\033[9;1t' 2>/dev/null || true
        fi
    fi
    apply_manager_console_tab_title "$new_title"
}
ensure_manager_windowed() {
    _IS_FULLSCREEN=0
    local app_ver; app_ver="v${VERSION#v}"
    local new_title="MP Mix Archive Manager [${app_ver}]"
    if mp_tty_audio_mode_active; then
        new_title="MP Mix Manager TTY Audio Mode [${app_ver}]"
    fi
    # CSI 10/9 window-ops make macOS Terminal drop the tab title and restore it.
    # A Linux console has no window to resize. They also restore a maximised
    # window, which undoes the multi-screen span, so a spanning layout skips
    # them and lets mp_screen_span_console own the geometry.
    if [ "${OS_TYPE:-}" != "macos" ] && ! mp_tty_audio_mode_active \
        && [ "${_MS_ON:-0}" -ne 1 ]; then
        printf '\033[10;0t\033[9;0t' 2>/dev/null || true
    fi
    apply_manager_console_tab_title "$new_title"
}
ensure_manager_fullscreen() {
    _IS_FULLSCREEN=1
    local app_ver; app_ver="v${VERSION#v}"
    local new_title="MP Mix Archive Manager [${app_ver}] (Fullscreen)"
    if [ "${OS_TYPE:-}" != "macos" ] && ! mp_tty_audio_mode_active; then
        printf '\033[10;1t\033[9;1t' 2>/dev/null || true
    fi
    apply_manager_console_tab_title "$new_title"
}
align_mix_windows_on_screen() {
[ "$OS_TYPE" = "windows" ] && return 0; local align_sh="$SCRIPT_DIR/scripts/align_mix_windows.py"; [ ! -f "$align_sh" ] && align_sh="$HOME/Documents/BASH_SCRIPTS/scripts/align_mix_windows.py"; [ ! -f "$align_sh" ] && align_sh="$PWD/scripts/align_mix_windows.py"; if [ -f "$align_sh" ] && command -v python3 &>/dev/null; then local mgr_pid="$$"; local parent_pid="$PPID"; (python3 "$align_sh" --mgr-pid "$mgr_pid" --parent-pid "$parent_pid" "$@" &>/dev/null || true) &
disown 2>/dev/null || true; fi
}
open_cover_art_window() {
if mp_tty_audio_mode_active; then return 0; fi
local target="$1"; [ -z "$target" ] || [ ! -f "$target" ] && return 1; local cover_title="Mix Cover Art Viewer"; if [ "$OS_TYPE" = "linux" ] || [ "$OS_TYPE" = "freebsd" ]; then ensure_bazzite_borderless_kwin_rule; if _has_flatpak "org.kde.gwenview"; then nohup flatpak run org.kde.gwenview "$target" &>/dev/null &
disown 2>/dev/null || true; align_mix_windows_on_screen --expect-cover; return 0; fi; for viewer in gwenview loupe eog feh xdg-open; do if command -v "$viewer" &>/dev/null; then nohup "$viewer" "$target" &>/dev/null &
disown 2>/dev/null || true; align_mix_windows_on_screen --expect-cover; return 0; fi; done; fi; if [ "$OS_TYPE" = "macos" ]; then open -a Preview "$target" &>/dev/null &
align_mix_windows_on_screen --expect-cover; return 0; fi; if [ "$OS_TYPE" = "windows" ]; then cmd.exe /c start "" "$target" &>/dev/null &
return 0; elif [ "$OS_TYPE" = "wsl" ]; then for viewer in wslview explorer.exe; do if command -v "$viewer" &>/dev/null; then "$viewer" "$(wslpath -w "$target" 2>/dev/null || echo "$target")" &>/dev/null &
return 0; fi; done; fi; open_path "$target"
}
# Git Bash as a Windows path. A bare `bash` inside Windows Terminal is
# C:\Windows\System32\bash.exe, the WSL launcher, which does not run this viewer.
_windows_git_bash() {
    local cand win
    for cand in \
        "${PROGRAMFILES:-}/Git/bin/bash.exe" \
        "${ProgramFiles:-}/Git/bin/bash.exe" \
        "${PROGRAMFILES_X86:-}/Git/bin/bash.exe" \
        "${LOCALAPPDATA:-}/Programs/Git/bin/bash.exe" \
        "/c/Program Files/Git/bin/bash.exe" \
        "/c/Program Files (x86)/Git/bin/bash.exe" \
        "/c/msys64/usr/bin/bash.exe"
    do
        [ -n "$cand" ] && [ -f "$cand" ] || continue
        if command -v cygpath >/dev/null 2>&1; then
            win="$(cygpath -w "$cand" 2>/dev/null || true)"
            [ -n "$win" ] && { printf '%s\n' "$win"; return 0; }
        fi
        printf '%s\n' "$cand"
        return 0
    done
    if command -v cygpath >/dev/null 2>&1 && command -v bash >/dev/null 2>&1; then
        win="$(cygpath -w "$(command -v bash)" 2>/dev/null || true)"
        case "$win" in
            *WindowsApps*|*\\System32\\*|*\\system32\\*) ;;
            *.exe) [ -f "$win" ] && { printf '%s\n' "$win"; return 0; } ;;
        esac
    fi
    return 1
}
open_tracklist_window() {
local target="$1" audio_arg="${2:-}"; [ -z "$target" ] || [ ! -f "$target" ] && return 1; [ -n "$audio_arg" ] && export MP_TRACKLIST_AUDIO_FILE="$audio_arg"; [ -n "${CURRENT_THEME:-}" ] && export CURRENT_THEME MP_TRACKLIST_THEME="$CURRENT_THEME"; local viewer_sh="$SCRIPT_DIR/scripts/view_tracklist_console.sh"; [ ! -f "$viewer_sh" ] && viewer_sh="$PWD/scripts/view_tracklist_console.sh"; [ ! -f "$viewer_sh" ] && viewer_sh="$SCRIPT_DIR/scripts/view_tracklist_console.sh"; [ ! -f "$viewer_sh" ] && viewer_sh="$PWD/view_tracklist_console.sh"; local tl_title="Mix Tracklist Viewer"; local viewer="${TRACKLIST_VIEWER:-console}"; if [ "$viewer" != "console" ] && [ "$viewer" != "auto" ] && [ -n "$viewer" ] && [ "$viewer" != "liquid_glass" ] && [ "$viewer" != "glass" ]; then if command -v "$viewer" &>/dev/null; then "$viewer" "$target" &>/dev/null &
return 0; fi; fi; if [ "${MP_LIQUID_GLASS:-0}" = "1" ] || [ "$viewer" = "liquid_glass" ] || [ "$viewer" = "glass" ]; then local lg_py=""; local lg_back="${MP_LIQUID_GLASS_BACKEND:-${LIQUID_GLASS_BACKEND:-opengl}}"; if [ "$OS_TYPE" = "macos" ] && [ -f "$SCRIPT_DIR/scripts/MP_Audio_Player_Liquid_Glass_OpenGL_macOS.py" ]; then lg_py="$SCRIPT_DIR/scripts/MP_Audio_Player_Liquid_Glass_OpenGL_macOS.py"; elif [ "$OS_TYPE" = "macos" ] && [ -f "$SCRIPT_DIR/scripts/MP_Audio_Player_Liquid_Glass_macOS.py" ]; then lg_py="$SCRIPT_DIR/scripts/MP_Audio_Player_Liquid_Glass_macOS.py"; elif [ "$lg_back" = "vulkan" ] && [ -f "$SCRIPT_DIR/scripts/MP_Audio_Player_Liquid_Glass.py" ]; then lg_py="$SCRIPT_DIR/scripts/MP_Audio_Player_Liquid_Glass.py"; elif [ -f "$SCRIPT_DIR/scripts/MP_Audio_Player_Liquid_Glass_OpenGL.py" ]; then lg_py="$SCRIPT_DIR/scripts/MP_Audio_Player_Liquid_Glass_OpenGL.py"; elif [ -f "$SCRIPT_DIR/scripts/MP_Audio_Player_Liquid_Glass.py" ]; then lg_py="$SCRIPT_DIR/scripts/MP_Audio_Player_Liquid_Glass.py"; fi; if [ -n "$lg_py" ]; then "${MP_PY_BIN:-python3}" "$lg_py" --tracklist "$target" ${audio_arg:+"--audio" "$audio_arg"} ${CURRENT_THEME:+"--theme" "$CURRENT_THEME"} &>/dev/null &
return 0; fi; fi; if [ "$OS_TYPE" = "linux" ] || [ "$OS_TYPE" = "freebsd" ]; then ensure_bazzite_borderless_kwin_rule; if command -v konsole &>/dev/null; then konsole --hide-menubar --hide-tabbar --separate --qwindowtitle "$tl_title" -p tabtitle="$tl_title" -p TerminalMargin=0 -p TerminalColumns=95 -p TerminalRows=35 -e bash "$viewer_sh" "$target" ${audio_arg:+"$audio_arg"} &>/dev/null &
(sleep 0.15; command -v xprop &>/dev/null && xprop -name "$tl_title" -f _MOTIF_WM_HINTS 32c -set _MOTIF_WM_HINTS "0x2, 0x0, 0x0, 0x0, 0x0" 2>/dev/null || true) &
return 0; elif command -v gnome-terminal &>/dev/null; then gnome-terminal --title="$tl_title" --hide-menubar -- bash "$viewer_sh" "$target" ${audio_arg:+"$audio_arg"} &>/dev/null &
return 0; elif command -v xfce4-terminal &>/dev/null; then xfce4-terminal --title="$tl_title" --hide-menubar --hide-borders -e "bash '$viewer_sh' '$target'${audio_arg:+ '$audio_arg'}" &>/dev/null &
return 0; elif command -v alacritty &>/dev/null; then alacritty --title "$tl_title" -e bash "$viewer_sh" "$target" ${audio_arg:+"$audio_arg"} &>/dev/null &
return 0; elif command -v foot &>/dev/null; then foot -T "$tl_title" bash "$viewer_sh" "$target" ${audio_arg:+"$audio_arg"} &>/dev/null &
return 0; elif command -v xterm &>/dev/null; then xterm -title "$tl_title" -bd 0 -geometry 95x35 -e bash "$viewer_sh" "$target" ${audio_arg:+"$audio_arg"} &>/dev/null &
return 0; fi; fi; if [ "$OS_TYPE" = "macos" ]; then local escaped_viewer escaped_target; escaped_viewer=$(printf '%s' "$viewer_sh" | sed 's/"/\\"/g'); escaped_target=$(printf '%s' "$target" | sed 's/"/\\"/g'); osascript -e "tell application \"Terminal\" to do script \"bash \\\"$escaped_viewer\\\" \\\"$escaped_target\\\"\"" &>/dev/null &
return 0; fi; if [ "$OS_TYPE" = "windows" ]; then local _tl_bash; _tl_bash="$(_windows_git_bash)"; if [ -n "$_tl_bash" ] && command -v wt.exe &>/dev/null; then wt.exe -w -1 --title "$tl_title" "$_tl_bash" "$viewer_sh" ${CURRENT_THEME:+--theme "$CURRENT_THEME"} "$target" ${audio_arg:+"$audio_arg"} &>/dev/null &
return 0; elif [ -n "${_tl_bash:-}" ] && command -v cmd.exe &>/dev/null; then cmd.exe /c start "$tl_title" "$_tl_bash" "$viewer_sh" ${CURRENT_THEME:+--theme "$CURRENT_THEME"} "$target" ${audio_arg:+"$audio_arg"} &>/dev/null &
return 0; fi; elif [ "$OS_TYPE" = "wsl" ]; then if command -v wt.exe &>/dev/null; then wt.exe -w 0 nt --title "$tl_title" wsl.exe -e bash "$viewer_sh" "$target" ${audio_arg:+"$audio_arg"} &>/dev/null &
return 0; fi; fi; open_path "$target"
}
find_mix_tracklist() {
local mix_file="$1"; [ -z "$mix_file" ] && return 1; local mix_basename; mix_basename=$(basename "$mix_file"); local mix_stem="${mix_basename%.*}"; local mix_dir; mix_dir="$(dirname "$mix_file")"; local ep_num=""; if [[ "$mix_stem" =~ [_\ -]([0-9]{2,3})([_\ -]|$) ]]; then ep_num="${BASH_REMATCH[1]}"; fi; local date_str=""; if [[ "$mix_stem" =~ ([0-9]{4}-[0-9]{2}-[0-9]{2}) ]]; then date_str="${BASH_REMATCH[1]}"; fi; local candidate_dirs=("$mix_dir" "$OUTPUT_DIR" "${MIX_ARCHIVE_DIR:-$PWD}/FLAC_CONVERTED_OUTPUTS" "${MIX_ARCHIVE_DIR:-$PWD}" "$PWD/FLAC_CONVERTED_OUTPUTS" "$PWD" "${MIX_ARCHIVE_DIR:-$PWD}/TEMP"); if command -v get_all_flac_output_dirs &>/dev/null; then while IFS= read -r f_dir; do [ -n "$f_dir" ] && candidate_dirs+=("$f_dir"); done < <(get_all_flac_output_dirs); fi; if command -v get_all_mix_archive_dirs &>/dev/null; then while IFS= read -r a_dir; do [ -n "$a_dir" ] && candidate_dirs+=("$a_dir"); done < <(get_all_mix_archive_dirs); fi; if [ -f "${mix_file%.*}.txt" ]; then echo "${mix_file%.*}.txt"; return 0; fi; for d in "${candidate_dirs[@]}"; do if [ -f "$d/${mix_stem}.txt" ]; then echo "$d/${mix_stem}.txt"; return 0; fi; done; if [ -n "$ep_num" ]; then shopt -s nullglob nocaseglob; for d in "${candidate_dirs[@]}"; do for match in "$d"/*"${ep_num}"*.txt; do if [ -f "$match" ]; then shopt -u nullglob nocaseglob; echo "$match"; return 0; fi; done; done; shopt -u nullglob nocaseglob; fi; if [ -n "$date_str" ]; then shopt -s nullglob nocaseglob; for d in "${candidate_dirs[@]}"; do for match in "$d"/*"${date_str}"*.txt; do if [ -f "$match" ]; then shopt -u nullglob nocaseglob; echo "$match"; return 0; fi; done; done; shopt -u nullglob nocaseglob; fi; local clean_kw; clean_kw=$(echo "$mix_stem" | sed -E 's/MPlanetarian|Stream|of|Frequency|Part|WMI|Mix//gi' | tr '_-' ' ' | awk '{print $1}'); if [ -n "$clean_kw" ] && [ "${#clean_kw}" -ge 4 ]; then shopt -s nullglob nocaseglob; for d in "${candidate_dirs[@]}"; do for match in "$d"/*"${clean_kw}"*.txt; do if [ -f "$match" ]; then shopt -u nullglob nocaseglob; echo "$match"; return 0; fi; done; done; shopt -u nullglob nocaseglob; fi; if [ -d "${MIX_ARCHIVE_DIR:-$PWD}" ]; then if [ -n "$ep_num" ]; then local deep_match; deep_match=$(find "${MIX_ARCHIVE_DIR:-$PWD}" -maxdepth 3 -type f -name "*${ep_num}*.txt" ! -path "*/SPEK_OUTPUTS/*" 2>/dev/null | head -1); if [ -n "$deep_match" ] && [ -f "$deep_match" ]; then echo "$deep_match"; return 0; fi; fi; if [ -n "$date_str" ]; then local deep_match_date; deep_match_date=$(find "${MIX_ARCHIVE_DIR:-$PWD}" -maxdepth 3 -type f -name "*${date_str}*.txt" ! -path "*/SPEK_OUTPUTS/*" 2>/dev/null | head -1); if [ -n "$deep_match_date" ] && [ -f "$deep_match_date" ]; then echo "$deep_match_date"; return 0; fi; fi; fi; local tmp_tl="/tmp/Tracklist_${mix_stem}.txt"; { echo "=================================================="; echo "STREAM OF FREQUENCY - MIX TRACKLIST"; echo "=================================================="; echo "Mix File:       $mix_basename"; [ -n "$ep_num" ] && echo "Episode:        Episode $ep_num"; [ -n "$date_str" ] && echo "Recorded Date:  $date_str"; echo "Directory:      $mix_dir"; echo "Detected on:    $(date '+%Y-%m-%d %H:%M:%S')"; echo "--------------------------------------------------"; echo "A standalone .txt tracklist file was not yet found"; echo "directly on disk for this mix file."; echo ""; echo "To auto-generate complete tracklists from your DJ"; echo "history or audio metadata, launch Option 16 in the"; echo "MP Mix Archive Manager."; echo "=================================================="; } > "$tmp_tl" 2>/dev/null; if [ -f "$tmp_tl" ]; then echo "$tmp_tl"; return 0; fi; return 1
}
find_mix_cover() {
local mix_file="$1"; [ -z "$mix_file" ] && return 1; local mix_basename; mix_basename=$(basename "$mix_file"); local mix_stem="${mix_basename%.*}"; local mix_dir; mix_dir="$(dirname "$mix_file")"; local ep_num=""; if [[ "$mix_stem" =~ [_\ -]([0-9]{2,3})([_\ -]|$) ]]; then ep_num="${BASH_REMATCH[1]}"; fi; local date_str=""; if [[ "$mix_stem" =~ ([0-9]{4}-[0-9]{2}-[0-9]{2}) ]]; then date_str="${BASH_REMATCH[1]}"; fi; local candidate_dirs=("$mix_dir" "$mix_dir/COVERS" "${MIX_ARCHIVE_DIR:-$PWD}/COVERS" "$PWD/COVERS" "${MIX_ARCHIVE_DIR:-$PWD}" "$PWD" "$SCRIPT_DIR/COVERS" "$SCRIPT_DIR"); if command -v get_all_mix_archive_dirs &>/dev/null; then while IFS= read -r a_dir; do [ -n "$a_dir" ] && candidate_dirs+=("$a_dir" "$a_dir/COVERS"); done < <(get_all_mix_archive_dirs); fi; for d in "${candidate_dirs[@]}"; do for ext in png jpg jpeg webp; do if [ -f "$d/${mix_stem}.${ext}" ]; then echo "$d/${mix_stem}.${ext}"; return 0; fi; done; done; if [ -n "$ep_num" ]; then shopt -s nullglob nocaseglob; for d in "${candidate_dirs[@]}"; do for match in "$d"/*"${ep_num}"*.png "$d"/*"${ep_num}"*.jpg; do if [ -f "$match" ]; then shopt -u nullglob nocaseglob; echo "$match"; return 0; fi; done; done; shopt -u nullglob nocaseglob; fi; if [ -n "$date_str" ]; then shopt -s nullglob nocaseglob; for d in "${candidate_dirs[@]}"; do for match in "$d"/*"${date_str}"*.png "$d"/*"${date_str}"*.jpg; do if [ -f "$match" ]; then shopt -u nullglob nocaseglob; echo "$match"; return 0; fi; done; done; shopt -u nullglob nocaseglob; fi; if [ -d "${MIX_ARCHIVE_DIR:-$PWD}" ]; then if [ -n "$ep_num" ]; then local deep_cov; deep_cov=$(find "${MIX_ARCHIVE_DIR:-$PWD}" -maxdepth 3 -type f \( -name "*${ep_num}*.png" -o -name "*${ep_num}*.jpg" \) ! -path "*/SPEK_OUTPUTS/*" 2>/dev/null | head -1); if [ -n "$deep_cov" ] && [ -f "$deep_cov" ]; then echo "$deep_cov"; return 0; fi; fi; fi; for d in "${candidate_dirs[@]}"; do if [ -f "$d/Cover_4K.png" ]; then echo "$d/Cover_4K.png"; return 0; fi; if [ -f "$d/Cover.png" ]; then echo "$d/Cover.png"; return 0; fi; if [ -f "$d/Cover.jpg" ]; then echo "$d/Cover.jpg"; return 0; fi; if [ -f "$d/001.png" ]; then echo "$d/001.png"; return 0; fi; done; if [ -f "$SCRIPT_DIR/assets/Cover.png" ]; then echo "$SCRIPT_DIR/assets/Cover.png"; return 0; fi; return 1
}
find_mix_spek() {
local mix_file="$1"; [ -n "$mix_file" ] || return 1; local mix_stem; mix_stem="$(basename "${mix_file%.*}")"; [ -n "$mix_stem" ] || return 1; local -a dirs=()
add_spek_dir() {
local cand="$1"; local resolved seen; [ -n "$cand" ] && [ -d "$cand" ] || return 0; resolved="$(cd "$cand" 2>/dev/null && pwd -P)" || return 0; for seen in "${dirs[@]}"; do [ "$seen" = "$resolved" ] && return 0; done; dirs+=("$resolved")
}
add_spek_dir "$(dirname "$mix_file")"; add_spek_dir "${SPEK_DIR:-}"; if [ -n "${MIX_ARCHIVE_DIR:-}" ]; then add_spek_dir "${MIX_ARCHIVE_DIR%/}/SPEK_OUTPUTS"; if [ -n "${SPEK_DIR:-}" ] && [[ "$SPEK_DIR" != /* ]]; then add_spek_dir "${MIX_ARCHIVE_DIR%/}/${SPEK_DIR}"; fi; fi; add_spek_dir "${PWD}/SPEK_OUTPUTS"; if command -v get_all_mix_archive_dirs &>/dev/null; then local archive_dir; while IFS= read -r archive_dir; do [ -z "$archive_dir" ] && continue; add_spek_dir "${archive_dir%/}/SPEK_OUTPUTS"; add_spek_dir "$(dirname "$archive_dir")/SPEK_OUTPUTS"; done < <(get_all_mix_archive_dirs); fi; local spek_dir spek_name; for spek_dir in "${dirs[@]}"; do for spek_name in "${mix_stem}_spectrogram.png" "${mix_stem}.spek.png" "${mix_stem}.spek" "${mix_stem}_spectrogram.jpg"; do if [ -s "$spek_dir/$spek_name" ]; then echo "$spek_dir/$spek_name"; return 0; fi; done; done; return 1
}
open_startup_mix_spek() {
local saved_mode="${AUTO_PLAY_MIX_SELECTION:-latest}"; local selected_mix=""; AUTO_PLAY_MIX_SELECTION="latest"; selected_mix="$(select_startup_mix)" || true; AUTO_PLAY_MIX_SELECTION="$saved_mode"; if [ -z "$selected_mix" ] || [ ! -s "$selected_mix" ]; then return 0; fi; if is_remote_or_cloud_path "$selected_mix" && ! is_internet_connected; then return 0; fi; local spek=""; spek="$(find_mix_spek "$selected_mix" 2>/dev/null || true)"; if [ -z "$spek" ] || [ ! -s "$spek" ]; then return 0; fi; STARTUP_SPEK_NOTICE="Spectrogram: $(basename "$spek")"; open_cover_art_window "$spek" || open_path "$spek"
}
copy_to_clipboard() {
local text="$1"; local cmd; if [ "$OS_TYPE" = "macos" ] || [ "$OS_TYPE" = "wsl" ]; then cmd="pbcopy"; elif [ "$OS_TYPE" = "windows" ]; then cmd="clip.exe"; else if command -v wl-copy &>/dev/null; then cmd="wl-copy"; elif command -v xclip &>/dev/null; then cmd="xclip -selection clipboard"; elif command -v pbcopy &>/dev/null; then cmd="pbcopy"; elif command -v clip.exe &>/dev/null; then cmd="clip.exe"; fi; fi; if [ -n "$cmd" ]; then printf "%s" "$text" | $cmd; return 0; fi; return 1
}
# MP_TTY_AUDIO_MODE_BEGIN
# MP Mix Manager TTY Audio Mode.
# Menu option 37 on Linux runs scripts/MP_Desktop_CLI_Switch.sh, which leaves
# Plasma for a TTY login or brings the desktop back. The flag file keeps the
# mode across that logout. While it is set, playback stays in the terminal
# player and desktop windows stay closed.
MP_TTY_AUDIO_MODE_FILE="${HOME:-}/.config/mix-manager/tty_audio_mode"

mp_tty_audio_mode_active() {
    [ "${MP_MIX_MANAGER_TTY_MODE:-0}" = "1" ] && return 0
    [ -n "${MP_TTY_AUDIO_MODE_FILE:-}" ] && [ -f "$MP_TTY_AUDIO_MODE_FILE" ] && return 0
    return 1
}

mp_tty_audio_mode_load() {
    MP_TTY_AUDIO_MODE_FILE="${HOME:-}/.config/mix-manager/tty_audio_mode"
    if [ -f "$MP_TTY_AUDIO_MODE_FILE" ] || [ "${MP_MIX_MANAGER_TTY_MODE:-0}" = "1" ]; then
        export MP_MIX_MANAGER_TTY_MODE=1
        AUTO_SHOW_COVER_ON_STARTUP=false
        AUTO_PLAY_YOUTUBE_ON_STARTUP=false
        mp_tty_session_begin
    fi
}

mp_tty_audio_mode_enable() {
    MP_TTY_AUDIO_MODE_FILE="${HOME:-}/.config/mix-manager/tty_audio_mode"
    mkdir -p "${HOME:-}/.config/mix-manager" 2>/dev/null || true
    printf '1\n' > "$MP_TTY_AUDIO_MODE_FILE"
    export MP_MIX_MANAGER_TTY_MODE=1
    AUTO_SHOW_COVER_ON_STARTUP=false
    AUTO_PLAY_YOUTUBE_ON_STARTUP=false
    mp_tty_session_begin
}

# An SSH login owns a pts and never a /dev/ttyN virtual console. It also has no
# display of its own, so the machine-wide desktop switch would either fail or,
# with X11 forwarding, stop the remote user's Plasma session. The mode is still
# real for this login: the terminal player, closed desktop windows, and the
# console restore all apply. It is not written to the flag file, because that
# file would then force the physical desktop into TTY Audio Mode after logout.
mp_tty_on_ssh_session() {
    [ -n "${SSH_CONNECTION:-}${SSH_CLIENT:-}" ] && return 0
    case "${SSH_TTY:-}" in /dev/*) return 0 ;; esac
    return 1
}

mp_tty_audio_mode_enable_session() {
    export MP_MIX_MANAGER_TTY_MODE=1
    AUTO_SHOW_COVER_ON_STARTUP=false
    AUTO_PLAY_YOUTUBE_ON_STARTUP=false
    mp_tty_session_begin
}

# The kernel keeps the last termios state. Restore echo, canonical input,
# and the cursor on the way out, including SEGV. INT and TERM still go
# through exit_mix_manager, which calls this same restore.
mp_tty_restore_terminal() {
    stty sane </dev/tty >/dev/tty 2>/dev/null || stty sane 2>/dev/null || true
    printf '\033[?25h\033[?7h\033[?1049l' >/dev/tty 2>/dev/null || printf '\033[?25h\033[?7h\033[?1049l' 2>/dev/null || true
}

mp_tty_crash_restore() {
    trap - SEGV EXIT INT TERM HUP
    MP_TTY_ABNORMAL_EXIT=1
    mp_tty_restore_terminal
    printf '\n[!] Application terminated.\n' >/dev/tty 2>/dev/null || printf '\n[!] Application terminated.\n'
    exit 139
}

mp_tty_on_linux_console() {
    local name=""
    name="$(tty 2>/dev/null || true)"
    case "$name" in
        /dev/tty[0-9]|/dev/tty[0-9][0-9]|/dev/console) return 0 ;;
    esac
    return 1
}

# Nice and realtime I/O only on the console service or a real virtual console.
# A desktop confirmation must not renice the Plasma session.
mp_tty_tune_priority() {
    [ "${MP_TTY_PRIORITY_TUNED:-0}" = "1" ] && return 0
    if [ "${MP_TTY_KIOSK:-0}" != "1" ] && ! mp_tty_on_linux_console; then
        return 0
    fi
    MP_TTY_PRIORITY_TUNED=1
    renice -n -10 -p $$ >/dev/null 2>&1 || true
    if command -v ionice >/dev/null 2>&1; then
        ionice -c 1 -n 0 -p $$ >/dev/null 2>&1 || ionice -c 2 -n 0 -p $$ >/dev/null 2>&1 || true
    fi
}

mp_tty_session_begin() {
    [ "${MP_TTY_SESSION_READY:-0}" = "1" ] && return 0
    MP_TTY_SESSION_READY=1
    export PYTHONUNBUFFERED=1
    export MP_MIX_MANAGER_TTY_MODE=1
    if [ "${MP_TTY_TRAPS_READY:-0}" != "1" ]; then
        MP_TTY_TRAPS_READY=1
        trap 'mp_tty_crash_restore' SEGV
    fi
    mp_tty_tune_priority
}

mp_tty_audio_mode_disable() {
    MP_TTY_AUDIO_MODE_FILE="${HOME:-}/.config/mix-manager/tty_audio_mode"
    rm -f "$MP_TTY_AUDIO_MODE_FILE" 2>/dev/null || true
    export MP_MIX_MANAGER_TTY_MODE=0
}

# 0 = refused because TTY Audio Mode is on. 1 = desktop actions may proceed.
mp_tty_skip_desktop() {
    mp_tty_audio_mode_active || return 1
    local what="${1:-This action}"
    echo -e "\n${BOLD}${YELLOW}MP Mix Manager TTY Audio Mode${NC}"
    echo -e "${YELLOW}${what} needs a graphical desktop, so it stays closed.${NC}"
    echo -e "${DIM}Audio stays in the terminal player. Option 37 returns to the desktop.${NC}"
    return 0
}

# tty     = a graphical session, so option 37 drops to the text console
# desktop = the boot target is already the text console, so option 37 returns to Plasma
# here    = already a text console, and the desktop login is still the boot target
_mp_tty_switch_target() {
    # An SSH login is already a text session. Taking the machine's console would
    # log the seated user out (or fail with no local seat), so option 37 only
    # turns the mode on for this login.
    if [ -n "${MP_TTY_SESSION_ONLY:-}" ] || mp_tty_on_ssh_session; then
        printf '%s\n' session
        return 0
    fi
    if [ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]; then
        printf '%s\n' tty
        return 0
    fi
    if [ "$(systemctl get-default 2>/dev/null || true)" = "multi-user.target" ]; then
        printf '%s\n' desktop
        return 0
    fi
    printf '%s\n' here
}

manage_linux_tty_desktop_switch() {
    if [ "${OS_TYPE:-}" != "linux" ]; then
        echo -e "\n${YELLOW}Linux TTY Desktop Switcher is available on Linux only.${NC}"
        press_enter
        return 0
    fi
    local switch="$SCRIPT_DIR/scripts/MP_Desktop_CLI_Switch.sh"
    if [ ! -f "$switch" ] && [ -f "$SCRIPT_DIR/MP_Desktop_CLI_Switch.sh" ]; then
        switch="$SCRIPT_DIR/MP_Desktop_CLI_Switch.sh"
    fi
    if [ ! -f "$switch" ]; then
        echo -e "\n${RED}MP_Desktop_CLI_Switch.sh was not found.${NC}"
        press_enter
        return 1
    fi
    local target ans="" rc=0
    target="$(_mp_tty_switch_target)"
    echo
    case "$target" in
        desktop)
            echo -e "${BOLD}${CYAN}Linux TTY Desktop Switcher${NC}"
            echo -e "This returns to the Plasma login screen and turns ${BOLD}MP Mix Manager TTY Audio Mode${NC} off."
            printf '%s' "Return to the desktop now? [y/N]: "
            read -r ans || ans=""
            case "$ans" in
                y|Y|yes|YES)
                    mp_tty_audio_mode_disable
                    echo -e "${GREEN}MP Mix Manager TTY Audio Mode is off.${NC}"
                    bash "$switch" || rc=$?
                    if [ "$rc" -ne 0 ]; then
                        echo -e "${YELLOW}The desktop login did not start.${NC}"
                        press_enter
                    fi
                    return "$rc"
                    ;;
            esac
            echo -e "${DIM}Staying on this console.${NC}"
            press_enter
            return 0
            ;;
        tty)
            echo -e "${BOLD}${CYAN}Linux TTY Desktop Switcher${NC}"
            echo -e "This enables ${BOLD}MP Mix Manager TTY Audio Mode${NC} and leaves the desktop for a text console."
            echo -e "MP Mix Manager opens on tty1 and restarts if it exits. Playback uses the terminal player."
            echo -e "Ctrl+Alt+F2 stays a login shell. Liquid Glass, MP Gui, and the visualizer stay closed."
            echo -e "Option 37 on the TTY turns the mode off and brings the desktop login back."
            printf '%s' "Switch to the TTY now? [y/N]: "
            read -r ans || ans=""
            case "$ans" in
                y|Y|yes|YES)
                    mp_tty_audio_mode_enable
                    echo -e "${GREEN}MP Mix Manager TTY Audio Mode is on.${NC}"
                    bash "$switch" || rc=$?
                    if [ "$rc" -ne 0 ]; then
                        echo -e "${YELLOW}The desktop is still up. TTY Audio Mode stays on in this window.${NC}"
                        press_enter
                    fi
                    return "$rc"
                    ;;
            esac
            echo -e "${DIM}Left the desktop session as it is.${NC}"
            press_enter
            return 0
            ;;
        session)
            echo -e "${BOLD}${CYAN}Linux TTY Desktop Switcher${NC}"
            echo -e "This is an SSH login, so only ${BOLD}MP Mix Manager TTY Audio Mode${NC} changes for this session."
            echo -e "The desktop on this machine and its login are left alone."
            echo -e "Playback uses the terminal player. Liquid Glass, MP Gui, and the visualizer stay closed."
            printf '%s' "Enable MP Mix Manager TTY Audio Mode for this SSH session? [y/N]: "
            read -r ans || ans=""
            case "$ans" in
                y|Y|yes|YES)
                    mp_tty_audio_mode_enable_session
                    echo -e "${GREEN}MP Mix Manager TTY Audio Mode is on for this session.${NC}"
                    press_enter
                    return 0
                    ;;
            esac
            echo -e "${DIM}TTY Audio Mode was not changed.${NC}"
            press_enter
            return 0
            ;;
        *)
            echo -e "${BOLD}${CYAN}Linux TTY Desktop Switcher${NC}"
            echo -e "This console is already a text session. Enabling ${BOLD}MP Mix Manager TTY Audio Mode${NC} keeps audio in the terminal player."
            printf '%s' "Enable MP Mix Manager TTY Audio Mode? [y/N]: "
            read -r ans || ans=""
            case "$ans" in
                y|Y|yes|YES)
                    mp_tty_audio_mode_enable
                    echo -e "${GREEN}MP Mix Manager TTY Audio Mode is on.${NC}"
                    press_enter
                    return 0
                    ;;
            esac
            echo -e "${DIM}TTY Audio Mode was not changed.${NC}"
            press_enter
            return 0
            ;;
    esac
}
# MP_TTY_AUDIO_MODE_END
launch_in_terminal() {
local title="$1"; local cmd="$2"; local mode="${3:-tab}"; if mp_tty_audio_mode_active; then echo -e "\n${BOLD}${CYAN}${title}${NC} ${DIM}(MP Mix Manager TTY Audio Mode, this console)${NC}\n"; local _tty_rc=0; PYTHONUNBUFFERED=1 bash -c "$cmd" || _tty_rc=$?; mp_tty_restore_terminal; return $_tty_rc; fi; if [ "$OS_TYPE" = "macos" ]; then if [ "${TERM_PROGRAM:-}" = "iTerm.app" ]; then
osascript - "$cmd" <<'APPLESCRIPT' &>/dev/null
on run argv
    set cmdText to item 1 of argv
    tell application "iTerm"
        activate
        if (count of windows) = 0 then
            create window with default profile
        end if
        tell current window
            create tab with default profile
            tell current session of current tab
                write text cmdText
            end tell
        end tell
    end tell
end run
APPLESCRIPT
return 0; fi; if [ "$mode" = "window" ]; then
osascript - "$cmd" <<'APPLESCRIPT' &>/dev/null
on run argv
    tell application "Terminal"
        activate
        do script (item 1 of argv)
    end tell
end run
APPLESCRIPT
return 0; fi; local launch_result=""
launch_result="$(osascript - "$cmd" <<'APPLESCRIPT'
on run argv
    set cmdText to item 1 of argv
    tell application "System Events"
        tell process "Terminal"
            set frontmost to true
            key code 53
        end tell
    end tell
    delay 0.1
    set beforeCount to 0
    tell application "System Events"
        tell process "Terminal"
            repeat with w in windows
                try
                    set beforeCount to beforeCount + (count of radio buttons of tab group 1 of w)
                end try
            end repeat
        end tell
    end tell
    tell application "Terminal"
        set oldIds to {}
        repeat with w in windows
            try
                set end of oldIds to (id of w as integer) as string
            end try
        end repeat
    end tell
    ignoring application responses
        tell application "System Events"
            tell process "Terminal"
                set frontmost to true
                click button 1 of tab group 1 of window 1
            end tell
        end tell
    end ignoring
    delay 0.7
    set afterCount to 0
    tell application "System Events"
        tell process "Terminal"
            repeat with w in windows
                try
                    set afterCount to afterCount + (count of radio buttons of tab group 1 of w)
                end try
            end repeat
        end tell
    end tell
    tell application "Terminal"
        set targetWin to missing value
        repeat with w in windows
            try
                set wid to (id of w as integer) as string
                set known to false
                repeat with oldId in oldIds
                    if (oldId as string) is equal to wid then set known to true
                end repeat
                if not known then
                    set hist to history of selected tab of w
                    set nm to name of w
                    if (count of hist) < 900 and hist contains "Last login" and nm does not contain "grok" and nm does not contain "ffmpeg" and nm does not contain "Mix Archive" then
                        set targetWin to w
                        exit repeat
                    end if
                end if
            end try
        end repeat
        if targetWin is not missing value then
            do script cmdText in selected tab of targetWin
            if afterCount > beforeCount then
                return "tab"
            end if
            return "window"
        end if
        do script cmdText
        return "fallback"
    end tell
end run
APPLESCRIPT
)" || launch_result="fail"
case "$launch_result" in tab*|window*|fallback*) return 0 ;; esac
osascript - "$cmd" <<'APPLESCRIPT' &>/dev/null
on run argv
    tell application "Terminal" to do script (item 1 of argv)
end run
APPLESCRIPT
return 0; elif [ "$OS_TYPE" = "windows" ]; then if command -v wt.exe &>/dev/null; then if [ "$mode" = "tab" ]; then wt.exe new-tab --title "$title" bash -c "$cmd" >/dev/null 2>&1 &
else wt.exe -w new --title "$title" bash -c "$cmd" >/dev/null 2>&1 &
fi; return 0; elif command -v start >/dev/null 2>&1; then start "$title" bash -c "$cmd" >/dev/null 2>&1 &
return 0; elif command -v cmd.exe &>/dev/null; then cmd.exe /c start "$title" bash -c "$cmd" >/dev/null 2>&1 &
return 0; fi; elif [ "$OS_TYPE" = "wsl" ]; then if command -v wt.exe &>/dev/null; then wt.exe -w 0 nt --title "$title" wsl.exe -e bash -c "$cmd" >/dev/null 2>&1 &
return 0; fi; fi; if [ "$mode" = "window" ]; then local _k_extra=(); if [[ "$title" == *"Mini"* || "$title" == *"Micro"* ]]; then _k_extra=(--profile MP_Mini_Player --hide-menubar --hide-tabbar); fi; if command -v konsole >/dev/null 2>&1; then nohup konsole "${_k_extra[@]}" --separate --workdir "$PWD" -p tabtitle="$title" -e bash -c "$cmd" >/dev/null 2>&1 &
return 0; elif command -v xdg-terminal-exec &>/dev/null; then nohup xdg-terminal-exec bash -c "$cmd" >/dev/null 2>&1 &
return 0; elif command -v gnome-terminal &>/dev/null; then nohup gnome-terminal --title="$title" -- bash -c "$cmd" >/dev/null 2>&1 &
return 0; elif command -v xterm &>/dev/null; then nohup xterm -T "$title" -e bash -c "$cmd" >/dev/null 2>&1 &
return 0; fi; else local qdbus_bin=""; if command -v qdbus-qt6 &>/dev/null; then qdbus_bin="qdbus-qt6"; elif command -v qdbus &>/dev/null; then qdbus_bin="qdbus"; fi; if [ -n "$qdbus_bin" ]; then local k_svc="${KONSOLE_DBUS_SERVICE:-}"; local k_win="${KONSOLE_DBUS_WINDOW:-}"; if [ -z "$k_svc" ]; then k_svc=$("$qdbus_bin" 2>/dev/null | grep -m1 -E "org\.kde\.konsole-[0-9]+" || true); fi; k_svc=$(echo "$k_svc" | xargs); if [ -n "$k_svc" ]; then if [ -z "$k_win" ] || ! "$qdbus_bin" "$k_svc" "$k_win" org.kde.konsole.Window.sessionCount &>/dev/null; then for candidate_win in "/Windows/1" "/Windows/2" "/Windows/3"; do if "$qdbus_bin" "$k_svc" "$candidate_win" org.kde.konsole.Window.sessionCount &>/dev/null; then k_win="$candidate_win"; break; fi; done; fi; if [ -n "$k_win" ]; then local session_id; session_id=$("$qdbus_bin" "$k_svc" "$k_win" org.kde.konsole.Window.newSession "" "$PWD" 2>/dev/null || true); session_id=$(echo "$session_id" | xargs); if [ -n "$session_id" ] && [ "$session_id" -gt 0 ] 2>/dev/null; then "$qdbus_bin" "$k_svc" "/Sessions/$session_id" org.kde.konsole.Session.setTitle 1 "$title" 2>/dev/null || true; for ((_w=0; _w<25; _w++)); do local disp; disp=$("$qdbus_bin" "$k_svc" "/Sessions/$session_id" org.kde.konsole.Session.getAllDisplayedText 2>/dev/null || true); if [[ "$disp" =~ (\$) || "$disp" =~ (\#) || "$disp" =~ (@) ]]; then break; fi; sleep 0.08; done; if "$qdbus_bin" "$k_svc" "/Sessions/$session_id" org.kde.konsole.Session.runCommand "$cmd" &>/dev/null; then sleep 0.25; local check_disp; check_disp=$("$qdbus_bin" "$k_svc" "/Sessions/$session_id" org.kde.konsole.Session.getAllDisplayedText 2>/dev/null || true); if [[ "$check_disp" =~ \$\ $ ]] || [[ "$check_disp" =~ @.*:\~.*\$ ]]; then "$qdbus_bin" "$k_svc" "/Sessions/$session_id" org.kde.konsole.Session.runCommand "$cmd" &>/dev/null || true; fi; return 0; else local child_pid; child_pid=$("$qdbus_bin" "$k_svc" "/Sessions/$session_id" org.kde.konsole.Session.processId 2>/dev/null || true); [ -n "$child_pid" ] && [ "$child_pid" -gt 0 ] 2>/dev/null && kill -9 "$child_pid" 2>/dev/null || true; fi; fi; fi; fi; fi; if command -v konsole >/dev/null 2>&1; then local _k_extra_f=(); if [[ "$title" == *"Mini"* || "$title" == *"Micro"* ]]; then _k_extra_f=(--profile MP_Mini_Player --hide-menubar --hide-tabbar); fi; nohup konsole "${_k_extra_f[@]}" --separate --workdir "$PWD" -p tabtitle="$title" -e bash -c "$cmd" >/dev/null 2>&1 &
return 0; elif command -v xdg-terminal-exec &>/dev/null; then nohup xdg-terminal-exec bash -c "$cmd" >/dev/null 2>&1 &
return 0; elif command -v gnome-terminal &>/dev/null; then nohup gnome-terminal --tab --title="$title" --working-directory="$PWD" -- bash -c "$cmd" >/dev/null 2>&1 &
return 0; elif command -v xfce4-terminal &>/dev/null; then local xfce_cmd; xfce_cmd="$(printf '%q' "$cmd")"; nohup xfce4-terminal --tab --title="$title" --working-directory="$PWD" -e "bash -lc ${xfce_cmd}" &>/dev/null &
return 0; fi; fi; return 1
}
toggle_mp_audio_player() {
local mp_py="$SCRIPT_DIR/scripts/MP_Audio_Player.py"; [ ! -f "$mp_py" ] && mp_py="$SCRIPT_DIR/MP_Audio_Player.py"; [ -f "$mp_py" ] && "${MP_PY_BIN:-python3}" "$mp_py" --toggle --only-if-running &>/dev/null &
}
# Drop the menu's LINES and COLUMNS before starting MP Audio Player.
# A new window must read its own size. Those variables belong to this menu.
_run_mp_audio_player() {
    # env cannot call a python3() function. A bare name hits the Windows Store alias.
    local bin="$1"
    shift
    if [ "$bin" = "python3" ] || [ "$bin" = "python" ] || [ "$bin" = "py" ]; then
        if command -v mp_python_bin >/dev/null 2>&1; then
            bin="$(mp_python_bin)"
        elif [ -n "${MP_PYTHON:-}" ]; then
            bin="$MP_PYTHON"
        fi
    fi
    local rc=0
    # The player can start while the terminal is mid-stretch. Its console can
    # still report the old 80x24 buffer even though this menu has already been
    # painted at the real size, which made the first Play DJ Mixes draw a
    # narrow frame that scrolled its own header away. Refresh the grid now and
    # pass the numbers this shell actually painted; the player only trusts
    # them for the first few seconds, so a later resize still comes from the
    # live console.
    update_terminal_geometry 1 >/dev/null 2>&1 || true
    local -a grid_env=()
    if [[ "${_TERM_COLS:-}" =~ ^[0-9]+$ && "${_TERM_LINES:-}" =~ ^[0-9]+$ ]]; then
        grid_env=(MP_TERM_COLS="$_TERM_COLS" MP_TERM_LINES="$_TERM_LINES")
    fi
    if type mp_tty_audio_mode_active >/dev/null 2>&1 && mp_tty_audio_mode_active; then
        env -u LINES -u COLUMNS PYTHONUNBUFFERED=1 MP_MIX_MANAGER_TTY_MODE=1 "${grid_env[@]}" "$bin" "$@" || rc=$?
        type mp_tty_restore_terminal >/dev/null 2>&1 && mp_tty_restore_terminal
        return "$rc"
    fi
    env -u LINES -u COLUMNS "${grid_env[@]}" "$bin" "$@"
}
# True while MP Gui is in its Vertical (portrait) window. M publishes the
# shape on every press, so the menu can read it and give the spare rows back
# to the list. Horizontal keeps the classic single-column spacing.
_mp_gui_vertical_menu() {
  [ "${MP_GUI_SESSION:-0}" = "1" ] || return 1
  local f="${HOME}/.config/mix-manager/gui_window_shape.$$" shape=""
  [ -f "$f" ] || return 1
  IFS= read -r shape < "$f" 2>/dev/null || shape=""
  shape="${shape//$'\r'/}"
  case "$shape" in
    VERTICAL|vertical|Vertical) return 0 ;;
  esac
  return 1
}
# MP Gui's Visualization button. The menu runs the same companion window
# behind itself that the Liquid Player has behind it, and this turns that
# window off and back on without closing it: the visualizer reads the flag and
# unmaps or maps the one window MP Gui owns, so its geometry, preset and place
# in the stack survive. Only ``gui_visible`` is written, so the Liquid Player's
# own button state is left exactly as it was.
_mp_gui_visualizer_state_py() {
  local py_bin="${MP_PY:-}"
  if [ -z "$py_bin" ] || [ ! -x "$py_bin" ]; then
    py_bin="$(command -v python3 2>/dev/null || command -v python 2>/dev/null || true)"
  fi
  [ -n "$py_bin" ] || return 1
  local vis_mod="$SCRIPT_DIR/scripts/liquid_player_visualizer.py"
  [ -f "$vis_mod" ] || vis_mod="$SCRIPT_DIR/liquid_player_visualizer.py"
  [ -f "$vis_mod" ] || return 1
  "$py_bin" "$vis_mod" "$@" 2>/dev/null
}
_mp_gui_visualizer_on() {
  local state=""
  state="$(_mp_gui_visualizer_state_py --gui-visible)" || return 1
  [ "$state" = "on" ]
}
_toggle_mp_gui_visualizer() {
  # Only meaningful inside MP Gui: a plain console has no companion window.
  if [ "${MP_GUI_SESSION:-0}" != "1" ]; then
    [ "${MP_LIQUID_GLASS:-0}" = "1" ] || { launch_mp_liquid_visualizer; return 0; }
  fi
  local was_on=1
  _mp_gui_visualizer_on || was_on=0
  if [ "$was_on" -eq 1 ]; then
    _mp_gui_visualizer_state_py --set-gui-visible off || return 1
  else
    _mp_gui_visualizer_state_py --set-gui-visible on || return 1
    # Turning it back on with no companion alive (the user closed it, or MP Gui
    # was opened with --no-visualizer) has to start the window again.
    _mp_gui_visualizer_ensure_running
  fi
  play_sound_effect "click" 2>/dev/null || true
  return 0
}
_mp_gui_visualizer_ensure_running() {
  [ "${MP_GUI_SESSION:-0}" = "1" ] || return 0
  local running=1
  if command -v _mp_gui_vis_running >/dev/null 2>&1; then
    _mp_gui_vis_running || running=0
  else
    # No MP_Gui.sh helper (a hand-started menu): ask the session module.
    local py_bin="${MP_PY:-python3}"
    "$py_bin" - "$SCRIPT_DIR" <<'PYVIS' >/dev/null 2>&1 || running=0
import sys
from pathlib import Path
root = Path(sys.argv[1])
sys.path.insert(0, str(root))
sys.path.insert(0, str(root / "scripts"))
from liquid_player_visualizer import companion_visualizer_running
raise SystemExit(0 if companion_visualizer_running(True) else 1)
PYVIS
  fi
  [ "$running" -eq 1 ] && return 0
  local py_bin="${MP_PY:-}"
  if [ -z "$py_bin" ] || [ ! -x "$py_bin" ]; then
    py_bin="$(command -v python3 2>/dev/null || command -v python 2>/dev/null || true)"
  fi
  [ -n "$py_bin" ] || return 1
  local vis_py="$SCRIPT_DIR/scripts/MP_Liquid_Visualizer.py"
  [ ! -f "$vis_py" ] && vis_py="$SCRIPT_DIR/scripts/mp_liquid_visualizer_vulkan.py"
  [ -f "$vis_py" ] || return 1
  mkdir -p "$HOME/.config/mix-manager" 2>/dev/null || true
  # This is MP Gui's own companion, not a window after the player returns:
  # the player retires its own background, and this only restores the menu's
  # when the Visualization button is switched back on with none alive.
  # shellcheck disable=SC2086
  ( MP_VISUALIZER_COMPANION=1 MP_VISUALIZER_MATCH_GUI=1 \
      "$py_bin" "$vis_py" --preset random >> "$HOME/.config/mix-manager/liquid_visualizer.log" 2>&1 & )
  disown 2>/dev/null || true
  return 0
}
# M in MP Gui toggles Vertical (portrait, text at 80%) and the normal
# Horizontal window. The glass host reads this file. It does not bind M,
# because search types that letter. Outside MP Gui, M still opens the player.
_toggle_mp_gui_window_shape() {
  local dir="${HOME}/.config/mix-manager"
  local f="$dir/gui_window_shape.$$"
  mkdir -p "$dir" 2>/dev/null || true
  local cur="HORIZONTAL"
  if [ -f "$f" ]; then
    IFS= read -r cur < "$f" || cur="HORIZONTAL"
  fi
  cur="${cur//$'\r'/}"
  case "$cur" in
    VERTICAL|vertical) cur="HORIZONTAL" ;;
    *) cur="VERTICAL" ;;
  esac
  local tmp="$dir/.gui_window_shape.$$.tmp"
  printf '%s\n' "$cur" > "$tmp" && mv -f "$tmp" "$f"
}
_mp_key_m() {
  if [ "${MP_GUI_SESSION:-0}" = "1" ]; then
    _toggle_mp_gui_window_shape
    return 0
  fi
  launch_mp_audio_player_window
}
# M on the main screen opens the normal player. Mini and Micro stay inside
# an already-open player window. The Mini profile is 74x14 and 30% opacity,
# and that window was opening gray and empty.
launch_mp_audio_player_window() {
    if mp_tty_audio_mode_active; then
        manage_mp_audio_player
        return 0
    fi
    local mp_py="$SCRIPT_DIR/scripts/MP_Audio_Player.py"
    [ ! -f "$mp_py" ] && mp_py="$SCRIPT_DIR/scripts/MP_Audio_Player.py"
    if [ -f "$mp_py" ]; then
        if [ -f "$SCRIPT_DIR/venv/bin/activate" ]; then
            source "$SCRIPT_DIR/venv/bin/activate"
        fi
        local py_bin
        py_bin="$(mp_python_bin)"

        if _run_mp_audio_player "$py_bin" "$mp_py" --new-window &>/dev/null; then return 0; fi
        launch_in_terminal "MP Audio Player" "env -u LINES -u COLUMNS \"$py_bin\" \"$mp_py\" --interactive" "window"
    fi
}
# MP Gui runs the same program with --manager. That window is the manager,
# not the MP Liquid player. A plain pgrep of the script name used to treat
# the GUI as an already-open player, so L did nothing.
# macOS pgrep -a prints only the pid, so the command match never saw either
# process. Linux pgrep -l drops the arguments, so --manager needs -a there.
# MP Gui and MP Liquid Player are capped at four windows (mp_instance_limit.py).
_mp_instance_limit_sh() {
    local s
    for s in "$SCRIPT_DIR/scripts/mp_instance_limit.sh" "$SCRIPT_DIR/mp_instance_limit.sh"; do
        if [ -f "$s" ]; then
            printf '%s\n' "$s"
            return 0
        fi
    done
    return 1
}
_mp_instance_source() {
    local s
    s="$(_mp_instance_limit_sh)" || return 1
    # shellcheck disable=SC1090
    source "$s"
    return 0
}
_mp_instance_limit_reached() {
    local role="$1"
    _mp_instance_source || return 1
    mp_instance_check "$role"
    [ $? -eq 3 ]
}
_mp_instance_announce_limit() {
    local role="$1" label
    case "$role" in
        gui) label="MP Gui" ;;
        player) label="MP Liquid Player" ;;
        *) label="MP Mix Manager" ;;
    esac
    echo -e "\n${YELLOW}${label} is already open 4 times. Close a window before opening another (4 is the maximum).${NC}\n"
    _mp_instance_source || return 0
    mp_instance_notify_limit "$role" || true
    mp_instance_focus "$role" || true
    return 0
}
_mp_liquid_glass_process_lines() {
    if [ "$(uname -s)" = "Darwin" ]; then
        pgrep -fl 'MP_Audio_Player_Liquid_Glas[s]' 2>/dev/null || true
    else
        pgrep -af 'MP_Audio_Player_Liquid_Glas[s]' 2>/dev/null || true
    fi
}
_mp_liquid_player_running() {
    local line
    while IFS= read -r line; do
        case "$line" in
            *--manager*) continue ;;
            *MP_Audio_Player_Liquid_Glass*) return 0 ;;
        esac
    done < <(_mp_liquid_glass_process_lines)
    return 1
}
# Raise the Liquid Player and move the pointer into it.
# 0 = focused, 1 = window not ready, 2 = no window manager tool.
# On macOS, wmctrl is absent. Returning 2 used to end the launch while the
# new window stayed behind a fullscreen Terminal.
_focus_mp_liquid_player() {
    if [ "$(uname -s)" = "Darwin" ]; then
        local _focus_sh="$SCRIPT_DIR/scripts/mp_gui_focus.sh"
        [ ! -f "$_focus_sh" ] && _focus_sh="$SCRIPT_DIR/mp_gui_focus.sh"
        if [ -f "$_focus_sh" ]; then
            # shellcheck disable=SC1091
            source "$_focus_sh"
            if declare -F mp_player_raise_host >/dev/null 2>&1 && mp_player_raise_host; then
                return 0
            fi
        fi
        return 1
    fi
    local py="$SCRIPT_DIR/scripts/window_mouse_focus.py"
    [ ! -f "$py" ] && py="$SCRIPT_DIR/window_mouse_focus.py"
    if [ -f "$py" ] && command -v python3 >/dev/null 2>&1; then
        "${MP_PY_BIN:-python3}" "$py"
        return $?
    fi
    if command -v wmctrl >/dev/null 2>&1; then
        wmctrl -a "MP Audio Player (Liquid Glass" 2>/dev/null && return 0
    fi
    return 2
}
# One Liquid Glass launch at a time, up to the four-window cap. mkdir is
# atomic, so startup autoplay and the fallback launch cannot both pass before
# either process exists. A fifth window is refused; the cap itself lives in
# mp_instance_limit.py and is shared with every other launcher.
_liquid_glass_claim_launch() {
    local lockdir="${HOME}/.config/mix-manager/liquid_glass_launch.lock"
    local oldp="" self_pid="${BASHPID:-$$}"
    # $$ does not change inside ( ). Two startup jobs would look like one owner.
    local _lg_line="" _lg_running=0
    while IFS= read -r _lg_line; do
        case "$_lg_line" in
            *--manager*) continue ;;
            *MP_Audio_Player_Liquid_Glass*) _lg_running=$((_lg_running + 1)) ;;
        esac
    done < <(_mp_liquid_glass_process_lines)
    if [ "$_lg_running" -ge 4 ]; then
        return 1
    fi
    if declare -F _mp_instance_limit_reached >/dev/null 2>&1 && _mp_instance_limit_reached player; then
        return 1
    fi
    mkdir -p "${HOME}/.config/mix-manager" 2>/dev/null || true
    if [ -d "$lockdir" ]; then
        IFS= read -r oldp < "$lockdir/pid" 2>/dev/null || oldp=""
        if [[ "$oldp" =~ ^[0-9]+$ ]] && kill -0 "$oldp" 2>/dev/null; then
            [ "$oldp" = "$self_pid" ] && return 0
            return 1
        fi
        rm -rf "$lockdir" 2>/dev/null || true
    fi
    if ! mkdir "$lockdir" 2>/dev/null; then
        return 1
    fi
    echo "$self_pid" > "$lockdir/pid" 2>/dev/null || true
    return 0
}
_liquid_glass_release_launch() {
    local lockdir="${HOME}/.config/mix-manager/liquid_glass_launch.lock"
    local oldp="" self_pid="${BASHPID:-$$}"
    IFS= read -r oldp < "$lockdir/pid" 2>/dev/null || oldp=""
    if [ "$oldp" = "$self_pid" ]; then
        rm -rf "$lockdir" 2>/dev/null || true
    fi
}
launch_mp_audio_player_liquid_glass() {
    if mp_tty_audio_mode_active; then
        echo -e "\n${BOLD}${YELLOW}MP Mix Manager TTY Audio Mode${NC}"
        echo -e "${YELLOW}Liquid Glass stays closed on this console. Opening the terminal player.${NC}\n"
        manage_mp_audio_player
        return 0
    fi
    local audio_file="${1:-}"
    local seek_pos="${2:-}"
    local mode="${3:-MIX_ARCHIVE}"
    local os_type="$(uname -s)"
    local arch_type="$(uname -m)"
    local py=""
    local backend_name="OpenGL"

# Resolve the install tree by marker file. No user name or version is assumed.
    local BASE_DIR="$SCRIPT_DIR"
    if [ ! -f "$BASE_DIR/MP_Audio_Player_Liquid_Glass_OpenGL.py" ] && [ ! -f "$BASE_DIR/MP_Audio_Player_Liquid_Glass.py" ]; then
        local _lib="$SCRIPT_DIR/scripts/lib/mp_install_dir.sh"
        [ ! -f "$_lib" ] && _lib="$SCRIPT_DIR/lib/mp_install_dir.sh"
        # shellcheck source=/dev/null
        [ -f "$_lib" ] && . "$_lib"
        local _found=""
        if command -v mp_find_install_dir >/dev/null 2>&1; then
            _found="$(mp_find_install_dir MP_Audio_Player_Liquid_Glass_OpenGL.py 2>/dev/null || true)"
            [ -z "$_found" ] && _found="$(mp_find_install_dir MP_Audio_Player_Liquid_Glass.py 2>/dev/null || true)"
        fi
        if [ -z "$_found" ]; then
            for _c in $(ls -d "$HOME"/MP*ix*anager* 2>/dev/null | sort -rV); do
                if [ -f "$_c/MP_Audio_Player_Liquid_Glass_OpenGL.py" ] || [ -f "$_c/MP_Audio_Player_Liquid_Glass.py" ] || [ -f "$_c/MP_Audio_Player_Liquid_Glass_macOS.py" ]; then
                    _found="$_c"
                    break
                fi
            done
        fi
        [ -n "$_found" ] && BASE_DIR="$_found"
    fi

    if [ "$os_type" = "Darwin" ]; then
        py="$BASE_DIR/MP_Audio_Player_Liquid_Glass_OpenGL_macOS.py"
        [ ! -f "$py" ] && py="$BASE_DIR/scripts/MP_Audio_Player_Liquid_Glass_OpenGL_macOS.py"
        backend_name="OpenGL (macOS)"
        if [ ! -f "$py" ]; then
            if [ "$arch_type" != "arm64" ]; then
                echo -e "\n${RED}Liquid Glass Metal mode requires Apple Silicon (M1/M2/M3/M4+). Intel Macs are not supported.${NC}\n"
                manage_mp_audio_player
                return
            fi
            py="$BASE_DIR/MP_Audio_Player_Liquid_Glass_macOS.py"
            [ ! -f "$py" ] && py="$BASE_DIR/scripts/MP_Audio_Player_Liquid_Glass_macOS.py"
            backend_name="Metal (Apple Silicon)"
        fi
    elif [ "$os_type" = "Linux" ] || [[ "$os_type" =~ ^(MINGW|MSYS|CYGWIN) ]]; then
    # Ensure we are in the correct base directory before running the player
        cd "$BASE_DIR" || cd "$SCRIPT_DIR" || exit 1
        local backend="${LIQUID_GLASS_BACKEND:-opengl}"
        backend="$(echo "$backend" | tr '[:upper:]' '[:lower:]')"
        # Raspberry Pi / low-power ARM: correct a Vulkan choice to OpenGL.
        # liquid_glass_vulkan.py refuses every non-NVIDIA device on purpose,
        # so `vulkan` here used to leave the user with no window at all.
        local _pi_lib="$BASE_DIR/scripts/lib/mp_pi_detect.sh"
        [ ! -f "$_pi_lib" ] && _pi_lib="$SCRIPT_DIR/scripts/lib/mp_pi_detect.sh"
        if [ -f "$_pi_lib" ]; then
            # shellcheck source=/dev/null
            . "$_pi_lib"
            command -v mp_pi_apply_defaults >/dev/null 2>&1 && mp_pi_apply_defaults
            if command -v mp_renderer_backend >/dev/null 2>&1; then
                local _resolved_backend
                _resolved_backend="$(mp_renderer_backend "$backend")"
                if [ "$_resolved_backend" != "$backend" ]; then
                    echo -e "\n${YELLOW}Liquid Glass: ${backend} is not available on $(mp_pi_summary | cut -d'|' -f1 | sed 's/ *$//'); using OpenGL.${NC}"
                fi
                backend="$_resolved_backend"
            fi
        fi
        if [ "$backend" = "vulkan" ]; then
            py="$BASE_DIR/MP_Audio_Player_Liquid_Glass.py"
            [ ! -f "$py" ] && py="$BASE_DIR/scripts/MP_Audio_Player_Liquid_Glass.py"
            backend_name="Vulkan"
        else
            py="$BASE_DIR/MP_Audio_Player_Liquid_Glass_OpenGL.py"
            [ ! -f "$py" ] && py="$BASE_DIR/scripts/MP_Audio_Player_Liquid_Glass_OpenGL.py"
            backend_name="OpenGL"
            if [ ! -f "$py" ]; then
                py="$BASE_DIR/MP_Audio_Player_Liquid_Glass.py"
                [ ! -f "$py" ] && py="$BASE_DIR/scripts/MP_Audio_Player_Liquid_Glass.py"
                backend_name="Vulkan"
            fi
        fi
    else
        echo -e "\n${YELLOW}Liquid Glass Mode requires Linux, Windows 10/11, or Apple Silicon macOS. Opening the standard MP Audio Player.${NC}\n"
        manage_mp_audio_player
        return
    fi

    if [ -z "$py" ] || [ ! -f "$py" ]; then
        echo -e "\n${RED}Liquid Glass player script was not found. Opening the standard MP Audio Player.${NC}\n"
        manage_mp_audio_player
        return
    fi

    # MP Liquid Player opens up to four windows. Only a fifth focuses one.
    if _mp_instance_limit_reached player; then
        _mp_instance_announce_limit player
        return 0
    fi

    if ! _liquid_glass_claim_launch; then
        _focus_mp_liquid_player
        return 0
    fi

    mkdir -p "$HOME/.config/mix-manager" 2>/dev/null || true
    local py_bin
    # The Liquid Glass window needs PyGObject. mp_python_bin can return the
    # Homebrew python3, which is first on PATH but has no "gi".
    py_bin="$(mp_gui_python_bin 2>/dev/null || true)"
    [ -n "$py_bin" ] || py_bin="$(mp_python_bin)"

    local -a py_args=()
    [ -n "$audio_file" ] && py_args=("--play" "$audio_file")
    [ -n "$seek_pos" ] && [ "$seek_pos" != "0" ] && [ "$seek_pos" != "0.0" ] && py_args+=(--seek-to "$seek_pos")
    [ "$mode" = "MUSIC" ] && py_args+=(--music-mode)

    # Export environment variables for proper rendering
    export TERM="${TERM:-xterm-256color}"
    export LIQUID_GLASS_BACKEND="${backend_name}"

    # The player starts the visualizer and closes that window when it exits.
    _LG_WINDOW_STARTED=1
    # Inside MP Gui the manager is the VTE child. A foreground player freezes
    # that window, and the GUI host must not be passed on as a GUI session.
    if [ "${MP_GUI_SESSION:-0}" = "1" ]; then
        local log_file="${HOME}/.config/mix-manager/liquid_glass.log"
        local -a _lg_env=(env -u MP_GUI_SESSION -u LINES -u COLUMNS MP_TAKE_MOUSE_FOCUS=1)
        if command -v setsid >/dev/null 2>&1; then
            setsid "${_lg_env[@]}" "$py_bin" "$py" "${py_args[@]}" >>"$log_file" 2>&1 </dev/null &
        else
            nohup "${_lg_env[@]}" "$py_bin" "$py" "${py_args[@]}" >>"$log_file" 2>&1 </dev/null &
        fi
        disown 2>/dev/null || true
        local _lg_pid=$! _lg_wait
        for _lg_wait in 1 2 3 4 5 6 7 8 9 10 11 12; do
            if _mp_liquid_player_running || ! kill -0 "$_lg_pid" 2>/dev/null; then
                break
            fi
            sleep 0.15
        done
        _liquid_glass_release_launch
        if ! _mp_liquid_player_running && ! kill -0 "$_lg_pid" 2>/dev/null; then
            echo -e "\n${RED}MP Audio Player (Liquid Glass Mode) did not stay open.${NC}"
            if [ -s "$log_file" ]; then
                echo -e "${YELLOW}Last lines from ${log_file}:${NC}"
                tail -n 20 "$log_file"
            fi
            return 1
        fi
        local _lg_focus_try _lg_focus_rc=1
        for _lg_focus_try in 1 2 3 4 5 6 7 8; do
            _focus_mp_liquid_player
            _lg_focus_rc=$?
            # 2 means this platform has no way to focus. Keep raising on
            # macOS after the first success so a late window still comes forward.
            [ "$_lg_focus_rc" -eq 2 ] && break
            sleep 0.2
        done
        return 0
    fi

    echo -e "\n${BOLD}${CYAN}Launching MP Audio Player (Liquid Glass Mode - ${backend_name})...${NC}\n"
    sleep 0.5
    "$py_bin" "$py" "${py_args[@]}"
    local _lg_rc=$?
    _liquid_glass_release_launch
    return $_lg_rc
}
# Option 3 opens the Liquid Glass window beside the manager and returns to the menu.
# Use this tree's launcher. ~/.local/bin/launch-liquid-glass points at another install,
# and hiding its output made a missing VTE typelib look like a dead menu item.
launch_liquid_glass_from_menu() {
    if mp_tty_audio_mode_active; then
        echo -e "\n${BOLD}${YELLOW}MP Mix Manager TTY Audio Mode${NC}"
        echo -e "${YELLOW}Liquid Glass stays closed on this console. Opening the terminal player.${NC}\n"
        manage_mp_audio_player
        return 0
    fi
    local launcher="" s
    for s in \
        "$SCRIPT_DIR/scripts/launch-liquid-glass" \
        "$SCRIPT_DIR/scripts/launch_liquid_glass.sh" \
        "$SCRIPT_DIR/launch-liquid-glass"; do
        if [ -f "$s" ]; then
            launcher="$s"
            break
        fi
    done
    if [ -z "$launcher" ]; then
        echo -e "\n${RED}Liquid Glass launcher was not found in ${SCRIPT_DIR}.${NC}"
        press_enter
        return 1
    fi
    # MP Liquid Player opens up to four windows. Only a fifth focuses one.
    if _mp_instance_limit_reached player; then
        _mp_instance_announce_limit player
        return 0
    fi
    local log_file="${HOME}/.config/mix-manager/liquid_glass.log"
    mkdir -p "${HOME}/.config/mix-manager" 2>/dev/null || true
    if command -v setsid >/dev/null 2>&1; then
        setsid "$launcher" >>"$log_file" 2>&1 </dev/null &
    else
        nohup "$launcher" >>"$log_file" 2>&1 </dev/null &
    fi
    disown 2>/dev/null || true
    local pid=$!
    local _lg_menu_try _lg_menu_rc=1
    for _lg_menu_try in 1 2 3 4 5 6 7 8; do
        sleep 0.2
        _focus_mp_liquid_player
        _lg_menu_rc=$?
        [ "$_lg_menu_rc" -eq 2 ] && break
    done
    if kill -0 "$pid" 2>/dev/null || _mp_liquid_player_running; then
        return 0
    fi
    echo -e "\n${RED}MP Audio Player (Liquid Glass Mode) did not stay open.${NC}"
    if [ -s "$log_file" ]; then
        echo -e "${YELLOW}Last lines from ${log_file}:${NC}"
        tail -n 20 "$log_file"
    fi
    press_enter
    return 1
}

# Launch Bigscreen VR on Linux. Bigscreen has no standalone Linux binary:
# it runs inside Steam, so Steam's app launch URL is the only supported path.
launch_bigscreen_linux() {
    local -a cmd=()
    if command -v steam >/dev/null 2>&1; then
        cmd=(steam)
    elif command -v snap >/dev/null 2>&1 && snap list steam >/dev/null 2>&1; then
        cmd=(snap run steam)
    elif command -v flatpak >/dev/null 2>&1 && flatpak info com.valvesoftware.Steam >/dev/null 2>&1; then
        cmd=(flatpak run com.valvesoftware.Steam)
    elif [ -x "$HOME/.steam/steam/steam.sh" ]; then
        cmd=("$HOME/.steam/steam/steam.sh")
    else
        echo -e "\n${RED}Steam was not found.${NC}"
        echo -e "${DIM}Bigscreen VR on Linux is only supported through Steam (app 457550).${NC}\n"
        return 1
    fi
    mkdir -p "$HOME/.config/mix-manager" 2>/dev/null || true
    echo -e "\n${BOLD}${CYAN}Launching Bigscreen VR through Steam (app 457550)...${NC}\n"
    if command -v setsid >/dev/null 2>&1; then
        setsid "${cmd[@]}" "steam://rungameid/457550" >>"$HOME/.config/mix-manager/vr_mode.log" 2>&1 </dev/null &
    else
        nohup "${cmd[@]}" "steam://rungameid/457550" >>"$HOME/.config/mix-manager/vr_mode.log" 2>&1 </dev/null &
    fi
    disown 2>/dev/null || true
    return 0
}

# VR Mode starts Bigscreen, centers the MP Liquid Player on the primary
# desktop on Windows, then starts the music once the player is centered.
# Windows uses the native Bigscreen executable; Linux always launches
# Bigscreen through Steam because that is the only supported Linux path.
enter_bigscreen_vr_mode() {
    if [ "${OS_TYPE:-linux}" = "linux" ]; then
        if mp_tty_skip_desktop "VR Mode"; then
            press_enter
            return 0
        fi
        clear
        echo -e "\n${BOLD}${MAGENTA}═══════════════════════════════════════════════════════════════════════════════${NC}"
        echo -e "${BOLD}${MAGENTA}      ENTERING VR MODE — BIGSCREEN VR (STEAM) + MP LIQUID PLAYER             ${NC}"
        echo -e "${BOLD}${MAGENTA}═══════════════════════════════════════════════════════════════════════════════${NC}\n"
        echo -e "  ${CYAN}1.${NC} Starting ${BOLD}Bigscreen VR${NC} through Steam (your headset is loading in)"
        echo -e "  ${CYAN}2.${NC} Opening the ${BOLD}MP Liquid Player${NC} on the desktop\n"
        echo -e "  ${DIM}Linux supports Bigscreen through Steam only (app 457550).${NC}\n"
        launch_bigscreen_linux || { press_enter; return 1; }
        sleep 2
        launch_mp_audio_player_liquid_glass
        echo -e "\n${GREEN}✓ Bigscreen VR is loading through Steam. Put on your headset and enjoy the mix.${NC}\n"
        press_enter
        return 0
    fi
    if [ "${OS_TYPE:-linux}" != "windows" ]; then
        clear
        echo -e "\n${BOLD}${RED}═══════════════════════════════════════════════════════════════════════════════${NC}"
        echo -e "${BOLD}${RED}                  VR MODE IS SUPPORTED ON LINUX AND WINDOWS                 ${NC}"
        echo -e "${BOLD}${RED}═══════════════════════════════════════════════════════════════════════════════${NC}"
        echo -e "  ${BOLD}Platform:${NC}   ${CYAN}$(uname -s 2>/dev/null || echo unknown)${NC}"
        echo -e "  ${BOLD}Required:${NC}   ${GREEN}Steam + Bigscreen VR (app 457550) on Linux, or Windows 10/11${NC}\n"
        echo -e "  ${DIM}The MP Liquid Player, MP Mix Manager, and CLI/TTY modes still work here.${NC}\n"
        press_enter
        return 1
    fi
    if mp_tty_skip_desktop "VR Mode"; then
        press_enter
        return 0
    fi
    local vr_py="$SCRIPT_DIR/scripts/bigscreen_vr.py"
    [ ! -f "$vr_py" ] && vr_py="$SCRIPT_DIR/bigscreen_vr.py"
    if [ ! -f "$vr_py" ]; then
        echo -e "\n${RED}Error: scripts/bigscreen_vr.py was not found.${NC}\n"
        press_enter
        return 1
    fi
    local py_bin
    py_bin="$(mp_python_bin)"
    local log_file="${HOME}/.config/mix-manager/vr_mode.log"
    mkdir -p "${HOME}/.config/mix-manager" 2>/dev/null || true
    clear
    echo -e "\n${BOLD}${MAGENTA}═══════════════════════════════════════════════════════════════════════════════${NC}"
    echo -e "${BOLD}${MAGENTA}      ENTERING VR MODE — BIGSCREEN + MP LIQUID PLAYER (WINDOWS)               ${NC}"
    echo -e "${BOLD}${MAGENTA}═══════════════════════════════════════════════════════════════════════════════${NC}\n"
    echo -e "  ${CYAN}1.${NC} Starting ${BOLD}Bigscreen VR${NC} (your headset is loading in)"
    echo -e "  ${CYAN}2.${NC} Centering the ${BOLD}MP Liquid Player${NC} on the primary desktop"
    echo -e "  ${CYAN}3.${NC} Starting the music once the player is centered\n"
    echo -e "  ${DIM}Theme: Retro Linux Memories • Music starts after the player is placed${NC}\n"
    MP_VR_MODE=1 MP_HEADER_CLI_MODE=vr "$py_bin" "$vr_py" --root "$SCRIPT_DIR"
    local vr_rc=$?
    if [ "$vr_rc" -eq 0 ]; then
        echo -e "${GREEN}✓ VR Mode is up. Put on your headset and enjoy the mix.${NC}\n"
        sleep 1.2
    else
        echo -e "${YELLOW}VR Mode did not start. See ${log_file}${NC}\n"
        [ -s "$log_file" ] && tail -n 12 "$log_file"
        press_enter
    fi
    return "$vr_rc"
}

# First main-menu row. Shift+A opens it from any menu. The launcher
# refuses to start unless Ollama is already answering.
#
# MP Harmony is optional, so this checks for the agent first. Without that
# check Shift+A cleared the screen and reset the terminal (stty sane) before the
# launcher could report the missing agent, which made the menu flicker and look
# broken on a machine that never installed it. Now the menu stays exactly as it
# is and only a short notice is printed.
launch_mp_harmony_from_menu() {
    mp_harmony_menu_gate || return 1
    local launcher="$SCRIPT_DIR/scripts/launch_mp_harmony.sh"
    if [ ! -f "$launcher" ]; then
        echo -e "\n${RED}scripts/launch_mp_harmony.sh was not found.${NC}"
        press_enter
        return 1
    fi
    stty sane </dev/tty >/dev/tty 2>&1 || true
    printf '\033[?25h\033[?7h\033[0m\n' >/dev/tty 2>/dev/null || true
    bash "$launcher" </dev/tty >/dev/tty 2>&1 || true
    stty sane </dev/tty >/dev/tty 2>&1 || true
}

# Option 36 opens the Mix Manager inside the same Liquid Glass window as the player.
# MP Gui opens up to four windows. Only a fifth launch focuses one instead.
# The Liquid Player may stay open beside it.
launch_mp_gui_from_menu() {
    if mp_tty_skip_desktop "MP Mix Manager GUI"; then
        press_enter
        return 0
    fi
    local launcher="$SCRIPT_DIR/scripts/MP_Gui.sh"
    if [ ! -f "$launcher" ]; then
        echo -e "\n${RED}MP_Gui.sh was not found in ${SCRIPT_DIR}.${NC}"
        press_enter
        return 1
    fi
    # Focus only when a fourth window is already up. A Metal --manager process
    # and a missing wmctrl used to make G return without opening anything.
    if _mp_instance_limit_reached gui; then
        if [ -f "$SCRIPT_DIR/scripts/mp_gui_focus.sh" ]; then
            # shellcheck disable=SC1091
            source "$SCRIPT_DIR/scripts/mp_gui_focus.sh"
            mp_gui_focus_if_open || true
        fi
        _mp_instance_announce_limit gui
        return 0
    fi
    local log_file="${HOME}/.config/mix-manager/mp_gui.log"
    mkdir -p "${HOME}/.config/mix-manager" 2>/dev/null || true
    if command -v setsid >/dev/null 2>&1; then
        setsid bash "$launcher" >>"$log_file" 2>&1 </dev/null &
    else
        nohup bash "$launcher" >>"$log_file" 2>&1 </dev/null &
    fi
    disown 2>/dev/null || true
    local pid=$!
    # Retry from this foreground shell. The host process cannot activate
    # itself over a fullscreen Terminal, and the window appears after the pid.
    if declare -F mp_gui_raise_host >/dev/null 2>&1; then
        local _raise_try=0
        while [ "$_raise_try" -lt 8 ]; do
            _raise_try=$((_raise_try + 1))
            sleep 0.2
            mp_gui_raise_host || true
        done
        mp_gui_raise_host || true
    else
        sleep 1.2
    fi
    if kill -0 "$pid" 2>/dev/null || pgrep -f 'MP_Audio_Player_Liquid_Glas[s].*--manager' >/dev/null 2>&1; then
        return 0
    fi
    echo -e "\n${RED}MP Mix Manager GUI did not stay open.${NC}"
    if [ -s "$log_file" ]; then
        echo -e "${YELLOW}Last lines from ${log_file}:${NC}"
        tail -n 20 "$log_file"
    fi
    press_enter
    return 1
}

# W in MP Gui opens an MP Black Glass pane at exactly the size of the glass
# window this menu is drawn in. Only inside MP Gui: outside it W stays a letter
# for the menu's type-to-select search, so no console user loses a key.
mp_black_glass_open() {
    # The helper reads the geometry MP Gui published (through MP_HOST_PID,
    # which the host puts in this process's environment) and starts one pane.
    local helper="$SCRIPT_DIR/scripts/black_glass_window.py"
    [ ! -f "$helper" ] && helper="$SCRIPT_DIR/black_glass_window.py"
    [ -f "$helper" ] || return 1
    local py_bin="${MP_PY_BIN:-}"
    if [ -z "$py_bin" ] || [ ! -x "$py_bin" ]; then
        py_bin="$(command -v python3 2>/dev/null || command -v python 2>/dev/null || true)"
    fi
    [ -n "$py_bin" ] || return 1
    "$py_bin" "$helper" --spawn-host --source "MP Gui" >/dev/null 2>&1
}

launch_mp_liquid_mixer() {
    # --quiet is the menu key path: the menu repaints itself, so the launcher
    # must not prompt or print into the alt-screen frame.
    local quiet=0
    if [ "${1:-}" = "--quiet" ]; then
        quiet=1
        shift
    fi
    if mp_tty_skip_desktop "MP Liquid Mixer"; then
        [ "$quiet" -eq 1 ] && return 0
        press_enter
        return 0
    fi
    local helper="$SCRIPT_DIR/scripts/liquid_mixer_launch.py"
    [ ! -f "$helper" ] && helper="$SCRIPT_DIR/liquid_mixer_launch.py"
    if [ ! -f "$helper" ]; then
        [ "$quiet" -eq 1 ] && return 1
        echo -e "\n${RED}Error: scripts/liquid_mixer_launch.py was not found in ${SCRIPT_DIR}!${NC}\n"
        press_enter
        return 1
    fi
    local py_bin="${MP_PY_BIN:-}"
    if [ -z "$py_bin" ] || [ ! -x "$py_bin" ]; then
        py_bin="$(command -v python3 2>/dev/null || command -v python 2>/dev/null || true)"
    fi
    if [ -z "$py_bin" ]; then
        [ "$quiet" -eq 1 ] && return 1
        echo -e "\n${RED}Error: python3 was not found in PATH.${NC}\n"
        press_enter
        return 1
    fi
    local result
    result="$("$py_bin" "$helper" launch 2>/dev/null || true)"
    if [ "$quiet" -eq 1 ]; then
        case "$result" in
            opened|already-open|starting) return 0 ;;
            *) return 1 ;;
        esac
    fi
    case "$result" in
        opened)
            echo -e "\n${GREEN}✓ Opening MP Liquid Mixer — one full-screen window with two MP Liquid Players.${NC}"
            echo -e "${DIM}Close the mixer window before pressing X again: only one mixer may run.${NC}\n"
            sleep 0.8
            ;;
        already-open|starting)
            echo -e "\n${YELLOW}MP Liquid Mixer is already open. One mixer owns the deck engines, so it was brought to the front instead.${NC}\n"
            sleep 1.0
            ;;
        unsupported)
            echo -e "\n${YELLOW}MP Liquid Mixer needs an X11 display (the Liquid Glass host runs under XWayland).${NC}\n"
            press_enter
            ;;
        *)
            echo -e "\n${RED}MP Liquid Mixer could not be opened.${NC}"
            local log_file="$HOME/.config/mix-manager/liquid_mixer.log"
            if [ -s "$log_file" ]; then
                echo -e "${YELLOW}Last lines from ${log_file}:${NC}"
                tail -n 20 "$log_file"
            fi
            press_enter
            return 1
            ;;
    esac
    return 0
}

# MP_Visualization_Generator.py was removed from the suite. The user-preset
# browser below can still select and activate an installed preset; it no longer
# offers a launch target that does not exist.

launch_mp_liquid_visualizer() {
    if mp_tty_skip_desktop "MP Liquid Visualizer"; then
        press_enter
        return 0
    fi
    # A Raspberry Pi cannot drive the raymarcher at a usable frame rate, so the
    # visualizer is not offered there at all. Say so once, in the console, and
    # leave every other app working.
    if type mp_is_raspberry_pi >/dev/null 2>&1 && mp_is_raspberry_pi \
       && [ "${MP_FORCE_VISUALIZER_ON_PI:-0}" != "1" ]; then
        echo -e "\n${YELLOW}The MP Visualizer is not available on Raspberry Pi.${NC}"
        echo -e "${DIM}The VideoCore GPU cannot run the 3D raymarch at a usable frame rate.${NC}"
        echo -e "${DIM}Every other MP app works normally.${NC}\n"
        press_enter
        return 0
    fi
    local preset_arg="${1:-}"
    local vis_py="$SCRIPT_DIR/scripts/MP_Liquid_Visualizer.py"
    [ ! -f "$vis_py" ] && vis_py="$SCRIPT_DIR/scripts/mp_liquid_visualizer_vulkan.py"
    if [ ! -f "$vis_py" ]; then
        echo -e "\n${RED}Error: MP_Liquid_Visualizer.py was not found in ${SCRIPT_DIR}!${NC}\n"
        return 1
    fi
    mkdir -p "$HOME/.config/mix-manager" 2>/dev/null || true
    local preset_label="Cosmic Dreamworlds (Liquid)"
    if [ -f "$HOME/.config/mix-manager/visualizer_preset" ]; then
        local saved_key
        saved_key="$(cat "$HOME/.config/mix-manager/visualizer_preset" 2>/dev/null || true)"
        [ "$saved_key" = "cosmic_dreamworlds_liquid" ] && preset_label="Cosmic Dreamworlds (Liquid)"
        [ "$saved_key" = "orbital_void_reflux" ] && preset_label="Orbital Void Reflux"
        [ "$saved_key" = "dreamworlds_ultra_mplanetarian" ] && preset_label="Dreamworlds Ultra (MPlanetarian Biomech)"
        [ "$saved_key" = "infinite_complexity" ] && preset_label="Infinite Complexity"
        [ "$saved_key" = "sensorium_interface" ] && preset_label="Sensorium Interface"
        [ "$saved_key" = "stream_of_frequency" ] && preset_label="Stream of Frequency"
        [ "$saved_key" = "beyond_dimensions" ] && preset_label="Beyond Dimensions"
        [ "$saved_key" = "particle_accelerator" ] && preset_label="Particle Accelerator"
        [ "$saved_key" = "cosmic_universe" ] && preset_label="Cosmic Universe"
        [ "$saved_key" = "dreamworlds_chromatic_storm" ] && preset_label="Dreamworlds (Chromatic Storm)"
        [ "$saved_key" = "random" ] && preset_label="Random Mode"
        # A user-generated preset has no hard-coded label above; ask the same
        # registry the visualizer reads.
        if [ -n "$saved_key" ] && [ -f "$SCRIPT_DIR/scripts/mp_visualizer_user_presets.py" ]; then
            _user_label="$("${MP_PY_BIN:-python3}" "$SCRIPT_DIR/scripts/mp_visualizer_user_presets.py" --label "$saved_key" 2>/dev/null || true)"
            [ -n "$_user_label" ] && preset_label="$_user_label"
        fi
    fi
    if [ -n "$preset_arg" ]; then
        case "$preset_arg" in
            random|rand|rnd|any|shuffle) preset_label="Random" ;;
            beyond_dimensions|*beyond*|*dimensions*|*cotangent*) preset_label="Beyond Dimensions" ;;
            particle_accelerator|*particle*|*accelerator*|*toroid*) preset_label="Particle Accelerator" ;;
            cosmic_universe|*cosmic*|*universe*|*constellation*|*horizon*) preset_label="Cosmic Universe" ;;
            dreamworlds_chromatic_storm|*chromatic*|*storm*) preset_label="Dreamworlds (Chromatic Storm)" ;;
            stream_of_frequency|*stream*|*frequency*) preset_label="Stream of Frequency" ;;
            orbital_void_reflux|*orbital*|*void*|*reflux*) preset_label="Orbital Void Reflux" ;;
            dreamworlds_ultra_mplanetarian|*mplanetarian*|*ultra*|*biomech*) preset_label="Dreamworlds Ultra (MPlanetarian Biomech)" ;;
            infinite_complexity|*infinite*|*complexity*) preset_label="Infinite Complexity" ;;
            sensorium_interface|*sensorium*|*interface*|*earth*|*flipper*) preset_label="Sensorium Interface" ;;
            *) preset_label="Cosmic Dreamworlds (Liquid)" ;;
        esac
    fi
    echo -e "\n${BOLD}${CYAN}Opening MP_Liquid_Visualizer [Preset: ${preset_label}] — 1094x734 on macOS, the Liquid Player size on Linux, 700x700 elsewhere, fixed borderless Vulkan window...${NC}"
    local _vis_open
    _vis_open=$(pgrep -af "MP_Liquid_Visualizer\.py|mp_liquid_visualizer_vulkan\.py" 2>/dev/null | grep -cE "python[0-9.]*(\.exe)? ")
    if [ "${_vis_open:-0}" -ge 16 ]; then
        echo -e "${YELLOW}16 MP Visualizer windows are already open.${NC}"
        echo -e "${DIM}Close one before opening another.${NC}\n"
        press_enter
        return 0
    fi
    echo -e "${DIM}Continually generates 3D synced to currently playing music (pauses in-place when stopped). Press Esc or 'q' to close.${NC}\n"
    if [ -n "$preset_arg" ]; then
        # Z from the manager is the user opening a window of their own, exactly
        # like the desktop shortcut and the player's own Z. Without this flag
        # the new window adopts the player's "active" state, bonds behind it
        # and refuses to stay fullscreen.
        MP_VISUALIZER_DETACHED=1 nohup "${MP_PY_BIN:-python3}" "$vis_py" --preset "$preset_arg" >> "$HOME/.config/mix-manager/liquid_visualizer.log" 2>&1 &
    else
        MP_VISUALIZER_DETACHED=1 nohup "${MP_PY_BIN:-python3}" "$vis_py" >> "$HOME/.config/mix-manager/liquid_visualizer.log" 2>&1 &
    fi
    disown
}
manage_mp_liquid_visualizer_presets() {
    local vis_py="$SCRIPT_DIR/scripts/MP_Liquid_Visualizer.py"
    [ ! -f "$vis_py" ] && vis_py="$SCRIPT_DIR/scripts/mp_liquid_visualizer_vulkan.py"
    while true; do
        local active_key="cosmic_dreamworlds_liquid"
        [ -f "$HOME/.config/mix-manager/visualizer_preset" ] && active_key="$(cat "$HOME/.config/mix-manager/visualizer_preset" 2>/dev/null || echo "cosmic_dreamworlds_liquid")"
        local p1_mark="  " p2_mark="  " p3_mark="  " p4_mark="  " p5_mark="  " p6_mark="  "
        local p7_mark="  " p8_mark="  " p9_mark="  " p10_mark="  " pr_mark="  "
        if [ "$active_key" = "orbital_void_reflux" ]; then p2_mark="★ "
        elif [ "$active_key" = "dreamworlds_ultra_mplanetarian" ]; then p3_mark="★ "
        elif [ "$active_key" = "infinite_complexity" ]; then p4_mark="★ "
        elif [ "$active_key" = "sensorium_interface" ]; then p5_mark="★ "
        elif [ "$active_key" = "stream_of_frequency" ]; then p6_mark="★ "
        elif [ "$active_key" = "beyond_dimensions" ]; then p7_mark="★ "
        elif [ "$active_key" = "particle_accelerator" ]; then p8_mark="★ "
        elif [ "$active_key" = "cosmic_universe" ]; then p9_mark="★ "
        elif [ "$active_key" = "dreamworlds_chromatic_storm" ]; then p10_mark="★ "
        elif [ "$active_key" = "random" ]; then pr_mark="★ "
        elif [[ "$active_key" == user_* ]]; then :  # marked in the User-Generated Presets submenu
        else p1_mark="★ "
        fi
        local hdr
        hdr="  ${BOLD}${CYAN}Engine:${NC}            Vulkan 1.x Native 3D Raymarching & Liquid Glass\n"
        hdr+="  ${BOLD}${CYAN}Window:${NC}            1094x734 on macOS, the Liquid Player size on Linux, 700x700 elsewhere (fixed borderless • Esc/q to Close)\n"
        hdr+="  ${BOLD}${CYAN}Multi-Monitor:${NC}     F10 fills every other monitor with this visualizer (fullscreen after 2s); F11 does it with a different random preset per screen; F10/F11 again closes the extras\n"
        hdr+="  ${BOLD}${CYAN}Audio Sync:${NC}        Continually generates 3D to playing music; freezes when paused/stopped\n"
        hdr+="  ${BOLD}${CYAN}Customization:${NC}     Preset selection only (1 Bandcamp Cover per Preset)\n"
        local user_count=0
        if [ -f "$SCRIPT_DIR/scripts/mp_visualizer_user_presets.py" ]; then
            user_count="$("${MP_PY_BIN:-python3}" "$SCRIPT_DIR/scripts/mp_visualizer_user_presets.py" --list 2>/dev/null | grep -c . || true)"
            user_count="${user_count//[[:space:]]/}"
            [ -z "$user_count" ] && user_count=0
        fi
        local opts=(
            "1|${p1_mark}Cosmic Dreamworlds (Liquid)|[MPlanetarian - Cosmic Dreamworlds Deluxe Edition]"
            "2|${p2_mark}Orbital Void Reflux|[MPlanetarian - Orbital Void Reflux (Cover_WMI_V2.png)]"
            "3|${p3_mark}Dreamworlds Ultra (MPlanetarian Biomech)|[MPlanetarian Xinri D & Start_Menu_Icon.png]"
            "4|${p4_mark}Infinite Complexity|[MPlanetarian Mirrored Madness & Cover_v4.png]"
            "5|${p5_mark}Sensorium Interface|[MPlanetarian Earth Flipper & Sensorium_Interface.jpeg]"
            "6|${p6_mark}Stream of Frequency|[MPlanetarian - Stream of Frequency (Official Cover)]"
            "7|${p7_mark}Beyond Dimensions|[MPlanetarian Beyond Basel 2023 & Cotangent Dimensions]"
            "8|${p8_mark}Particle Accelerator|[MPlanetarian TOROID & Vortex Sync (Mateh's Version)]"
            "9|${p9_mark}Cosmic Universe|[MPlanetarian Constellation & The Cosmological Horizon]"
            "+|${p10_mark}Dreamworlds (Chromatic Storm)|[Dreamworlds Lockscreen — six smooth vessel sequences]"
            "u|★ User-Generated Presets — ${user_count} installed|[Presets already installed in ~/.config/mix-manager/visualizer-presets]"
            "r|${pr_mark}Random Preset Mode|[Randomly Selects a Visualizer Preset on Each Run]"
            "l|Launch MP_Liquid_Visualizer Now|(1094x734 on macOS, the Liquid Player size on Linux, 700x700 elsewhere Borderless Vulkan Window)"
            "0|Return to Previous Menu|(or Esc / q)"
        )
        run_interactive_submenu "MP_LIQUID_VISUALIZER — NATIVE VULKAN 3D PRESET SUITE" "$hdr" opts 0
        case "$REPLY" in
            1) [ -f "$vis_py" ] && "${MP_PY_BIN:-python3}" "$vis_py" --set-preset "Cosmic Dreamworlds (Liquid)"; echo -e "\n${GREEN}✔ Active Preset set to: Cosmic Dreamworlds (Liquid)${NC}"; sleep 1 ;;
            2) [ -f "$vis_py" ] && "${MP_PY_BIN:-python3}" "$vis_py" --set-preset "Orbital Void Reflux"; echo -e "\n${GREEN}✔ Active Preset set to: Orbital Void Reflux${NC}"; sleep 1 ;;
            3) [ -f "$vis_py" ] && "${MP_PY_BIN:-python3}" "$vis_py" --set-preset "Dreamworlds Ultra (MPlanetarian Biomech)"; echo -e "\n${GREEN}✔ Active Preset set to: Dreamworlds Ultra (MPlanetarian Biomech)${NC}"; sleep 1 ;;
            4) [ -f "$vis_py" ] && "${MP_PY_BIN:-python3}" "$vis_py" --set-preset "Infinite Complexity"; echo -e "\n${GREEN}✔ Active Preset set to: Infinite Complexity${NC}"; sleep 1 ;;
            5) [ -f "$vis_py" ] && "${MP_PY_BIN:-python3}" "$vis_py" --set-preset "Sensorium Interface"; echo -e "\n${GREEN}✔ Active Preset set to: Sensorium Interface${NC}"; sleep 1 ;;
            6) [ -f "$vis_py" ] && "${MP_PY_BIN:-python3}" "$vis_py" --set-preset "Stream of Frequency"; echo -e "\n${GREEN}✔ Active Preset set to: Stream of Frequency${NC}"; sleep 1 ;;
            7) [ -f "$vis_py" ] && "${MP_PY_BIN:-python3}" "$vis_py" --set-preset "Beyond Dimensions"; echo -e "\n${GREEN}✔ Active Preset set to: Beyond Dimensions${NC}"; sleep 1 ;;
            8) [ -f "$vis_py" ] && "${MP_PY_BIN:-python3}" "$vis_py" --set-preset "Particle Accelerator"; echo -e "\n${GREEN}✔ Active Preset set to: Particle Accelerator${NC}"; sleep 1 ;;
            9) [ -f "$vis_py" ] && "${MP_PY_BIN:-python3}" "$vis_py" --set-preset "Cosmic Universe"; echo -e "\n${GREEN}✔ Active Preset set to: Cosmic Universe${NC}"; sleep 1 ;;
            +|chromatic|storm) [ -f "$vis_py" ] && "${MP_PY_BIN:-python3}" "$vis_py" --set-preset "Dreamworlds (Chromatic Storm)"; echo -e "\n${GREEN}✔ Active Preset set to: Dreamworlds (Chromatic Storm)${NC}"; sleep 1 ;;
            u|U|user|users|generated|generator)
                local -a _uopts=() _ukeys=()
                local _uline="" _ukey="" _uname="" _ualbum="" _ui=1
                while IFS= read -r _uline; do
                    [ -n "$_uline" ] || continue
                    IFS='|' read -r _ukey _uname _ualbum <<< "$_uline"
                    [ -n "$_ukey" ] || continue
                    _uopts+=("${_ui}|${_uname}|[${_ukey}]")
                    _ukeys+=("$_ukey")
                    _ui=$((_ui + 1))
                done < <("${MP_PY_BIN:-python3}" "$SCRIPT_DIR/scripts/mp_visualizer_user_presets.py" --list-menu 2>/dev/null)
                _uopts+=("0|Return to Previous Menu|(or Esc / q)")
                local _uhdr
                _uhdr="  ${BOLD}${CYAN}Installed:${NC}         ${#_ukeys[@]} user-generated preset(s) in ~/.config/mix-manager/visualizer-presets\n"
                _uhdr+="  ${BOLD}${CYAN}Backends:${NC}          Vulkan SPIR-V • OpenGL GLSL • Metal MSL (generated from one scene)\n"
                while true; do
                    run_interactive_submenu "USER-GENERATED MP VISUALIZER PRESETS" "$_uhdr" "${_uopts[@]}"
                    case "$REPLY" in
                        0|[qQ]|[eE][xX][iI][tT]|ESC) break ;;
                        *)
                            if [[ "$REPLY" =~ ^[0-9]+$ ]]; then
                                local _uidx=$((REPLY - 1))
                                if [ "$_uidx" -ge 0 ] && [ "$_uidx" -lt "${#_ukeys[@]}" ]; then
                                    local _usel="${_ukeys[$_uidx]}"
                                    "${MP_PY_BIN:-python3}" "$SCRIPT_DIR/scripts/mp_visualizer_user_presets.py" --set-active "$_usel" 2>/dev/null || true
                                    echo -e "\n${GREEN}✔ Active Preset set to: ${_usel}${NC}"
                                    sleep 1
                                else
                                    echo -e "\n${RED}Invalid selection.${NC}"; sleep 1
                                fi
                            else
                                echo -e "\n${RED}Invalid selection.${NC}"; sleep 1
                            fi ;;
                    esac
                done ;;
            r|R|rand|random) mkdir -p "$HOME/.config/mix-manager" 2>/dev/null; echo "random" > "$HOME/.config/mix-manager/visualizer_preset"; echo -e "\n${GREEN}✔ Active Preset set to: Random Mode${NC}"; sleep 1 ;;
            l|L|z|Z) launch_mp_liquid_visualizer; sleep 1; return 0 ;;
            0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
            *) echo -e "\n${RED}Invalid selection.${NC}"; sleep 1 ;;
        esac
    done
}
# ------------------------------------------------------------------------------
# MP Visualizer frame-rate cap
#
# The raymarch is the one part of the suite that can saturate a GPU, so the cap
# is a user setting rather than a fixed number: a laptop on battery wants 30, a
# desktop card can hold 60, 120 or 144. It is stored as MP_VISUALIZER_FPS_CAP,
# which every renderer already reads (0 means "follow the display").
# ------------------------------------------------------------------------------
configure_visualizer_fps_cap() {
while true; do
    local cur="${MP_VISUALIZER_FPS_CAP:-0}"
    local cur_label="Uncapped (follow the display)"
    case "$cur" in
        30)  cur_label="30 FPS" ;;
        60)  cur_label="60 FPS" ;;
        120) cur_label="120 FPS" ;;
        144) cur_label="144 FPS" ;;
    esac
    local hdr
    hdr="  Current Visualizer cap: ${BOLD}${GREEN}${cur_label}${NC}\n"
    hdr+="  ${DIM}A cap below the display rate keeps the GPU cooler and leaves headroom for audio.${NC}\n"
    if type mp_is_raspberry_pi >/dev/null 2>&1 && mp_is_raspberry_pi; then
        hdr+="  ${YELLOW}This machine is a Raspberry Pi, where the MP Visualizer is not available at all.${NC}\n"
    fi
    local opts=(
        "1|30 FPS|(Coolest - best for laptops on battery and older GPUs)"
        "2|60 FPS|(Smooth - matches most desktop displays)"
        "3|120 FPS|(High refresh displays)"
        "4|144 FPS|(Gaming monitors and 144 Hz panels)"
        "5|Uncapped|(Follow the display's own refresh rate)"
        "0|Return to Settings|(or Esc / q)"
    )
    run_interactive_submenu "MP VISUALIZER FRAME-RATE CAP" "$hdr" opts 0
    local chosen="" label=""
    case "$REPLY" in
        1) chosen=30;  label="30 FPS" ;;
        2) chosen=60;  label="60 FPS" ;;
        3) chosen=120; label="120 FPS" ;;
        4) chosen=144; label="144 FPS" ;;
        5) chosen=0;   label="Uncapped" ;;
        0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
        *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1; continue ;;
    esac
    save_config_setting "MP_VISUALIZER_FPS_CAP" "$chosen"
    export MP_VISUALIZER_FPS_CAP="$chosen"
    echo -e "\n${GREEN}✓ Visualizer cap set to ${BOLD}${label}${NC}${GREEN}.${NC}"
    echo -e "${DIM}Applies to the next MP Visualizer window you open.${NC}\n"
    sleep 1.4
    return 0
done
}

# MP Visualizer background window
#
# MP Gui and the MP Liquid Player each open a companion raymarch window behind
# themselves. It is the heaviest GPU work in the suite, so it can be turned off
# here (and during setup) without reinstalling anything.
configure_visualizer_companion() {
while true; do
    local cur="1" f v
    for f in "${SCRIPT_DIR:-$PWD}/config.env" "$HOME/.config/mix-manager/config.env"; do
        [ -f "$f" ] || continue
        v="$(grep -E '^MP_VISUALIZER_COMPANION_ENABLED=' "$f" 2>/dev/null \
            | tail -n 1 | cut -d'=' -f2- | tr -d '"'\'' ' | tr '[:upper:]' '[:lower:]')"
        [ -n "$v" ] && cur="$v"
    done
    case "$cur" in
        0|no|false|off|disabled|none) cur=0 ;;
        *) cur=1 ;;
    esac
    local label hdr
    if [ "$cur" -eq 1 ]; then label="${GREEN}Enabled${NC}"; else label="${YELLOW}Disabled${NC}"; fi
    hdr="  Current MP Visualizer background window: ${BOLD}${label}\n"
    hdr+="  ${DIM}MP Gui and MP Liquid Player open it behind their own window.${NC}\n"
    hdr+="  ${DIM}(You might want to disable this if you are running on a Slow Graphics Card / System)${NC}\n"
    local opts=(
        "1|Enable|(Show the MP Visualizer behind MP Gui and MP Liquid Player)"
        "2|Disable|(No background raymarch - best for a Slow Graphics Card / System)"
        "0|Return to Settings|(or Esc / q)"
    )
    run_interactive_submenu "MP VISUALIZER BACKGROUND WINDOW" "$hdr" opts 0
    local chosen=""
    case "$REPLY" in
        1) chosen=1 ;;
        2) chosen=0 ;;
        0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
        *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1; continue ;;
    esac
    save_config_setting "MP_VISUALIZER_COMPANION_ENABLED" "$chosen"
    export MP_VISUALIZER_COMPANION_ENABLED="$chosen"
    if [ "$chosen" -eq 1 ]; then
        echo -e "\n${GREEN}✓ MP Visualizer background window ${BOLD}enabled${NC}${GREEN}.${NC}"
        echo -e "${DIM}MP Gui and MP Liquid Player will show it the next time they open.${NC}\n"
    else
        echo -e "\n${GREEN}✓ MP Visualizer background window ${BOLD}disabled${NC}${GREEN}.${NC}"
        echo -e "${DIM}Close an open MP Visualizer window to stop the current one.${NC}\n"
    fi
    sleep 1.4
    return 0
done
}

configure_liquid_glass_backend() {
local cur="${LIQUID_GLASS_BACKEND:-opengl}"
while true; do
    cur="${LIQUID_GLASS_BACKEND:-opengl}"
    cur="$(echo "$cur" | tr '[:upper:]' '[:lower:]')"
    local og_mark="" vk_mark="" hdr
    [ "$cur" = "opengl" ] && og_mark="  ${GREEN}★ ACTIVE (DEFAULT)${NC}"
    [ "$cur" = "vulkan" ] && vk_mark="  ${GREEN}★ ACTIVE${NC}"
    hdr="  Current Active Backend: ${BOLD}${GREEN}${cur^^}${NC}\n"
    local opts=("1|OpenGL (Recommended / Default)|Broad compatibility: AMD Radeon, Intel HD/Iris/Arc, NVIDIA, Mesa & older GPUs${og_mark}" "2|Vulkan (Hardware Acceleration)|Direct Vulkan pipeline (Requires NVIDIA discrete GPU and libvulkan)${vk_mark}" "3|Toggle between OpenGL & Vulkan|" "0|Return to Previous Menu|(or Esc / q)")
    run_interactive_submenu "CONFIGURE STANDALONE LIQUID GLASS PLAYER BACKEND" "$hdr" opts 0
    case "$REPLY" in
        1|opengl|OpenGL|gl|GL)
            LIQUID_GLASS_BACKEND="opengl"
            save_config_setting "LIQUID_GLASS_BACKEND" "opengl"
            echo -e "\n${GREEN}✓ Liquid Glass backend set to 'opengl' (Default - AMD/Intel/NVIDIA/Older Cards) and saved!${NC}"
            sleep 1
            return 0
            ;;
        2|vulkan|Vulkan|vk|VK)
            LIQUID_GLASS_BACKEND="vulkan"
            save_config_setting "LIQUID_GLASS_BACKEND" "vulkan"
            echo -e "\n${GREEN}✓ Liquid Glass backend set to 'vulkan' (NVIDIA Vulkan Hardware) and saved!${NC}"
            sleep 1
            return 0
            ;;
        3|toggle)
            if [ "$cur" = "opengl" ]; then
                LIQUID_GLASS_BACKEND="vulkan"
            else
                LIQUID_GLASS_BACKEND="opengl"
            fi
            save_config_setting "LIQUID_GLASS_BACKEND" "$LIQUID_GLASS_BACKEND"
            echo -e "\n${GREEN}✓ Liquid Glass backend toggled to: ${LIQUID_GLASS_BACKEND^^} and saved!${NC}"
            sleep 1
            return 0
            ;;
        0|[qQ]|[eE][xX][iI][tT]|ESC)
            return 0
            ;;
        *)
            echo -e "\n${RED}Invalid choice!${NC}"
            sleep 1
            ;;
    esac
done
}
# Shared archive/config helpers (drive-letter-aware splitting, one config
# search order). Sourced before config.env so the helpers are available to the
# rest of the file.
if [ -f "$SCRIPT_DIR/scripts/lib/mp_config.sh" ]; then source "$SCRIPT_DIR/scripts/lib/mp_config.sh"; elif [ -f "$SCRIPT_DIR/lib/mp_config.sh" ]; then source "$SCRIPT_DIR/lib/mp_config.sh"; fi
mp_ensure_config "$SCRIPT_DIR" 2>/dev/null || true; MP_CONFIG_FILE="$(mp_config_path "$SCRIPT_DIR" 2>/dev/null || true)"; if [ -n "$MP_CONFIG_FILE" ]; then if type mp_source_config >/dev/null 2>&1; then mp_source_config "$MP_CONFIG_FILE"; else source "$MP_CONFIG_FILE"; fi; fi
OUTPUT_DIR="${OUTPUT_DIR:-FLAC_CONVERTED_OUTPUTS}"; ARCHIVE_DIR="${ARCHIVE_DIR:-CONVERTED_WAV_FILES}"; MP3_OUTPUT_DIR="${MP3_OUTPUT_DIR:-MP3_CONVERTED_OUTPUTS}"; WAV_OUTPUT_DIR="${WAV_OUTPUT_DIR:-WAV_CONVERTED_OUTPUTS}"; MP4_OUTPUT_DIR="${MP4_OUTPUT_DIR:-MP4_CONVERTED_OUTPUTS}"; EXTRA_MIX_ARCHIVE_DIRS="${EXTRA_MIX_ARCHIVE_DIRS:-${MIX_ARCHIVE_DIRS:-}}"; export OUTPUT_DIR ARCHIVE_DIR MP3_OUTPUT_DIR WAV_OUTPUT_DIR MP4_OUTPUT_DIR EXTRA_MIX_ARCHIVE_DIRS
is_mix_archive_configured() {
if [ "${MIX_ARCHIVE_CONFIGURED:-false}" = "true" ] && [ -n "${MIX_ARCHIVE_DIR:-}" ]; then return 0; fi; return 1
}
WAN2GP_CONFIGURED="${WAN2GP_CONFIGURED:-false}"; WAN2GP_DIR="${WAN2GP_DIR:-}"; WAN2GP_PYTHON="${WAN2GP_PYTHON:-}"; WAN2GP_OUTPUTS="${WAN2GP_OUTPUTS:-}"; WAN2GP_FLUX_BATCH_DIR="${WAN2GP_FLUX_BATCH_DIR:-}"; WAN2GP_LTX_BATCH_DIR="${WAN2GP_LTX_BATCH_DIR:-}"; WAN2GP_INFTLKBATCH_DIR="${WAN2GP_INFTLKBATCH_DIR:-$HOME/WAN2GP_INFTLKBATCH}"; export WAN2GP_CONFIGURED WAN2GP_DIR WAN2GP_PYTHON WAN2GP_OUTPUTS WAN2GP_FLUX_BATCH_DIR WAN2GP_LTX_BATCH_DIR WAN2GP_INFTLKBATCH_DIR
is_wan2gp_configured() {
if [ "${WAN2GP_CONFIGURED:-false}" = "true" ] && [ -n "${WAN2GP_OUTPUTS:-}" ] && [ -n "${WAN2GP_FLUX_BATCH_DIR:-}" ] && [ -n "${WAN2GP_LTX_BATCH_DIR:-}" ]; then return 0; fi; return 1
}
_LAST_INTERNET_CHECK=0; _CACHED_INTERNET_STATUS=""
load_header_cache() {
local c_file="$HOME/.config/mix-manager/header_cache.env"
# These lines carry baked ANSI colours, so a cache written under a different
# palette is unusable even if it still parses. save_header_cache() stamps the
# theme that painted it and save_theme()/sync_theme_from_file() delete the
# file; this catches the remaining case, a refresh worker that started before
# the switch and wrote its finished lines after the invalidation ran.
if [ -f "$c_file" ]; then
    local _cache_theme="" _cline=""
    while IFS= read -r _cline || [ -n "$_cline" ]; do
        if [[ "$_cline" == _CACHED_THEME=* ]]; then
            _cache_theme="${_cline#_CACHED_THEME=}"
            _cache_theme="${_cache_theme//\'/}"
            _cache_theme="${_cache_theme//\"/}"
            break
        fi
    done < "$c_file" 2>/dev/null
    local _live_theme=""
    _live_theme="$(_theme_file_name 2>/dev/null)"
    if [ -n "$_cache_theme" ] && [ -n "$_live_theme" ] && [ "$_cache_theme" != "$_live_theme" ]; then
        rm -f "$c_file" 2>/dev/null || true
    fi
fi
if [ -f "$c_file" ]; then source "$c_file" 2>/dev/null || true; local now="${EPOCHSECONDS:-0}"; [ "$now" -eq 0 ] && now=$(date +%s 2>/dev/null || echo 0); _LAST_STATS_CHECK="$now"; _LAST_CLOUD_CHECK="$now"; _LAST_WEATHER_CHECK="$now"; _LAST_PLANETS_CHECK="$now"; _LAST_AUDIO_IFACE_CHECK="$now"; _LAST_OS_UPDATE_CHECK="$now"; _LAST_INTERNET_CHECK="$now"; _LAST_ALARM_STATUS_CHECK="$now"; fi
command -v _reflow_audio_iface_display >/dev/null 2>&1 && _reflow_audio_iface_display
}
save_header_cache() {
local c_dir="$HOME/.config/mix-manager"; [ ! -d "$c_dir" ] && mkdir -p "$c_dir" 2>/dev/null || true; local c_file="$c_dir/header_cache.env"; local c_tmp="$c_file.$$.tmp"; { printf '_CACHED_THEME=%q\n' "${CURRENT_THEME:-}"; printf '_CACHED_STATS_CORE=%q\n' "${_CACHED_STATS_CORE:-}"; printf '_CACHED_CLOUD_STATUS=%q\n' "${_CACHED_CLOUD_STATUS:-}"; printf '_CACHED_WEATHER_DISPLAY=%q\n' "${_CACHED_WEATHER_DISPLAY:-}"; printf '_CACHED_PLANETS_DISPLAY=%q\n' "${_CACHED_PLANETS_DISPLAY:-}"; printf '_CACHED_AUDIO_IFACE_DISPLAY=%q\n' "${_CACHED_AUDIO_IFACE_DISPLAY:-}"; printf '_CACHED_ALARM_CLOCK_STATUS=%q\n' "${_CACHED_ALARM_CLOCK_STATUS:-}"; printf '_CACHED_OS_BADGE=%q\n' "${_CACHED_OS_BADGE:-}"; printf '_CACHED_OS_UPDATE_STATUS=%q\n' "${_CACHED_OS_UPDATE_STATUS:-}"; printf '_CACHED_INTERNET_STATUS=%q\n' "${_CACHED_INTERNET_STATUS:-online}"; printf '_CACHED_TOP_5_BADGE=%q\n' "${_CACHED_TOP_5_BADGE:-}"; printf '_CACHED_NOW_PLAYING=%q\n' "${_CACHED_NOW_PLAYING:-}"; } > "$c_tmp" 2>/dev/null && mv -f "$c_tmp" "$c_file" 2>/dev/null || rm -f "$c_tmp" 2>/dev/null || true
}
header_cache_signature() {
printf -v "$1" '%s' "${_CACHED_STATS_CORE:-}|${_CACHED_CLOUD_STATUS:-}|${_CACHED_WEATHER_DISPLAY:-}|${_CACHED_PLANETS_DISPLAY:-}|${_CACHED_AUDIO_IFACE_DISPLAY:-}|${_CACHED_ALARM_CLOCK_STATUS:-}|${_CACHED_OS_UPDATE_STATUS:-}|${_CACHED_INTERNET_STATUS:-}|${_CACHED_TOP_5_BADGE:-}|${_CACHED_NOW_PLAYING:-}"
}
refresh_header_cache_worker() {
local lock_dir="$HOME/.config/mix-manager"
local lock_file="$lock_dir/.header_refresh_stamp"
local now="${EPOCHSECONDS:-0}" stamp_age=999999 stamp_now=0
[ "$now" -eq 0 ] && now=$(date +%s 2>/dev/null || echo 0)
if [ -f "$lock_file" ]; then
    stamp_now="$(tr -d ' \t\r\n' < "$lock_file" 2>/dev/null || echo 0)"
    [[ "$stamp_now" =~ ^[0-9]+$ ]] || stamp_now=0
    stamp_age=$((now - stamp_now))
fi
# The archive scan is the slow part. Weather, planets, latency, and the
# alarm row are what the header is missing when that scan is skipped.
_mp_refresh_header_rows() {
    load_header_cache 2>/dev/null || true
    _LAST_AUDIO_IFACE_CHECK=0
    _LAST_WEATHER_CHECK=0
    _LAST_PLANETS_CHECK=0
    _LAST_ALARM_STATUS_CHECK=0
    get_active_audio_interface_display >/dev/null || true
    get_current_weather >/dev/null || true
    get_planets_above_horizon >/dev/null || true
    get_alarm_clock_status_display >/dev/null || true
    save_header_cache
}
if [ "$stamp_age" -lt 30 ]; then
    _mp_refresh_header_rows >/dev/null 2>&1
    return 0
fi
mkdir -p "$lock_dir" 2>/dev/null
echo "$now" > "$lock_file"
(
    _mp_refresh_header_rows
    _LAST_OS_UPDATE_CHECK=0
    _LAST_CLOUD_CHECK=0
    _LAST_TOP_5_CHECK=0
    _LAST_INTERNET_CHECK=0
    is_internet_connected || true
    get_os_badge >/dev/null || true
    get_os_update_status >/dev/null || true
    refresh_now_playing_lines >/dev/null || true
    get_top_5_status_badge >/dev/null || true
    save_header_cache
    ensure_playlists_generated_dirs --all >/dev/null || true
    show_stats --force >/dev/null || true
    get_cloud_backup_badge >/dev/null || true
    save_header_cache
) >/dev/null 2>&1
}
_LAST_HDR_REFRESH_SPAWN=0
maybe_spawn_header_refresh() {
local now="${EPOCHSECONDS:-0}"; [ "$now" -eq 0 ] && now=$(date +%s 2>/dev/null || echo 0); if [ $((now - _LAST_HDR_REFRESH_SPAWN)) -ge 60 ]; then _LAST_HDR_REFRESH_SPAWN="$now"; (refresh_header_cache_worker &>/dev/null &); fi
}
load_header_cache; declare -A _CACHED_ARCHIVE_DIRS
is_internet_connected() {
local now=${EPOCHSECONDS:-0}; if [ "$now" -eq 0 ]; then now=$(date +%s 2>/dev/null || echo 0); fi; if [ $((now - _LAST_INTERNET_CHECK)) -lt 30 ] && [ -n "$_CACHED_INTERNET_STATUS" ]; then [ "$_CACHED_INTERNET_STATUS" = "online" ]; return $?; fi; _LAST_INTERNET_CHECK="$now"; curl -s -I --connect-timeout 0.25 http://1.1.1.1 &>/dev/null && _CACHED_INTERNET_STATUS="online" || _CACHED_INTERNET_STATUS="offline"; [ "$_CACHED_INTERNET_STATUS" = "online" ]
}
_CACHED_REMOTE_MOUNTS_LOADED=0; _CACHED_REMOTE_MOUNTS=()
is_remote_or_cloud_path() {
local p="$1"; [ -z "$p" ] && return 1; case "$p" in *GoogleDrive*|*google-drive*|*rclone*|*Dropbox*|*dropbox*|*iCloud*|*icloud*|*OneDrive*|*onedrive*|*Nextcloud*|*nextcloud*) return 0 ;; esac; [[ "${OS_TYPE:-}" == "windows" || "${UNAME_S:-}" =~ (MINGW|MSYS|CYGWIN) ]] && return 1; if [ "$_CACHED_REMOTE_MOUNTS_LOADED" -eq 0 ]; then _CACHED_REMOTE_MOUNTS_LOADED=1; if [ -f /proc/mounts ]; then local _mp _fst; while read -r _ _mp _fst _; do case "$_fst" in fuse.rclone|nfs|nfs4|cifs|smbfs|fuse.sshfs|davfs) _CACHED_REMOTE_MOUNTS+=("$_mp") ;; esac; done < /proc/mounts 2>/dev/null; fi; fi; local _rmp; for _rmp in "${_CACHED_REMOTE_MOUNTS[@]}"; do [[ "$p" == "$_rmp"* ]] && return 0; done; return 1
}
get_all_mix_archive_dirs() {
local key="all_mix_archive_dirs"; if [[ -n "${_CACHED_ARCHIVE_DIRS[$key]}" ]]; then printf '%s\n' "${_CACHED_ARCHIVE_DIRS[$key]}"; return 0; fi; local dirs=(); local primary="${MIX_ARCHIVE_DIR:-$SCRIPT_DIR/MIX_ARCHIVE}"; if [ -n "$primary" ]; then local clean_p="${primary//\\//}"; if [[ ! "$clean_p" =~ ^[a-zA-Z]:/$ && "$clean_p" != "/" ]]; then clean_p="${clean_p%/}"; fi; if ! is_remote_or_cloud_path "$clean_p" || is_internet_connected; then if [[ "$clean_p" =~ ^[A-Za-z]:/?$ ]]; then local _proot="${clean_p%/}"; if mp_dir_ready "$_proot/MIX_ARCHIVE"; then dirs+=("$_proot/MIX_ARCHIVE"); elif mp_dir_ready "$_proot/FLAC_CONVERTED_OUTPUTS"; then dirs+=("$_proot/FLAC_CONVERTED_OUTPUTS"); fi; elif mp_dir_ready "$clean_p"; then dirs+=("$clean_p"); fi; fi; fi; local raw_extras="${EXTRA_MIX_ARCHIVE_DIRS:-${MIX_ARCHIVE_DIRS:-}}"; if [ -n "$raw_extras" ]; then local item; while IFS= read -r item || [ -n "$item" ]; do [ -z "$item" ] && continue; if is_remote_or_cloud_path "$item" && ! is_internet_connected; then continue; fi; if [[ "$item" =~ ^[A-Za-z]:/?$ ]]; then local _root="${item%/}"; if mp_dir_ready "$_root/MIX_ARCHIVE"; then dirs+=("$_root/MIX_ARCHIVE"); elif mp_dir_ready "$_root/FLAC_CONVERTED_OUTPUTS"; then dirs+=("$_root/FLAC_CONVERTED_OUTPUTS"); fi; continue; fi; mp_dir_ready "$item" || continue; dirs+=("$item"); done < <(mp_split_extra_dirs "$raw_extras"); fi; if [ -n "${ICLOUD_PATH:-}" ] && [ -d "$ICLOUD_PATH" ]; then dirs+=("${ICLOUD_PATH%/}"); fi; if [ -n "${DROPBOX_PATH:-}" ] && [ -d "$DROPBOX_PATH" ]; then dirs+=("${DROPBOX_PATH%/}"); fi; _CACHED_ARCHIVE_DIRS[$key]=$(IFS=$'\n'; echo "${dirs[*]}"); printf '%s\n' "${_CACHED_ARCHIVE_DIRS[$key]}"
}
get_all_flac_output_dirs() {
if [ "${1:-}" != "--refresh" ] && [ ${#_CACHED_ALL_FLAC_OUTPUT_DIRS[@]} -gt 0 ]; then printf '%s\n' "${_CACHED_ALL_FLAC_OUTPUT_DIRS[@]}"; return 0; fi; local flac_dirs=(); local seen=(); if [ -n "${OUTPUT_DIR:-}" ] && mp_dir_ready "$OUTPUT_DIR"; then local clean_out="${OUTPUT_DIR%/}"; flac_dirs+=("$clean_out"); seen+=("$clean_out"); fi; while IFS= read -r adir; do [ -z "$adir" ] && continue; local clean_a="${adir%/}"; if [[ "$clean_a" =~ FLAC_CONVERTED_OUTPUTS$ ]]; then if mp_dir_ready "$clean_a" && [[ ! " ${seen[*]} " =~ " ${clean_a} " ]]; then seen+=("$clean_a"); flac_dirs+=("$clean_a"); fi; elif mp_dir_ready "$clean_a/FLAC_CONVERTED_OUTPUTS"; then local sub="$clean_a/FLAC_CONVERTED_OUTPUTS"; if [[ ! " ${seen[*]} " =~ " ${sub} " ]]; then seen+=("$sub"); flac_dirs+=("$sub"); fi; elif mp_dir_ready "$clean_a"; then if [[ ! " ${seen[*]} " =~ " ${clean_a} " ]]; then local has_flac=0; shopt -s nullglob nocaseglob; local test_flacs=("$clean_a"/*.flac); shopt -u nullglob nocaseglob; [ ${#test_flacs[@]} -gt 0 ] && has_flac=1; if [ "$has_flac" -eq 1 ]; then seen+=("$clean_a"); flac_dirs+=("$clean_a"); fi; fi; fi; done < <(get_all_mix_archive_dirs); _CACHED_ALL_FLAC_OUTPUT_DIRS=("${flac_dirs[@]}"); printf '%s\n' "${flac_dirs[@]}"
}
get_all_wav_archive_dirs() {
if [ "${1:-}" != "--refresh" ] && [ ${#_CACHED_ALL_WAV_ARCHIVE_DIRS[@]} -gt 0 ]; then printf '%s\n' "${_CACHED_ALL_WAV_ARCHIVE_DIRS[@]}"; return 0; fi; local wav_dirs=(); local seen=(); if [ -n "${ARCHIVE_DIR:-}" ] && mp_dir_ready "$ARCHIVE_DIR"; then local clean_a="${ARCHIVE_DIR%/}"; wav_dirs+=("$clean_a"); seen+=("$clean_a"); fi; while IFS= read -r adir; do [ -z "$adir" ] && continue; local clean_a="${adir%/}"; if [[ "$clean_a" =~ CONVERTED_WAV_FILES$ ]]; then if mp_dir_ready "$clean_a" && [[ ! " ${seen[*]} " =~ " ${clean_a} " ]]; then seen+=("$clean_a"); wav_dirs+=("$clean_a"); fi; elif mp_dir_ready "$clean_a/CONVERTED_WAV_FILES"; then local sub="$clean_a/CONVERTED_WAV_FILES"; if [[ ! " ${seen[*]} " =~ " ${sub} " ]]; then seen+=("$sub"); wav_dirs+=("$sub"); fi; fi; done < <(get_all_mix_archive_dirs); _CACHED_ALL_WAV_ARCHIVE_DIRS=("${wav_dirs[@]}"); printf '%s\n' "${wav_dirs[@]}"
}
if is_mix_archive_configured && { ! is_remote_or_cloud_path "$MIX_ARCHIVE_DIR" || is_internet_connected; } && [ -d "$MIX_ARCHIVE_DIR" ]; then
    # Never die here. The archive is usually a removable or network mount, so an
    # unmounted drive must leave the manager usable so the user can fix the
    # path, remount, or work from the local tree. `|| exit 1` closed the whole
    # application with no message.
    cd "$MIX_ARCHIVE_DIR" 2>/dev/null || { [ -n "${SCRIPT_DIR:-}" ] && cd "$SCRIPT_DIR"; } || true; else MIX_ARCHIVE_DIR="${MIX_ARCHIVE_DIR:-$SCRIPT_DIR/MIX_ARCHIVE}"; [ -d "$SCRIPT_DIR/MIX_ARCHIVE/FLAC_CONVERTED_OUTPUTS" ] || mkdir -p "$SCRIPT_DIR/MIX_ARCHIVE"/{FLAC_CONVERTED_OUTPUTS,CONVERTED_WAV_FILES,MP3_CONVERTED_OUTPUTS,WAV_CONVERTED_OUTPUTS,MP4_CONVERTED_OUTPUTS} 2>/dev/null || true; if [ -d "$MIX_ARCHIVE_DIR" ]; then
    cd "$MIX_ARCHIVE_DIR" 2>/dev/null || { [ -n "${SCRIPT_DIR:-}" ] && cd "$SCRIPT_DIR"; } || true
else
    { [ -n "${SCRIPT_DIR:-}" ] && cd "$SCRIPT_DIR/MIX_ARCHIVE"; } 2>/dev/null || { [ -n "${SCRIPT_DIR:-}" ] && cd "$SCRIPT_DIR"; } || true
fi; fi; if [ -n "${MIX_ARCHIVE_DIR:-}" ] && { ! is_remote_or_cloud_path "$MIX_ARCHIVE_DIR" || is_internet_connected; } && [ -d "$MIX_ARCHIVE_DIR" ]; then if ! is_remote_or_cloud_path "$MIX_ARCHIVE_DIR"; then [ -d "$MIX_ARCHIVE_DIR/FLAC_CONVERTED_OUTPUTS" ] || mkdir -p "$MIX_ARCHIVE_DIR"/{FLAC_CONVERTED_OUTPUTS,CONVERTED_WAV_FILES,MP3_CONVERTED_OUTPUTS,WAV_CONVERTED_OUTPUTS,MP4_CONVERTED_OUTPUTS} 2>/dev/null || true; fi; if [ ! -d "$OUTPUT_DIR" ] && [ -d "$MIX_ARCHIVE_DIR/$OUTPUT_DIR" ]; then OUTPUT_DIR="$MIX_ARCHIVE_DIR/$OUTPUT_DIR"; elif [ ! -d "$OUTPUT_DIR" ]; then OUTPUT_DIR="$MIX_ARCHIVE_DIR/FLAC_CONVERTED_OUTPUTS"; fi; if [ ! -d "$ARCHIVE_DIR" ] && [ -d "$MIX_ARCHIVE_DIR/$ARCHIVE_DIR" ]; then ARCHIVE_DIR="$MIX_ARCHIVE_DIR/$ARCHIVE_DIR"; elif [ ! -d "$ARCHIVE_DIR" ]; then ARCHIVE_DIR="$MIX_ARCHIVE_DIR/CONVERTED_WAV_FILES"; fi; if [ ! -d "$MP3_OUTPUT_DIR" ] && [ -d "$MIX_ARCHIVE_DIR/$MP3_OUTPUT_DIR" ]; then MP3_OUTPUT_DIR="$MIX_ARCHIVE_DIR/$MP3_OUTPUT_DIR"; elif [ ! -d "$MP3_OUTPUT_DIR" ]; then MP3_OUTPUT_DIR="$MIX_ARCHIVE_DIR/MP3_CONVERTED_OUTPUTS"; fi; if [ ! -d "$WAV_OUTPUT_DIR" ] && [ -d "$MIX_ARCHIVE_DIR/$WAV_OUTPUT_DIR" ]; then WAV_OUTPUT_DIR="$MIX_ARCHIVE_DIR/$WAV_OUTPUT_DIR"; elif [ ! -d "$WAV_OUTPUT_DIR" ]; then WAV_OUTPUT_DIR="$MIX_ARCHIVE_DIR/WAV_CONVERTED_OUTPUTS"; fi; if [ ! -d "$MP4_OUTPUT_DIR" ] && [ -d "$MIX_ARCHIVE_DIR/$MP4_OUTPUT_DIR" ]; then MP4_OUTPUT_DIR="$MIX_ARCHIVE_DIR/$MP4_OUTPUT_DIR"; elif [ ! -d "$MP4_OUTPUT_DIR" ]; then MP4_OUTPUT_DIR="$MIX_ARCHIVE_DIR/MP4_CONVERTED_OUTPUTS"; fi; export OUTPUT_DIR ARCHIVE_DIR MP3_OUTPUT_DIR WAV_OUTPUT_DIR MP4_OUTPUT_DIR; fi
ensure_playlists_generated_dirs() {
local mode="${1:-}"; [ -d "$SCRIPT_DIR/PLAYLISTS_GENERATED" ] || mkdir -p "$SCRIPT_DIR/PLAYLISTS_GENERATED" 2>/dev/null || true; if [ "$mode" != "--all" ]; then local primary="${MIX_ARCHIVE_DIR:-}"; primary="${primary//\\//}"; primary="${primary%/}"; if [ -n "$primary" ] && ! is_remote_or_cloud_path "$primary" && [ -d "$primary" ]; then [ -d "$primary/PLAYLISTS_GENERATED" ] || mkdir -p "$primary/PLAYLISTS_GENERATED" 2>/dev/null || true; fi; return 0; fi; local all_arch_dirs=(); while IFS= read -r adir; do [ -n "$adir" ] && all_arch_dirs+=("$adir"); done < <(get_all_mix_archive_dirs 2>/dev/null); for pdir in "${all_arch_dirs[@]}"; do if is_remote_or_cloud_path "$pdir"; then continue; fi; if [ -d "$pdir" ]; then [ -d "$pdir/PLAYLISTS_GENERATED" ] || mkdir -p "$pdir/PLAYLISTS_GENERATED" 2>/dev/null || true; if [[ "$pdir" =~ (FLAC_CONVERTED_OUTPUTS|CONVERTED_WAV_FILES|MP3_CONVERTED_OUTPUTS)/?$ ]]; then local pparent; pparent="$(dirname "$pdir")"; if [ -d "$pparent" ] && [ ! -d "$pparent/PLAYLISTS_GENERATED" ]; then mkdir -p "$pparent/PLAYLISTS_GENERATED" 2>/dev/null || true; fi; fi; fi; done
}
ensure_playlists_generated_dirs; DEFAULT_AUDIO_PLAYER="${DEFAULT_AUDIO_PLAYER:-mp_liquid_glass}"; LIQUID_GLASS_BACKEND="${LIQUID_GLASS_BACKEND:-opengl}"; export LIQUID_GLASS_BACKEND; AUTO_PLAY_ON_STARTUP="${AUTO_PLAY_ON_STARTUP:-true}"; AUTO_SHOW_COVER_ON_STARTUP="${AUTO_SHOW_COVER_ON_STARTUP:-false}"; AUTO_SHOW_TRACKLIST_ON_STARTUP="${AUTO_SHOW_TRACKLIST_ON_STARTUP:-false}"; TRACKLIST_VIEWER="${TRACKLIST_VIEWER:-console}"; AUTO_PLAY_MIX_SELECTION="${AUTO_PLAY_MIX_SELECTION:-latest}"; DEFAULT_VIDEO_PLAYER="${DEFAULT_VIDEO_PLAYER:-vlc}"; AUTO_PLAY_YOUTUBE_ON_STARTUP="${AUTO_PLAY_YOUTUBE_ON_STARTUP:-false}"; STARTUP_YOUTUBE_URL="${STARTUP_YOUTUBE_URL:-}"; WEATHER_ENABLED="${WEATHER_ENABLED:-true}"; WEATHER_LOCATION="${WEATHER_LOCATION:-Swansea, UK}"; STARTUP_AUTOPLAY_EXECUTED=0; STARTUP_AUTOPLAY_NOTICE=""; STARTUP_SPEK_NOTICE=""
DAILY_REPORTS_ENABLED="${DAILY_REPORTS_ENABLED:-true}"; DAILY_REPORTS_TIME="${DAILY_REPORTS_TIME:-10:00}"; MONTHLY_REPORTS_ENABLED="${MONTHLY_REPORTS_ENABLED:-true}"; YEARLY_REPORTS_ENABLED="${YEARLY_REPORTS_ENABLED:-true}"; LAST_DAILY_REPORT_DATE="${LAST_DAILY_REPORT_DATE:-}"; LAST_MONTHLY_REPORT_DATE="${LAST_MONTHLY_REPORT_DATE:-}"; LAST_YEARLY_REPORT_DATE="${LAST_YEARLY_REPORT_DATE:-}"
save_config_setting() {
local key="$1" val="${2//\\//}" cfg f line found out; cfg="$(mp_config_write_path "$SCRIPT_DIR" 2>/dev/null || true)"; [ -n "$cfg" ] || cfg="${SCRIPT_DIR:-$PWD}/config.env"; mkdir -p "${cfg%/*}" 2>/dev/null || true; local targets=("$cfg"); if [ -f "$SCRIPT_DIR/config.env" ] && [ "$cfg" != "$SCRIPT_DIR/config.env" ] && [ -w "$SCRIPT_DIR/config.env" ]; then targets+=("$SCRIPT_DIR/config.env"); fi; for f in "${targets[@]}"; do found=0; out=""; if [ -f "$f" ]; then while IFS= read -r line || [ -n "$line" ]; do if [[ "$line" =~ ^[[:space:]]*${key}= ]]; then out+="${key}=\"${val}\""$'\n'; found=1; else out+="${line}"$'\n'; fi; done < "$f"; fi; (( !found )) && out+="${key}=\"${val}\""$'\n'; printf '%s' "$out" > "$f" 2>/dev/null || true; done
}
# ------------------------------------------------------------------------------
# Traktor / DJ history source (SMB share, local cache, tracklist matching)
# ------------------------------------------------------------------------------
# All of the hard work lives in scripts/traktor_history.py so the manager, the
# conversion script and the standalone tools share one implementation. These
# wrappers only resolve the interpreter and pass arguments through.
traktor_history_py() {
local py=""
if [ -n "${MP_PY_BIN:-}" ] && [ -f "${MP_PY_BIN:-}" ]; then py="$MP_PY_BIN"; fi
if [ -z "$py" ] && declare -F mp_python_bin >/dev/null 2>&1; then py="$(mp_python_bin 2>/dev/null || true)"; py="${py//$'\r'/}"; fi
if [ -z "$py" ] || [ ! -f "$py" ]; then py="$(command -v python3 || command -v python || true)"; fi
[ -n "$py" ] || return 127
local helper="$SCRIPT_DIR/scripts/traktor_history.py"
[ -f "$helper" ] || helper="$SCRIPT_DIR/traktor_history.py"
[ -f "$helper" ] || return 127
"$py" "$helper" "$@"
}
# One-line summary for a menu header. Never contacts the network.
traktor_history_status_line() {
local st host share count
st="$(traktor_history_py --status --json 2>/dev/null | tr -d '\r')" || { printf 'not configured'; return 0; }
host="$(printf '%s' "$st" | sed -n 's/.*"host": "\([^"]*\)".*/\1/p')"
share="$(printf '%s' "$st" | sed -n 's/.*"share": "\([^"]*\)".*/\1/p')"
count="$(printf '%s' "$st" | sed -n 's/.*"local_count": \([0-9]*\).*/\1/p')"
if [ -n "$host" ]; then printf '%s\\%s  (%s local history files)' "$host" "$share" "${count:-0}"
else printf 'local only  (%s history files)' "${count:-0}"; fi
}
# True when a share is configured, or a local/cached History folder exists.
traktor_history_source_configured() {
local st
st="$(traktor_history_py --status --json 2>/dev/null | tr -d '\r')" || return 1
case "$st" in *'"configured": true'*) return 0 ;; esac
case "$st" in *'"local_count": 0'*) return 1 ;; *'"local_count":'*) return 0 ;; esac
return 1
}
# Copy new history files into the local cache. Quiet unless the share is
# unreachable or something was copied, so a menu repaint never blocks on the LAN.
traktor_sync_history() {
local max_age="${1:-300}"
traktor_history_py --sync --max-age "$max_age" 2>/dev/null | tr -d '\r'
}
# Interactive setup screen. Accepts the exact UNC path Explorer shows, or the
# same path without leading slashes, so a Windows user can paste and press
# Enter. The password is passed through the environment, not the process list.
configure_traktor_history_source() {
local status_json current_unc current_user
status_json="$(traktor_history_py --status --json 2>/dev/null | tr -d '\r')"
current_unc="$(printf '%s' "$status_json" | sed -n 's/.*"unc": "\([^"]*\)".*/\1/p')"
current_user="$(printf '%s' "$status_json" | sed -n 's/.*"user": "\([^"]*\)".*/\1/p')"
clear
printf '\n%b\n' "${BOLD}${MAGENTA}${S70:-==================================================}${NC}"
printf '%b\n' "${BOLD}${MAGENTA}   CONFIGURE TRAKTOR HISTORY SOURCE (SMB SHARE)${NC}"
printf '%b\n\n' "${BOLD}${MAGENTA}${S70:-==================================================}${NC}"
echo -e "  ${DIM}Mix tracklists are built from Traktor's history_*.nml files.${NC}"
echo -e "  ${DIM}When Traktor runs on another machine, point the manager at that${NC}"
echo -e "  ${DIM}machine's History folder over SMB. Only new files are copied.${NC}\n"
[ -n "$current_unc" ] && echo -e "  ${BOLD}${CYAN}Current source:${NC} ${current_unc}\n"
echo -e "  ${BOLD}${CYAN}Example:${NC} \\\\\\\\192.168.1.138\\\\mplanetarian\\\\Documents\\\\Native Instruments\\\\Traktor 3.11.1\\\\History"
echo -e "  ${DIM}Leave the folder off to search the usual Traktor locations.${NC}\n"
local in_path in_user in_pass
read -r -p "Traktor History path or host: " in_path
in_path="${in_path%\"}"; in_path="${in_path#\"}"; in_path="${in_path%\'}"; in_path="${in_path#\'}"
if [ -z "$in_path" ]; then echo -e "\n${YELLOW}Cancelled.${NC}"; sleep 1; return 0; fi
if [[ ! "$in_path" =~ ^(\\\\|//) ]] && [[ "$in_path" == *\\* || "$in_path" == */* ]]; then
in_path="\\\\${in_path}"
fi
printf 'SMB user [%s]: ' "${current_user:-$(id -un 2>/dev/null || echo '')}"
read -r in_user
in_user="${in_user:-$current_user}"
printf 'SMB password (hidden, Enter keeps the saved one): '
IFS= read -rs in_pass || true
echo ""
local args=(--save --json)
if [[ "$in_path" =~ ^(\\\\|//) ]]; then args+=(--smb-path "$in_path"); else args+=(--host "$in_path"); fi
[ -n "$in_user" ] && args+=(--user "$in_user")
echo -e "\n${DIM}Checking the share...${NC}"
local out rc=0
out="$(MP_TRAKTOR_SMB_PASSWORD="$in_pass" traktor_history_py "${args[@]}" 2>&1)" || rc=$?
if [ "$rc" -ne 0 ]; then
echo -e "\n${BOLD}${RED}✖ Could not use that source.${NC}"
printf '%s\n' "$out" | sed 's/^/    /'
echo -e "\n${DIM}Check that the host is on, the share opens in Explorer, and the login${NC}"
echo -e "${DIM}can read the Traktor folder. Windows also refuses two logins to one${NC}"
echo -e "${DIM}server (error 1219): disconnect the other mapping first.${NC}"
press_enter
return 1
fi
echo -e "\n${BOLD}${GREEN}✔ Traktor history source saved and verified.${NC}"
printf '%s\n' "$out" | sed -n 's/.*"count": *\([0-9][0-9]*\).*/    History files found: \1/p' | head -n 1
if [ -z "$in_pass" ]; then
echo -e "    ${YELLOW}No password was entered; if the share needs one, set it here.${NC}"
fi
echo -e "\n${DIM}Copying history files into the local cache...${NC}"
traktor_sync_history 0 | sed 's/^/    /'
press_enter
return 0
}
log_mp_error() {
# Every physical line carries its own [YYYY-MM-DD HH:MM:SS] stamp so a
# multi-line entry can still be grep'd or tailed by time. Set
# MP_ERROR_DEDUPE_SECONDS to collapse repeats inside that window; off by
# default so a deliberate retry is recorded every time.
local comp="${1:-MixManager}" msg="${2:-Unknown error}" details="${3:-}"
local log_file="${SCRIPT_DIR}/MP_Error.log" stamp now prev id marker
local dedupe="${MP_ERROR_DEDUPE_SECONDS:-0}" dedupe_dir="${TMPDIR:-/tmp}/mp-error-dedupe"
if [ "$dedupe" -gt 0 ] 2>/dev/null && command -v cksum >/dev/null 2>&1; then
    mkdir -p "$dedupe_dir" 2>/dev/null || true
    id=$(printf '%s' "E|${comp}|${msg}" | cksum 2>/dev/null | awk '{print $1}')
    if [ -n "$id" ]; then
        marker="${dedupe_dir}/${id}"; now=$(date +%s 2>/dev/null || echo 0)
        if [ -f "$marker" ]; then
            prev=$(cat "$marker" 2>/dev/null || echo 0)
            [ $((now - prev)) -lt "$dedupe" ] 2>/dev/null && return 0
        fi
        printf '%s' "$now" > "$marker" 2>/dev/null || true
    fi
fi
stamp="$(date '+%Y-%m-%d %H:%M:%S')"
_mp_log_emit() {
    local target="$1" out=""
    out="[$stamp] [ERROR] [$comp] $msg"$'\n'
    [ -n "$details" ] && out+="[$stamp]   Details: $details"$'\n'
    out+="----------------------------------------------------------------------"$'\n'
    printf '%s' "$out" >> "$target" 2>/dev/null || true
}
_mp_log_emit "$log_file"
[ -d "$HOME/.config/mix-manager" ] && _mp_log_emit "$HOME/.config/mix-manager/MP_Error.log"
}
track_user_activity() {
local action="$1" cat="${2:-menu_operation}" dur="${3:-0}" st="${4:-success}" det="${5:-}"
command -v update_mp_bridge_action &>/dev/null && update_mp_bridge_action "$action" "$cat"
[ -f "$SCRIPT_DIR/scripts/mp_activity_tracker.py" ] && python3 "$SCRIPT_DIR/scripts/mp_activity_tracker.py" --record "$action" "$cat" "$dur" "$det" &>/dev/null || true
}
run_sub_script() {
local script_name="$1"; shift; local bash_bin="${BASH:-bash}" rc=0 t_start="${EPOCHSECONDS:-$(date +%s 2>/dev/null || echo 0)}"
track_user_activity "Run Script: $script_name" "script_execution" 0 "pending" "Args: $*"
if [ -x "$SCRIPT_DIR/scripts/$script_name" ]; then "$SCRIPT_DIR/scripts/$script_name" "$@"; rc=$?; elif [ -f "$SCRIPT_DIR/scripts/$script_name" ]; then "$bash_bin" "$SCRIPT_DIR/scripts/$script_name" "$@"; rc=$?; elif [ -x "$SCRIPT_DIR/$script_name" ]; then "$SCRIPT_DIR/$script_name" "$@"; rc=$?; elif [ -f "$SCRIPT_DIR/$script_name" ]; then "$bash_bin" "$SCRIPT_DIR/$script_name" "$@"; rc=$?; elif [ -x "./$script_name" ]; then "./$script_name" "$@"; rc=$?; elif [ -f "./$script_name" ]; then "$bash_bin" "./$script_name" "$@"; rc=$?; elif command -v "$script_name" &>/dev/null; then "$script_name" "$@"; rc=$?; else echo -e "${RED}Error: Script '$script_name' not found in $(pwd) or $SCRIPT_DIR!${NC}"; rc=1; fi
local t_end="${EPOCHSECONDS:-$(date +%s 2>/dev/null || echo 0)}" dur=$((t_end - t_start))
if [ "$rc" -ne 0 ]; then log_mp_error "run_sub_script" "Script '$script_name' failed with exit code $rc" "Args: ${*:-<none>} | Duration: ${dur}s"; track_user_activity "Run Script: $script_name" "script_execution" "$dur" "error" "Exit code: $rc"; else track_user_activity "Run Script: $script_name" "script_execution" "$dur" "success" "Completed"; fi
return "$rc"
}
is_mix_in_strawberry_playlist() {
local mix_file="$1"; [ -z "$mix_file" ] && return 1
python3 -c "
import sqlite3, os, sys, urllib.parse
filepath = sys.argv[1]
fname = os.path.basename(filepath)
stem = os.path.splitext(fname)[0]
enc_fname = urllib.parse.quote(fname)
db_candidates = [
    os.path.expanduser('~/.local/share/strawberry/strawberry/strawberry.db'),
    os.path.expanduser('~/.var/app/org.strawberrymusicplayer.strawberry/data/strawberry/strawberry/strawberry.db'),
    os.path.expanduser('~/Library/Application Support/Strawberry/strawberry/strawberry.db'),
]
found = False
for db in db_candidates:
    if os.path.isfile(db):
        try:
            conn = sqlite3.connect(f'file:{db}?mode=ro', uri=True)
            cur = conn.cursor()
            query = '''SELECT count(*) FROM playlist_items WHERE url LIKE ? OR url LIKE ? OR url LIKE ? OR title = ? OR title LIKE ?'''
            cur.execute(query, (f'%{fname}%', f'%{enc_fname}%', f'%{filepath}%', stem, f'%{stem}%'))
            cnt = cur.fetchone()[0]
            conn.close()
            if cnt > 0:
                found = True
                break
        except Exception:
            pass
sys.exit(0 if found else 1)
" "$mix_file" 2>/dev/null
}
is_mix_in_audacious_playlist() {
local mix_file="$1"; [ -z "$mix_file" ] && return 1; local bname; bname="$(basename "$mix_file")"; local stem="${bname%.*}"; if command -v audtool &>/dev/null; then if audtool playlist-display 2>/dev/null | grep -i -F "$stem" &>/dev/null; then return 0; fi; fi; return 1
}
_mpris_player_info() {
local pfx="$1" pname="$2"; eval "${pfx}_RUNNING=0 ${pfx}_STATE='' ${pfx}_TITLE='' ${pfx}_ARTIST='' ${pfx}_ALBUM='' ${pfx}_RAW_PATH='' ${pfx}_RESOLVED_PATH='' ${pfx}_FILE_EXISTS=0 ${pfx}_FILE_SIZE='' ${pfx}_POSITION=0 ${pfx}_DURATION=0 ${pfx}_POS_FMT='00:00' ${pfx}_DUR_FMT='00:00' ${pfx}_PROGRESS_PCT=0"; [[ "${OS_TYPE:-}" == "windows" || "${UNAME_S:-}" =~ (MINGW|MSYS|CYGWIN) ]] && return 1; if [ "$pname" = "audacious" ]; then pgrep -x audacious &>/dev/null || (command -v qdbus &>/dev/null && timeout 0.5 qdbus org.mpris.MediaPlayer2.audacious &>/dev/null) || return 1; else pgrep -x "$pname" &>/dev/null || (command -v qdbus &>/dev/null && timeout 0.5 qdbus "org.mpris.MediaPlayer2.$pname" &>/dev/null) || return 1; fi; local raw
raw=$(python3 -c '
import subprocess, urllib.parse, sys, os, shutil
pname = sys.argv[1]
dest, path, iface = f"org.mpris.MediaPlayer2.{pname}", "/org/mpris/MediaPlayer2", "org.mpris.MediaPlayer2.Player"
def run(cmd):
    return subprocess.check_output(cmd, stderr=subprocess.DEVNULL, timeout=1.5).decode("utf-8", errors="ignore").strip()
def get_prop(prop):
    try: return run(["qdbus", dest, path, f"{iface}.{prop}"])
    except Exception: pass
    if pname == "strawberry":
        try:
            if prop == "PlaybackStatus": return run(["playerctl", "-p", "strawberry", "status"])
            if prop == "Position": return run(["playerctl", "-p", "strawberry", "position"])
        except Exception: pass
    try:
        for line in run(["dbus-send", "--print-reply", f"--dest={dest}", path, "org.freedesktop.DBus.Properties.Get", "string:" + iface, "string:" + prop]).splitlines():
            if "variant" in line:
                p = line.strip().split(None, 2)
                if len(p) >= 3: return p[2].strip().strip("\"")
    except Exception: pass
    return ""
def get_meta():
    try:
        m = {k.strip(): v.strip() for l in run(["qdbus", dest, path, f"{iface}.Metadata"]).splitlines() if ": " in l for k, v in [l.split(": ", 1)]}
        if m: return m
    except Exception: pass
    if pname == "strawberry":
        try:
            return {k: run(["playerctl", "-p", "strawberry", "metadata", k]) for k in ("xesam:url", "xesam:title", "xesam:artist", "xesam:album", "mpris:length")}
        except Exception: pass
    return {}
status, meta = get_prop("PlaybackStatus"), get_meta()
aud_cmd = ["audtool"] if (shutil.which("audtool") and pname == "audacious") else None
if aud_cmd and (not status or not meta):
    try:
        if not status: status = run(aud_cmd + ["playback-status"])
        if not meta:
            fn, ln = run(aud_cmd + ["current-song-filename"]), run(aud_cmd + ["current-song-length-seconds"])
            meta = {"xesam:title": run(aud_cmd + ["current-song"]), "xesam:url": ("file://" + fn) if fn else "", "mpris:length": str(int(ln)*1000000) if ln.isdigit() else "0"}
    except Exception: pass
if not status: sys.exit(1)
u = meta.get("xesam:url", "")
u = urllib.parse.unquote(u[7:] if u.startswith("file://") else (u[6:] if u.startswith("file:/") else u))
title, artist, album = meta.get("xesam:title", ""), meta.get("xesam:artist", ""), meta.get("xesam:album", "") or meta.get("album", "")
if not title and u: title = os.path.splitext(os.path.basename(u))[0]
def to_sec(v):
    try: return int(v) // 1000000
    except Exception:
        try: return int(float(v))
        except Exception: return 0
dur_s, pos_s = to_sec(meta.get("mpris:length", "0")), to_sec(get_prop("Position"))
if aud_cmd and (dur_s == 0 or pos_s == 0):
    try:
        if dur_s == 0:
            ln = run(aud_cmd + ["current-song-length-seconds"])
            if ln.isdigit(): dur_s = int(ln)
        if pos_s == 0:
            oln = run(aud_cmd + ["current-song-output-length-seconds"])
            if oln.isdigit(): pos_s = int(oln)
    except Exception: pass
print("\x1f".join([status.lower(), title, artist, album, u, str(max(0, int(pos_s))), str(max(0, int(dur_s)))]))
' "$pname" 2>/dev/null) || return 1
[ -z "$raw" ] && return 1; local st ti ar al rp po du; IFS=$'\x1f' read -r st ti ar al rp po du <<< "$raw"; po=${po:-0}; du=${du:-0}; local pf df pct=0 res="$rp" ex=0 sz=""; pf=$(_fmt_sec "$po"); df=$(_fmt_sec "$du"); (( du > 0 )) && pct=$(( po * 100 / du )); if [ -n "$res" ] && [ -e "$res" ]; then ex=1; else local alt="${rp/#\/media\//\/run\/media\/}"; if [ -n "$alt" ] && [ -e "$alt" ]; then res="$alt"; ex=1; else local pid fd lt; for pid in $(pgrep -x "$pname" 2>/dev/null); do for fd in /proc/"$pid"/fd/*; do [ -e "$fd" ] || continue; lt=$(readlink "$fd" 2>/dev/null); case "$lt" in *.flac|*.wav|*.wave|*.w64|*.rf64|*.mp3|*.mp2|*.mp1|*.mpga|*.ogg|*.oga|*.opus|*.spx|*.m4a|*.m4b|*.m4p|*.aac|*.alac|*.aiff|*.aif|*.aifc|*.wma|*.ape|*.wv|*.tta|*.tak|*.mpc|*.mpp|*.ac3|*.eac3|*.dts|*.caf|*.au|*.snd|*.amr|*.3ga|*.dsf|*.dff|*.mka|*.voc|*.ofr|*.ofs) [ -f "$lt" ] && { res="$lt"; ex=1; break 2; } ;; esac; done; done; fi; fi; (( ex )) && sz=$(ls -lh "$res" 2>/dev/null | awk '{print $5}'); printf -v "${pfx}_RUNNING" '%s' 1; printf -v "${pfx}_STATE" '%s' "$st"; printf -v "${pfx}_TITLE" '%s' "$ti"; printf -v "${pfx}_ARTIST" '%s' "$ar"; printf -v "${pfx}_ALBUM" '%s' "$al"; printf -v "${pfx}_RAW_PATH" '%s' "$rp"; printf -v "${pfx}_RESOLVED_PATH" '%s' "$res"; printf -v "${pfx}_FILE_EXISTS" '%s' "$ex"; printf -v "${pfx}_FILE_SIZE" '%s' "$sz"; printf -v "${pfx}_POSITION" '%s' "$po"; printf -v "${pfx}_DURATION" '%s' "$du"; printf -v "${pfx}_POS_FMT" '%s' "$pf"; printf -v "${pfx}_DUR_FMT" '%s' "$df"; printf -v "${pfx}_PROGRESS_PCT" '%s' "$pct"; return 0
}
get_audacious_track_info() { _mpris_player_info AUDACIOUS audacious; }
get_strawberry_track_info() { _mpris_player_info STRAWBERRY strawberry; }
_CACHED_PID_CHECK_PID=""; _CACHED_PID_CHECK_TIME=0; _CACHED_PID_CHECK_RES=1
is_system_pid_alive() {
local pid_to_check="$1"; [ -z "$pid_to_check" ] && return 1; local now="$SECONDS"; if [ "$pid_to_check" = "$_CACHED_PID_CHECK_PID" ] && [ $(( now - _CACHED_PID_CHECK_TIME )) -lt 3 ]; then return "$_CACHED_PID_CHECK_RES"; fi; local alive=1; if [[ "$UNAME_S" =~ (MINGW|MSYS|CYGWIN) ]]; then if ps -W 2>/dev/null | awk -v pid="$pid_to_check" '$4 == pid {found=1; exit} END {exit !found}'; then alive=0; fi; else if kill -0 "$pid_to_check" 2>/dev/null; then alive=0; fi; fi; _CACHED_PID_CHECK_PID="$pid_to_check"; _CACHED_PID_CHECK_TIME="$now"; _CACHED_PID_CHECK_RES="$alive"; return "$alive"
}
_CACHED_PLAYER_CHECK_TIME=-10; _CACHED_PLAYER_ACTIVE_RES=1
get_mp_audio_player_track_info() {
local now="$SECONDS"; if [ $(( now - _CACHED_PLAYER_CHECK_TIME )) -lt 1 ] && [ -n "$MP_PLAYER_STATE" ]; then return "$_CACHED_PLAYER_ACTIVE_RES"; fi; _CACHED_PLAYER_CHECK_TIME="$now"; MP_PLAYER_RUNNING=0; MP_PLAYER_STATE=""; MP_PLAYER_MODE="MIX_ARCHIVE"; MP_PLAYER_TITLE=""; MP_PLAYER_RAW_PATH=""; MP_PLAYER_RESOLVED_PATH=""; MP_PLAYER_FILE_EXISTS=0; MP_PLAYER_FILE_SIZE=""; MP_PLAYER_POS_SEC=0; MP_PLAYER_DUR_SEC=0; MP_PLAYER_POS_FMT="00:00"; MP_PLAYER_DUR_FMT="00:00"; MP_PLAYER_PROGRESS_PCT=0; MP_PLAYER_MINI_EQ=""; MP_PLAYER_VOLUME=85; MP_PLAYER_RECORDING="false"; local state_file="$HOME/.config/mix-manager/mp_player_state.json"; if [ ! -f "$state_file" ]; then _CACHED_PLAYER_ACTIVE_RES=1; return 1; fi; local content=""; read -r content < "$state_file" 2>/dev/null || true; if [ -z "$content" ]; then _CACHED_PLAYER_ACTIVE_RES=1; return 1; fi; local is_run="false" p_pid=0; [[ "$content" =~ \"running\":\ *(true|false) ]] && is_run="${BASH_REMATCH[1]}"; if [ "$is_run" != "true" ]; then _CACHED_PLAYER_ACTIVE_RES=1; return 1; fi; [[ "$content" =~ \"state\":\ *\"([^\"]+)\" ]] && MP_PLAYER_STATE="${BASH_REMATCH[1]}"; if [ "$MP_PLAYER_STATE" = "stopped" ]; then _CACHED_PLAYER_ACTIVE_RES=1; return 1; fi; [[ "$content" =~ \"mode\":\ *\"([^\"]+)\" ]] && MP_PLAYER_MODE="${BASH_REMATCH[1]}"; [[ "$content" =~ \"position_sec\":\ *([0-9.]+) ]] && MP_PLAYER_POS_SEC="${BASH_REMATCH[1]}"; [[ "$content" =~ \"duration_sec\":\ *([0-9.]+) ]] && MP_PLAYER_DUR_SEC="${BASH_REMATCH[1]}"; [[ "$content" =~ \"position_fmt\":\ *\"([^\"]+)\" ]] && MP_PLAYER_POS_FMT="${BASH_REMATCH[1]}"; [[ "$content" =~ \"duration_fmt\":\ *\"([^\"]+)\" ]] && MP_PLAYER_DUR_FMT="${BASH_REMATCH[1]}"; [[ "$content" =~ \"progress_pct\":\ *([0-9.]+) ]] && MP_PLAYER_PROGRESS_PCT="${BASH_REMATCH[1]}"; [[ "$content" =~ \"title\":\ *\"([^\"]+)\" ]] && { MP_PLAYER_TITLE="${BASH_REMATCH[1]}"; if declare -F _json_decode >/dev/null 2>&1; then MP_PLAYER_TITLE="$(_json_decode "$MP_PLAYER_TITLE")"; fi; }; [[ "$content" =~ \"mini_eq\":\ *\"([^\"]*)\" ]] && { MP_PLAYER_MINI_EQ="${BASH_REMATCH[1]}"; if declare -F _mp_player_eq_field >/dev/null 2>&1; then MP_PLAYER_MINI_EQ="$(_mp_player_eq_field "$MP_PLAYER_MINI_EQ")"; fi; }; [[ "$content" =~ \"volume\":\ *([0-9]+) ]] && MP_PLAYER_VOLUME="${BASH_REMATCH[1]}"; [[ "$content" =~ \"recording\":\ *(true|false) ]] && MP_PLAYER_RECORDING="${BASH_REMATCH[1]}"; [[ "$content" =~ \"path\":\ *\"([^\"]+)\" ]] && MP_PLAYER_RAW_PATH="${BASH_REMATCH[1]}"; [[ "$content" =~ \"pid\":\ *([0-9]+) ]] && p_pid="${BASH_REMATCH[1]}"; if [ -n "$p_pid" ] && [ "$p_pid" -gt 0 ] 2>/dev/null; then if ! is_system_pid_alive "$p_pid"; then _CACHED_PLAYER_ACTIVE_RES=1; return 1; fi; fi; MP_PLAYER_RUNNING=1; MP_PLAYER_RESOLVED_PATH="$MP_PLAYER_RAW_PATH"; [ -n "$MP_PLAYER_RESOLVED_PATH" ] && [ -f "$MP_PLAYER_RESOLVED_PATH" ] && MP_PLAYER_FILE_EXISTS=1; _CACHED_PLAYER_ACTIVE_RES=0; return 0
}
# Play DJ Mixes (menu option 1). The engine applies the saved preset while it
# starts, and that curve is sometimes not Flat. A reset issued before launch
# only rewrites the file; the running engine keeps what it already loaded.
# Wait until this launch is accepting commands, then run --reset-eq so the
# live equaliser is Flat.
_flatten_eq_after_mix_player_loads() {
    local py_bin="$1"
    local py_script="$2"
    (
        # A background subshell must not inherit the manager EXIT trap, or
        # leaving this waiter would tear the menu down.
        trap - EXIT INT TERM HUP
        trap '' INT HUP
        local i ready=1
        for ((i=1; i<=180; i++)); do
            if "$py_bin" -c 'import os,socket,sys
cfg=os.path.expanduser("~/.config/mix-manager")
sock=os.path.join(cfg,"mp_audio_player.sock")
portf=os.path.join(cfg,"mp_audio_player.port")
try:
    if hasattr(socket,"AF_UNIX") and os.path.exists(sock):
        s=socket.socket(socket.AF_UNIX,socket.SOCK_STREAM)
        s.settimeout(0.4)
        s.connect(sock)
        s.close()
        sys.exit(0)
    if os.path.isfile(portf):
        port=int(open(portf,encoding="utf-8").read().strip())
        s=socket.socket(socket.AF_INET,socket.SOCK_STREAM)
        s.settimeout(0.4)
        s.connect(("127.0.0.1",port))
        s.close()
        sys.exit(0)
except Exception:
    pass
sys.exit(1)' >/dev/null 2>&1; then
                ready=0
                break
            fi
            sleep 0.5
        done
        # The socket comes up just before the first track reapplies the loaded
        # bands. Flatten after that, so the curve the engine just applied is
        # the one --reset-eq replaces.
        if [ "$ready" -eq 0 ]; then
            sleep 0.75
        fi
        "$py_bin" "$py_script" --reset-eq >/dev/null 2>&1 || true
    ) >/dev/null 2>&1 &
    disown 2>/dev/null || true
}
# Build the archive sidecar while the user is still reading the menu. A cold
# Play DJ Mixes otherwise walks every configured archive before its first
# frame, which is the "slow to load" half of the first-launch report.
_prewarm_mix_archive_cache() {
    local py_script="$SCRIPT_DIR/scripts/MP_Audio_Player.py"
    [ ! -f "$py_script" ] && py_script="$SCRIPT_DIR/scripts/MP_Audio_Player.py"
    [ -f "$py_script" ] || return 0
    local py_bin=""
    if command -v mp_python_bin >/dev/null 2>&1; then
        py_bin="$(mp_python_bin 2>/dev/null || true)"
    fi
    [ -n "$py_bin" ] || py_bin="${MP_PY_BIN:-}"
    [ -n "$py_bin" ] || return 0
    (
        trap - EXIT INT TERM HUP
        trap '' INT HUP
        "$py_bin" "$py_script" --list-mixes >/dev/null 2>&1
    ) >/dev/null 2>&1 &
    disown 2>/dev/null || true
}
manage_mp_audio_player() {
    local py_script="$SCRIPT_DIR/scripts/MP_Audio_Player.py"
    [ ! -f "$py_script" ] && py_script="$SCRIPT_DIR/scripts/MP_Audio_Player.py"
    if [ ! -f "$py_script" ]; then
        local _lib="$SCRIPT_DIR/scripts/lib/mp_install_dir.sh"
        [ ! -f "$_lib" ] && _lib="$SCRIPT_DIR/lib/mp_install_dir.sh"
        # shellcheck source=/dev/null
        [ -f "$_lib" ] && . "$_lib"
        local _root=""
        command -v mp_find_install_dir >/dev/null 2>&1 && _root="$(mp_find_install_dir MP_Audio_Player.py 2>/dev/null || true)"
        if [ -z "$_root" ]; then
            for _c in $(ls -d "$HOME"/MP*ix*anager* 2>/dev/null | sort -rV); do
                if [ -f "$_c/MP_Audio_Player.py" ] || [ -f "$_c/scripts/MP_Audio_Player.py" ]; then
                    _root="$_c"
                    break
                fi
            done
        fi
        if [ -f "$_root/MP_Audio_Player.py" ]; then
            py_script="$_root/MP_Audio_Player.py"
        elif [ -f "$_root/scripts/MP_Audio_Player.py" ]; then
            py_script="$_root/scripts/MP_Audio_Player.py"
        fi
    fi
    
    if [ -f "$py_script" ]; then
        # Activate virtual environment if it exists
        if [ -f "$SCRIPT_DIR/venv/bin/activate" ]; then
            source "$SCRIPT_DIR/venv/bin/activate"
        fi
        
        # Absolute path. env cannot see a python3() function, and the Store alias
        # exits before Play DJ Mixes can draw the archive playlist.
        local py_bin
        py_bin="$(mp_python_bin)"

        # Option 1 passes --mix-archive-mode. Flatten after that player is up.
        # Other launches of this function (TTY, a bare attach) are left alone.
        local _arg
        for _arg in "$@"; do
            if [ "$_arg" = "--mix-archive-mode" ]; then
                _flatten_eq_after_mix_player_loads "$py_bin" "$py_script"
                break
            fi
        done

        _run_mp_audio_player "$py_bin" "$py_script" --interactive "$@"
    else
        echo -e "${RED}Error: MP_Audio_Player.py not found!${NC}"
        press_enter
    fi
}
manage_music_folders_menu() {
    local py_script="$SCRIPT_DIR/scripts/music_folders_manager.py"
    [ ! -f "$py_script" ] && py_script="$SCRIPT_DIR/music_folders_manager.py"
    if [ -f "$py_script" ]; then
        # Use the same verified interpreter as the player and tray. A bare
        # python3 is the Microsoft Store alias on many Windows installations.
        local py_bin="${MP_PY_BIN:-}"
        if [ -z "$py_bin" ] && command -v mp_python_bin >/dev/null 2>&1; then
            py_bin="$(mp_python_bin 2>/dev/null || true)"
        fi
        if [ -z "$py_bin" ] || [ "$py_bin" = "python3" ]; then
            echo -e "${RED}Error: Python 3 was not found. Install Python or run install.sh again.${NC}"
            press_enter
            return 1
        fi
        "$py_bin" "$py_script" --menu "$@"
    else
        echo -e "${RED}Error: music_folders_manager.py not found!${NC}"
        press_enter
        return 1
    fi
}
get_cliamp_track_info() {
CLIAMP_RUNNING=0 CLIAMP_STATE="" CLIAMP_TITLE="" CLIAMP_ARTIST="" CLIAMP_RAW_PATH="" CLIAMP_RESOLVED_PATH="" CLIAMP_FILE_EXISTS=0 CLIAMP_FILE_SIZE="" CLIAMP_POSITION=0 CLIAMP_DURATION=0 CLIAMP_POS_FMT="00:00" CLIAMP_DUR_FMT="00:00" CLIAMP_PROGRESS_PCT=0; local cliamp_bin="cliamp"; if ! command -v cliamp &>/dev/null; then if [ -x "$SCRIPT_DIR/bin/cliamp" ]; then cliamp_bin="$SCRIPT_DIR/bin/cliamp"; elif [ -x "$HOME/.local/bin/cliamp" ]; then cliamp_bin="$HOME/.local/bin/cliamp"; else return 1; fi; fi; local pids; pids=$(pgrep -x cliamp 2>/dev/null); [ -z "$pids" ] && return 1; CLIAMP_RUNNING=1; local status_json parsed; status_json=$("$cliamp_bin" status --json 2>/dev/null); [ -z "$status_json" ] && return 1; parsed=$(jq -r 'select(.ok==true)|[(.state//"unknown"),(.track.title//""),(.track.artist//""),(.track.path//""),((.position//0)|floor|tostring),((.duration//0)|floor|tostring)]|join("\u001f")' <<<"$status_json" 2>/dev/null); [ -z "$parsed" ] && return 1; IFS=$'\x1f' read -r CLIAMP_STATE CLIAMP_TITLE CLIAMP_ARTIST CLIAMP_RAW_PATH CLIAMP_POSITION CLIAMP_DURATION <<< "$parsed"; CLIAMP_POSITION=${CLIAMP_POSITION:-0}; CLIAMP_DURATION=${CLIAMP_DURATION:-0}; CLIAMP_POS_FMT=$(_fmt_sec "$CLIAMP_POSITION"); CLIAMP_DUR_FMT=$(_fmt_sec "$CLIAMP_DURATION"); (( CLIAMP_DURATION > 0 )) && CLIAMP_PROGRESS_PCT=$((CLIAMP_POSITION * 100 / CLIAMP_DURATION)); CLIAMP_RESOLVED_PATH="$CLIAMP_RAW_PATH"; if [ -n "$CLIAMP_RESOLVED_PATH" ] && [ -e "$CLIAMP_RESOLVED_PATH" ]; then CLIAMP_FILE_EXISTS=1; else local alt="${CLIAMP_RAW_PATH/#\/media\//\/run\/media\/}" bname="${CLIAMP_RAW_PATH##*/}"; if [ -n "$alt" ] && [ -e "$alt" ]; then CLIAMP_RESOLVED_PATH="$alt"; CLIAMP_FILE_EXISTS=1; else local pid fd target dir; for pid in $pids; do for fd in /proc/"$pid"/fd/*; do [ -e "$fd" ] || continue; target=$(readlink "$fd" 2>/dev/null); if [ -n "$target" ] && [ "$bname" = "${target##*/}" ] && [ -e "$target" ]; then CLIAMP_RESOLVED_PATH="$target"; CLIAMP_FILE_EXISTS=1; break 2; fi; done; done; if [ "$CLIAMP_FILE_EXISTS" -eq 0 ] && [ -n "$bname" ]; then for dir in "${MIX_ARCHIVE_DIR:-}" "${MIX_ARCHIVE_DIR:-}/CONVERTED_WAV_FILES" "${MIX_ARCHIVE_DIR:-}/FLAC_CONVERTED_OUTPUTS" "$SCRIPT_DIR/MIX_ARCHIVE" "$SCRIPT_DIR/MIX_ARCHIVE/CONVERTED_WAV_FILES" "$SCRIPT_DIR/MIX_ARCHIVE/FLAC_CONVERTED_OUTPUTS" "/Volumes/WD BLACK B/MIX_ARCHIVE" "/Volumes/WD BLACK B/MIX_ARCHIVE/CONVERTED_WAV_FILES" "/Volumes/WD BLACK B/MIX_ARCHIVE/FLAC_CONVERTED_OUTPUTS" "/Volumes/MIX_ARCHIVE" "/d/MIX_ARCHIVE" "/e/MIX_ARCHIVE" "D:/MIX_ARCHIVE" "E:/MIX_ARCHIVE" "/mnt/d/MIX_ARCHIVE" "$SCRIPT_DIR" "$SCRIPT_DIR/CONVERTED_WAV_FILES" "$SCRIPT_DIR/FLAC_CONVERTED_OUTPUTS" "$PWD"; do if [ -n "$dir" ] && [ -f "$dir/$bname" ]; then CLIAMP_RESOLVED_PATH="$dir/$bname"; CLIAMP_FILE_EXISTS=1; break; fi; done; fi; fi; fi; (( CLIAMP_FILE_EXISTS )) && CLIAMP_FILE_SIZE=$(ls -lh "$CLIAMP_RESOLVED_PATH" 2>/dev/null | awk '{print $5}'); return 0
}
save_playback_resume_state() {
    local resume_file="$HOME/.config/mix-manager/playback_resume.json"
    local r_path="" r_pos=0 r_dur=0 r_title="" r_player="${DEFAULT_AUDIO_PLAYER:-mp_audio_player}" r_mode="MIX_ARCHIVE"
    if get_mp_audio_player_track_info 2>/dev/null && [ -n "${MP_PLAYER_RAW_PATH:-}" ] && [ -f "${MP_PLAYER_RAW_PATH:-}" ]; then
        r_path="$MP_PLAYER_RAW_PATH"
        r_pos="${MP_PLAYER_POS_SEC:-0}"
        r_dur="${MP_PLAYER_DUR_SEC:-0}"
        r_title="${MP_PLAYER_TITLE:-}"
        r_player="mp_audio_player"
        r_mode="${MP_PLAYER_MODE:-MIX_ARCHIVE}"
    elif get_audacious_track_info 2>/dev/null && [ -n "${AUDACIOUS_RESOLVED_PATH:-}" ] && [ -f "${AUDACIOUS_RESOLVED_PATH:-}" ]; then
        r_path="$AUDACIOUS_RESOLVED_PATH"
        r_pos="${AUDACIOUS_POSITION:-0}"
        r_dur="${AUDACIOUS_DURATION:-0}"
        r_title="${AUDACIOUS_TITLE:-}"
        r_player="audacious"
    elif get_strawberry_track_info 2>/dev/null && [ -n "${STRAWBERRY_RESOLVED_PATH:-}" ] && [ -f "${STRAWBERRY_RESOLVED_PATH:-}" ]; then
        r_path="$STRAWBERRY_RESOLVED_PATH"
        r_pos="${STRAWBERRY_POSITION:-0}"
        r_dur="${STRAWBERRY_DURATION:-0}"
        r_title="${STRAWBERRY_TITLE:-}"
        r_player="strawberry"
    elif get_cliamp_track_info 2>/dev/null && [ -n "${CLIAMP_RESOLVED_PATH:-}" ] && [ -f "${CLIAMP_RESOLVED_PATH:-}" ]; then
        r_path="$CLIAMP_RESOLVED_PATH"
        r_pos="${CLIAMP_POSITION:-0}"
        r_dur="${CLIAMP_DURATION:-0}"
        r_title="${CLIAMP_TITLE:-}"
        r_player="cliamp"
    elif command -v detect_currently_playing_mix &>/dev/null; then
        local detected=""
        detected="$(detect_currently_playing_mix 2>/dev/null || true)"
        if [ -n "$detected" ] && [ -f "$detected" ]; then
            r_path="$detected"
            r_title="$(basename "$detected")"
            r_player="${DEFAULT_AUDIO_PLAYER:-audacious}"
        fi
    fi
    if [ -n "$r_path" ] && [ -f "$r_path" ]; then
        mkdir -p "$(dirname "$resume_file")" 2>/dev/null || true
        python3 - "$resume_file" "$r_path" "$r_pos" "$r_dur" "$r_title" "$r_player" "$r_mode" << 'PY' 2>/dev/null || true
import sys, json, time, os
dst, path, pos, dur, title, player, mode = sys.argv[1:8]
try: pos = float(pos)
except Exception: pos = 0.0
try: dur = float(dur)
except Exception: dur = 0.0
if pos <= 0.0 and os.path.exists(dst):
    try:
        with open(dst, "r", encoding="utf-8") as f_prev:
            prev_data = json.load(f_prev)
        if isinstance(prev_data, dict) and prev_data.get("path") == path:
            prev_pos = float(prev_data.get("position_sec", 0.0))
            if prev_pos > 0.0:
                pos = prev_pos
    except Exception:
        pass
data = dict(
    path=path,
    position_sec=round(pos, 2),
    duration_sec=round(dur, 2),
    title=title or os.path.basename(path),
    player=player,
    mode=mode,
    timestamp=time.time(),
)
tmp = dst + ".tmp"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2)
os.replace(tmp, dst)
PY
    fi
}
case "${1:-}" in --reinstall|reinstall|factory-reset|--factory-reset) shift; if [ -f "$SCRIPT_DIR/scripts/reinstall_mp_manager.sh" ]; then exec bash "$SCRIPT_DIR/scripts/reinstall_mp_manager.sh" "$@"; elif [ -f "$SCRIPT_DIR/reinstall_mp_manager.sh" ]; then exec bash "$SCRIPT_DIR/reinstall_mp_manager.sh" "$@"; fi; if [ -f "$SCRIPT_DIR/scripts/install.sh" ]; then exec bash "$SCRIPT_DIR/scripts/install.sh" --reinstall "$@"; fi; echo "Error: reinstall helper not found." >&2; exit 1 ;; --music|--music-mode|music) shift; manage_music_folders_menu "$@"; exit 0 ;; visualizer-generator|--visualizer-generator|visualisation-generator|--visualisation-generator|visualization-generator|--visualization-generator|mp-visualisation-generator|mp-visualization-generator) echo "MP Visualisation Generator is no longer included. Use the MP Liquid Visualizer preset browser instead." >&2; exit 1 ;; visualizer|--visualizer|vis|--vis|mp-visualizer|--mp-visualizer) shift; launch_mp_liquid_visualizer "$@"; exit 0 ;; --track|--current-track|--audacious-path|--strawberry-path|--cliamp-path|-p) if get_audacious_track_info 2>/dev/null && [ -n "$AUDACIOUS_RESOLVED_PATH" ]; then echo "$AUDACIOUS_RESOLVED_PATH"; exit 0; elif get_strawberry_track_info 2>/dev/null && [ -n "$STRAWBERRY_RESOLVED_PATH" ]; then echo "$STRAWBERRY_RESOLVED_PATH"; exit 0; elif get_cliamp_track_info 2>/dev/null && [ -n "$CLIAMP_RESOLVED_PATH" ]; then echo "$CLIAMP_RESOLVED_PATH"; exit 0; else detected_p=$(detect_currently_playing_mix 2>/dev/null); [ -n "$detected_p" ] && [ -f "$detected_p" ] && { echo "$detected_p"; exit 0; }; echo "Error: No track currently playing in Audacious, Strawberry, cliamp, or supported players." >&2; exit 1; fi ;; --audacious-info) if get_audacious_track_info 2>/dev/null; then printf "State: %s\nTitle: %s\nArtist: %s\nAlbum: %s\nTime: %s / %s (%s%%)\nPath: %s\n" "$AUDACIOUS_STATE" "$AUDACIOUS_TITLE" "$AUDACIOUS_ARTIST" "$AUDACIOUS_ALBUM" "$AUDACIOUS_POS_FMT" "$AUDACIOUS_DUR_FMT" "$AUDACIOUS_PROGRESS_PCT" "$AUDACIOUS_RESOLVED_PATH"; [ -n "$AUDACIOUS_FILE_SIZE" ] && echo "Size: $AUDACIOUS_FILE_SIZE"; exit 0; else echo "Error: Audacious is not running or no track playing." >&2; exit 1; fi ;; --strawberry-info) if get_strawberry_track_info 2>/dev/null; then printf "State: %s\nTitle: %s\nArtist: %s\nAlbum: %s\nTime: %s / %s (%s%%)\nPath: %s\n" "$STRAWBERRY_STATE" "$STRAWBERRY_TITLE" "$STRAWBERRY_ARTIST" "$STRAWBERRY_ALBUM" "$STRAWBERRY_POS_FMT" "$STRAWBERRY_DUR_FMT" "$STRAWBERRY_PROGRESS_PCT" "$STRAWBERRY_RESOLVED_PATH"; [ -n "$STRAWBERRY_FILE_SIZE" ] && echo "Size: $STRAWBERRY_FILE_SIZE"; exit 0; else echo "Error: Strawberry is not running or no track playing." >&2; exit 1; fi ;; --climpaudio-info) if get_cliamp_track_info 2>/dev/null; then printf "State: %s\nTitle: %s\nArtist: %s\nTime: %s / %s (%s%%)\nPath: %s\n" "$CLIAMP_STATE" "$CLIAMP_TITLE" "$CLIAMP_ARTIST" "$CLIAMP_POS_FMT" "$CLIAMP_DUR_FMT" "$CLIAMP_PROGRESS_PCT" "$CLIAMP_RESOLVED_PATH"; [ -n "$CLIAMP_FILE_SIZE" ] && echo "Size: $CLIAMP_FILE_SIZE"; exit 0; else echo "Error: MP CLI Audio Player is not running or no track playing." >&2; exit 1; fi ;; --help|-h|help) shift; [ -x "$SCRIPT_DIR/scripts/show_help.sh" ] && exec bash "$SCRIPT_DIR/scripts/show_help.sh" "$@"; [ -x "$SCRIPT_DIR/scripts/show_help.sh" ] && exec bash "$SCRIPT_DIR/scripts/show_help.sh" "$@"; exit 0 ;; --version|-v|version) shift; [ -x "$SCRIPT_DIR/scripts/update_manager.sh" ] && exec bash "$SCRIPT_DIR/scripts/update_manager.sh" --version "$@"; [ -x "$SCRIPT_DIR/scripts/update_manager.sh" ] && exec bash "$SCRIPT_DIR/scripts/update_manager.sh" --version "$@"; exit 0 ;; update|--update) shift; [ -x "$SCRIPT_DIR/scripts/update_manager.sh" ] && exec bash "$SCRIPT_DIR/scripts/update_manager.sh" "$@"; [ -x "$SCRIPT_DIR/scripts/update_manager.sh" ] && exec bash "$SCRIPT_DIR/scripts/update_manager.sh" "$@"; exit 0 ;; --top5|--top-5|top5|top-5) shift; [ -x "$SCRIPT_DIR/scripts/manage_top_5_tracks.sh" ] && exec bash "$SCRIPT_DIR/scripts/manage_top_5_tracks.sh" "$@"; [ -f "$SCRIPT_DIR/scripts/top_5_tracks_manager.py" ] && exec "${MP_PY_BIN:-python3}" "$SCRIPT_DIR/scripts/top_5_tracks_manager.py" "$@"; exit 0 ;; --infinite-talk*|--inftlk*|--infinite-talker*|--stephen-hawking*) shift; run_wan2gp_infinite_talker "$@"; exit 0 ;; esac; CLI_INITIAL_ACTION="${1:-}"; _LAST_STATS_CHECK=0; _CACHED_STATS_CORE=""
invalidate_archive_stats_cache() {
_LAST_STATS_CHECK=0; _CACHED_STATS_CORE=""
}
show_stats() {
local force="${1:-}"; local now="${EPOCHSECONDS:-0}"; [ "$now" -eq 0 ] && now=$(date +%s 2>/dev/null || echo 0); if [ "$force" != "--force" ] && [ "$force" != "-f" ]; then if [ -z "$_CACHED_STATS_CORE" ]; then load_header_cache 2>/dev/null || true; fi; if [ -n "$_CACHED_STATS_CORE" ]; then echo -e "$_CACHED_STATS_CORE"; else _LAST_STATS_CHECK="$now"; _CACHED_STATS_CORE="${BOLD}${BLUE}=== CURRENT STATUS & STATISTICS ===${NC}\n  ${DIM}⚡ Loading archive statistics in background...${NC}"; echo -e "$_CACHED_STATS_CORE"; fi; else _LAST_STATS_CHECK="$now"; local stats_buff=""; stats_buff+="${BOLD}${BLUE}=== CURRENT STATUS & STATISTICS ===${NC}\n"; if ! is_internet_connected; then stats_buff+="  ${DIM}${YELLOW}⚡ Offline Mode: Cloud storage excluded from scan${NC}\n"; fi; local wav_dirs=(); while IFS= read -r wdir; do [ -n "$wdir" ] && [ -d "$wdir" ] && wav_dirs+=("$wdir"); done < <(get_all_wav_archive_dirs); local all_flac_dirs=(); while IFS= read -r fdir; do [ -n "$fdir" ] && [ -d "$fdir" ] && all_flac_dirs+=("$fdir"); done < <(get_all_flac_output_dirs); local all_parent_dirs=(); while IFS= read -r pdir; do [ -n "$pdir" ] && [ -d "$pdir" ] && all_parent_dirs+=("$pdir"); done < <(get_all_mix_archive_dirs); local root_wav_count=0; local root_wav_size_mb=0; local archive_wav_count=0; local archive_wav_size_gb="0.00"; local total_flac_count=0; local missing_tl_count=0; local mp3_count=0; local wav_out_count=0; local mp4_count=0; local w_str f_str p_str stats_out; w_str="$(printf '%s\n' "${wav_dirs[@]}")"; f_str="$(printf '%s\n' "${all_flac_dirs[@]}")"; p_str="$(printf '%s\n' "${all_parent_dirs[@]}")"
stats_out=$(python3 - "$PWD" "$w_str" "$f_str" "$p_str" << 'PY' 2>/dev/null || true
import os, sys
root_dir = sys.argv[1]
wav_dirs = [d for d in sys.argv[2].splitlines() if d and os.path.isdir(d)]
flac_dirs = [d for d in sys.argv[3].splitlines() if d and os.path.isdir(d)]
parent_dirs = [d for d in sys.argv[4].splitlines() if d and os.path.isdir(d)]
root_wav_count = 0
root_wav_size = 0
if os.path.isdir(root_dir):
    try:
        with os.scandir(root_dir) as it:
            for entry in it:
                if entry.name.lower().endswith('.wav') and entry.is_file():
                    root_wav_count += 1
                    root_wav_size += entry.stat().st_size
    except Exception:
        pass
root_wav_size_mb = root_wav_size // (1024 * 1024)
archive_wav_count = 0
archive_wav_size = 0
for d in wav_dirs:
    try:
        with os.scandir(d) as it:
            for entry in it:
                if entry.name.lower().endswith('.wav') and entry.is_file():
                    archive_wav_count += 1
                    archive_wav_size += entry.stat().st_size
    except Exception:
        pass
archive_wav_size_gb = f"{archive_wav_size / (1024**3):.2f}"
total_flac_count = 0
missing_tl_count = 0
for d in flac_dirs:
    try:
        names = set(os.listdir(d))
        flacs = [n for n in names if n.lower().endswith('.flac')]
        total_flac_count += len(flacs)
        for f in flacs:
            stem = f.rsplit('.', 1)[0]
            if f"{stem}.txt" not in names:
                missing_tl_count += 1
    except Exception:
        pass
mp3_count = 0
wav_out_count = 0
mp4_count = 0
for p in parent_dirs:
    for kind, ext in [('MP3_CONVERTED_OUTPUTS', '.mp3'), ('WAV_CONVERTED_OUTPUTS', '.wav'), ('MP4_CONVERTED_OUTPUTS', '.mp4')]:
        sub_d = os.path.join(p, kind)
        if os.path.isdir(sub_d):
            try:
                count = sum(1 for e in os.scandir(sub_d) if e.name.lower().endswith(ext) and e.is_file())
                if ext == '.mp3': mp3_count += count
                elif ext == '.wav': wav_out_count += count
                elif ext == '.mp4': mp4_count += count
            except Exception:
                pass
print(f"{root_wav_count}|{root_wav_size_mb}|{archive_wav_count}|{archive_wav_size_gb}|{total_flac_count}|{missing_tl_count}|{mp3_count}|{wav_out_count}|{mp4_count}")
PY
)
if [ -n "$stats_out" ]; then IFS='|' read -r root_wav_count root_wav_size_mb archive_wav_count archive_wav_size_gb total_flac_count missing_tl_count mp3_count wav_out_count mp4_count <<< "$stats_out"; else shopt -s nullglob nocaseglob; local root_wavs=(./*.wav); root_wav_count=${#root_wavs[@]}; local root_wav_size=0; for w in "${root_wavs[@]}"; do [ -f "$w" ] && root_wav_size=$((root_wav_size + $(stat -c %s "$w" 2>/dev/null || wc -c < "$w"))); done; root_wav_size_mb=$((root_wav_size / 1024 / 1024)); for wdir in "${wav_dirs[@]}"; do local cur_wavs=("$wdir"/*.wav); archive_wav_count=$((archive_wav_count + ${#cur_wavs[@]})); done; for fdir in "${all_flac_dirs[@]}"; do local cur_flacs=("$fdir"/*.flac); total_flac_count=$((total_flac_count + ${#cur_flacs[@]})); done; shopt -u nullglob nocaseglob; fi; local loc_count=${#all_flac_dirs[@]}; local loc_note=""; if [ "$loc_count" -gt 1 ]; then loc_note=" across ${BOLD}${WHITE}${loc_count}${NC}${CYAN} storage archives${NC}"; fi; stats_buff+="  Root Directory WAVs (Pending Conversion):  ${BOLD}${YELLOW}${root_wav_count}${NC} files (${root_wav_size_mb} MB)\n"; stats_buff+="  Archive Directory WAVs (Converted):       ${BOLD}${GREEN}${archive_wav_count}${NC} files (${archive_wav_size_gb} GB)\n"; stats_buff+="  Total FLAC Files Generated:               ${BOLD}${CYAN}${total_flac_count}${NC} files${loc_note}\n"; [ "$mp3_count" -gt 0 ] && stats_buff+="  Total MP3 Files Generated:                ${BOLD}${CYAN}${mp3_count}${NC} files\n"; [ "$wav_out_count" -gt 0 ] && stats_buff+="  Total WAV Converted Outputs:              ${BOLD}${CYAN}${wav_out_count}${NC} files\n"; [ "$mp4_count" -gt 0 ] && stats_buff+="  Total MP4 Videos Generated:               ${BOLD}${CYAN}${mp4_count}${NC} videos\n"; if [ "$missing_tl_count" -gt 0 ]; then stats_buff+="  FLAC Files Missing Tracklists:            ${BOLD}${RED}${missing_tl_count}${NC} files\n"; else stats_buff+="  FLAC Files Missing Tracklists:            ${BOLD}${GREEN}0${NC} files (All complete!)\n"; fi; local cloud_stat; cloud_stat=$(get_cloud_backup_badge 2>/dev/null); [ -n "$cloud_stat" ] && stats_buff+="  ${cloud_stat}\n"; _CACHED_STATS_CORE="$(printf '%b' "$stats_buff")"; save_header_cache 2>/dev/null || true; echo -e "$_CACHED_STATS_CORE"; fi; if [ "$force" = "--force" ] || [ "$force" = "-f" ]; then _CACHED_NOW_PLAYING="$(refresh_now_playing_lines 2>/dev/null || true)"; save_header_cache 2>/dev/null || true; fi; [ -n "${_CACHED_NOW_PLAYING:-}" ] && printf '%s\n' "$_CACHED_NOW_PLAYING"; echo -e "${BLUE}===================================${NC}"
}
refresh_now_playing_lines() {
if get_audacious_track_info 2>/dev/null; then local st_badge; case "$AUDACIOUS_STATE" in playing) st_badge="${BOLD}${GREEN}▶ PLAYING${NC}" ;; paused)  st_badge="${BOLD}${YELLOW}⏸ PAUSED${NC}" ;; stopped) st_badge="${BOLD}${RED}⏹ STOPPED${NC}" ;; *)       st_badge="${BOLD}${CYAN}${AUDACIOUS_STATE^^}${NC}" ;; esac; echo -e "  --------------------------------------------------\n  Audacious Audio Player:                   ${st_badge} [${AUDACIOUS_POS_FMT} / ${AUDACIOUS_DUR_FMT}] (${AUDACIOUS_PROGRESS_PCT}%)\n  Audacious Current Track:                  ${BOLD}${YELLOW}${AUDACIOUS_TITLE}${NC}${AUDACIOUS_ARTIST:+ - $AUDACIOUS_ARTIST}"; [ -n "$AUDACIOUS_RESOLVED_PATH" ] && echo -e "  Audacious Active File Path:               ${BOLD}${CYAN}${AUDACIOUS_RESOLVED_PATH}${NC}"; if [ -n "$AUDACIOUS_RESOLVED_PATH" ] && [ -f "$AUDACIOUS_RESOLVED_PATH" ]; then local audio_spec; audio_spec=$(get_playing_audio_spec_summary "$AUDACIOUS_RESOLVED_PATH"); [ -n "$audio_spec" ] && echo -e "  Audio Specifications:                     ${BOLD}${GREEN}${audio_spec}${NC}"; fi; elif get_strawberry_track_info 2>/dev/null; then local st_badge; case "$STRAWBERRY_STATE" in playing) st_badge="${BOLD}${GREEN}▶ PLAYING${NC}" ;; paused)  st_badge="${BOLD}${YELLOW}⏸ PAUSED${NC}" ;; stopped) st_badge="${BOLD}${RED}⏹ STOPPED${NC}" ;; *)       st_badge="${BOLD}${CYAN}${STRAWBERRY_STATE^^}${NC}" ;; esac; echo -e "  --------------------------------------------------\n  Strawberry Music Player:                  ${st_badge} [${STRAWBERRY_POS_FMT} / ${STRAWBERRY_DUR_FMT}] (${STRAWBERRY_PROGRESS_PCT}%)\n  Strawberry Current Track:                 ${BOLD}${YELLOW}${STRAWBERRY_TITLE}${NC}${STRAWBERRY_ARTIST:+ - $STRAWBERRY_ARTIST}"; [ -n "$STRAWBERRY_RESOLVED_PATH" ] && echo -e "  Strawberry Active File Path:              ${BOLD}${CYAN}${STRAWBERRY_RESOLVED_PATH}${NC}"; if [ -n "$STRAWBERRY_RESOLVED_PATH" ] && [ -f "$STRAWBERRY_RESOLVED_PATH" ]; then local audio_spec; audio_spec=$(get_playing_audio_spec_summary "$STRAWBERRY_RESOLVED_PATH"); [ -n "$audio_spec" ] && echo -e "  Audio Specifications:                     ${BOLD}${GREEN}${audio_spec}${NC}"; fi; elif get_cliamp_track_info 2>/dev/null; then local st_badge; case "$CLIAMP_STATE" in playing) st_badge="${BOLD}${GREEN}▶ PLAYING${NC}" ;; paused)  st_badge="${BOLD}${YELLOW}⏸ PAUSED${NC}" ;; stopped) st_badge="${BOLD}${RED}⏹ STOPPED${NC}" ;; *)       st_badge="${BOLD}${CYAN}${CLIAMP_STATE}${NC}" ;; esac; echo -e "  --------------------------------------------------\n  Cliamp Music Player:                      ${st_badge} [${CLIAMP_POS_FMT} / ${CLIAMP_DUR_FMT}] (${CLIAMP_PROGRESS_PCT}%)\n  Cliamp Current Track:                     ${BOLD}${YELLOW}${CLIAMP_TITLE}${NC} - ${CLIAMP_ARTIST}\n  Cliamp Active File Path:                  ${BOLD}${CYAN}${CLIAMP_RESOLVED_PATH}${NC}"; if [ -n "$CLIAMP_RESOLVED_PATH" ] && [ -f "$CLIAMP_RESOLVED_PATH" ]; then local audio_spec; audio_spec=$(get_playing_audio_spec_summary "$CLIAMP_RESOLVED_PATH"); [ -n "$audio_spec" ] && echo -e "  Audio Specifications:                     ${BOLD}${GREEN}${audio_spec}${NC}"; fi; else local other_mix; other_mix=$(detect_currently_playing_mix 2>/dev/null); if [ -n "$other_mix" ] && [ -f "$other_mix" ]; then local audio_spec; audio_spec=$(get_playing_audio_spec_summary "$other_mix"); echo -e "  --------------------------------------------------"; echo -e "  Active Playing Mix:                       ${BOLD}${GREEN}$(basename "$other_mix")${NC}"; [ -n "$audio_spec" ] && echo -e "  Audio Specifications:                     ${BOLD}${GREEN}${audio_spec}${NC}"; fi; fi
}
# Ask before anything irreversible. Several maintenance and cleanup menu
# entries ran `rm -rf`, `pkg clean -a`, `docker system prune -f` and a swap
# flush from a single keypress with no prompt at all.
mp_confirm_destructive() {
    local prompt="${1:-This cannot be undone. Continue?}"
    local reply=""
    echo ""
    echo -e "${YELLOW}${prompt}${NC}"
    read -r -p "Type YES to continue (anything else cancels): " reply
    [ "$reply" = "YES" ]
}

# Stop every MP Audio Player owned by the current user. The old implementation
# was a bare `pkill -9 -f` on the player's name, which also matched a text
# editor that merely had the file open, another user's player, and this manager
# itself.
# Hide or restore every MP window (Hidden Mode). The implementation lives in
# scripts/mp_hidden_mode.py so the manager, the player and the visualizer all
# share one toggle and one piece of state.
toggle_hidden_mode() {
    local py="${SCRIPT_DIR:-.}/scripts/mp_hidden_mode.py"
    [ ! -f "$py" ] && py="${SCRIPT_DIR:-.}/mp_hidden_mode.py"
    if [ ! -f "$py" ]; then
        echo -e "\n${RED}Hidden Mode is not installed (scripts/mp_hidden_mode.py missing).${NC}"
        return 1
    fi
    local py_bin
    py_bin="$(mp_python_bin 2>/dev/null || command -v python3)"
    "$py_bin" "$py" toggle 2>/dev/null || true
}

mp_stop_audio_players() {
    local pid
    for pid in $(pgrep -u "$(id -u)" -f "MP_Audio_Player" 2>/dev/null || true); do
        [ "$pid" = "$$" ] && continue
        # Confirm the executable name; a full cmdline substring is not enough.
        if [ -r "/proc/$pid/cmdline" ]; then
            case "$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null)" in
                *MP_Audio_Player*) kill -9 "$pid" 2>/dev/null || true ;;
            esac
        elif command -v ps >/dev/null 2>&1; then
            case "$(ps -p "$pid" -o command= 2>/dev/null)" in
                *MP_Audio_Player*) kill -9 "$pid" 2>/dev/null || true ;;
            esac
        fi
    done
    rm -f "${HOME}/.config/mix-manager/mp_player.pid" \
          "${HOME}/.config/mix-manager/mp_audio_player.port" \
          "${HOME}/.config/mix-manager/mp_audio_player.sock" 2>/dev/null || true
}

press_enter() {
echo ""
local prompt_msg="${1:-Press [Enter] to return to the main menu...}"
printf '%s' "$prompt_msg"
while true; do
    local key=""
    IFS= read -rsn1 -t 0.05 key 2>/dev/null || { local _rc=$?; if (( _rc > 128 )); then _gamepad_press_key key || continue; else read -r _discard 2>/dev/null || true; break; fi; }
    case "$key" in
        "") echo ""; break ;;
        " ")
            toggle_mp_audio_player
            printf '\r\033[K%s \033[1;32m[♫ Playback Toggled]\033[0m' "$prompt_msg"
            ;;
        m|M)
            if [ "${MP_GUI_SESSION:-0}" = "1" ]; then
                _toggle_mp_gui_window_shape
            else
                launch_mp_audio_player_window
                printf '\r\033[K%s \033[1;36m[♫ MP Audio Player Launched]\033[0m' "$prompt_msg"
            fi
            ;;
        l|L)
            launch_mp_audio_player_liquid_glass >/dev/null 2>&1
            printf '\r\033[K%s \033[1;36m[♫ Liquid Glass Player Launched]\033[0m' "$prompt_msg"
            ;;
        g|G)
            launch_mp_gui_from_menu >/dev/null 2>&1
            printf '\r\033[K%s \033[1;36m[✦ MP Gui Launched]\033[0m' "$prompt_msg"
            ;;
        K)
            mp_stop_audio_players
            rm -f "${HOME}/.config/mix-manager/mp_player.pid" "${HOME}/.config/mix-manager/mp_audio_player.port" "${HOME}/.config/mix-manager/mp_audio_player.sock" 2>/dev/null || true
            _CACHED_PLAYER_CHECK_TIME=0
            _CACHED_PLAYER_ACTIVE_RES=1
            MP_PLAYER_RUNNING=0
            MP_PLAYER_STATE="stopped"
            printf '\r\033[K%s \033[1;31m[♫ MP Audio Player Terminated (Shift+K)]\033[0m' "$prompt_msg"
            ;;
        $'\e') local rest=""; read -rsn2 -t 0.05 rest 2>/dev/null || true; echo ""; break ;;
        q|Q) echo ""; break ;;
        *) echo ""; break ;;
    esac
done
}
rename_mix() {
echo -e "\n${BOLD}${BLUE}=== RENAME MIX FILE & ASSOCIATED ASSETS ===${NC}"; read -r -p "Enter current FLAC filename (or search keyword): " src_flac; src_flac_name=$(basename "$src_flac" | tr -d '\r' | tr -d '\n'); local src_path=""; local found_dir=""; if [ -f "$src_flac" ]; then src_path="$src_flac"; found_dir="$(dirname "$src_path")"; src_flac_name="$(basename "$src_path")"; else while IFS= read -r fdir; do if [ -n "$fdir" ] && [ -f "$fdir/$src_flac_name" ]; then src_path="$fdir/$src_flac_name"; found_dir="$fdir"; break; fi; done < <(get_all_flac_output_dirs); fi; if [ -z "$src_path" ]; then local candidates=(); while IFS= read -r fdir; do if [ -d "$fdir" ]; then shopt -s nullglob nocaseglob; for mf in "$fdir"/*"$src_flac"*.flac; do [ -f "$mf" ] && candidates+=("$mf"); done; shopt -u nullglob nocaseglob; fi; done < <(get_all_flac_output_dirs); if [ ${#candidates[@]} -eq 1 ]; then src_path="${candidates[0]}"; found_dir="$(dirname "$src_path")"; src_flac_name="$(basename "$src_path")"; elif [ ${#candidates[@]} -gt 1 ]; then echo -e "\nMultiple matching FLAC files found:"; for i in "${!candidates[@]}"; do echo "  $((i+1))) [$(basename "$(dirname "${candidates[$i]}")")] $(basename "${candidates[$i]}")"; done; read -r -p "Select mix to rename [1-${#candidates[@]}]: " pick; if [[ "$pick" =~ ^[0-9]+$ ]] && [ "$pick" -ge 1 ] && [ "$pick" -le "${#candidates[@]}" ]; then src_path="${candidates[$((pick-1))]}"; found_dir="$(dirname "$src_path")"; src_flac_name="$(basename "$src_path")"; else echo -e "${RED}Invalid selection.${NC}"; return; fi; fi; fi; if [ -z "$src_path" ] || [ ! -f "$src_path" ]; then echo -e "${RED}Error: File '$src_flac' not found across any configured archive directories!${NC}"; return; fi; echo -e "\n${CYAN}Located Mix in:${NC} ${found_dir}\nCurrent file: ${WHITE}$src_flac_name${NC}"; read -r -p "Enter destination filename for final FLAC: " dest_flac; dest_flac_name=$(basename "$dest_flac" | tr -d '\r' | tr -d '\n'); [[ "$dest_flac_name" != *.flac ]] && dest_flac_name="${dest_flac_name}.flac"; dest_path="${found_dir}/${dest_flac_name}"; if [ -f "$dest_path" ]; then echo -e "${RED}Error: Destination file '$dest_path' already exists!${NC}"; return; fi; mv "$src_path" "$dest_path"; echo -e "${GREEN}✓ Renamed FLAC: $src_flac_name ➔ $dest_flac_name${NC}"; src_base="${src_flac_name%.*}"; dest_base="${dest_flac_name%.*}"; src_txt="${found_dir}/${src_base}.txt"; dest_txt="${found_dir}/${dest_base}.txt"; if [ -f "$src_txt" ]; then mv "$src_txt" "$dest_txt"; echo -e "${GREEN}✓ Renamed Tracklist: $(basename "$src_txt") ➔ $(basename "$dest_txt")${NC}"; fi; local spek_dirs=("SPEK_OUTPUTS" "${found_dir}/SPEK_OUTPUTS" "$(dirname "$found_dir")/SPEK_OUTPUTS"); for s_dir in "${spek_dirs[@]}"; do if [ -f "$s_dir/${src_base}_spectrogram.png" ]; then mv "$s_dir/${src_base}_spectrogram.png" "$s_dir/${dest_base}_spectrogram.png"; echo -e "${GREEN}✓ Renamed Spectrogram in $s_dir: ${src_base}_spectrogram.png ➔ ${dest_base}_spectrogram.png${NC}"; fi; done
}
view_tasks() {
echo -e "\n${BOLD}${BLUE}=== RUNNING BACKGROUND TASKS ===${NC}"; local tasks_found=0; if pgrep -f "Make_SOF_FLAC_CONVERSION.sh" > /dev/null || pgrep -x "ffmpeg" > /dev/null; then echo -e "  [${YELLOW}RUNNING${NC}] FLAC Conversion Batch Job (Make_SOF_FLAC_CONVERSION.sh / ffmpeg)"; ((tasks_found++)); fi; if pgrep -f "Check_Find_Tracklists.sh" > /dev/null; then echo -e "  [${YELLOW}RUNNING${NC}] Tracklist Generator Job (Check_Find_Tracklists.sh)"; ((tasks_found++)); fi; if pgrep -f "Verify_FLAC_Files.sh" > /dev/null; then echo -e "  [${YELLOW}RUNNING${NC}] FLAC Verification Scan (Verify_FLAC_Files.sh)"; ((tasks_found++)); fi; if pgrep -f "backup_to_gdrive.sh" > /dev/null || pgrep -f "backup_mix_archive.sh" > /dev/null || pgrep -x "rclone" > /dev/null; then echo -e "  [${YELLOW}RUNNING${NC}] Cloud Backup / Active Transfer (backup_mix_archive.sh / rclone)"; ((tasks_found++)); fi; if pgrep -f "import_new_mixes.sh" > /dev/null; then echo -e "  [${YELLOW}RUNNING${NC}] SMB Import Process (import_new_mixes.sh)"; ((tasks_found++)); fi; if pgrep -f "SOF_Live_Tracker.sh" > /dev/null; then echo -e "  [${YELLOW}RUNNING${NC}] Live Tracklist Monitor (SOF_Live_Tracker.sh)"; ((tasks_found++)); fi; local chrome_upload_info=""; if command -v chrome-upload-monitor &>/dev/null; then chrome_upload_info=$(chrome-upload-monitor --check 2>/dev/null || true); elif [ -x "$HOME/.local/bin/chrome-upload-monitor" ]; then chrome_upload_info=$("$HOME/.local/bin/chrome-upload-monitor" --check 2>/dev/null || true); elif [ -x "./scripts/chrome_upload_monitor.py" ]; then chrome_upload_info=$(python3 ./scripts/chrome_upload_monitor.py --check 2>/dev/null || true); fi; if [ -n "$chrome_upload_info" ]; then echo -e "  [${YELLOW}RUNNING${NC}] Chrome Podcast Connect / Web Upload: ${CYAN}${chrome_upload_info}${NC}"; ((tasks_found++)); fi; if pgrep -f "python.*wgp\.py" > /dev/null; then local wgp_pids; wgp_pids=$(pgrep -f "python.*wgp\.py" | tr '\n' ' '); echo -e "  [${GREEN}RUNNING${NC}] WAN2GP AI Video Server (PID: ${wgp_pids})"; ((tasks_found++)); fi; if pgrep -f "wan2gp_flux_batch" > /dev/null; then local flux_pids; flux_pids=$(pgrep -f "wan2gp_flux_batch" | tr '\n' ' '); echo -e "  [${GREEN}RUNNING${NC}] WAN2GP Flux 2 Klein Batch Processor (PID: ${flux_pids})"; ((tasks_found++)); fi; if pgrep -f "wan2gp_ltx.*batch" > /dev/null; then local ltx_pids; ltx_pids=$(pgrep -f "wan2gp_ltx.*batch" | tr '\n' ' '); echo -e "  [${GREEN}RUNNING${NC}] WAN2GP LTX Video Batch Processor (PID: ${ltx_pids})"; ((tasks_found++)); fi; if pgrep -f "remove_duplicate_images\.py" > /dev/null; then local dup_pids; dup_pids=$(pgrep -f "remove_duplicate_images\.py" | tr '\n' ' '); echo -e "  [${GREEN}RUNNING${NC}] Duplicate Image Remover (PID: ${dup_pids})"; ((tasks_found++)); fi; if pgrep -f "dj_monitor" > /dev/null; then local tm_pids
tm_pids=$(pgrep -f "dj_monitor" | tr '\n' ' '); echo -e "  [${GREEN}RUNNING${NC}] DJ Live Monitor & Audio Recorder (PID: ${tm_pids})"; ((tasks_found++)); fi; if pgrep -x "DJ" > /dev/null || pgrep -x "DJ.exe" > /dev/null || pgrep -f "DJ Pro" > /dev/null; then local tp_pids; tp_pids=$(pgrep -x "DJ" 2>/dev/null || pgrep -x "DJ.exe" 2>/dev/null || pgrep -f "DJ Pro" 2>/dev/null | tr '\n' ' '); echo -e "  [${GREEN}RUNNING${NC}] Native Instruments DJ Pro DJ (PID: ${tp_pids})"; ((tasks_found++)); fi; if systemctl is-active --quiet sshd || pgrep -x sshd > /dev/null; then local ssh_pids; ssh_pids=$(pgrep -x sshd | tr '\n' ' '); echo -e "  [${GREEN}RUNNING${NC}] SSH Server (sshd - Port 22, PID: ${ssh_pids})"; ((tasks_found++)); fi; if systemctl is-active --quiet smb || pgrep -x smbd > /dev/null; then local smb_pids; smb_pids=$(pgrep -x smbd | tr '\n' ' '); echo -e "  [${GREEN}RUNNING${NC}] Samba File Sharing (smbd, nmbd, wsdd - Ports 139, 445, PID: ${smb_pids})"; ((tasks_found++)); fi; if systemctl is-active --quiet vsftpd || pgrep -x vsftpd > /dev/null; then local ftp_pids; ftp_pids=$(pgrep -x vsftpd | tr '\n' ' '); echo -e "  [${GREEN}RUNNING${NC}] FTP Server (vsftpd - Port 21, PID: ${ftp_pids})"; ((tasks_found++)); fi; if pgrep -f "ujust" > /dev/null || pgrep -f "rpm-ostree" > /dev/null; then echo -e "  [${YELLOW}RUNNING${NC}] System Maintenance / Update (ujust / rpm-ostree)"; ((tasks_found++)); fi; if pgrep -i -f "audacious" > /dev/null; then local aud_pids aud_desc=""; aud_pids=$(pgrep -i -f audacious | tr '\n' ' '); if get_audacious_track_info 2>/dev/null; then aud_desc=" [${AUDACIOUS_STATE^^}: ${AUDACIOUS_TITLE} - ${AUDACIOUS_POS_FMT}/${AUDACIOUS_DUR_FMT}]"; fi; echo -e "  [${GREEN}RUNNING${NC}] Audacious Audio Player (PID: ${aud_pids})${aud_desc}"; ((tasks_found++)); fi; if pgrep -i -f "strawberry" > /dev/null; then local straw_pids straw_desc=""; straw_pids=$(pgrep -i -f strawberry | tr '\n' ' '); if get_strawberry_track_info 2>/dev/null; then straw_desc=" [${STRAWBERRY_STATE^^}: ${STRAWBERRY_TITLE} - ${STRAWBERRY_POS_FMT}/${STRAWBERRY_DUR_FMT}]"; fi; echo -e "  [${GREEN}RUNNING${NC}] Strawberry Music Player (PID: ${straw_pids})${straw_desc}"; ((tasks_found++)); fi; if pgrep -x "cliamp" > /dev/null; then local cliamp_pids cliamp_desc=""; cliamp_pids=$(pgrep -x cliamp | tr '\n' ' '); if get_cliamp_track_info 2>/dev/null; then cliamp_desc=" [${CLIAMP_STATE^^}: ${CLIAMP_TITLE} - ${CLIAMP_POS_FMT}/${CLIAMP_DUR_FMT}]"; fi; echo -e "  [${GREEN}RUNNING${NC}] cliamp Retro Music Player (PID: ${cliamp_pids})${cliamp_desc}"; ((tasks_found++)); fi;  local bsz_running=false; local bsz_has_agent=false; if command -v netstat.exe &>/dev/null; then if netstat.exe -ano 2>/dev/null | grep -E ":8090\s+.*LISTENING" &>/dev/null; then bsz_running=true; fi; if netstat.exe -ano 2>/dev/null | grep -E ":45876\s+.*LISTENING" &>/dev/null; then bsz_has_agent=true; fi; elif command -v curl &>/dev/null; then if curl -s -m 1 -o /dev/null "http://localhost:8090/" 2>/dev/null; then bsz_running=true; fi; fi; if [ "$bsz_running" = false ] && command -v tasklist.exe &>/dev/null; then if tasklist.exe //FI "IMAGENAME eq beszel.exe" 2>/dev/null | grep -qi "beszel.exe"; then bsz_running=true; fi; if tasklist.exe //FI "IMAGENAME eq beszel-agent.exe" 2>/dev/null | grep -qi "beszel-agent.exe"; then bsz_has_agent=true; fi; fi; if [ "$bsz_running" = false ] && command -v podman &>/dev/null; then if podman ps --filter "name=beszel" --format "{{.Names}}" 2>/dev/null | grep -q "^beszel$"; then bsz_running=true; if podman ps --filter "name=beszel-agent" --format "{{.Names}}" 2>/dev/null | grep -q "^beszel-agent$"; then bsz_has_agent=true; fi; fi; fi; if [ "$bsz_running" = true ]; then local bsz_status="Hub :8090"; [ "$bsz_has_agent" = true ] && bsz_status="Hub :8090 + Agent"; echo -e "  [${GREEN}RUNNING${NC}] Beszel Server Monitoring (${bsz_status})"; ((tasks_found++)); fi; local olm_running=false olm_pids=""; if curl -s --connect-timeout 1 "http://127.0.0.1:11434/" 2>/dev/null | grep -qi "Ollama is running"; then olm_running=true; fi; if [ "$OS_TYPE" = "windows" ]; then if command -v netstat.exe &>/dev/null; then olm_pids=$(netstat.exe -ano 2>/dev/null | grep -E ":11434\s+.*LISTENING" | awk '{print $5}' | sort -u | tr '\n' ' ')
[ -n "$olm_pids" ] && olm_running=true; fi; if [ "$olm_running" = "false" ] && command -v tasklist.exe &>/dev/null; then if tasklist.exe //FI "IMAGENAME eq ollama.exe" 2>/dev/null | grep -qi "ollama.exe"; then olm_running=true; olm_pids=$(tasklist.exe //FI "IMAGENAME eq ollama.exe" //FO CSV //NH 2>/dev/null | awk -F'","' '{print $2}' | tr -d '"\r ' | tr '\n' ' '); fi; fi; else if pgrep -f "ollama serve" &>/dev/null; then olm_running=true; olm_pids=$(pgrep -f "ollama serve" 2>/dev/null | tr '\n' ' '); fi; fi; if [ "$olm_running" = "true" ]; then local olm_pid_str=""; [ -n "$olm_pids" ] && olm_pid_str=", PID: ${olm_pids% }"; echo -e "  [${GREEN}RUNNING${NC}] Ollama Local AI Server (http://127.0.0.1:11434${olm_pid_str})"; ((tasks_found++)); fi; local webui_running=false webui_pids="" webui_port=8080; for p in 8080 42004; do if curl -s -I --connect-timeout 0.75 "http://127.0.0.1:${p}/" 2>/dev/null | grep -qi "HTTP/" || curl -s -I --connect-timeout 0.75 "http://localhost:${p}/" 2>/dev/null | grep -qi "HTTP/"; then webui_running=true; webui_port=$p; break; fi; done; if [ "$OS_TYPE" = "windows" ]; then if command -v netstat.exe &>/dev/null; then local n_pids; n_pids=$(netstat.exe -ano 2>/dev/null | tr -d '\r' | awk -v port=":${webui_port}" '$2 ~ port && $4 == "LISTENING" {print $5}' | sort -u | tr '\n' ' '); if [ -n "$n_pids" ]; then webui_pids="$n_pids"; webui_running=true; fi; fi; if [ "$webui_running" = "false" ] && command -v tasklist.exe &>/dev/null; then if tasklist.exe //FI "WINDOWTITLE eq Open WebUI*" 2>/dev/null | grep -qi "cmd.exe\|python.exe"; then webui_running=true; fi; fi; else if systemctl --user is-active --quiet "open-webui.service" 2>/dev/null || pgrep -f "open-webui" &>/dev/null; then webui_running=true; webui_pids=$(pgrep -f "open-webui" 2>/dev/null | tr '\n' ' '); fi; fi; if [ "$webui_running" = "true" ]; then local webui_pid_str=""; [ -n "$webui_pids" ] && webui_pid_str=", PID: ${webui_pids% }"; echo -e "  [${GREEN}RUNNING${NC}] Open WebUI Server (http://localhost:${webui_port}${webui_pid_str})"; ((tasks_found++)); fi; if [ $tasks_found -eq 0 ]; then echo -e "  ${GREEN}No active background tasks found.${NC}"; fi; echo -e "${BLUE}================================${NC}"
}
view_cover() {
echo -e "\n${BOLD}${BLUE}=== VIEW COVER ART BY MIX NUMBER ===${NC}"; read -r -p "Enter the mix/episode number (e.g. 037, 063): " mix_num; if [ -z "$mix_num" ]; then echo -e "${RED}Error: Mix number cannot be empty.${NC}"; return; fi; shopt -s nullglob nocaseglob; local matches=(COVERS/*"${mix_num}"*.png COVERS/*"${mix_num}"*.jpg COVERS/*"${mix_num}"*.jpeg); if [ ${#matches[@]} -eq 0 ]; then echo -e "${YELLOW}No matching cover art found in COVERS/ for mix number '${mix_num}'.${NC}"; return; fi; echo -e "${GREEN}Found match(es):${NC}"; local i=1; for m in "${matches[@]}"; do echo "  $i) $(basename "$m")"; ((i++)); done; local choice=1; if [ ${#matches[@]} -gt 1 ]; then read -r -p "Select which file to view [1-$((i-1))]: " choice; fi; local target_index=$((choice - 1)); local selected_cover="${matches[$target_index]}"; if [ -f "$selected_cover" ]; then echo -e "${CYAN}Launching external image viewer for $(basename "$selected_cover")...${NC}"; open_path "$selected_cover"; else echo -e "${RED}Error: Selected file does not exist.${NC}"; fi
}
generate_youtube_video() {
local yt_hdr="  Encodes video with hardware acceleration (NVENC / VideoToolbox / libx264)\n  and studio-grade 320kbps AAC audio with smooth 5-second audio fading.\n"
local opts=("1|4K UHD (3840x2160 @ 30fps)|Ultra High Definition (Still Cover Art + Audio)" "2|1080p Full HD (1920x1080 @ 30fps)|Standard High Definition (Still Cover Art + Audio)" "3|720p HD (1280x720 @ 30fps)|Fast Export & Compact File Size (Still Cover Art + Audio)" "4|Looping MP4-to-MP4 Video Creator|(Loop MP4 with Segment Fades, Audio & Thumbnails)" "5|Launch Universal Video Generator Wizard|(generate_youtube_video.sh)" "6|Generate YouTube Shorts Promo Video|(1080x1920 Vertical 42s Dreamworlds Promo - generate_youtube_short_promo.py)" "0|Cancel & Return to Main Menu|(or Esc / q)")
run_interactive_submenu "YOUTUBE VIDEO GENERATION SUITE (4K UHD / 1080p / 720p)" "$yt_hdr" opts 0
local res="1080p"; local v_choice="$REPLY"
case "$v_choice" in 1) res="4k" ;; 2) res="1080p" ;; 3) res="720p" ;;
4) echo -e "\n${BOLD}${CYAN}--- MP4 to MP4 Looping Video Creator ---${NC}\n"; read -r -p "Enter Audio file path (.wav / .flac): " mp4_audio; read -r -p "Enter Input Video file path (.mp4 / .mkv): " mp4_video; read -r -p "Enter Intro/Outro Thumbnail image (optional, leave blank for auto): " mp4_thumb; read -r -p "Enter Output directory or target file path (default: $MP4_OUTPUT_DIR): " mp4_out; [ -z "$mp4_out" ] && mp4_out="$MP4_OUTPUT_DIR"; run_sub_script "Make_SOF_Episode_From_MP4_Audio_Output_MP4_1080p_Video.sh" "$mp4_audio" "$mp4_video" "$mp4_thumb" "$mp4_out" "1080p"; press_enter; return 0 ;;
5) run_sub_script "generate_youtube_video.sh"; press_enter; return 0 ;;
6|short|shorts) echo -e "\n${BOLD}${CYAN}--- YouTube Shorts Promo Video Generator (1080x1920) ---${NC}\n"; python3 "$SCRIPT_DIR/scripts/generate_youtube_short_promo.py"; press_enter; return 0 ;;
0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
*) res="1080p" ;;
esac
local flac_list=(); local search_dirs=(); [ -d "$OUTPUT_DIR" ] && search_dirs+=("$OUTPUT_DIR"); [ -d "$WAV_OUTPUT_DIR" ] && search_dirs+=("$WAV_OUTPUT_DIR"); [ -d "$ARCHIVE_DIR" ] && search_dirs+=("$ARCHIVE_DIR"); [ -n "${MIX_ARCHIVE_DIR:-}" ] && [ -d "$MIX_ARCHIVE_DIR/FLAC_CONVERTED_OUTPUTS" ] && search_dirs+=("$MIX_ARCHIVE_DIR/FLAC_CONVERTED_OUTPUTS"); [ -n "${MIX_ARCHIVE_DIR:-}" ] && [ -d "$MIX_ARCHIVE_DIR/WAV_CONVERTED_OUTPUTS" ] && search_dirs+=("$MIX_ARCHIVE_DIR/WAV_CONVERTED_OUTPUTS"); [ -n "${MIX_ARCHIVE_DIR:-}" ] && [ -d "$MIX_ARCHIVE_DIR/CONVERTED_WAV_FILES" ] && search_dirs+=("$MIX_ARCHIVE_DIR/CONVERTED_WAV_FILES"); [ -d "$SCRIPT_DIR/FLAC_CONVERTED_OUTPUTS" ] && search_dirs+=("$SCRIPT_DIR/FLAC_CONVERTED_OUTPUTS"); search_dirs+=("$PWD"); local patterns=(); for sdir in "${search_dirs[@]}"; do patterns+=("$sdir"/*.flac "$sdir"/*.wav); done; local seen_stems="|"; local f; while IFS= read -r f; do if [ -n "$f" ] && [ -f "$f" ]; then local bname stem stem_lower preferred_f; bname=$(basename "$f"); stem="${bname%.*}"; stem_lower=$(echo "$stem" | tr '[:upper:]' '[:lower:]'); if [[ "$seen_stems" != *"|$stem_lower|"* ]]; then seen_stems="${seen_stems}${stem_lower}|"; preferred_f="$f"; if [[ "$f" == *.wav ]] || [[ "$f" == *.WAV ]]; then local flac_companion="${f%.*}.flac"; [ -f "$flac_companion" ] && preferred_f="$flac_companion"; fi; flac_list+=("$preferred_f"); fi; fi; done < <(ls -td "${patterns[@]}" 2>/dev/null)
local flac_input=""
if [ ${#flac_list[@]} -gt 0 ]; then
    local limit=10; [ ${#flac_list[@]} -lt $limit ] && limit=${#flac_list[@]}
    local mix_opts=() i
    for ((i=0; i<limit; i++)); do mix_opts+=("$((i + 1))|$(basename "${flac_list[$i]}")|"); done
    mix_opts+=("0|Enter a custom filename instead|(or Esc / q)")
    run_interactive_submenu "AVAILABLE MIXES IN ARCHIVE (LATEST ${limit} MIXES)" "" mix_opts 0
    local chosen_mix="$REPLY"
    if [[ "$chosen_mix" =~ ^[0-9]+$ ]] && [ "$chosen_mix" -ge 1 ] && [ "$chosen_mix" -le "$limit" ]; then
        flac_input="${flac_list[$((chosen_mix - 1))]}"
    elif [ -n "$chosen_mix" ] && [ "$chosen_mix" != "0" ] && [ "$chosen_mix" != "ESC" ] && [ "$chosen_mix" != "q" ] && [ "$chosen_mix" != "Q" ]; then
        flac_input="$chosen_mix"
    fi
fi
if [ -z "$flac_input" ]; then read -r -p "Enter filename/path of the audio file (.flac / .wav): " flac_input; fi
flac_input=$(echo "$flac_input" | sed -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//"); [ -z "$flac_input" ] && { echo -e "${RED}Error: Audio file is required.${NC}"; return; }; read -r -p "Enter Cover PNG path (leave blank for auto-detect / Cover.png): " cover_input; cover_input=$(echo "$cover_input" | sed -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//"); case "$res" in 4k) run_sub_script "Make_SOF_Episode_From_PNG_FLAC_Output_MP4_4K_Video.sh" "$flac_input" "$cover_input" "$MP4_OUTPUT_DIR" ;; 720p) run_sub_script "Make_SOF_Episode_From_PNG_FLAC_Output_MP4_720p_Video.sh" "$flac_input" "$cover_input" "$MP4_OUTPUT_DIR"; ;; *) run_sub_script "Make_SOF_Episode_From_PNG_FLAC_Output_MP4_1080p_Video.sh" "$flac_input" "$cover_input" "$MP4_OUTPUT_DIR" ;; esac
}
cut_video_clip() {
echo -e "\n${BOLD}${BLUE}=== CUT VIDEO FILE (.MP4 / .MKV) ===${NC}\n"; run_sub_script "Cut_Video.sh" "$@"
}
split_flac_audio() {
echo -e "\n${BOLD}${BLUE}=== SPLIT FLAC AUDIO FILE ===${NC}\n"; run_sub_script "Split_FLAC_File.sh" "$@"
}
split_video_clip() {
echo -e "\n${BOLD}${BLUE}=== SPLIT VIDEO FILE (.MP4) ===${NC}\n"; run_sub_script "Split_Video_File.sh" "$@"
}
manage_video_cut_and_split() {
local opts=("1|Cut / Trim Video File by Start & End Time|(Cut_Video.sh)" "2|Split Video File (.mp4) into Equal Parts|(Split_Video_File.sh)" "0|Return to Main Menu|(or Esc / q)"); while true; do run_interactive_submenu "VIDEO CUTTING & SPLITTING SUITE" "" opts 0; case "$REPLY" in 1) run_sub_script "Cut_Video.sh"; press_enter; ;; 2) run_sub_script "Split_Video_File.sh"; press_enter; ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1.2 ;; esac; done
}
launch_cliamp() {
echo -e "\n${BOLD}${YELLOW}Launching cliamp Music Player in a new window...${NC}\n"; local cliamp_bin
if command -v cliamp &>/dev/null; then cliamp_bin="cliamp"; elif [ -x "$SCRIPT_DIR/bin/cliamp" ]; then cliamp_bin="$SCRIPT_DIR/bin/cliamp"; elif [ -x "$HOME/.local/bin/cliamp" ]; then cliamp_bin="$HOME/.local/bin/cliamp"; else echo -e "${RED}Error: cliamp command not found in PATH or bin!${NC}"; press_enter; return 1; fi; if launch_in_terminal "cliamp" "$cliamp_bin" "window"; then echo -e "${GREEN}✓ cliamp launched in a new window.${NC}"; sleep 1.2; else echo -e "${RED}Error: No supported terminal emulator found to launch in a new window.${NC}"; press_enter; return 1; fi
}
monitor_cliamp_live() {
echo -e "\n${BOLD}${YELLOW}Starting Real-Time cliamp Monitor (Press 'q' or Ctrl+C to exit)...${NC}\n"; sleep 0.5; trap 'break' INT; while true; do if ! get_cliamp_track_info 2>/dev/null; then clear; echo -e "${BOLD}${MAGENTA}=== CLIAMP LIVE TRACKLIST MONITOR ===${NC}\n\n${YELLOW}cliamp is currently idle or no active track is playing.${NC}\n${DIM}Waiting for playback... (Press 'q' to quit)${NC}"; read -r -t 1 -n 1 key 2>/dev/null || true; if [[ "$key" == "q" || "$key" == "Q" ]]; then break; fi; continue; fi; clear; echo -e "${BOLD}${MAGENTA}==================================================${NC}\n${BOLD}${MAGENTA}           CLIAMP LIVE REAL-TIME MONITOR          ${NC}\n${BOLD}${MAGENTA}==================================================${NC}\n"; local st_badge; case "$CLIAMP_STATE" in playing) st_badge="${BOLD}${GREEN}▶ PLAYING${NC}" ;; paused)  st_badge="${BOLD}${YELLOW}⏸ PAUSED${NC}" ;; stopped) st_badge="${BOLD}${RED}⏹ STOPPED${NC}" ;; *)       st_badge="${BOLD}${CYAN}${CLIAMP_STATE}${NC}" ;; esac; local bar_len=32; local filled_len=$(( CLIAMP_PROGRESS_PCT * bar_len / 100 )); local empty_len=$(( bar_len - filled_len )); local bar=""; for ((i=0; i<filled_len; i++)); do bar="${bar}="; done; if [ $filled_len -lt $bar_len ]; then bar="${bar}>"; empty_len=$((empty_len - 1)); fi; for ((i=0; i<empty_len; i++)); do bar="${bar}-"; done; echo -e "  Status:        ${st_badge}\n  Title:         ${BOLD}${YELLOW}${CLIAMP_TITLE}${NC}\n  Artist:        ${BOLD}${WHITE}${CLIAMP_ARTIST}${NC}\n  Position:      ${BOLD}${CYAN}${CLIAMP_POS_FMT} / ${CLIAMP_DUR_FMT}${NC} [${bar}] (${CLIAMP_PROGRESS_PCT}%)"; echo ""; echo -e "  ${BOLD}${GREEN}Current File:${NC}  ${BOLD}${CYAN}${CLIAMP_RESOLVED_PATH}${NC}"; if [ "$CLIAMP_FILE_EXISTS" -eq 1 ]; then echo -e "  File Size:     ${GREEN}${CLIAMP_FILE_SIZE}${NC}"; else echo -e "  File Status:   ${RED}File not found at path${NC}"; fi; echo ""; echo -e "${DIM}Shortcuts: [p] Play/Pause  [n] Next  [b] Prev  [c] Copy Path  [o] Open Folder  [q] Exit${NC}"; read -r -t 1 -n 1 key 2>/dev/null || true; case "$key" in c|C) copy_to_clipboard "$CLIAMP_RESOLVED_PATH" || true ;; o|O) open_path "$(dirname "$CLIAMP_RESOLVED_PATH")"; ;; p|P) cliamp toggle 2>/dev/null || true ;; n|N) cliamp next 2>/dev/null || true ;; b|B) cliamp prev 2>/dev/null || true ;; q|Q) break ;; esac; done; trap 'exit_mix_manager' INT
}
manage_cliamp() {
while true; do
    if ! get_cliamp_track_info 2>/dev/null; then
        local cliamp_pids; cliamp_pids=$(pgrep -x cliamp 2>/dev/null)
        local hdr="  Player Status:  "
        if [ -z "$cliamp_pids" ]; then hdr+="${BOLD}${RED}○ NOT RUNNING${NC}\n"; else hdr+="${BOLD}${YELLOW}● RUNNING (Idle / No Active Track)${NC} (PID: ${cliamp_pids})\n"; fi
        local opts=("1|Launch cliamp in New Terminal Window|" "2|Resume / Start Playback|(cliamp play)" "0|Return to Main Menu|(or Esc / q)")
        run_interactive_submenu "CLIAMP MUSIC PLAYER & NOW PLAYING INFO" "$hdr" opts 0
        case "$REPLY" in 1) launch_cliamp; break ;; 2) cliamp play 2>/dev/null; sleep 0.5 ;; 0|q|Q|[eE][xX][iI][tT]|ESC) break ;; *) echo -e "${RED}Invalid option!${NC}"; sleep 1 ;; esac
        continue
    fi
    local pids; pids=$(pgrep -x cliamp 2>/dev/null | tr '\n' ' ')
    local st_badge; case "$CLIAMP_STATE" in playing) st_badge="${BOLD}${GREEN}▶ PLAYING${NC}" ;; paused)  st_badge="${BOLD}${YELLOW}⏸ PAUSED${NC}" ;; stopped) st_badge="${BOLD}${RED}⏹ STOPPED${NC}" ;; *)       st_badge="${BOLD}${CYAN}${CLIAMP_STATE}${NC}" ;; esac
    local bar_len=30 filled_len=$(( CLIAMP_PROGRESS_PCT * bar_len / 100 )) empty_len=$(( bar_len - filled_len )) bar="" i
    for ((i=0; i<filled_len; i++)); do bar="${bar}="; done
    if [ $filled_len -lt $bar_len ]; then bar="${bar}>"; empty_len=$((empty_len - 1)); fi
    for ((i=0; i<empty_len; i++)); do bar="${bar}-"; done
    local hdr
    hdr="  Player Status:  ${st_badge} (PID: ${pids})\n"
    hdr+="  Current Track:  ${BOLD}${YELLOW}${CLIAMP_TITLE}${NC}\n"
    hdr+="  Artist:         ${BOLD}${WHITE}${CLIAMP_ARTIST}${NC}\n"
    hdr+="  Playback Time:  ${BOLD}${CYAN}${CLIAMP_POS_FMT} / ${CLIAMP_DUR_FMT}${NC} [${bar}] (${CLIAMP_PROGRESS_PCT}%)\n"
    hdr+="  ${BOLD}${GREEN}Current Track File Path:${NC} ${BOLD}${CYAN}${CLIAMP_RESOLVED_PATH}${NC}\n"
    [ "$CLIAMP_RAW_PATH" != "$CLIAMP_RESOLVED_PATH" ] && hdr+="  ${DIM}(Raw cliamp Path: ${CLIAMP_RAW_PATH})${NC}\n"
    if [ "$CLIAMP_FILE_EXISTS" -eq 1 ]; then
        hdr+="  File Status:    ${GREEN}✓ File exists on disk${NC} (${CLIAMP_FILE_SIZE})\n"
        local cli_spec; cli_spec=$(get_playing_audio_spec_summary "$CLIAMP_RESOLVED_PATH")
        [ -n "$cli_spec" ] && hdr+="  Audio Specs:    ${BOLD}${GREEN}${cli_spec}${NC}\n"
    else
        hdr+="  File Status:    ${RED}✗ File not found at resolved location${NC}\n"
    fi
    local opts=(
        "1|Copy File Path to Clipboard|(System Clipboard)"
        "2|Open Containing Folder in File Browser|(File Manager)"
        "3|View Spek Spectrogram of Current Track|"
        "4|View Tracklist Text File of Current Track|"
        "5|View Full Audio File Specifications & Stream Analysis|(inspect_audio)"
        "6|Play / Pause Toggle|(cliamp toggle)"
        "7|Skip to Next Track|(cliamp next)"
        "8|Skip to Previous Track|(cliamp prev)"
        "9|Launch / Bring Up cliamp Terminal Window|"
        "10|Live Real-Time Monitor|(Updates Every Second)"
        "0|Return to Main Menu|(or Esc / q)"
    )
    run_interactive_submenu "CLIAMP MUSIC PLAYER & NOW PLAYING INFO" "$hdr" opts 0
    case "$REPLY" in
        1|[cC]) if copy_to_clipboard "$CLIAMP_RESOLVED_PATH"; then echo -e "\n${GREEN}✓ File path copied to clipboard!${NC}"; else echo -e "\n${YELLOW}Clipboard utility not available.${NC}"; fi; sleep 1.2 ;;
        2|[oO]) local folder_dir; folder_dir=$(dirname "$CLIAMP_RESOLVED_PATH"); if [ -d "$folder_dir" ]; then echo -e "\n${GREEN}Opening $folder_dir in file manager...${NC}"; open_path "$folder_dir"; else echo -e "\n${RED}Directory $folder_dir does not exist!${NC}"; fi; sleep 1.2 ;;
        3|[sS]) local bname_no_ext; bname_no_ext=$(basename "$CLIAMP_RESOLVED_PATH"); bname_no_ext="${bname_no_ext%.*}"; shopt -s nullglob nocaseglob; local spek_matches=(SPEK_OUTPUTS/*"${bname_no_ext}"*.png SPEK_OUTPUTS/*"${CLIAMP_TITLE}"*.png); shopt -u nullglob nocaseglob; if [ ${#spek_matches[@]} -gt 0 ] && [ -f "${spek_matches[0]}" ]; then echo -e "\n${GREEN}Opening spectrogram: $(basename "${spek_matches[0]}")...${NC}"; open_path "${spek_matches[0]}"; else echo -e "\n${YELLOW}No matching spectrogram found for '${bname_no_ext}' in SPEK_OUTPUTS/.${NC}"; fi; sleep 1.5 ;;
        4|[tT]) local bname_no_ext; bname_no_ext=$(basename "$CLIAMP_RESOLVED_PATH"); bname_no_ext="${bname_no_ext%.*}"; shopt -s nullglob nocaseglob; local tl_matches=("${OUTPUT_DIR}/${bname_no_ext}.txt" "${bname_no_ext}.txt" "${OUTPUT_DIR}/*${CLIAMP_TITLE}*.txt"); shopt -u nullglob nocaseglob; local found_tl=""; for tm in "${tl_matches[@]}"; do if [ -f "$tm" ]; then found_tl="$tm"; break; fi; done; if [ -n "$found_tl" ]; then echo -e "\n${BOLD}${CYAN}=== TRACKLIST: $(basename "$found_tl") ===${NC}\n"; cat "$found_tl"; press_enter; else echo -e "\n${YELLOW}No tracklist .txt file found for '${bname_no_ext}'.${NC}"; sleep 1.5; fi ;;
        5|[iI]) inspect_playing_audio_file "$CLIAMP_RESOLVED_PATH" ;;
        6|[pP]) cliamp toggle 2>/dev/null || true; sleep 0.4 ;;
        7|[nN]) cliamp next 2>/dev/null || true; sleep 0.5 ;;
        8|[bB]) cliamp prev 2>/dev/null || true; sleep 0.5 ;;
        9|[lL]) launch_cliamp; break ;;
        10|[wW]) monitor_cliamp_live ;;
        0|q|Q|[eE][xX][iI][tT]|ESC) break ;;
        *) echo -e "\n${RED}Invalid choice!${NC}"; sleep 1 ;;
    esac
done
}
launch_video_playlists() {
while true; do local opts=("1|Play NFT Videos Playlist in VLC|(NFT_VIDEOS.xspf)" "2|Regenerate NFT Playlist from ${NFT_VIDEOS_DIR:-$HOME/NFT_VIDEOS}|" "0|Return to Main Menu|(or Esc / q)"); run_interactive_submenu "LAUNCH VIDEO PLAYLISTS (VLC)" "" opts 0; case "$REPLY" in 1) if [ -x "$HOME/.local/bin/update-nft-playlist" ]; then "$HOME/.local/bin/update-nft-playlist" --quiet; fi; local nft_pl="$HOME/Desktop/DESKTOP/NFT_VIDEOS.xspf"; [ ! -f "$nft_pl" ] && nft_pl="$HOME/Desktop/NFT_VIDEOS.xspf"; [ ! -f "$nft_pl" ] && nft_pl="$HOME/Desktop/DESKTOP/NFT_VIDEOS.m3u"; [ ! -f "$nft_pl" ] && nft_pl="$HOME/Desktop/NFT_VIDEOS.m3u"; if [ -f "$nft_pl" ]; then echo -e "${GREEN}Launching VLC with NFT Videos playlist...${NC}"; nohup vlc "$nft_pl" &>/dev/null &
sleep 1.2; else echo -e "${RED}Error: NFT Videos playlist not found on Desktop or Desktop/DESKTOP!${NC}"; press_enter; fi ;; 2) if [ -x "$HOME/.local/bin/update-nft-playlist" ]; then "$HOME/.local/bin/update-nft-playlist"; else echo -e "${RED}Error: update-nft-playlist helper not found!${NC}"; fi; press_enter ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "${RED}Invalid selection.${NC}"; sleep 1; ;; esac; done
}
close_all_desktop_apps() {
echo -e "\n${BOLD}${RED}=== CLOSE ALL DESKTOP APPLICATIONS ===${NC}\n${YELLOW}This will close all open desktop application windows while keeping the Manager open.${NC}"; read -r -p "Are you sure you want to proceed? [y/N]: " confirm; if [[ ! "$confirm" =~ ^[Yy]$ ]]; then echo -e "${BLUE}Operation canceled.${NC}"; sleep 1; return; fi; echo -e "\n${CYAN}Identifying active Manager session and closing other windows...${NC}"; if [ "$OS_TYPE" = "macos" ]; then
osascript -e 'tell application "System Events"
            set appList to name of every application process whose visible is true and name is not "Terminal" and name is not "iTerm2" and name is not "Finder" and name is not "Ghostty" and name is not "Alacritty" and name is not "kitty"
            repeat with appName in appList
                tell application appName to quit
            end repeat
        end tell' 2>/dev/null
echo -e "${GREEN}✓ Closed open macOS applications.${NC}"; press_enter; return 0; elif [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; then powershell.exe -Command "Get-Process | Where-Object { \$_.MainWindowTitle -ne '' -and \$_.ProcessName -notmatch 'bash|cmd|powershell|WindowsTerminal|mintty|conhost|explorer' } | ForEach-Object { \$_.CloseMainWindow() }" 2>/dev/null; echo -e "${GREEN}✓ Closed open Windows desktop applications.${NC}"; press_enter; return 0; fi; local current_pid=$$; local mgr_pids=("$current_pid"); local p=$current_pid; while [ "$p" -gt 1 ]; do p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' '); if [ -n "$p" ] && [ "$p" -gt 0 ]; then mgr_pids+=("$p"); else break; fi; done; local my_win_hex=""; if [ -n "${WINDOWID:-}" ]; then my_win_hex=$(printf "0x%08x" "$WINDOWID" 2>/dev/null || true); fi; local closed_count=0; if command -v wmctrl &>/dev/null; then while read -r win_id desktop_num win_pid host win_title; do if [ "$desktop_num" -lt 0 ] || [[ "$win_title" == *"plasmashell"* ]]; then continue; fi; if [ -n "$my_win_hex" ] && [ "$win_id" = "$my_win_hex" ]; then continue; fi; local is_mgr=false; for mp in "${mgr_pids[@]}"; do if [ "$win_pid" = "$mp" ]; then is_mgr=true; break; fi; done; if [ "$is_mgr" = true ]; then continue; fi; if wmctrl -i -c "$win_id" 2>/dev/null; then closed_count=$((closed_count + 1)); fi; done < <(wmctrl -lp 2>/dev/null); fi; sleep 1; local apps_to_clean=("vlc" "mpv" "strawberry" "cliamp" "btop" "nvtop" "top" "cpu-x" "GPUViewer" "steam" "steamwebhelper"); for app in "${apps_to_clean[@]}"; do pkill -x "$app" 2>/dev/null || true; done; echo -e "${GREEN}✓ Closed $closed_count application window(s).${NC}\n${GREEN}✓ Active MP Mix Archive Manager kept open and protected.${NC}"; press_enter
}
block_internet() {
echo -e "\n${BOLD}${RED}=== BLOCK INTERNET ACCESS (LAN ONLY) ===${NC}"; local script="$HOME/Documents/BASH_SCRIPTS/block-internet"; [ ! -f "$script" ] && script="$HOME/bin/block-internet"; [ ! -f "$script" ] && script="$SCRIPT_DIR/bin/block-internet"; [ ! -f "$script" ] && script="$SCRIPT_DIR/block-internet"; if command -v systemd-run &>/dev/null; then echo -e "${YELLOW}Running via systemd-run...${NC}\n"; if command -v block-internet &>/dev/null; then systemd-run --user --pipe block-internet; elif [ -f "$script" ]; then systemd-run --user --pipe "$script"; else echo -e "${RED}Error: block-internet script not found!${NC}"; fi; elif [ -f "$script" ]; then echo -e "${YELLOW}Running $script...${NC}\n"; sudo bash "$script"; elif command -v block-internet &>/dev/null; then echo -e "${YELLOW}Running block-internet...${NC}\n"; sudo block-internet; else echo -e "${RED}Error: block-internet script not found at $script!${NC}"; fi; press_enter
}
unblock_internet() {
echo -e "\n${BOLD}${GREEN}=== RESTORE / UNBLOCK INTERNET ACCESS ===${NC}"; local script="$HOME/Documents/BASH_SCRIPTS/unblock-internet"; [ ! -f "$script" ] && script="$HOME/bin/unblock-internet"; [ ! -f "$script" ] && script="$SCRIPT_DIR/bin/unblock-internet"; [ ! -f "$script" ] && script="$SCRIPT_DIR/unblock-internet"; if command -v systemd-run &>/dev/null; then echo -e "${YELLOW}Running via systemd-run...${NC}\n"; if command -v unblock-internet &>/dev/null; then systemd-run --user --pipe unblock-internet; elif [ -f "$script" ]; then systemd-run --user --pipe "$script"; else echo -e "${RED}Error: unblock-internet script not found!${NC}"; fi; elif [ -f "$script" ]; then echo -e "${YELLOW}Running $script...${NC}\n"; sudo bash "$script"; elif command -v unblock-internet &>/dev/null; then echo -e "${YELLOW}Running unblock-internet...${NC}\n"; sudo unblock-internet; else echo -e "${RED}Error: unblock-internet script not found at $script!${NC}"; fi; press_enter
}
launch_geexlab_demos() {
echo -e "\n${BOLD}${YELLOW}Launching GeeXLab Demo Launcher (FurMark)...${NC}\n"; local furmark_dir="${FURMARK_DIR:-$HOME/Documents/FurMark_linux64}"; if [ -d "$furmark_dir" ] && [ -x "$furmark_dir/demo_launcher.sh" ]; then sleep 0.5; trap ':' INT; (cd "$furmark_dir" && ./demo_launcher.sh); trap 'exit_mix_manager' INT; else echo -e "${RED}Error: demo_launcher.sh not found or not executable in $furmark_dir!${NC}"; press_enter; fi
}
list_usb_midi_devices() {
echo -e "\n${BOLD}${CYAN}=== CONNECTED USB MIDI DEVICES ===${NC}\n"; if command -v list-midi-devices &>/dev/null; then list-midi-devices; elif [ -x "$HOME/bin/list-midi-devices" ]; then "$HOME/bin/list-midi-devices"; else echo -e "${RED}Error: list-midi-devices command not found in PATH or ~/bin!${NC}"; press_enter; return; fi; echo ""; echo -e "${DIM}Options: Press [Enter] to return to menu, or [w] for real-time live monitor...${NC}"; read -r -p "> " midi_opt; if [[ "$midi_opt" =~ ^[wW]$ ]]; then echo -e "\n${BOLD}${YELLOW}Launching Live MIDI Monitor (Press Ctrl+C to return)...${NC}\n"; sleep 0.5; trap ':' INT; if command -v list-midi-devices &>/dev/null; then list-midi-devices -w; else "$HOME/bin/list-midi-devices" -w; fi; trap 'exit_mix_manager' INT; fi
}
switch_to_wayland() {
if [ "$OS_TYPE" = "macos" ]; then echo -e "\n${BOLD}${YELLOW}macOS uses Quartz / WindowServer compositor.${NC}\n${CYAN}Opening macOS Display Settings...${NC}"; open "x-apple.systempreferences:com.apple.Displays-Settings.extension" 2>/dev/null || open /System/Library/PreferencePanes/Displays.prefPane 2>/dev/null; press_enter; return 0; elif [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; then echo -e "\n${BOLD}${YELLOW}Windows 10/11 uses Desktop Window Manager (DWM).${NC}\n${CYAN}Opening Windows Display Settings...${NC}"; cmd.exe /c start ms-settings:display 2>/dev/null; press_enter; return 0; fi; local script="$SCRIPT_DIR/scripts/switch-to-plasma-wayland.sh"; [ ! -f "$script" ] && script="$SCRIPT_DIR/scripts/switch-to-plasma-wayland.sh"; [ ! -f "$script" ] && script="$HOME/Documents/BASH_SCRIPTS/switch-to-plasma-wayland.sh"; if [ -x "$script" ]; then "$script"; elif [ -f "$script" ]; then bash "$script"; else echo -e "${RED}Error: Switch script not found at $script!${NC}"; press_enter; fi
}
switch_to_x11() {
if [ "$OS_TYPE" = "macos" ]; then echo -e "\n${BOLD}${YELLOW}macOS Audio & Sound Configuration.${NC}\n${CYAN}Opening Audio MIDI Setup...${NC}"; open -a "Audio MIDI Setup" 2>/dev/null || open /System/Applications/Utilities/Audio\ MIDI\ Setup.app 2>/dev/null; press_enter; return 0; elif [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; then echo -e "\n${BOLD}${YELLOW}Windows Audio Control Panel.${NC}\n${CYAN}Opening Windows Sound Settings...${NC}"; cmd.exe /c start control.exe mmsys.cpl 2>/dev/null; press_enter; return 0; fi; local script="$SCRIPT_DIR/scripts/switch-to-plasma-x11.sh"; [ ! -f "$script" ] && script="$SCRIPT_DIR/scripts/switch-to-plasma-x11.sh"; [ ! -f "$script" ] && script="$HOME/Documents/BASH_SCRIPTS/switch-to-plasma-x11.sh"; if [ -x "$script" ]; then "$script"; elif [ -f "$script" ]; then bash "$script"; else echo -e "${RED}Error: Switch script not found at $script!${NC}"; press_enter; fi
}
launch_wan2gp_terminal() {
local profile="$1"; local title="WAN2GP (Profile $profile)"; local script="$SCRIPT_DIR/scripts/wan2gp.sh"; [ ! -f "$script" ] && script="$SCRIPT_DIR/wan2gp.sh"; [ ! -f "$script" ] && script="$HOME/wan2gp.sh"; [ ! -f "$script" ] && script="$HOME/Documents/BASH_SCRIPTS/wan2gp.sh"; export WAN2GP_OUTPUTS WAN2GP_FLUX_BATCH_DIR WAN2GP_LTX_BATCH_DIR WAN2GP_DIR WAN2GP_PYTHON; local cmd="export WAN2GP_OUTPUTS=\"$WAN2GP_OUTPUTS\" WAN2GP_FLUX_BATCH_DIR=\"$WAN2GP_FLUX_BATCH_DIR\" WAN2GP_LTX_BATCH_DIR=\"$WAN2GP_LTX_BATCH_DIR\" WAN2GP_DIR=\"$WAN2GP_DIR\" WAN2GP_PYTHON=\"$WAN2GP_PYTHON\"; bash \"$script\" \"$profile\"; echo ''; echo 'WAN2GP finished. Press [Enter] to exit...'; read -r"; if launch_in_terminal "$title" "$cmd" "tab"; then echo -e "${GREEN}✓ WAN2GP launched in a new console tab/window (Profile $profile).${NC}"; sleep 1.2; return 0; else echo -e "${RED}Error: No supported terminal emulator found to launch in a new window/tab.${NC}"; press_enter; return 1; fi
}
launch_wan2gp_flux_batch_terminal() {
local mode="$1"; local title="WAN2GP Flux 2 Klein Batch"; if [[ "$mode" == *"--multi-control"* ]]; then title="WAN2GP Flux Multi-Control Batch"; fi; local script="$SCRIPT_DIR/scripts/wan2gp_flux_batch.py"; [ ! -f "$script" ] && script="$SCRIPT_DIR/wan2gp_flux_batch.py"; [ ! -f "$script" ] && script="$HOME/wan2gp_flux_batch.py"; [ ! -f "$script" ] && script="$HOME/Documents/BASH_SCRIPTS/scripts/wan2gp_flux_batch.py"; if [ ! -f "$script" ]; then echo -e "${RED}Error: wan2gp_flux_batch.py not found!${NC}"; press_enter; return 1; fi; chmod +x "$script" 2>/dev/null || true; export WAN2GP_OUTPUTS WAN2GP_FLUX_BATCH_DIR WAN2GP_LTX_BATCH_DIR WAN2GP_DIR WAN2GP_PYTHON; local cmd="export WAN2GP_OUTPUTS=\"$WAN2GP_OUTPUTS\" WAN2GP_FLUX_BATCH_DIR=\"$WAN2GP_FLUX_BATCH_DIR\" WAN2GP_LTX_BATCH_DIR=\"$WAN2GP_LTX_BATCH_DIR\" WAN2GP_DIR=\"$WAN2GP_DIR\" WAN2GP_PYTHON=\"$WAN2GP_PYTHON\"; bash \"$script\" --batch-dir \"$WAN2GP_FLUX_BATCH_DIR\" --output-dir \"$WAN2GP_OUTPUTS\" $mode; echo ''; echo 'Batch process finished. Press [Enter] to exit...'; read -r"; if launch_in_terminal "$title" "$cmd" "tab"; then echo -e "${GREEN}✓ Flux 2 Klein 9B Batch Processor launched in a new console tab/window.${NC}"; sleep 1.2; return 0; else echo -e "${RED}Error: No supported terminal emulator found to launch in a new window/tab.${NC}"; press_enter; return 1; fi
}
launch_wan2gp_ltx_batch_terminal() {
local mode="$1"; local model="${2:-2b}"; local lora="${3:-${WAN2GP_LTX_LORA:-bfs_head_swap}}"; local title="WAN2GP LTX Video ${model^^} Batch"; if [ -n "$lora" ] && [ "$lora" != "none" ]; then title="WAN2GP LTX Video ${model^^} [${lora}]"; elif [[ "$mode" == *"--no-control"* ]]; then title="WAN2GP LTX Video ${model^^} (Pure I2V)"; elif [[ "$mode" == *"--watch"* ]]; then title="WAN2GP LTX Video ${model^^} (Watch Mode)"; fi; local script="$SCRIPT_DIR/scripts/wan2gp_ltx_batch.py"; [ ! -f "$script" ] && script="$SCRIPT_DIR/wan2gp_ltx_batch.py"; [ ! -f "$script" ] && script="$HOME/wan2gp_ltx_batch.py"; [ ! -f "$script" ] && script="$HOME/Documents/BASH_SCRIPTS/scripts/wan2gp_ltx_batch.py"; if [ ! -f "$script" ]; then echo -e "${RED}Error: wan2gp_ltx_batch.py not found!${NC}"; press_enter; return 1; fi; chmod +x "$script" 2>/dev/null || true; local lora_arg=""; if [ -n "$lora" ] && [ "$lora" != "none" ]; then lora_arg="--lora $lora"; fi; export WAN2GP_OUTPUTS WAN2GP_FLUX_BATCH_DIR WAN2GP_LTX_BATCH_DIR WAN2GP_DIR WAN2GP_PYTHON; local cmd="export WAN2GP_OUTPUTS=\"$WAN2GP_OUTPUTS\" WAN2GP_FLUX_BATCH_DIR=\"$WAN2GP_FLUX_BATCH_DIR\" WAN2GP_LTX_BATCH_DIR=\"$WAN2GP_LTX_BATCH_DIR\" WAN2GP_DIR=\"$WAN2GP_DIR\" WAN2GP_PYTHON=\"$WAN2GP_PYTHON\"; bash \"$script\" --model $model $lora_arg --batch-dir \"$WAN2GP_LTX_BATCH_DIR\" --output-dir \"$WAN2GP_OUTPUTS\" $mode; echo ''; echo 'Batch process finished. Press [Enter] to exit...'; read -r"; if launch_in_terminal "$title" "$cmd" "tab"; then echo -e "${GREEN}✓ LTX Video ${model^^} Batch Processor launched in a new console tab/window.${NC}"; sleep 1.2; return 0; else echo -e "${RED}Error: No supported terminal emulator found to launch in a new window/tab.${NC}"; press_enter; return 1; fi
}
launch_wan2gp_inftlk_batch_terminal() {
local mode="$1"; local title="MP Infinite Talker (Stephen Hawking)"; if [[ "$mode" == *"--watch"* ]]; then title="MP Infinite Talker (Watch Mode)"; fi; local script="$SCRIPT_DIR/scripts/MP_Infinite_Talker.py"; [ ! -f "$script" ] && script="$SCRIPT_DIR/scripts/MP_Infinite_Talker.py"; [ ! -f "$script" ] && script="$HOME/MP_Infinite_Talker.py"; if [ ! -f "$script" ]; then echo -e "${RED}Error: MP_Infinite_Talker.py not found!${NC}"; press_enter; return 1; fi; chmod +x "$script" 2>/dev/null || true; export WAN2GP_OUTPUTS WAN2GP_INFTLKBATCH_DIR WAN2GP_FLUX_BATCH_DIR WAN2GP_LTX_BATCH_DIR WAN2GP_DIR WAN2GP_PYTHON; local batch_d="${WAN2GP_INFTLKBATCH_DIR:-$HOME/WAN2GP_INFTLKBATCH}"; local cmd="export WAN2GP_OUTPUTS=\"$WAN2GP_OUTPUTS\" WAN2GP_INFTLKBATCH_DIR=\"$batch_d\" WAN2GP_FLUX_BATCH_DIR=\"$WAN2GP_FLUX_BATCH_DIR\" WAN2GP_LTX_BATCH_DIR=\"$WAN2GP_LTX_BATCH_DIR\" WAN2GP_DIR=\"$WAN2GP_DIR\" WAN2GP_PYTHON=\"$WAN2GP_PYTHON\"; bash \"$script\" --batch-dir \"$batch_d\" --output-dir \"$WAN2GP_OUTPUTS\" $mode; echo ''; echo 'Infinite Talk process finished. Press [Enter] to exit...'; read -r"; if launch_in_terminal "$title" "$cmd" "tab"; then echo -e "${GREEN}✓ MP Infinite Talker launched in a new console tab/window.${NC}"; sleep 1.2; return 0; else echo -e "${RED}Error: No supported terminal emulator found to launch in a new window/tab.${NC}"; press_enter; return 1; fi
}
run_wan2gp_infinite_talker() {
local script="$SCRIPT_DIR/scripts/MP_Infinite_Talker.py"; [ ! -f "$script" ] && script="$SCRIPT_DIR/scripts/MP_Infinite_Talker.py"; [ ! -f "$script" ] && script="$SCRIPT_DIR/scripts/MP_Infinite_Talker.sh"; if [ -f "$script" ]; then bash "$script" "$@"; else echo -e "${RED}Error: MP_Infinite_Talker.py not found at $script!${NC}"; press_enter; fi
}
clear_wan2gp_logs() {
local script="$SCRIPT_DIR/clear-wan2gp-logs.sh"; [ ! -f "$script" ] && script="$SCRIPT_DIR/scripts/clear-wan2gp-logs.sh"; [ ! -f "$script" ] && script="$HOME/Documents/BASH_SCRIPTS/clear-wan2gp-logs.sh"; if [ -x "$script" ]; then "$script"; elif [ -f "$script" ]; then bash "$script"; else echo -e "${RED}Error: Clear WAN2GP logs script not found at $script!${NC}"; press_enter; fi
}
run_duplicate_image_remover() {
echo -e "\n${BOLD}${GREEN}=== BYTE-FOR-BYTE DUPLICATE IMAGE REMOVER ===${NC}\n"; local script="./scripts/remove_duplicate_images.py"; [ ! -f "$script" ] && script="$SCRIPT_DIR/scripts/remove_duplicate_images.py"; [ ! -f "$script" ] && script="$SCRIPT_DIR/scripts/remove_duplicate_images.py"; [ ! -f "$script" ] && script="${MIX_ARCHIVE_DIR:-$SCRIPT_DIR/MIX_ARCHIVE}/remove_duplicate_images.py"; [ ! -f "$script" ] && script="$HOME/Documents/BASH_SCRIPTS/remove_duplicate_images.py"; if [ -f "$script" ]; then python3 "$script"; else echo -e "${RED}Error: remove_duplicate_images.py not found at $script!${NC}"; fi; echo ""; read -r -p "Press [Enter] to return to the WAN2GP menu..."
}
run_wan2gp_tts_batch() {
local script="$SCRIPT_DIR/scripts/wan2gp_tts_batch.py"; [ ! -f "$script" ] && script="$SCRIPT_DIR/wan2gp_tts_batch.py"; [ ! -f "$script" ] && script="$HOME/wan2gp_tts_batch.py"; [ ! -f "$script" ] && script="$HOME/bin/wan2gp_tts_batch"; if [ -f "$script" ]; then python3 "$script" "$@"; else echo -e "${RED}Error: wan2gp_tts_batch.py not found at $script!${NC}"; press_enter; fi
}
run_wan2gp_output_monitor() {
local script="$SCRIPT_DIR/scripts/MP_Video_Image_Dir_WAN2GP_Output_Monitor.py"; [ ! -f "$script" ] && script="$SCRIPT_DIR/scripts/MP_Video_Image_Dir_WAN2GP_Output_Monitor.py"; [ ! -f "$script" ] && script="$HOME/Downloads/MP_Video_Image_Dir_WAN2GP_Output_Monitor.py"; if [ ! -f "$script" ]; then echo -e "${RED}Error: MP_Video_Image_Dir_WAN2GP_Output_Monitor.py not found!${NC}"; press_enter; return 1; fi; chmod +x "$script" 2>/dev/null || true; local target_dir="${1:-${WAN2GP_OUTPUTS:-}}"; if [ -z "$target_dir" ] || [ ! -d "$target_dir" ]; then if [ -d "${WAN2GP_OUTPUTS:-$HOME/WAN2GP_OUTPUTS}" ]; then target_dir="${WAN2GP_OUTPUTS:-$HOME/WAN2GP_OUTPUTS}"; elif [ -d "$HOME/Documents/WAN2GP_OUTPUTS" ]; then target_dir="$HOME/Documents/WAN2GP_OUTPUTS"; elif [ -d "$HOME/WAN2GP_OUTPUTS" ]; then target_dir="$HOME/WAN2GP_OUTPUTS"; fi; fi
local mon_opts=(
"1|Launch Output Monitor in Current Terminal|(Live console view)"
"2|Launch Output Monitor in New Terminal Window/Tab|(Keeps Manager running)"
"3|Configure / Change Output Directory to Monitor|(Select Any Directory)"
"4|Set Current Selection as Default WAN2GP_OUTPUTS|(Save to config.env)"
"SEP|SEP|"
"0|Return to WAN2GP Menu|(or Esc / q)"
)
while true; do
local hdr="  Current Monitored Directory: ${BOLD}${CYAN}${target_dir:-Not Configured}${NC}\n  Default WAN2GP Outputs Dir:  ${BOLD}${GREEN}${WAN2GP_OUTPUTS:-Not Configured}${NC}\n"
run_interactive_submenu "MP VIDEO & IMAGE DIRECTORY OUTPUT MONITOR" "$hdr" mon_opts 0
case "$REPLY" in
1)
echo -e "\n${GREEN}Starting MP Video & Image Directory Output Monitor...${NC}\n"
export WAN2GP_OUTPUTS="$target_dir"
python3 "$script" --dir "$target_dir"
echo ""
read -r -p "Press [Enter] to return to the Monitor menu..."
;;
2)
local title="MP Media Output Monitor"
local cmd="export WAN2GP_OUTPUTS=\"$target_dir\"; python3 \"$script\" --dir \"$target_dir\"; echo ''; echo 'Monitor stopped. Press [Enter] to exit...'; read -r"
if launch_in_terminal "$title" "$cmd" "tab"; then
echo -e "\n${GREEN}✓ MP Video & Image Directory Output Monitor launched in a new terminal tab/window.${NC}"
sleep 1.5
else
echo -e "\n${YELLOW}Could not open new terminal window; running in current terminal...${NC}\n"
export WAN2GP_OUTPUTS="$target_dir"
python3 "$script" --dir "$target_dir"
echo ""
read -r -p "Press [Enter] to return to the Monitor menu..."
fi
;;
3)
echo -e "\n${BOLD}${CYAN}Configure Output Directory to Monitor:${NC}\nEnter path of any directory to monitor (e.g. /path/to/folder or ~/Documents/WAN2GP_OUTPUTS):"
read -r -e -p "Directory path: " new_dir
new_dir="${new_dir#"${new_dir%%[![:space:]]*}"}"
new_dir="${new_dir%"${new_dir##*[![:space:]]}"}"
if [[ "$new_dir" == "~"* ]]; then new_dir="${HOME}${new_dir:1}"; fi
if [ -n "$new_dir" ]; then
if [ ! -d "$new_dir" ]; then
echo -e "${YELLOW}Directory does not exist: $new_dir${NC}"
read -r -p "Would you like to create this directory? [y/N]: " create_ans
if [[ "$create_ans" =~ ^[yY] ]]; then mkdir -p "$new_dir" 2>/dev/null && echo -e "${GREEN}Created directory: $new_dir${NC}" || echo -e "${RED}Failed to create directory.${NC}"; fi
fi
if [ -d "$new_dir" ]; then
target_dir="$new_dir"
echo -e "${GREEN}✓ Monitored directory set to: $target_dir${NC}"
read -r -p "Also set this as the default WAN2GP_OUTPUTS in config.env? [y/N]: " save_ans
if [[ "$save_ans" =~ ^[yY] ]]; then
save_config_setting "WAN2GP_OUTPUTS" "$target_dir"
WAN2GP_OUTPUTS="$target_dir"
export WAN2GP_OUTPUTS
echo -e "${GREEN}✓ Saved to config.env as WAN2GP_OUTPUTS.${NC}"
fi
sleep 1.2
else
echo -e "${RED}Path is not a valid directory.${NC}"
sleep 1.5
fi
fi
;;
4)
if [ -n "$target_dir" ] && [ -d "$target_dir" ]; then
save_config_setting "WAN2GP_OUTPUTS" "$target_dir"
WAN2GP_OUTPUTS="$target_dir"
export WAN2GP_OUTPUTS
echo -e "\n${GREEN}✓ Successfully saved WAN2GP_OUTPUTS=\"$target_dir\" to config.env!${NC}"
sleep 1.5
else
echo -e "\n${RED}Current target directory is invalid or not found.${NC}"
sleep 1.5
fi
;;
0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
*)
local expanded_path="$REPLY"
if [[ "$expanded_path" == "~"* ]]; then expanded_path="${HOME}${expanded_path:1}"; fi
if [ -n "$expanded_path" ] && [ -d "$expanded_path" ]; then
target_dir="$expanded_path"
echo -e "\n${GREEN}✓ Monitored directory set to: $target_dir${NC}"
sleep 1
else
echo -e "\n${RED}Invalid option!${NC}"
sleep 1
fi
;;
esac
done
}
configure_wan2gp_directories() {
clear; echo -e "${BOLD}${MAGENTA}${S70}${NC}\n${BOLD}${MAGENTA}          CONFIGURE WAN2GP WORKSPACE & OUTPUT DIRECTORIES             ${NC}\n${BOLD}${MAGENTA}${S70}${NC}\n\nWAN2GP operations require four directory locations to be configured:\n  ${BOLD}1. WAN2GP Outputs Directory${NC}     : Master destination for generated videos/images\n  ${BOLD}2. Flux Batch Workspace${NC}         : Input/working folder for Flux 2 Klein 9B\n  ${BOLD}3. LTX Video Batch Workspace${NC}    : Input/working folder for LTX Video models\n  ${BOLD}4. Infinite Talk Batch Workspace${NC}: Input/working folder for Infinite Talk (Stephen Hawking & Voice Cloning)\n"; local is_win=false; if [[ "$OSTYPE" == "msys"* || "$OSTYPE" == "cygwin"* ]] || [ -n "${WINDIR:-}" ] || command -v cmd.exe &>/dev/null; then is_win=true; fi; local def_outputs def_flux def_ltx def_inftlk; if [ "$is_win" = true ]; then def_outputs="D:/DATA_DRIVE_MOVED/WAN2GP_OUTPUTS"; def_flux="D:/DATA_DRIVE_MOVED/WAN2GP_FLUX_BATCH"; def_ltx="D:/DATA_DRIVE_MOVED/WAN2GP_LTX_BATCH"; def_inftlk="D:/DATA_DRIVE_MOVED/WAN2GP_INFTLKBATCH"; else def_outputs="/run/media/${USER:-user}/GAMES1/DATA_DRIVE_MOVED/WAN2GP_OUTPUTS"; def_flux="/run/media/${USER:-user}/GAMES1/DATA_DRIVE_MOVED/WAN2GP_FLUX_BATCH"; def_ltx="/run/media/${USER:-user}/GAMES1/DATA_DRIVE_MOVED/WAN2GP_LTX_BATCH"; def_inftlk="/run/media/${USER:-user}/GAMES1/DATA_DRIVE_MOVED/WAN2GP_INFTLKBATCH"; fi; [ -n "$WAN2GP_OUTPUTS" ] && def_outputs="$WAN2GP_OUTPUTS"; [ -n "$WAN2GP_FLUX_BATCH_DIR" ] && def_flux="$WAN2GP_FLUX_BATCH_DIR"; [ -n "$WAN2GP_LTX_BATCH_DIR" ] && def_ltx="$WAN2GP_LTX_BATCH_DIR"; [ -n "$WAN2GP_INFTLKBATCH_DIR" ] && def_inftlk="$WAN2GP_INFTLKBATCH_DIR"; if [ "$is_win" = true ]; then echo -e "${YELLOW}[Windows Mode] You can enter paths like: D:\\DATA_DRIVE_MOVED\\WAN2GP_OUTPUTS or D:/DATA_DRIVE_MOVED/...${NC}\n"; else echo -e "${YELLOW}[Linux/Unix Mode] You can enter paths like: /run/media/$USER/... or ~/WAN2GP_OUTPUTS${NC}\n"; fi; local in_outputs; echo -e "${BOLD}${CYAN}[1/4] WAN2GP General Outputs Directory:${NC}\nCurrent / Default: ${BOLD}${GREEN}${def_outputs}${NC}"; read -r -p "Enter path [Press Enter to keep default, or 'q' to cancel]: " in_outputs; in_outputs="${in_outputs#"${in_outputs%%[![:space:]]*}"}"; in_outputs="${in_outputs%"${in_outputs##*[![:space:]]}"}"; if [ "$in_outputs" = "q" ] || [ "$in_outputs" = "Q" ]; then echo -e "\n${YELLOW}Configuration canceled.${NC}"; sleep 1; return 1; fi; [ -z "$in_outputs" ] && in_outputs="$def_outputs"; in_outputs="${in_outputs//\\//}"; local in_flux; echo -e "\n${BOLD}${CYAN}[2/4] Flux 2 Klein 9B Batch Workspace Directory:${NC}\nCurrent / Default: ${BOLD}${GREEN}${def_flux}${NC}"; read -r -p "Enter path [Press Enter to keep default, or 'q' to cancel]: " in_flux; in_flux="${in_flux#"${in_flux%%[![:space:]]*}"}"; in_flux="${in_flux%"${in_flux##*[![:space:]]}"}"; if [ "$in_flux" = "q" ] || [ "$in_flux" = "Q" ]; then echo -e "\n${YELLOW}Configuration canceled.${NC}"; sleep 1; return 1; fi; [ -z "$in_flux" ] && in_flux="$def_flux"; in_flux="${in_flux//\\//}"; local in_ltx; echo -e "\n${BOLD}${CYAN}[3/4] LTX Video Batch Workspace Directory:${NC}\nCurrent / Default: ${BOLD}${GREEN}${def_ltx}${NC}"; read -r -p "Enter path [Press Enter to keep default, or 'q' to cancel]: " in_ltx; in_ltx="${in_ltx#"${in_ltx%%[![:space:]]*}"}"; in_ltx="${in_ltx%"${in_ltx##*[![:space:]]}"}"; if [ "$in_ltx" = "q" ] || [ "$in_ltx" = "Q" ]; then echo -e "\n${YELLOW}Configuration canceled.${NC}"; sleep 1; return 1; fi; [ -z "$in_ltx" ] && in_ltx="$def_ltx"; in_ltx="${in_ltx//\\//}"; local in_inftlk; echo -e "\n${BOLD}${CYAN}[4/4] Infinite Talk Batch Workspace Directory:${NC}\nCurrent / Default: ${BOLD}${GREEN}${def_inftlk}${NC}"; read -r -p "Enter path [Press Enter to keep default, or 'q' to cancel]: " in_inftlk; in_inftlk="${in_inftlk#"${in_inftlk%%[![:space:]]*}"}"; in_inftlk="${in_inftlk%"${in_inftlk##*[![:space:]]}"}"; if [ "$in_inftlk" = "q" ] || [ "$in_inftlk" = "Q" ]; then echo -e "\n${YELLOW}Configuration canceled.${NC}"; sleep 1; return 1; fi; [ -z "$in_inftlk" ] && in_inftlk="$def_inftlk"; in_inftlk="${in_inftlk//\\//}"; echo -e "\n${CYAN}Creating and verifying directory structures...${NC}"; mkdir -p "$in_outputs" 2>/dev/null || true; mkdir -p "$in_flux" "$in_flux/CTRL_IMAGE" "$in_flux/PROCESSED" "$in_flux/PENDING_ICONIC" 2>/dev/null || true; mkdir -p "$in_ltx" "$in_ltx/CTRL_VIDEO" "$in_ltx/PROCESSED" 2>/dev/null || true; mkdir -p "$in_inftlk" "$in_inftlk/CTRL_IMAGE" "$in_inftlk/PROCESSED" "$in_inftlk/OUTPUTS" "$in_inftlk/VOICES" "$in_inftlk/TTS_CONVERTED" 2>/dev/null || true
save_config_setting "WAN2GP_OUTPUTS" "$in_outputs"; save_config_setting "WAN2GP_FLUX_BATCH_DIR" "$in_flux"; save_config_setting "WAN2GP_LTX_BATCH_DIR" "$in_ltx"; save_config_setting "WAN2GP_INFTLKBATCH_DIR" "$in_inftlk"; save_config_setting "WAN2GP_CONFIGURED" "true"; WAN2GP_OUTPUTS="$in_outputs"; WAN2GP_FLUX_BATCH_DIR="$in_flux"; WAN2GP_LTX_BATCH_DIR="$in_ltx"; WAN2GP_INFTLKBATCH_DIR="$in_inftlk"; WAN2GP_CONFIGURED="true"; export WAN2GP_OUTPUTS WAN2GP_FLUX_BATCH_DIR WAN2GP_LTX_BATCH_DIR WAN2GP_INFTLKBATCH_DIR WAN2GP_CONFIGURED; echo -e "${GREEN}✓ Successfully configured WAN2GP Directories:${NC}\n  • Outputs : ${BOLD}${in_outputs}${NC}\n  • Flux    : ${BOLD}${in_flux}${NC} (with CTRL_IMAGE, PROCESSED, PENDING_ICONIC)\n  • LTX     : ${BOLD}${in_ltx}${NC} (with CTRL_VIDEO, PROCESSED)\n  • InfTalk : ${BOLD}${in_inftlk}${NC} (with CTRL_IMAGE, PROCESSED, OUTPUTS, VOICES, TTS_CONVERTED)"; echo ""; press_enter; return 0
}
manage_wan2gp() {
local init_opts=(
"1|Configure WAN2GP Directories Now|(Outputs, Flux, LTX, InfTalk)"
"0|Return to Previous Menu|(or Esc / q)"
)
local init_hdr="  ${YELLOW}Notice: WAN2GP Output & Batch Directories are not yet configured.${NC}\n  Before accessing WAN2GP operations, you must configure directory paths.\n"
while ! is_wan2gp_configured; do
run_interactive_submenu "WAN2GP DIRECTORY CONFIGURATION" "$init_hdr" init_opts 0
case "$REPLY" in
1) configure_wan2gp_directories ;;
0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
*) echo -e "${RED}Invalid selection.${NC}"; sleep 1 ;;
esac
done

local w_opts=(
"SECTION|SERVER ENGINE CONTROL|"
"1|Start in Profile 2 (High Speed)|(2B Models & VRAM-Resident - New Tab/Window)"
"2|Start in Profile 4.5 (Low VRAM)|(14B Models Offload - New Tab/Window)"
"3|Stop Running WAN2GP Server|(Kill wgp.py server process)"
"4|Restart in Profile 2|(High Speed / 2B Models)"
"5|Restart in Profile 4.5|(Low VRAM / 14B Models)"
"6|View Detailed Status & Memory Usage|(wgp status)"
"7|Clear WAN2GP Logs|(clear-wan2gp-logs.sh)"
"SECTION|FLUX 2 KLEIN 9B IMAGE BATCH|"
"8|Run Flux 2 Klein 9B Image Processor|[Single Control Image]"
"9|Run Flux 2 Klein 9B Image Processor|[Multi-Control Images] (All in CTRL_IMAGE)"
"10|Run Flux 2 Klein 9B in Watch Mode|[Single Control Image]"
"11|Run Flux 2 Klein 9B in Watch Mode|[Multi-Control Images]"
"SECTION|LTX VIDEO GENERATION & LORA BATCH|"
"12|Run LTX Video 2B Batch Video Processor|[Single Control Video] (CTRL_VIDEO)"
"13|Run LTX Video 2B Batch Video Processor|[Pure Image-to-Video] (No Control Video)"
"14|Run LTX Video 2B in Watch Mode|[Single Control Video]"
"15|Run LTX Video 2B in Watch Mode|[Pure Image-to-Video]"
"16|Run LTX Video 13B Batch Video Processor|[Single Control Video] (CTRL_VIDEO)"
"17|Run LTX Video 13B Batch Video Processor|[Pure Image-to-Video] (No Control Video)"
"18|Run LTX Video 13B in Watch Mode|[Single Control Video]"
"19|Run LTX Video 13B in Watch Mode|[Pure Image-to-Video]"
"20|Run LTX-2 2.5 22B Batch Processor|[EditAnything v2 LoRA]"
"21|Run LTX-2 2.5 22B Batch Processor|[BFS Head Swap IC-LoRA]"
"22|Run LTX-2 2.5 22B Batch Processor|[Deblur & Decompression LoRAs]"
"23|Run LTX-2 2.5 22B Batch Processor|[Clean Base / Video+Audio]"
"SECTION|INFINITE TALKER & AUDIO / IMAGE UTILITIES|"
"24|Scan & Remove Byte-for-Byte Duplicate Images|(remove_duplicate_images.py)"
"25|Text to Speech (TTS) Batch Converter & Audio Player|(wan2gp_tts_batch.py)"
"26|Run MP Infinite Talker Batch|[Stephen Hawking / Control Image]"
"27|Run MP Infinite Talker in Watch Mode|[Auto-process incoming inputs]"
"28|Generate Single Infinite Talk Video|[Interactive Prompt / Text / Audio]"
"29|Infinite Talk Voice Manager|[Edge-TTS, Custom Voices & Stephen Hawking]"
"30|MP Video Image Directory Output Monitor|(FLUX / LTX / WAN2GP)"
"SECTION|CONFIGURATION & UPDATES|"
"31|Update WAN2GP Server to Latest Upstream Release|(Git Rebase + uv pip)"
"32|Configure / Change Output & Batch Directory Paths|(Outputs, Flux, LTX, InfTalk)"
"SEP|SEP|"
"0|Return to Previous Menu|(or Esc / q / 33)"
)

while true; do
local wgp_pids flux_pids ltx_pids inftlk_pids dup_pids
wgp_pids=$(pgrep -f "python.*wgp\.py" 2>/dev/null | tr '\n' ' ' || true)
flux_pids=$(pgrep -f "wan2gp_flux_batch" 2>/dev/null | tr '\n' ' ' || true)
ltx_pids=$(pgrep -f "wan2gp_ltx.*batch" 2>/dev/null | tr '\n' ' ' || true)
inftlk_pids=$(pgrep -f "MP_Infinite_Talker" 2>/dev/null | tr '\n' ' ' || true)
dup_pids=$(pgrep -f "remove_duplicate_images\.py" 2>/dev/null | tr '\n' ' ' || true)

local wgp_st="${RED}○ STOPPED${NC}"
[ -n "$wgp_pids" ] && wgp_st="${GREEN}● RUNNING${NC} (PID: ${wgp_pids% })"
local flux_st="${RED}○ STOPPED${NC}"
[ -n "$flux_pids" ] && flux_st="${GREEN}● RUNNING${NC} (PID: ${flux_pids% })"
local ltx_st="${RED}○ STOPPED${NC}"
[ -n "$ltx_pids" ] && ltx_st="${GREEN}● RUNNING${NC} (PID: ${ltx_pids% })"
local inftlk_st="${RED}○ STOPPED${NC}"
[ -n "$inftlk_pids" ] && inftlk_st="${GREEN}● RUNNING${NC} (PID: ${inftlk_pids% })"

local inftlk_info=""
local inftlk_d="${WAN2GP_INFTLKBATCH_DIR:-$HOME/WAN2GP_INFTLKBATCH}"
if [ -d "$inftlk_d" ]; then
shopt -s nullglob nocaseglob
local inftlk_inputs=("$inftlk_d"/*.wav "$inftlk_d"/*.mp3 "$inftlk_d"/*.flac "$inftlk_d"/*.m4a "$inftlk_d"/*.ogg "$inftlk_d"/*.txt)
shopt -u nullglob nocaseglob
local inftlk_ctrl="${inftlk_d}/CTRL_IMAGE/Stephen_Hawking.png"
local ctrl_st="${YELLOW}Custom${NC}"
[ -f "$inftlk_ctrl" ] && ctrl_st="${GREEN}Stephen_Hawking.png${NC}"
inftlk_info="  InfTalk Batch:       ${BOLD}${CYAN}${#inftlk_inputs[@]} pending input(s)${NC} | Avatar: ${ctrl_st}\n"
fi

local ltx_info=""
local ltx_ctrl_dir="${WAN2GP_LTX_BATCH_DIR:-$HOME/WAN2GP_LTX_BATCH}/CTRL_VIDEO"
[ ! -d "$ltx_ctrl_dir" ] && ltx_ctrl_dir="$HOME/WAN2GP_LTX_BATCH/CTRL_VIDEO"
if [ -d "$ltx_ctrl_dir" ]; then
shopt -s nullglob nocaseglob
local ltx_ctrl_vids=("$ltx_ctrl_dir"/*.mp4 "$ltx_ctrl_dir"/*.mov "$ltx_ctrl_dir"/*.avi "$ltx_ctrl_dir"/*.mkv "$ltx_ctrl_dir"/*.webm)
shopt -u nullglob nocaseglob
if [ ${#ltx_ctrl_vids[@]} -gt 0 ]; then
ltx_info="  LTX Control Video:   ${BOLD}${YELLOW}${#ltx_ctrl_vids[@]} video(s) detected in CTRL_VIDEO${NC}\n"
fi
fi

local dup_info=""
[ -n "$dup_pids" ] && dup_info="  Duplicate Cleaner:   ${BOLD}${GREEN}● RUNNING${NC} (PID: ${dup_pids% })\n"

local tts_info=""
local tts_dir="${WAN2GP_TTSBATCH_DIR:-$(dirname "$WAN2GP_OUTPUTS")/WAN2GP_TTSBATCH}"
[ ! -d "$tts_dir" ] && tts_dir="$HOME/WAN2GP_TTSBATCH"
[ ! -d "$tts_dir" ] && tts_dir="$HOME/WAN2GP_TTSBATCH"
if [ -d "$tts_dir" ]; then
shopt -s nullglob
local tts_txts=("$tts_dir"/*.txt)
local tts_wavs=("$tts_dir"/TTS_CONVERTED/*.wav)
shopt -u nullglob
tts_info="  TTS Batch:           ${BOLD}${CYAN}${#tts_txts[@]} .txt pending${NC} | ${BOLD}${GREEN}${#tts_wavs[@]} audio converted in TTS_CONVERTED${NC}\n"
fi

local hdr="  Outputs Dir:         ${BOLD}${CYAN}${WAN2GP_OUTPUTS}${NC}\n  Flux Batch Dir:      ${BOLD}${CYAN}${WAN2GP_FLUX_BATCH_DIR}${NC}\n  LTX Batch Dir:       ${BOLD}${CYAN}${WAN2GP_LTX_BATCH_DIR}${NC}\n  Server Status:       ${wgp_st} | Flux: ${flux_st}\n  LTX Video Batch:     ${ltx_st} | InfTalk: ${inftlk_st}\n${inftlk_info}${ltx_info}${dup_info}${tts_info}"

run_interactive_submenu "WAN2GP AI VIDEO & IMAGE WORKSTATION SUITE" "$hdr" w_opts 0
case "$REPLY" in
1)
if [ -n "$wgp_pids" ]; then
echo -e "\n${YELLOW}WAN2GP is already running (PID: $wgp_pids). Stop or restart it first.${NC}"
sleep 2
else
echo -e "\n${GREEN}Launching WAN2GP in Profile 2...${NC}"
launch_wan2gp_terminal "2"
fi
;;
2)
if [ -n "$wgp_pids" ]; then
echo -e "\n${YELLOW}WAN2GP is already running (PID: $wgp_pids). Stop or restart it first.${NC}"
sleep 2
else
echo -e "\n${YELLOW}Launching WAN2GP in Profile 4.5...${NC}"
launch_wan2gp_terminal "4.5"
fi
;;
3)
echo -e "\n${YELLOW}Stopping WAN2GP...${NC}"
run_sub_script "wan2gp.sh" stop
press_enter
;;
4)
echo -e "\n${YELLOW}Stopping existing WAN2GP instance...${NC}"
run_sub_script "wan2gp.sh" stop
sleep 1
echo -e "${GREEN}Restarting WAN2GP in Profile 2...${NC}"
launch_wan2gp_terminal "2"
;;
5)
echo -e "\n${YELLOW}Stopping existing WAN2GP instance...${NC}"
run_sub_script "wan2gp.sh" stop
sleep 1
echo -e "${YELLOW}Restarting WAN2GP in Profile 4.5...${NC}"
launch_wan2gp_terminal "4.5"
;;
6)
echo -e "\n${BOLD}${BLUE}=== WAN2GP STATUS ===${NC}\n"
run_sub_script "wan2gp.sh" status
press_enter
;;
7)
clear_wan2gp_logs
;;
8)
echo -e "\n${GREEN}Launching Flux 2 Klein 9B Batch Image Processor (Single Control)...${NC}"
launch_wan2gp_flux_batch_terminal "--single-control"
;;
9)
echo -e "\n${GREEN}Launching Flux 2 Klein 9B Batch Image Processor (Multi-Control Images)...${NC}"
launch_wan2gp_flux_batch_terminal "--multi-control"
;;
10)
echo -e "\n${GREEN}Launching Flux 2 Klein 9B in Watch Mode (Single Control)...${NC}"
launch_wan2gp_flux_batch_terminal "--watch --single-control"
;;
11)
echo -e "\n${GREEN}Launching Flux 2 Klein 9B in Watch Mode (Multi-Control Images)...${NC}"
launch_wan2gp_flux_batch_terminal "--watch --multi-control"
;;
12)
echo -e "\n${GREEN}Launching LTX Video 2B Batch Video Processor (Single Control Video)...${NC}"
launch_wan2gp_ltx_batch_terminal "" "2b"
;;
13)
echo -e "\n${GREEN}Launching LTX Video 2B Batch Video Processor (Pure Image-to-Video)...${NC}"
launch_wan2gp_ltx_batch_terminal "--no-control" "2b"
;;
14)
echo -e "\n${GREEN}Launching LTX Video 2B in Watch Mode (Single Control Video)...${NC}"
launch_wan2gp_ltx_batch_terminal "--watch" "2b"
;;
15)
echo -e "\n${GREEN}Launching LTX Video 2B in Watch Mode (Pure Image-to-Video)...${NC}"
launch_wan2gp_ltx_batch_terminal "--watch --no-control" "2b"
;;
16)
echo -e "\n${GREEN}Launching LTX Video 13B Batch Video Processor (Single Control Video)...${NC}"
launch_wan2gp_ltx_batch_terminal "" "13b"
;;
17)
echo -e "\n${GREEN}Launching LTX Video 13B Batch Video Processor (Pure Image-to-Video)...${NC}"
launch_wan2gp_ltx_batch_terminal "--no-control" "13b"
;;
18)
echo -e "\n${GREEN}Launching LTX Video 13B in Watch Mode (Single Control Video)...${NC}"
launch_wan2gp_ltx_batch_terminal "--watch" "13b"
;;
19)
echo -e "\n${GREEN}Launching LTX Video 13B in Watch Mode (Pure Image-to-Video)...${NC}"
launch_wan2gp_ltx_batch_terminal "--watch --no-control" "13b"
;;
20)
echo -e "\n${GREEN}Launching LTX-2 2.5 22B Batch Processor with EditAnything v2 LoRA...${NC}"
launch_wan2gp_ltx_batch_terminal "" "25_22b" "editanything_v2"
;;
21)
echo -e "\n${GREEN}Launching LTX-2 2.5 22B Batch Processor with BFS Head Swap IC-LoRA...${NC}"
launch_wan2gp_ltx_batch_terminal "" "25_22b" "bfs_head_swap"
;;
22)
echo -e "\n${GREEN}Launching LTX-2 2.5 22B Batch Processor with Deblur LoRA...${NC}"
launch_wan2gp_ltx_batch_terminal "" "25_22b" "deblur"
;;
23)
echo -e "\n${GREEN}Launching LTX-2 2.5 22B Batch Processor (Clean Base / Video+Audio)...${NC}"
launch_wan2gp_ltx_batch_terminal "" "25_22b" "none"
;;
24)
run_duplicate_image_remover
;;
25)
run_wan2gp_tts_batch
;;
26)
echo -e "\n${GREEN}Launching MP Infinite Talker Batch (Stephen Hawking)...${NC}"
launch_wan2gp_inftlk_batch_terminal ""
;;
27)
echo -e "\n${GREEN}Launching MP Infinite Talker in Watch Mode...${NC}"
launch_wan2gp_inftlk_batch_terminal "--watch"
;;
28)
run_wan2gp_infinite_talker
;;
29)
run_wan2gp_infinite_talker --list-voices
press_enter
;;
30|monitor|output-monitor)
run_wan2gp_output_monitor
;;
31|[uU]|update)
echo -e "\n${BOLD}${MAGENTA}==================================================${NC}\n${BOLD}${MAGENTA}       UPDATE WAN2GP TO LATEST RELEASE            ${NC}\n${BOLD}${MAGENTA}==================================================${NC}\n"
read -r -p "Proceed with updating WAN2GP from upstream git repository? [Y/n]: " _up_confirm
if [[ -z "$_up_confirm" || "$_up_confirm" =~ ^[Yy]$ ]]; then
run_sub_script "wan2gp.sh" update
else
echo -e "\n${YELLOW}Update cancelled.${NC}"
fi
press_enter
;;
32|[cC]|config|dirs)
configure_wan2gp_directories
;;
0|33|[qQ]|[eE][xX][iI][tT]|ESC)
return 0
;;
*)
echo -e "\n${RED}Invalid option!${NC}"
sleep 1.2
;;
esac
done
}
manage_beszel() {
if [ $# -gt 0 ]; then run_sub_script "beszel.sh" "$@"; return; fi
local b_opts=(
"SECTION|SERVICES CONTROL|"
"1|Start Beszel Monitoring Hub & Local Agent|(Background Services)"
"2|Start Beszel Monitoring Hub Only|(Web Dashboard :8090)"
"3|Start Beszel Agent Only|(Hardware & GPU Telemetry Reporter)"
"SECTION|BROWSER ACCESS|"
"4|Open Beszel Web Dashboard in Browser|(http://localhost:8090)"
"SECTION|STOP & RESTART|"
"5|Stop Beszel Hub & Agent Services|(Kill running instances)"
"6|Stop Beszel Hub Only|(Stop Web Dashboard)"
"7|Stop Beszel Agent Only|(Stop Telemetry Reporter)"
"8|Restart Beszel Hub & Agent Services|(Clean restart all)"
"SECTION|DIAGNOSTICS & LOGS|"
"9|View Beszel Server Log Files|(beszel-hub.log & agent.log)"
"10|View Beszel Detailed Service Status|(PIDs, Ports, Systemd / Podman)"
"SEP|SEP|"
"0|Return to Previous Menu|(or Esc / q)"
)
while true; do
local hub_pids agent_pids
if [ "$OS_TYPE" = "windows" ]; then
if command -v tasklist.exe &>/dev/null; then
hub_pids=$(tasklist.exe //FI "IMAGENAME eq beszel.exe" //FO CSV //NH 2>/dev/null | awk -F'","' '{print $2}' | tr -d '"\r ' | tr '\n' ' ')
agent_pids=$(tasklist.exe //FI "IMAGENAME eq beszel-agent.exe" //FO CSV //NH 2>/dev/null | awk -F'","' '{print $2}' | tr -d '"\r ' | tr '\n' ' ')
fi
if [ -z "$hub_pids" ] && command -v netstat.exe &>/dev/null; then
hub_pids=$(netstat.exe -ano 2>/dev/null | awk '$2 ~ /:8090$/ && $4 == "LISTENING" {print $5}' | sort -u | tr '\n' ' ')
fi
if [ -z "$agent_pids" ] && command -v netstat.exe &>/dev/null; then
agent_pids=$(netstat.exe -ano 2>/dev/null | awk '$2 ~ /:45876$/ && $4 == "LISTENING" {print $5}' | sort -u | tr '\n' ' ')
fi
else
hub_pids=$(pgrep -f "beszel.*serve" 2>/dev/null | tr '\n' ' ' || true)
[ -z "$hub_pids" ] && hub_pids=$(pgrep -x "beszel" 2>/dev/null | tr '\n' ' ' || true)
if [ -z "$hub_pids" ] && command -v podman &>/dev/null; then
podman ps --filter "name=beszel" --format "{{.Names}}" 2>/dev/null | grep -q "^beszel$" && hub_pids="Container"
fi
agent_pids=$(pgrep -f "beszel-agent" 2>/dev/null | tr '\n' ' ' || true)
[ -z "$agent_pids" ] && agent_pids=$(pgrep -x "beszel-agent" 2>/dev/null | tr '\n' ' ' || true)
if [ -z "$agent_pids" ] && command -v podman &>/dev/null; then
podman ps --filter "name=beszel-agent" --format "{{.Names}}" 2>/dev/null | grep -q "^beszel-agent$" && agent_pids="Container"
fi
fi
local h_st="${RED}○ STOPPED${NC}"
[ -n "$hub_pids" ] && h_st="${GREEN}● RUNNING${NC} (${hub_pids% })"
local a_st="${RED}○ STOPPED${NC}"
[ -n "$agent_pids" ] && a_st="${GREEN}● RUNNING${NC} (${agent_pids% })"
local hdr="  Beszel Hub (Port 8090):    ${h_st}\n  Beszel Agent (Port 45876): ${a_st}\n"
run_interactive_submenu "BESZEL WORKSTATION & GPU MONITORING SUITE" "$hdr" b_opts 0
case "$REPLY" in
1) run_sub_script "beszel.sh" start; press_enter ;;
2) run_sub_script "beszel.sh" start-hub; press_enter ;;
3) run_sub_script "beszel.sh" start-agent; press_enter ;;
4) run_sub_script "beszel.sh" open; press_enter ;;
5) run_sub_script "beszel.sh" stop; press_enter ;;
6) run_sub_script "beszel.sh" stop-hub; press_enter ;;
7) run_sub_script "beszel.sh" stop-agent; press_enter ;;
8) run_sub_script "beszel.sh" restart; press_enter ;;
9) run_sub_script "beszel.sh" logs; press_enter ;;
10) run_sub_script "beszel.sh" status; press_enter ;;
0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
*) echo -e "\n${RED}Invalid option!${NC}"; sleep 1.2 ;;
esac
done
}
manage_ollama() {
if [ $# -gt 0 ]; then run_sub_script "manage_ollama.sh" "$@"; return; fi
local ol_opts=(
"SECTION|SERVER ENGINE CONTROL|"
"1|Start Ollama Server (Background Daemon)|[ollama serve / container]"
"2|Start Ollama Server in New Terminal Window|(Live output & logs)"
"3|Stop Running Ollama Server|(Kill serve daemon / container)"
"4|Restart Ollama Server|(Clean restart backend)"
"SECTION|INTERACTIVE CHAT & VOICE AI|"
"5|Chat with a Local Model|(Interactive CLI: Qwen, LLaMA, DeepSeek...)"
"6|Start Voice Chat with Local Models|(Matrix Cast: Morpheus, Smith, Neo, Trinity...)"
"7|View Archived Audio Responses & Transcripts|(MP Harmony & Voice AI Archive)"
"SECTION|DIAGNOSTICS & LOGS|"
"8|View Server Log File|(ollama-serve.log)"
"9|View Detailed Status & Models|(run_sub_script manage_ollama.sh status)"
"SEP|SEP|"
"0|Return to Previous Menu|(or Esc / q)"
)
while true; do
local st_str="${RED}○ STOPPED${NC}"
local pids=""
if [ "$OS_TYPE" = "windows" ]; then
if command -v tasklist.exe &>/dev/null && tasklist.exe //FI "IMAGENAME eq ollama.exe" 2>/dev/null | grep -qi "ollama.exe"; then
st_str="${GREEN}● RUNNING${NC}"
fi
elif curl -s --connect-timeout 1 "http://127.0.0.1:11434/" 2>/dev/null | grep -qi "Ollama is running"; then
pids=$(pgrep -f "ollama serve" 2>/dev/null | tr '\n' ' ' || true)
st_str="${GREEN}● RUNNING${NC}${pids:+ (PID: ${pids% })}"
elif pgrep -f "ollama serve" &>/dev/null; then
pids=$(pgrep -f "ollama serve" 2>/dev/null | tr '\n' ' ' || true)
st_str="${GREEN}● RUNNING${NC}${pids:+ (PID: ${pids% })}"
fi
local hdr="  Server Status:  ${st_str}\n  Endpoint:       ${CYAN}http://127.0.0.1:11434${NC}\n"
run_interactive_submenu "OLLAMA LOCAL LLM SERVER MANAGER" "$hdr" ol_opts 0
case "$REPLY" in
1) run_sub_script "manage_ollama.sh" start; press_enter ;;
2) run_sub_script "manage_ollama.sh" start-window; press_enter ;;
3) run_sub_script "manage_ollama.sh" stop; press_enter ;;
4) run_sub_script "manage_ollama.sh" restart; press_enter ;;
5) run_sub_script "manage_ollama.sh" chat ;;
6) run_sub_script "manage_ollama.sh" voice ;;
7) run_sub_script "manage_ollama.sh" audio; press_enter ;;
8) run_sub_script "manage_ollama.sh" logs; press_enter ;;
9) run_sub_script "manage_ollama.sh" status; press_enter ;;
0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
*) echo -e "\n${RED}Invalid option!${NC}"; sleep 1.2 ;;
esac
done
}
manage_open_webui() {
if [ $# -gt 0 ]; then run_sub_script "manage_open_webui.sh" "$@"; return; fi
local ow_opts=(
"SECTION|BROWSER ACCESS|"
"1|Open in Web Browser|(http://localhost:42004 or http://localhost:8080)"
"SECTION|SERVICE CONTROLS|"
"2|Start Server|(start_openwebui.bat / conda env daemon)"
"3|Stop Server|(taskkill / stop webui backend)"
"4|Restart Server|(Clean restart backend)"
"SECTION|MAINTENANCE & LOGS|"
"5|View Server Logs / Console Output|(open-webui.log)"
"6|Check / Install Open WebUI Updates|(pip / git pull)"
"SEP|SEP|"
"0|Return to Previous Menu|(or Esc / q)"
)
while true; do
local port="42004"
[ "$OS_TYPE" = "windows" ] && port="8080"
local st_str="${RED}○ STOPPED${NC}"
local pids=""
if curl -s --connect-timeout 1 "http://127.0.0.1:${port}/" &>/dev/null; then
pids=$(pgrep -f "open-webui serve|open_webui" 2>/dev/null | tr '\n' ' ' || true)
st_str="${GREEN}● RUNNING${NC}${pids:+ (PID: ${pids% })}"
elif pgrep -f "open-webui serve|open_webui" &>/dev/null; then
pids=$(pgrep -f "open-webui serve|open_webui" 2>/dev/null | tr '\n' ' ' || true)
st_str="${GREEN}● RUNNING${NC}${pids:+ (PID: ${pids% })}"
fi
local hdr="  Server Status:  ${st_str}\n  Web Endpoint:   ${CYAN}http://localhost:${port}${NC}\n  Data Directory: ${CYAN}X:\\OPENWEBUI\\data${NC}\n"
run_interactive_submenu "OPEN WEBUI SERVER & WEB CHAT MANAGER" "$hdr" ow_opts 0
case "$REPLY" in
1) run_sub_script "manage_open_webui.sh" open; press_enter ;;
2) run_sub_script "manage_open_webui.sh" start; press_enter ;;
3) run_sub_script "manage_open_webui.sh" stop; press_enter ;;
4) run_sub_script "manage_open_webui.sh" restart; press_enter ;;
5) run_sub_script "manage_open_webui.sh" logs; press_enter ;;
6) run_sub_script "manage_open_webui.sh" update; press_enter ;;
0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
*) echo -e "\n${RED}Invalid option!${NC}"; sleep 1.2 ;;
esac
done
}
manage_harmony_agent() {
if [ $# -gt 0 ]; then
    # A chat/voice/start action needs the agent. Status and install still work
    # so the user can see what is missing and install it.
    case "$1" in
        status|install|setup|path|deps|unit)
            ;;
        # Ollama voice chat runs against the Ollama models and does not need
        # the agent itself, so it stays reachable when the agent is absent.
        ollama-voice|ollama-voice-chat|voice-ollama)
            ;;
        *)
            mp_harmony_menu_gate || return 1
            ;;
    esac
    run_sub_script "manage_harmony_agent.sh" "$@"; return
fi
mp_harmony_menu_gate || return 1
local ha_opts=(
"SECTION|INTERACTIVE CHAT & VOICE AI|"
"1|Launch Interactive Chat CLI with MP Harmony Agent|(Terminal Console)"
"2|Launch Voice Chat CLI with MP Harmony Agent|(Matrix Cast: Smith, Morpheus, Neo, Trinity, Oracle, Zion)"
"3|Launch Voice Chat with Ollama Models|(Matrix Cast Voice AI with Local Models)"
"SECTION|SERVER & VOICE BRIDGE (:11435)|"
"4|Start MP Harmony Voice Bridge / Server|(Background Daemon :11435)"
"5|Start MP Harmony Voice Bridge in New Window|(Live Logs & Interactive Audio)"
"6|Stop Running MP Harmony Agent / Server|(Kill server daemon)"
"7|Restart MP Harmony Agent / Server|(Clean restart backend)"
"SECTION|AUDIO ARCHIVE & LOGS|"
"8|View Archived Audio Responses & Transcripts|(MP Harmony Agent Speech Archive)"
"9|View Server Log File|(harmony-agent.log)"
"10|View Server Status & Diagnostic Details|(run_sub_script manage_harmony_agent.sh status)"
"SEP|SEP|"
"0|Return to Previous Menu|(or Esc / q)"
)
while true; do
local st_str="${RED}○ STOPPED${NC}"
local pids=""
if curl -s --connect-timeout 1 "http://127.0.0.1:11435/health" 2>/dev/null | grep -qi "ok"; then
pids=$(pgrep -f "harmony.*agent|harmony_bridge" 2>/dev/null | tr '\n' ' ' || true)
st_str="${GREEN}● RUNNING${NC}${pids:+ (PID: ${pids% })}"
elif pgrep -f "harmony.*agent|harmony_bridge" &>/dev/null; then
pids=$(pgrep -f "harmony.*agent|harmony_bridge" 2>/dev/null | tr '\n' ' ' || true)
st_str="${GREEN}● RUNNING${NC}${pids:+ (PID: ${pids% })}"
fi
local hdr="  Server Status:  ${st_str}\n  Endpoint:       ${CYAN}http://127.0.0.1:11435${NC}\n"
run_interactive_submenu "MP HARMONY AI AGENT & VOICE BRIDGE (:11435)" "$hdr" ha_opts 0
case "$REPLY" in
1) run_sub_script "manage_harmony_agent.sh" chat ;;
2) run_sub_script "manage_harmony_agent.sh" voice ;;
3) run_sub_script "manage_harmony_agent.sh" ollama-voice ;;
4) run_sub_script "manage_harmony_agent.sh" start; press_enter ;;
5) run_sub_script "manage_harmony_agent.sh" start-window; press_enter ;;
6) run_sub_script "manage_harmony_agent.sh" stop; press_enter ;;
7) run_sub_script "manage_harmony_agent.sh" restart; press_enter ;;
8) run_sub_script "manage_harmony_agent.sh" audio; press_enter ;;
9) run_sub_script "manage_harmony_agent.sh" logs; press_enter ;;
10) run_sub_script "manage_harmony_agent.sh" status; press_enter ;;
0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
*) echo -e "\n${RED}Invalid option!${NC}"; sleep 1.2 ;;
esac
done
}
_control_net_service() {
local action="$1"; local target="$2"; if command -v systemctl &>/dev/null; then case "$target" in all) sudo systemctl "$action" sshd smb nmb wsdd vsftpd 2>/dev/null || true ;; ssh) sudo systemctl "$action" sshd ;; smb) sudo systemctl "$action" smb nmb wsdd ;; ftp) sudo systemctl "$action" vsftpd ;; esac; elif [ "$OS_TYPE" = "freebsd" ] || command -v service &>/dev/null; then case "$target" in all) sudo service sshd "$action" 2>/dev/null || true; sudo service samba_server "$action" 2>/dev/null || sudo service smbd "$action" 2>/dev/null || true; sudo service vsftpd "$action" 2>/dev/null || sudo service ftpd "$action" 2>/dev/null || true ;; ssh) sudo service sshd "$action" 2>/dev/null || true ;; smb) sudo service samba_server "$action" 2>/dev/null || sudo service smbd "$action" 2>/dev/null || true ;; ftp) sudo service vsftpd "$action" 2>/dev/null || sudo service ftpd "$action" 2>/dev/null || true ;; esac; elif [ "$OS_TYPE" = "macos" ]; then case "$target" in all) sudo systemsetup -setremotelogin "$([ "$action" = "stop" ] && echo "off" || echo "on")" 2>/dev/null || true; if [ "$action" = "start" ]; then sudo launchctl load -w /System/Library/LaunchDaemons/com.apple.smbd.plist 2>/dev/null || true; elif [ "$action" = "stop" ]; then sudo launchctl unload -w /System/Library/LaunchDaemons/com.apple.smbd.plist 2>/dev/null || true; fi ;; ssh) if [ "$action" = "start" ]; then sudo systemsetup -setremotelogin on 2>/dev/null || sudo launchctl load -w /System/Library/LaunchDaemons/ssh.plist 2>/dev/null; elif [ "$action" = "stop" ]; then sudo systemsetup -setremotelogin off 2>/dev/null || sudo launchctl unload -w /System/Library/LaunchDaemons/ssh.plist 2>/dev/null; else sudo launchctl stop com.openssh.sshd 2>/dev/null; sudo launchctl start com.openssh.sshd 2>/dev/null; fi; ;; smb) if [ "$action" = "start" ]; then sudo launchctl load -w /System/Library/LaunchDaemons/com.apple.smbd.plist 2>/dev/null; elif [ "$action" = "stop" ]; then sudo launchctl unload -w /System/Library/LaunchDaemons/com.apple.smbd.plist 2>/dev/null; else sudo launchctl unload -w /System/Library/LaunchDaemons/com.apple.smbd.plist 2>/dev/null; sleep 0.5; sudo launchctl load -w /System/Library/LaunchDaemons/com.apple.smbd.plist 2>/dev/null; fi ;; ftp) echo -e "${YELLOW}macOS does not provide a built-in FTP daemon in modern versions.${NC}"; ;; esac; elif [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; then if command -v powershell.exe &>/dev/null; then local ps_action="Start-Service"; [ "$action" = "stop" ] && ps_action="Stop-Service"; [ "$action" = "restart" ] && ps_action="Restart-Service"; case "$target" in all) powershell.exe -NoProfile -Command "$ps_action -Name 'sshd','LanmanServer' -ErrorAction SilentlyContinue" 2>/dev/null || true ;; ssh) powershell.exe -NoProfile -Command "$ps_action -Name 'sshd' -ErrorAction SilentlyContinue" 2>/dev/null || true ;; smb) powershell.exe -NoProfile -Command "$ps_action -Name 'LanmanServer' -ErrorAction SilentlyContinue" 2>/dev/null || true ;; ftp) powershell.exe -NoProfile -Command "$ps_action -Name 'ftpsvc' -ErrorAction SilentlyContinue" 2>/dev/null || true ;; esac; else echo -e "${YELLOW}Please manage Windows Services using services.msc.${NC}"; fi; else echo -e "${RED}No supported service manager found (systemctl or service).${NC}"; fi
}
manage_network_services() {
while true; do
    local ssh_status="${BOLD}${RED}○ STOPPED${NC}" smb_status="${BOLD}${RED}○ STOPPED${NC}" ftp_status="${BOLD}${RED}○ STOPPED${NC}"
    if (command -v systemctl &>/dev/null && systemctl is-active --quiet sshd 2>/dev/null) || pgrep -x sshd >/dev/null; then local ssh_pids; ssh_pids=$(pgrep -x sshd | tr '\n' ' '); ssh_status="${BOLD}${GREEN}● RUNNING${NC} (Port 22, PID: ${ssh_pids})"; fi
    if (command -v systemctl &>/dev/null && systemctl is-active --quiet smb 2>/dev/null) || pgrep -x smbd >/dev/null; then local smb_pids; smb_pids=$(pgrep -x smbd | tr '\n' ' '); smb_status="${BOLD}${GREEN}● RUNNING${NC} (Ports 139, 445, PID: ${smb_pids})"; fi
    if (command -v systemctl &>/dev/null && systemctl is-active --quiet vsftpd 2>/dev/null) || pgrep -x vsftpd >/dev/null || pgrep -x ftpd >/dev/null; then local ftp_pids; ftp_pids=$( (pgrep -x vsftpd 2>/dev/null || pgrep -x ftpd 2>/dev/null) | tr '\n' ' '); ftp_status="${BOLD}${GREEN}● RUNNING${NC} (Port 21, PID: ${ftp_pids})"; fi
    local hdr
    hdr="  SSH Server (sshd):          ${ssh_status}\n"
    hdr+="  Samba Share (smbd/wsdd):    ${smb_status}\n"
    hdr+="  FTP Server (vsftpd/ftpd):   ${ftp_status}\n"
    local opts=(
        "1|${GREEN}Start All Services${NC}|(SSH, SMB, FTP)"
        "2|${RED}Stop All Services${NC}|(SSH, SMB, FTP)"
        "3|${YELLOW}Restart All Services${NC}|(SSH, SMB, FTP)"
        "SEP|SEP|"
        "4|Start SSH|"
        "5|Stop SSH|"
        "6|Restart SSH|"
        "7|Start Samba (SMB)|"
        "8|Stop Samba (SMB)|"
        "9|Restart Samba (SMB)|"
        "10|Start FTP|"
        "11|Stop FTP|"
        "12|Restart FTP|"
        "SEP|SEP|"
        "13|View Detailed Service Status|"
        "0|Return to Main Menu|(or Esc / q)"
    )
    run_interactive_submenu "NETWORK SERVICES MANAGER (SSH, SAMBA & FTP)" "$hdr" opts 0
    case "$REPLY" in
        1) echo -e "\n${BOLD}${GREEN}Starting all network services (SSH, SMB, FTP)...${NC}\n"; _control_net_service "start" "all"; sleep 1; press_enter ;;
        2) echo -e "\n${BOLD}${RED}Stopping all network services (SSH, SMB, FTP)...${NC}\n"; _control_net_service "stop" "all"; sleep 1; press_enter ;;
        3) echo -e "\n${BOLD}${YELLOW}Restarting all network services (SSH, SMB, FTP)...${NC}\n"; _control_net_service "restart" "all"; sleep 1; press_enter ;;
        4) echo -e "\n${BOLD}${GREEN}Starting SSH Server (sshd)...${NC}\n"; _control_net_service "start" "ssh"; sleep 1; press_enter ;;
        5) echo -e "\n${BOLD}${RED}Stopping SSH Server (sshd)...${NC}\n"; _control_net_service "stop" "ssh"; sleep 1; press_enter ;;
        6) echo -e "\n${BOLD}${YELLOW}Restarting SSH Server (sshd)...${NC}\n"; _control_net_service "restart" "ssh"; sleep 1; press_enter ;;
        7) echo -e "\n${BOLD}${GREEN}Starting Samba Server (smb, nmb, wsdd)...${NC}\n"; _control_net_service "start" "smb"; sleep 1; press_enter ;;
        8) echo -e "\n${BOLD}${RED}Stopping Samba Server (smb, nmb, wsdd)...${NC}\n"; _control_net_service "stop" "smb"; sleep 1; press_enter ;;
        9) echo -e "\n${BOLD}${YELLOW}Restarting Samba Server (smb, nmb, wsdd)...${NC}\n"; _control_net_service "restart" "smb"; sleep 1; press_enter ;;
        10) echo -e "\n${BOLD}${GREEN}Starting FTP Server (vsftpd)...${NC}\n"; _control_net_service "start" "ftp"; sleep 1; press_enter ;;
        11) echo -e "\n${BOLD}${RED}Stopping FTP Server (vsftpd)...${NC}\n"; _control_net_service "stop" "ftp"; sleep 1; press_enter ;;
        12) echo -e "\n${BOLD}${YELLOW}Restarting FTP Server (vsftpd)...${NC}\n"; _control_net_service "restart" "ftp"; sleep 1; press_enter ;;
        13) echo -e "\n${BOLD}${BLUE}=== DETAILED NETWORK SERVICES STATUS ===${NC}\n"; if command -v systemctl &>/dev/null; then systemctl status sshd smb wsdd vsftpd --no-pager -l; elif [ "$OS_TYPE" = "freebsd" ] || command -v service &>/dev/null; then echo -e "${CYAN}--- SSH Server ---${NC}"; service sshd status 2>/dev/null || true; echo -e "\n${CYAN}--- Samba File Sharing ---${NC}"; service samba_server status 2>/dev/null || service smbd status 2>/dev/null || true; echo -e "\n${CYAN}--- FTP Server ---${NC}"; service vsftpd status 2>/dev/null || service ftpd status 2>/dev/null || true; elif [ "$OS_TYPE" = "macos" ]; then echo -e "${CYAN}--- SSH Server ---${NC}"; sudo systemsetup -getremotelogin 2>/dev/null || launchctl list | grep ssh || true; echo -e "\n${CYAN}--- Samba File Sharing ---${NC}"; launchctl list | grep smbd || true; elif [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; then if command -v powershell.exe &>/dev/null; then powershell.exe -NoProfile -Command "Get-Service -Name 'sshd','LanmanServer','ftpsvc' -ErrorAction SilentlyContinue | Format-Table -AutoSize" 2>/dev/null || true; fi; fi; echo ""; press_enter ;;
        0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
        *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1.5 ;;
    esac
done
}
launch_system_process_monitor() {
local refresh="${1:-10}"; local mon="$SCRIPT_DIR/scripts/MP_Monitor_Bash.sh"; [ ! -f "$mon" ] && mon="$SCRIPT_DIR/scripts/MP_Monitor_Bash.sh"; if [ ! -f "$mon" ]; then echo -e "\n${RED}Monitor script not found: MP_Monitor_Bash.sh${NC}"; press_enter; return 1; fi; local mon_q dir_q run_cmd; mon_q="$(printf '%q' "$mon")"; dir_q="$(printf '%q' "$SCRIPT_DIR")"; run_cmd="cd ${dir_q} && exec bash ${mon_q} --refresh ${refresh}"; echo -e "\n${BOLD}${GREEN}Opening Monitor System Processes and Bash Commands with System Info in a new terminal tab...${NC}\n"; if launch_in_terminal "Monitor System Processes and Bash Commands with System Info" "$run_cmd" "tab"; then echo -e "${GREEN}✓ Monitor is running in a new tab of this Terminal. This menu stays here.${NC}\n${DIM}Refresh interval: ${refresh}s. History log: ${SCRIPT_DIR}/running_history.log${NC}"; sleep 1.2; else echo -e "${YELLOW}No separate terminal tab was available. Running the monitor here. Ctrl+C returns to the menu.${NC}\n"; sleep 0.6; trap ':' INT; bash "$mon" --refresh "$refresh"; trap 'exit_mix_manager' INT; press_enter; fi
}
manage_process_and_bash_monitor() {
local opts=("1|Launch Monitor|(refresh every 10 seconds)" "2|Launch Monitor|(refresh every 5 seconds)" "3|Launch Monitor|(refresh every 2 seconds)" "0|Return to Main Menu|(or Esc / q)"); while true; do run_interactive_submenu "MONITOR SYSTEM PROCESSES & BASH COMMANDS" "  ${DIM}macOS and Linux. Opens in a new tab of the terminal running Mix Manager.${NC}\n  ${DIM}Snapshots append to running_history.log and are never cleared.${NC}\n" opts 0; case "$REPLY" in 1) launch_system_process_monitor 10 ;; 2) launch_system_process_monitor 5 ;; 3) launch_system_process_monitor 2 ;; 4|0|[qQ]|[eE][xX][iI][tT]|ESC|back) return 0 ;; *) echo -e "\n${RED}Invalid choice!${NC}"; sleep 1.2 ;; esac; done
}
# ── Measured system cleanup ──────────────────────────────────────────────────
# The maintenance page used to print a fixed "cleared!" line for every step,
# whatever the step actually did, and the Complete Cleanup Suite hid
# `rm -rf ~/.cache/thumbnails` inside the `else` branch of its ujust check, so
# on Bazzite (where ujust exists) thumbnails were never touched. Three other
# things were quietly missing:
#   * `ujust clean-system` runs `flatpak uninstall --unused` with no `-y`, which
#     stops and waits for an answer on a terminal, and it never touches the DNF
#     cache (measured at 573 MB here) or the per-user journal (88 MB here).
#   * `sudo journalctl --vacuum-size` only vacuums the system journal; the user
#     journal is a separate store.
#   * Pinned Flatpak runtimes are never candidates for `--unused`, so they stay
#     on disk forever. This box carries ~3.9 GB of aarch64 runtimes pinned in
#     the user installation that no x86_64 host can ever use.
# Every step below is now measured with df before and after, so the summary
# reports what was really freed instead of a claim.
_MP_CLEAN_LABELS=()
_MP_CLEAN_BEFORE=()
_MP_CLEAN_AFTER=()
_MP_CLEAN_START_KB=0

# ── Windows 10/11 cleanup helpers ────────────────────────────────────────────
# Windows gets its own allow-listed menu instead of the Linux package-manager
# page. The file work lives in scripts/windows_cleanup.ps1 so the same rules
# are auditable in one place: caches, stale temp files, WER reports, Explorer
# cache databases, crash dumps and MP Mix Manager's own logs. User documents,
# music, mixes, playlists, settings, themes and archives are never targeted.
_mp_win_system_root() {
    local drive="${SystemDrive:-}" root=""
    # SystemDrive is not exported into Git Bash, but WINDIR/SystemRoot are.
    # Prefer them so a profile on D: still measures the Windows drive (C:).
    if [ -z "$drive" ] && [ -n "${WINDIR:-}" ]; then drive="${WINDIR:0:2}"; fi
    if [ -z "$drive" ] && [ -n "${SystemRoot:-}" ]; then drive="${SystemRoot:0:2}"; fi
    if [ -z "$drive" ]; then
        case "$HOME" in
            /[a-zA-Z]/*) drive="${HOME:1:1}:" ;;
            /mnt/[a-zA-Z]/*) printf '/mnt/%s' "${HOME:5:1}"; return 0 ;;
            *) drive="C:" ;;
        esac
    fi
    if command -v cygpath >/dev/null 2>&1; then
        root=$(cygpath -u "$drive" 2>/dev/null) || root=""
    elif command -v wslpath >/dev/null 2>&1; then
        root=$(wslpath -u "$drive" 2>/dev/null) || root=""
    fi
    [ -n "$root" ] || root="/c"
    printf '%s' "$root"
}

_mp_win_free_kb() {
    local root avail
    root=$(_mp_win_system_root)
    avail=$(df -Pk "$root" 2>/dev/null | awk 'NR==2 {print $4}')
    [[ "$avail" =~ ^[0-9]+$ ]] || avail=0
    printf '%s' "$avail"
}

# Convert a MSYS/WSL path to the Windows path PowerShell's -File expects.
_mp_win_to_path() {
    local path="$1"
    if command -v cygpath >/dev/null 2>&1; then
        cygpath -w "$path" 2>/dev/null || printf '%s' "$path"
    elif command -v wslpath >/dev/null 2>&1; then
        wslpath -w "$path" 2>/dev/null || printf '%s' "$path"
    else
        printf '%s' "$path"
    fi
}

_mp_win_powershell_bin() {
    if command -v powershell.exe >/dev/null 2>&1; then command -v powershell.exe
    elif command -v pwsh.exe >/dev/null 2>&1; then command -v pwsh.exe
    elif command -v powershell >/dev/null 2>&1; then command -v powershell
    elif command -v pwsh >/dev/null 2>&1; then command -v pwsh
    fi
}

_mp_win_cleanup_ps() {
    local ps_script ps_win ps_bin dry=() config_win root_win cache_win cache2_win
    ps_script="$SCRIPT_DIR/scripts/windows_cleanup.ps1"
    [ -f "$ps_script" ] || ps_script="$SCRIPT_DIR/windows_cleanup.ps1"
    if [ ! -f "$ps_script" ]; then
        echo -e "${YELLOW}     Windows cleanup helper not found: scripts/windows_cleanup.ps1${NC}"
        return 1
    fi
    ps_bin=$(_mp_win_powershell_bin)
    if [ -z "$ps_bin" ]; then
        echo -e "${YELLOW}     Windows PowerShell was not found; this step was skipped.${NC}"
        return 1
    fi
    [ "${MP_WIN_CLEAN_DRY_RUN:-0}" = "1" ] && dry=(-DryRun)
    ps_win=$(_mp_win_to_path "$ps_script")
    config_win=$(_mp_win_to_path "$HOME/.config/mix-manager")
    root_win=$(_mp_win_to_path "$SCRIPT_DIR")
    cache_win=$(_mp_win_to_path "$HOME/.cache/mix-manager")
    cache2_win=$(_mp_win_to_path "$HOME/.cache/mp-mix-manager")
    "$ps_bin" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$ps_win" \
        "$@" "${dry[@]}" -ConfigDir "$config_win" -InstallRoot "$root_win" \
        -CacheDir "$cache_win" -MpCacheDir "$cache2_win" 2>&1 | sed 's/\r$//'
    return ${PIPESTATUS[0]}
}

_mp_win_clean_mp_cache()    { _mp_win_cleanup_ps -Action MpCache; }
_mp_win_clean_temp()        { _mp_win_cleanup_ps -Action Temp -OlderThanHours 24; }
_mp_win_clean_wer()         { _mp_win_cleanup_ps -Action Wer -OlderThanHours 24; }
_mp_win_clean_thumbnails()  { _mp_win_cleanup_ps -Action Thumbnails; }
_mp_win_clean_crash_dumps() { _mp_win_cleanup_ps -Action CrashDumps -OlderThanHours 24; }
_mp_win_clean_recycle_bin() { _mp_win_cleanup_ps -Action RecycleBin; }
_mp_win_optimize_volume()   { _mp_win_cleanup_ps -Action Trim; }
_mp_win_open_disk_cleanup() { _mp_win_cleanup_ps -Action DiskCleanup; }

_mp_free_kb() {
    local path="${1:-$HOME}" avail
    # On Windows the cleanup targets live on the system drive, not in $HOME
    # when the manager runs from WSL. Measure the drive the files are on.
    if [ "${OS_TYPE:-}" = "windows" ] || [ "${OS_TYPE:-}" = "wsl" ]; then
        avail=$(_mp_win_free_kb)
    else
        avail=$(df -Pk "$path" 2>/dev/null | awk 'NR==2 {print $4}')
    fi
    [[ "$avail" =~ ^[0-9]+$ ]] || avail=0
    printf '%s' "$avail"
}

_mp_human_kb() {
    local kb="${1:-0}"
    [[ "$kb" =~ ^-?[0-9]+$ ]] || kb=0
    if [ "$kb" -ge 1048576 ] || [ "$kb" -le -1048576 ]; then
        awk -v k="$kb" 'BEGIN { printf "%.2f GB", k / 1048576 }'
    elif [ "$kb" -ge 1024 ] || [ "$kb" -le -1024 ]; then
        awk -v k="$kb" 'BEGIN { printf "%.1f MB", k / 1024 }'
    else
        printf '%s KB' "$kb"
    fi
}

# "725.7 MB" / "213.0 kB" / "1.7 GB" -> KiB
_mp_size_to_kb() {
    local raw="$1" num unit
    num=$(printf '%s' "$raw" | grep -oE '[0-9]+([.][0-9]+)?' | head -n 1)
    unit=$(printf '%s' "$raw" | tr -d '[:space:]\302\240' | sed 's/^.*[0-9]//' | tr 'a-z' 'A-Z')
    [ -z "$num" ] && { printf '0'; return 0; }
    case "$unit" in
        TB|TIB|T) awk -v n="$num" 'BEGIN { printf "%.0f", n * 1073741824 }' ;;
        GB|GIB|G) awk -v n="$num" 'BEGIN { printf "%.0f", n * 1048576 }' ;;
        MB|MIB|M) awk -v n="$num" 'BEGIN { printf "%.0f", n * 1024 }' ;;
        *)        awk -v n="$num" 'BEGIN { printf "%.0f", n }' ;;
    esac
}

_mp_cleanup_begin() {
    _MP_CLEAN_LABELS=()
    _MP_CLEAN_BEFORE=()
    _MP_CLEAN_AFTER=()
    _MP_CLEAN_START_KB=$(_mp_free_kb)
}

# Run one step, measure it, and record the result. A failing step never aborts
# the suite: cleanup should keep going and say which part did not work.
_mp_cleanup_step() {
    local label="$1"; shift
    local before after delta
    before=$(_mp_free_kb)
    echo -e "${BOLD}${CYAN}  » ${label}${NC}"
    "$@" || echo -e "${DIM}     (step reported an error; continuing)${NC}"
    sync 2>/dev/null || true
    after=$(_mp_free_kb)
    _MP_CLEAN_LABELS+=("$label")
    _MP_CLEAN_BEFORE+=("$before")
    _MP_CLEAN_AFTER+=("$after")
    delta=$(( after - before ))
    if [ "$delta" -gt 0 ]; then
        echo -e "${GREEN}     ✓ $(_mp_human_kb "$delta") reclaimed${NC}"
    else
        echo -e "${DIM}     · nothing to reclaim${NC}"
    fi
}

_mp_clean_permission_hint() {
    local what="$1"
    echo -e "${DIM}     ${what}${NC}"
}

_mp_cleanup_summary() {
    local i n=${#_MP_CLEAN_LABELS[@]} delta net
    sync 2>/dev/null || true
    net=$(( $(_mp_free_kb) - _MP_CLEAN_START_KB ))
    echo ""
    echo -e "${BOLD}${CYAN}  ── Cleanup summary ──────────────────────────────────────────${NC}"
    for (( i = 0; i < n; i++ )); do
        delta=$(( ${_MP_CLEAN_AFTER[$i]} - ${_MP_CLEAN_BEFORE[$i]} ))
        if [ "$delta" -gt 0 ]; then
            printf '  %-44s %s\n' "${_MP_CLEAN_LABELS[$i]}" "+$(_mp_human_kb "$delta")"
        else
            printf '  %-44s %s\n' "${_MP_CLEAN_LABELS[$i]}" "no change"
        fi
    done
    echo -e "${BOLD}${CYAN}  ─────────────────────────────────────────────────────────────${NC}"
    if [ "$net" -gt 0 ]; then
        echo -e "  ${BOLD}${GREEN}Net free space gained: $(_mp_human_kb "$net")${NC}"
    elif [ "$net" -eq 0 ]; then
        echo -e "  ${BOLD}${YELLOW}Net free space gained: none${NC}"
    else
        echo -e "  ${BOLD}${YELLOW}Net free space change: $(_mp_human_kb "$net") (other writes outpaced the cleanup)${NC}"
    fi
    local _measure_path="$HOME" _measure_desc="the filesystem holding your home directory"
    if [ "${OS_TYPE:-}" = "windows" ] || [ "${OS_TYPE:-}" = "wsl" ]; then
        _measure_path=$(_mp_win_system_root)
        _measure_desc="the Windows system drive"
    fi
    echo -e "${DIM}  Measured on $(df -Pk "$_measure_path" 2>/dev/null | awk 'NR==2 {print $6}'), ${_measure_desc}.${NC}"
    echo -e "${DIM}  A step can report \"nothing to reclaim\" while the net figure still moves,${NC}"
    echo -e "${DIM}  because a background process writes to the same filesystem during the run.${NC}"
}

# Package caches. `ujust clean-system` covers podman, Flatpak, ostree and Brew
# but deliberately leaves the DNF cache alone, which is the largest single
# reclaimable directory on a Fedora/Bazzite host.
_mp_clean_package_caches() {
    local did=0
    if command -v dnf5 &>/dev/null; then
        sudo dnf5 clean all || true
        sudo dnf5 autoremove -y || true
        did=1
    elif command -v dnf &>/dev/null; then
        sudo dnf clean all || true
        sudo dnf autoremove -y || true
        did=1
    elif command -v apt-get &>/dev/null; then
        sudo apt-get autoremove -y || true
        sudo apt-get clean || true
        did=1
    elif command -v pacman &>/dev/null; then
        sudo pacman -Sc --noconfirm || true
        did=1
    elif command -v zypper &>/dev/null; then
        sudo zypper clean -a || true
        did=1
    elif command -v pkg &>/dev/null; then
        sudo pkg clean -a || true
        did=1
    fi
    # -b clears temporary files and -m clears cached repo metadata. -r is
    # deliberately absent: it deletes the rollback deployment, which is the
    # way back from a bad upgrade.
    if command -v rpm-ostree &>/dev/null && [ -e /run/ostree-booted ]; then
        sudo rpm-ostree cleanup -b -m 2>/dev/null || rpm-ostree cleanup -b -m 2>/dev/null || true
        did=1
    fi
    [ "$did" -eq 0 ] && _mp_clean_permission_hint "No supported package manager found."
    return 0
}

_mp_clean_flatpak_unused() {
    if ! command -v flatpak &>/dev/null; then
        _mp_clean_permission_hint "Flatpak is not installed."
        return 0
    fi
    local inst out removed=0
    # `--noninteractive -y` matters: without it `uninstall` stops on a "(y/N)"
    # prompt, which used to make `ujust clean-system` look like it had hung.
    for inst in --system --user; do
        out=$(flatpak uninstall --unused --noninteractive -y "$inst" 2>/dev/null) || true
        case "$out" in
            *Uninstall\ complete*|*"Uninstalling"*) removed=1
                printf '%s\n' "$out" | sed 's/^/     /' ;;
        esac
    done
    # --unused skips pinned runtimes by design; say so rather than pretend the
    # runtime store is empty.
    [ "$removed" -eq 0 ] && _mp_clean_permission_hint \
        "No unreferenced runtimes. Pinned runtimes are never candidates (see below)."
    return 0
}

_mp_flatpak_ref_kb() {
    local ref="${1#runtime/}" size
    size=$( { flatpak list --runtime --columns=ref,size 2>/dev/null; \
              flatpak list --runtime --user --columns=ref,size 2>/dev/null; } \
            | awk -F'\t' -v r="$ref" '$1 == r { print $2; exit }' )
    if [ -z "$size" ]; then printf '0'; else _mp_size_to_kb "$size"; fi
}

# `flatpak uninstall --unused` can never remove a pinned runtime, so a pin is a
# permanent decision. Report the ones the host cannot use at all so they can be
# unpinned on purpose instead of silently filling the disk.
_mp_report_pinned_runtimes() {
    command -v flatpak &>/dev/null || return 0
    local refs="" ref arch size_kb total_kb=0 dead_kb=0 count=0 dead_count=0
    refs=$( { flatpak pin 2>/dev/null; flatpak pin --user 2>/dev/null; } \
            | sed 's/^[[:space:]]*//' | sed '/^$/d' | sort -u )
    [ -z "$refs" ] && return 0
    while IFS= read -r ref; do
        [ -z "$ref" ] && continue
        size_kb=$(_mp_flatpak_ref_kb "$ref")
        total_kb=$(( total_kb + size_kb ))
        count=$(( count + 1 ))
        arch="${ref#runtime/}"; arch="${arch#*/}"; arch="${arch%%/*}"
        if [ -n "${UNAME_M:-}" ] && [ -n "$arch" ] && [ "$arch" != "$UNAME_M" ]; then
            dead_kb=$(( dead_kb + size_kb ))
            dead_count=$(( dead_count + 1 ))
        fi
    done <<< "$refs"
    echo ""
    echo -e "${BOLD}${CYAN}  ── Pinned Flatpak runtimes ───────────────────────────────────${NC}"
    printf '  %-44s %s\n' "${count} pinned runtime(s)" "$(_mp_human_kb "$total_kb")"
    if [ "$dead_count" -gt 0 ]; then
        printf '  %-44s %s\n' "${dead_count} for a foreign CPU ($UNAME_M host)" "$(_mp_human_kb "$dead_kb")"
        echo -e "${DIM}  Pinned runtimes are exempt from --unused and stay on disk until unpinned.${NC}"
        echo -e "${DIM}  To release them:  flatpak pin --user --remove 'runtime/*/aarch64/*'${NC}"
    fi
    return 0
}

_mp_clean_podman_images() {
    local engine="" vol="" reply=""
    if command -v podman &>/dev/null; then
        engine=podman
    elif command -v docker &>/dev/null; then
        engine=docker
    else
        _mp_clean_permission_hint "No container engine installed."
        return 0
    fi
    if [ "$engine" = "podman" ]; then
        podman image prune -af 2>/dev/null || true
        # `image prune` never touches volumes and `ujust clean-system` does not
        # either, yet volumes are where the space actually sits on this box.
        vol=$(podman system df --format '{{.Type}}|{{.Reclaimable}}' 2>/dev/null \
              | awk -F'|' '$1 == "Local Volumes" { print $2 }')
        case "$vol" in
            ""|*"(0%)"*|0B*|0\ B*) : ;;
            *)
                echo -e "${YELLOW}     Reclaimable container volumes: ${vol}${NC}"
                read -r -p "     Remove unused podman volumes too? [y/N]: " reply
                case "$reply" in
                    [yY]|[yY][eE][sS]) podman volume prune -f 2>/dev/null || true ;;
                    *) echo -e "${DIM}     Volumes kept.${NC}" ;;
                esac
                ;;
        esac
    else
        docker image prune -af 2>/dev/null || true
    fi
    return 0
}

_mp_clean_brew() {
    if ! command -v brew &>/dev/null; then
        _mp_clean_permission_hint "Homebrew is not installed."
        return 0
    fi
    brew cleanup -s 2>/dev/null || true
    brew autoremove 2>/dev/null || true
    return 0
}

_mp_clean_user_temp() {
    local dir removed=0
    for dir in "$HOME/.cache/thumbnails" "$HOME/.thumbnails"; do
        [ -d "$dir" ] || continue
        find "$dir" -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>/dev/null && removed=1
    done
    [ "$removed" -eq 0 ] && _mp_clean_permission_hint "No thumbnail cache to remove."
    return 0
}

_mp_clean_journal() {
    if ! command -v journalctl &>/dev/null; then
        _mp_clean_permission_hint "journalctl is not available."
        return 0
    fi
    # The system and per-user journals are separate stores, so a single
    # `sudo journalctl --vacuum-size` leaves the user journal behind intact.
    local before after
    before=$(journalctl --disk-usage 2>/dev/null | grep -oE '[0-9.]+[KMGT]' | head -n 1)
    if command -v sudo &>/dev/null; then
        sudo journalctl --vacuum-size=200M 2>/dev/null | tail -n 1 || true
    fi
    journalctl --user --vacuum-size=200M 2>/dev/null | tail -n 1 || true
    after=$(journalctl --disk-usage 2>/dev/null | grep -oE '[0-9.]+[KMGT]' | head -n 1)
    [ -n "$after" ] && echo -e "${DIM}     Journal now ${after}${before:+, was ${before}}.${NC}"
    return 0
}

_mp_drop_caches() {
    echo -e "${BOLD}${CYAN}  » Dropping page cache, dentries and inodes${NC}"
    # The file is always mode 0200 owned by root, so a `-w` test as a normal
    # user is meaningless here; existence is what distinguishes Linux from the
    # other hosts this manager supports.
    if [ ! -e /proc/sys/vm/drop_caches ]; then
        _mp_clean_permission_hint "This host has no /proc/sys/vm/drop_caches; skipped."
        return 0
    fi
    sync
    if echo 3 | sudo tee /proc/sys/vm/drop_caches &>/dev/null \
        || sudo sysctl -w vm.drop_caches=3 &>/dev/null; then
        echo -e "${DIM}     Page cache dropped.${NC}"
    else
        echo -e "${YELLOW}     Could not drop caches (sudo declined).${NC}"
    fi
    # Saying "space recovered" here would be wrong: the kernel reclaims page
    # cache on its own the moment anything needs the memory, and dropping it
    # early only makes the next reads slower.
    echo -e "${DIM}     This frees RAM, not disk space. Nothing is added to the summary.${NC}"
}

_mp_clean_swap() {
    local used_kb avail_kb
    [ -r /proc/meminfo ] || { _mp_clean_permission_hint "No /proc/meminfo; swap check skipped."; return 0; }
    used_kb=$(awk '/SwapTotal:/ { t = $2 } /SwapFree:/ { f = $2 } END { print (t - f) }' /proc/meminfo 2>/dev/null)
    avail_kb=$(awk '/MemAvailable:/ { print $2 }' /proc/meminfo 2>/dev/null)
    [[ "$used_kb" =~ ^[0-9]+$ ]] || used_kb=0
    [[ "$avail_kb" =~ ^[0-9]+$ ]] || avail_kb=0
    if [ "$used_kb" -le 1024 ]; then
        echo -e "${BOLD}${CYAN}  » Swap${NC}"
        echo -e "${DIM}     Swap is already empty.${NC}"
        return 0
    fi
    echo -e "${BOLD}${CYAN}  » Swap${NC}"
    echo -e "     Swap in use: $(_mp_human_kb "$used_kb")   Available RAM: $(_mp_human_kb "$avail_kb")"
    # swapoff pulls every swapped page back into RAM. With less free RAM than
    # swap in use that is an out-of-memory kill, not a cleanup, which is why
    # the old unconditional `swapoff -a` was dangerous on a zram host.
    if [ "$avail_kb" -lt $(( used_kb + used_kb / 4 )) ]; then
        echo -e "${YELLOW}     Not flushing: the swapped pages would not fit in free RAM.${NC}"
        echo -e "${DIM}     swapoff would force the kernel to kill processes to make room.${NC}"
        return 0
    fi
    local reply=""
    read -r -p "     Flush swap back into RAM now? [y/N]: " reply
    case "$reply" in
        [yY]|[yY][eE][sS])
            if sudo swapoff -a && sudo swapon -a; then
                echo -e "${GREEN}     ✓ Swap flushed.${NC}"
            else
                echo -e "${YELLOW}     Swap cycle failed; swap was left as it was.${NC}"
            fi
            ;;
        *) echo -e "${DIM}     Skipped.${NC}" ;;
    esac
    return 0
}

_mp_discard_granularity() {
    local dev="$1" sys base gran
    base="${dev##*/}"
    sys=$(readlink -f "/sys/class/block/$base" 2>/dev/null) || return 1
    [ -n "$sys" ] && [ -d "$sys" ] || return 1
    # A partition has no queue/ of its own; discard support belongs to the
    # whole disk, so fall back to the parent device.
    for gran in "$sys/queue/discard_granularity" \
                 "$(dirname "$sys")/queue/discard_granularity"; do
        if [ -r "$gran" ]; then
            cat "$gran" 2>/dev/null
            return 0
        fi
    done
    return 1
}

_mp_clean_fstrim() {
    if ! command -v fstrim &>/dev/null; then
        _mp_clean_permission_hint "fstrim is not installed."
        return 0
    fi
    echo -e "${BOLD}${CYAN}  » Trimming mounted filesystems${NC}"
    # `fstrim -av` walks every filesystem, and on a device that reports no
    # discard support it can grind for minutes without freeing anything. This
    # box's USB archive disk (/dev/sdb, granularity 0) is exactly that case.
    # Check the block device first, then bound each trim with a timeout so the
    # step can never look like a hang.
    local mount src dev gran trimmed=0 skipped=0 can_trim=0 line
    local -A seen_dev=()
    # `findmnt -rno TARGET,SOURCE` is whitespace separated, so a mount point
    # with a space in it ("WD BLACK B") cannot be split reliably. -P emits
    # key="value" pairs, which is unambiguous.
    while IFS= read -r line; do
        [ -z "$line" ] && continue
        mount=$(printf '%s\n' "$line" | sed -n 's/.*TARGET="\([^"]*\)".*/\1/p')
        src=$(printf '%s\n' "$line" | sed -n 's/.*SOURCE="\([^"]*\)".*/\1/p')
        [ -z "$mount" ] && continue
        # Subvolumes and bind mounts report the same block device many times
        # (/etc, /var, /var/home and /sysroot are all /dev/sdb3 here), and one
        # /usr/share/...gresource entry is a single file, not a mount to trim.
        [ -d "$mount" ] || continue
        dev=$(readlink -f "$src" 2>/dev/null)
        case "$dev" in
            /dev/*) ;;
            *) continue ;;
        esac
        [ -n "${seen_dev[$dev]+set}" ] && continue
        seen_dev[$dev]=1
        can_trim=1
        if gran=$(_mp_discard_granularity "$dev"); then
            if [ "${gran:-0}" = "0" ]; then
                echo -e "${DIM}     Skipping $mount (${dev##*/} reports no discard support).${NC}"
                skipped=$(( skipped + 1 ))
                continue
            fi
        fi
        echo -e "${DIM}     Trimming $mount...${NC}"
        if timeout 120 sudo fstrim "$mount" 2>/dev/null; then
            trimmed=$(( trimmed + 1 ))
        else
            echo -e "${YELLOW}     $mount did not trim (busy, unsupported, or timed out).${NC}"
        fi
    done < <(findmnt -P -no TARGET,SOURCE --types btrfs,ext2,ext3,ext4,xfs,f2fs 2>/dev/null)
    if [ "$can_trim" -eq 0 ]; then
        # Fall back to the plain invocation on hosts without findmnt output.
        timeout 120 sudo fstrim -av 2>/dev/null || true
    fi
    if command -v systemctl &>/dev/null && systemctl is-enabled fstrim.timer &>/dev/null; then
        echo -e "${DIM}     fstrim.timer already runs this weekly; a manual trim is harmless.${NC}"
    fi
    # Trim is not a space-freeing operation: it returns blocks the SSD no longer
    # needs, and df does not grow. Saying otherwise would be a lie.
    echo -e "${DIM}     Trim returns unused blocks to the SSD, so df does not grow.${NC}"
    return 0
}

mp_do_system_clean() {
    echo -e "\n${BOLD}${YELLOW}=== SYSTEM CLEANUP ===${NC}"
    echo -e "${DIM}Each step is measured; nothing is called freed unless df grew.${NC}\n"
    _mp_cleanup_begin
    _mp_cleanup_step "Package caches & unused packages" _mp_clean_package_caches
    _mp_cleanup_step "Unused Flatpak runtimes" _mp_clean_flatpak_unused
    _mp_cleanup_step "Container images" _mp_clean_podman_images
    _mp_cleanup_step "Homebrew caches" _mp_clean_brew
    _mp_cleanup_step "User thumbnails" _mp_clean_user_temp
    _mp_cleanup_summary
    _mp_report_pinned_runtimes
}

mp_do_journal_vacuum() {
    echo -e "\n${BOLD}${YELLOW}=== JOURNAL VACUUM (system + user) ===${NC}"
    echo -e "${DIM}Target: 200 MB per store.${NC}\n"
    _mp_cleanup_begin
    _mp_cleanup_step "Journal vacuum to 200 MB" _mp_clean_journal
    _mp_cleanup_summary
}

mp_do_cleanup_suite() {
    echo -e "\n${BOLD}${GREEN}=== COMPLETE CLEANUP SUITE ===${NC}\n"
    echo -e "${DIM}Each step is measured; nothing is called freed unless df grew.${NC}\n"
    _mp_cleanup_begin
    echo -e "${BOLD}${BLUE}[1/4] System cleanup${NC}"
    _mp_cleanup_step "Package caches & unused packages" _mp_clean_package_caches
    _mp_cleanup_step "Unused Flatpak runtimes" _mp_clean_flatpak_unused
    _mp_cleanup_step "Container images" _mp_clean_podman_images
    _mp_cleanup_step "Homebrew caches" _mp_clean_brew
    _mp_cleanup_step "User thumbnails" _mp_clean_user_temp
    echo ""
    echo -e "${BOLD}${BLUE}[2/4] System & user journals${NC}"
    _mp_cleanup_step "Journal vacuum to 200 MB" _mp_clean_journal
    echo ""
    echo -e "${BOLD}${BLUE}[3/4] RAM cache & swap${NC}"
    _mp_drop_caches
    _mp_clean_swap
    echo ""
    echo -e "${BOLD}${BLUE}[4/4] SSD trim${NC}"
    _mp_clean_fstrim
    echo ""
    _mp_cleanup_summary
    _mp_report_pinned_runtimes
    echo ""
    if command -v free &>/dev/null; then
        echo -e "${BOLD}Memory now:${NC}"
        free -h
    fi
    echo ""
    echo -e "${BOLD}${GREEN}[✓] Complete cleanup finished.${NC}"
}

# ── Windows 10/11 cleanup pages ──────────────────────────────────────────────
# Every action is the same measured wrapper the Linux page uses, so a Windows
# run reports what was actually reclaimed instead of printing a fixed "done".
mp_do_windows_mp_clean() {
    echo -e "\n${BOLD}${YELLOW}=== MP MIX MANAGER CACHE & HISTORY CLEANUP ===${NC}"
    echo -e "${DIM}Removes archive/header caches, MP_Error.log and diagnostic/history logs.${NC}"
    echo -e "${DIM}Theme, settings, playlists, music and mix archives are kept.${NC}\n"
    _mp_cleanup_begin
    _mp_cleanup_step "MP cache, error log & history files" _mp_win_clean_mp_cache
    _mp_cleanup_summary
}

mp_do_windows_temp_clean() {
    echo -e "\n${BOLD}${YELLOW}=== WINDOWS TEMPORARY FILE CLEANUP ===${NC}"
    echo -e "${DIM}Only stale items older than 24 hours are removed; locked files are skipped.${NC}\n"
    _mp_cleanup_begin
    _mp_cleanup_step "Stale user & Windows temp files (24h+)" _mp_win_clean_temp
    _mp_cleanup_summary
}

mp_do_windows_wer_clean() {
    echo -e "\n${BOLD}${YELLOW}=== WINDOWS ERROR REPORTING HISTORY ===${NC}"
    echo -e "${DIM}Removes old WER ReportArchive / ReportQueue entries; Windows recreates them.${NC}\n"
    _mp_cleanup_begin
    _mp_cleanup_step "Windows Error Reporting history" _mp_win_clean_wer
    _mp_cleanup_summary
}

mp_do_windows_thumbnail_clean() {
    echo -e "\n${BOLD}${YELLOW}=== THUMBNAIL & ICON CACHE REBUILD ===${NC}"
    echo -e "${DIM}Explorer regenerates these cache databases automatically.${NC}\n"
    _mp_cleanup_begin
    _mp_cleanup_step "Thumbnail & icon caches" _mp_win_clean_thumbnails
    _mp_cleanup_summary
}

mp_do_windows_crash_dump_clean() {
    echo -e "\n${BOLD}${YELLOW}=== USER CRASH DUMP CLEANUP ===${NC}"
    echo -e "${DIM}Only dumps older than 24 hours are removed.${NC}\n"
    _mp_cleanup_begin
    _mp_cleanup_step "User crash dumps (24h+)" _mp_win_clean_crash_dumps
    _mp_cleanup_summary
}

mp_do_windows_recycle_bin() {
    echo -e "\n${BOLD}${YELLOW}=== EMPTY RECYCLE BIN (SYSTEM DRIVE) ===${NC}"
    echo -e "${DIM}This affects the current user's Recycle Bin on the Windows system drive only.${NC}\n"
    _mp_cleanup_begin
    _mp_cleanup_step "Recycle Bin for the system drive" _mp_win_clean_recycle_bin
    _mp_cleanup_summary
}

mp_do_windows_cleanup_suite() {
    echo -e "\n${BOLD}${GREEN}=== COMPLETE SAFE WINDOWS CLEANUP SUITE ===${NC}\n"
    echo -e "${DIM}Allow-list only: caches, stale temp files and diagnostic history.${NC}"
    echo -e "${DIM}User files, documents, music, mixes and the Recycle Bin are left alone.${NC}\n"
    _mp_cleanup_begin
    echo -e "${BOLD}${BLUE}[1/5] MP Mix Manager cache & history${NC}"
    _mp_cleanup_step "MP cache, error log & history files" _mp_win_clean_mp_cache
    echo ""
    echo -e "${BOLD}${BLUE}[2/5] Temporary files${NC}"
    _mp_cleanup_step "Stale user & Windows temp files (24h+)" _mp_win_clean_temp
    echo ""
    echo -e "${BOLD}${BLUE}[3/5] Windows diagnostic history${NC}"
    _mp_cleanup_step "Windows Error Reporting history" _mp_win_clean_wer
    _mp_cleanup_step "User crash dumps (24h+)" _mp_win_clean_crash_dumps
    echo ""
    echo -e "${BOLD}${BLUE}[4/5] Explorer caches${NC}"
    _mp_cleanup_step "Thumbnail & icon caches" _mp_win_clean_thumbnails
    echo ""
    echo -e "${BOLD}${BLUE}[5/5] SSD trim${NC}"
    _mp_win_optimize_volume
    echo ""
    _mp_cleanup_summary
    echo -e "${DIM}The Recycle Bin was not emptied; use menu option 6 if you want that.${NC}"
    echo -e "${BOLD}${GREEN}[✓] Complete safe Windows cleanup finished.${NC}"
}

manage_windows_maintenance() {
while true; do
    local win_disp="Windows 10/11" win_build="" free_kb free_h cache_size=""
    if [[ "$UNAME_S" =~ NT-10\.0-([0-9]+) ]]; then
        win_build="${BASH_REMATCH[1]}"
        if [ "${win_build:-0}" -ge 22000 ] 2>/dev/null; then
            win_disp="Windows 11 (build ${win_build})"
        else
            win_disp="Windows 10 (build ${win_build})"
        fi
    fi
    free_kb=$(_mp_win_free_kb)
    free_h=$(_mp_human_kb "$free_kb")
    if [ -d "$HOME/.config/mix-manager" ]; then
        cache_size=$(du -sh "$HOME/.config/mix-manager" 2>/dev/null | awk '{print $1}')
    fi
    local m_hdr="  Windows Edition:             ${GREEN}${win_disp}${NC}\n"
    m_hdr+="  System Drive Free Space:     ${GREEN}${free_h}${NC}\n"
    [ -n "$cache_size" ] && m_hdr+="  MP Mix Manager Config/Cache: ${CYAN}${cache_size}${NC}\n"
    m_hdr+="  ${DIM}Allow-list only: caches, stale temp files and diagnostic logs.${NC}\n"
    m_hdr+="  ${DIM}Music, mixes, playlists, settings, themes and archives are never touched.${NC}\n"
    local -a m_opts=(
        "1|Clean MP Mix Manager Cache, Error Log & History Files|(archive/header caches, *.log, activity/import/backup/verify history)"
        "2|Clear Stale Temporary Files|(%TEMP%, LocalAppData\\Temp, Windows\\Temp; older than 24 hours)"
        "3|Clear Windows Error Reporting (WER) History|(ReportArchive / ReportQueue; older than 24 hours)"
        "4|Rebuild Thumbnail & Icon Caches|(Explorer regenerates them automatically)"
        "5|Clear User Crash Dumps|(%LOCALAPPDATA%\\CrashDumps; older than 24 hours)"
        "6|Empty Recycle Bin for the System Drive|(asks for confirmation; other drives are left alone)"
        "7|${BOLD}${YELLOW}Run Complete Safe Windows Cleanup Suite${NC}|(measured: MP caches, temp, WER, crash dumps, thumbnail caches, TRIM)"
        "SEP|SEP|"
        "8|Optimize / TRIM the System Drive|(${GREEN}Optimize-Volume${NC}; SSD re-trim, no disk-space claim)"
        "9|Open Windows Update Settings|(${GREEN}ms-settings:windowsupdate${NC})"
        "10|Open Windows Disk Cleanup|(${GREEN}cleanmgr${NC}; review and choose what Windows may remove)"
        "11|Upgrade Installed Apps with winget|(${GREEN}winget upgrade --all${NC}; maintenance, not cleanup)"
        "12|Check Drive Space Statistics|(${GREEN}Get_All_Drive_Space.sh${NC})"
        "13|Monitor System Processes and Bash Commands|(${GREEN}MP_Monitor_Bash.sh${NC}, new terminal tab)"
        "0|Return to Main Menu|(or Esc / q)"
    )
    run_interactive_submenu "WINDOWS 10/11 CLEANUP MENU" "$m_hdr" m_opts 0
    case "$REPLY" in
        1) mp_confirm_destructive "This clears MP Mix Manager caches, the error log and diagnostic/history logs. Theme, settings, playlists, music and archives are kept." || { press_enter; continue; }
           mp_do_windows_mp_clean; press_enter ;;
        2) mp_do_windows_temp_clean; press_enter ;;
        3) mp_do_windows_wer_clean; press_enter ;;
        4) mp_do_windows_thumbnail_clean; press_enter ;;
        5) mp_do_windows_crash_dump_clean; press_enter ;;
        6) mp_confirm_destructive "This empties the Recycle Bin for the Windows system drive. Files in it cannot be restored afterwards." || { press_enter; continue; }
           mp_do_windows_recycle_bin; press_enter ;;
        7) mp_confirm_destructive "The complete suite removes allow-listed caches, stale temp files, WER history, crash dumps and MP logs, then trims the system drive. The Recycle Bin is left alone." || { press_enter; continue; }
           mp_do_windows_cleanup_suite; press_enter ;;
        8) echo -e "\n${BOLD}${YELLOW}=== OPTIMIZE / TRIM SYSTEM DRIVE ===${NC}\n"; _mp_win_optimize_volume; echo -e "\n${DIM}TRIM returns unused blocks to the SSD; it does not change free-space figures.${NC}"; press_enter ;;
        9) echo -e "\n${BOLD}${YELLOW}Opening Windows Update Settings...${NC}\n"; cmd.exe /c "start ms-settings:windowsupdate" 2>/dev/null || powershell.exe -NoProfile -Command "Start-Process 'ms-settings:windowsupdate'" 2>/dev/null || true; echo -e "${GREEN}✓ Windows Update settings opened.${NC}"; press_enter ;;
        10) echo -e "\n${BOLD}${YELLOW}Opening Windows Disk Cleanup...${NC}\n"; _mp_win_open_disk_cleanup; press_enter ;;
        11) echo -e "\n${BOLD}${YELLOW}Upgrading installed applications via winget...${NC}\n"; cmd.exe /c "winget upgrade --all" 2>/dev/null || echo -e "${RED}winget not found.${NC}"; press_enter ;;
        12) local drive_sh="$SCRIPT_DIR/scripts/Get_All_Drive_Space.sh"; [ ! -f "$drive_sh" ] && drive_sh="$SCRIPT_DIR/scripts/Get_All_Drive_Space.sh"; if [ -f "$drive_sh" ]; then echo ""; bash "$drive_sh"; else echo -e "\n${RED}Drive space script not found: $drive_sh${NC}"; fi; echo ""; press_enter ;;
        13|m|monitor|mp-monitor) manage_process_and_bash_monitor ;;
        0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
        *) echo -e "\n${RED}Invalid choice!${NC}"; sleep 1.2 ;;
    esac
done
}

manage_system_maintenance() {
# Windows 10/11 is not the Linux package-manager page. Hand off before the
# generic menu is built, so a Windows user always lands in the allow-listed
# Windows cleanup menu and can never trigger an APT/DNF/Flatpak branch.
if [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; then
    manage_windows_maintenance
    return 0
fi
while true; do
    local m_hdr=""
    if [ "$OS_TYPE" = "macos" ]; then
        local brew_count="N/A" brew_formulae="N/A"
        if command -v brew &>/dev/null; then brew_count=$(brew list --cask 2>/dev/null | wc -l | tr -d ' '); brew_formulae=$(brew list --formula 2>/dev/null | wc -l | tr -d ' '); m_hdr+="  Homebrew Packages Installed: ${CYAN}${brew_formulae} formulae, ${brew_count} casks${NC}\n"; fi
        m_hdr+="  macOS Version:               ${GREEN}$(sw_vers -productVersion 2>/dev/null || uname -r)${NC}\n"
    local -a m_opts=(
        "1|Check Drive Space Statistics (${GREEN}Get_All_Drive_Space.sh${NC}) [Mounted & Unmounted]|"
        "2|Open macOS Software Update Window (${GREEN}System Settings / Software Update${NC})|"
        "3|Clean Homebrew Caches & Old Packages (${GREEN}brew cleanup -s && brew autoremove${NC})|"
        "4|Full Homebrew Package Upgrade (${GREEN}brew update && brew upgrade${NC})|"
        "5|Purge Inactive System RAM Memory (${GREEN}sudo purge${NC})|"
        "6|Clear User Caches & Temporary Files (${GREEN}rm -rf ~/Library/Caches/*${NC})|"
        "7|${BOLD}${YELLOW}Run Complete macOS Maintenance Suite${NC}|"
        "8|Monitor System Processes and Bash Commands with System Info ${GREEN}(MP_Monitor_Bash.sh, new Terminal tab)${NC}|"
        "0|Return to Main Menu|(or Esc / q)"
    )
        run_interactive_submenu "macOS SYSTEM MAINTENANCE & CLEANUP" "$m_hdr" m_opts 0
        m_choice="$REPLY"
case "$m_choice" in 1) local drive_sh="$SCRIPT_DIR/scripts/Get_All_Drive_Space.sh"; [ ! -f "$drive_sh" ] && drive_sh="$SCRIPT_DIR/scripts/Get_All_Drive_Space.sh"; if [ -f "$drive_sh" ]; then echo ""; bash "$drive_sh"; else echo -e "\n${RED}Drive space script not found: $drive_sh${NC}"; fi; echo ""; press_enter ;; 2) echo -e "\n${BOLD}${YELLOW}Opening macOS Software Update Window in System Settings...${NC}\n"; open "x-apple.systempreferences:com.apple.preferences.softwareupdate" 2>/dev/null || open /System/Library/PreferencePanes/SoftwareUpdate.prefPane 2>/dev/null || true; echo -e "${GREEN}✓ macOS Software Update settings opened.${NC}"; press_enter ;; 3) echo -e "\n${BOLD}${YELLOW}Cleaning Homebrew...${NC}\n"; brew cleanup -s && brew autoremove; press_enter; ;; 4) echo -e "\n${BOLD}${YELLOW}Updating Homebrew & packages...${NC}\n"; brew update && brew upgrade; press_enter ;; 5) echo -e "\n${BOLD}${YELLOW}Purging inactive memory...${NC}\n"; sudo purge 2>/dev/null || purge 2>/dev/null || echo "Purge completed."; press_enter; ;; 6) mp_confirm_destructive "This deletes every file in ~/Library/Caches." || { press_enter; continue; }; echo -e "\n${BOLD}${YELLOW}Clearing user caches...${NC}\n"; rm -rf ~/Library/Caches/* 2>/dev/null || true
echo -e "${GREEN}✓ User caches cleared.${NC}"; press_enter; ;; 7) mp_confirm_destructive "The full cleanup suite wipes ~/Library/Caches and runs sudo purge." || { press_enter; continue; }; echo -e "\n${BOLD}${GREEN}=== RUNNING COMPLETE macOS CLEANUP SUITE ===${NC}\n\n${BOLD}${BLUE}[1/4] Opening Software Update window...${NC}"; open "x-apple.systempreferences:com.apple.preferences.softwareupdate" 2>/dev/null || open /System/Library/PreferencePanes/SoftwareUpdate.prefPane 2>/dev/null || true; echo -e "${BOLD}${BLUE}[2/4] Cleaning Homebrew caches...${NC}"; command -v brew &>/dev/null && brew cleanup -s && brew autoremove; echo -e "${BOLD}${BLUE}[3/4] Clearing user caches...${NC}"; rm -rf ~/Library/Caches/* 2>/dev/null || true; echo -e "${BOLD}${BLUE}[4/4] Purging inactive RAM...${NC}"; sudo purge 2>/dev/null || true; echo -e "${GREEN}✓ Cleanup suite finished!${NC}"; press_enter; ;; 8|m|monitor|mp-monitor) manage_process_and_bash_monitor ;; 9|0|[qQ]|[eE][xX][iI][tT]|ESC) return 0; ;; *) echo -e "\n${RED}Invalid choice!${NC}"; sleep 1.2; ;; esac
    elif [ "$OS_TYPE" = "freebsd" ]; then
        local pkg_count="N/A"
        if command -v pkg &>/dev/null; then pkg_count=$(pkg info 2>/dev/null | wc -l | tr -d ' '); fi
        m_hdr="  FreeBSD Version:             ${GREEN}$(uname -r) ($(uname -m))${NC}\n  Packages Installed (pkg):    ${CYAN}${pkg_count}${NC}\n"
    local -a m_opts=(
        "1|Check Drive Space Statistics (${GREEN}Get_All_Drive_Space.sh${NC}) [Mounted & Unmounted]|"
        "2|Clean Package Caches & Old Deps (${GREEN}pkg clean -a && pkg autoremove${NC})|"
        "3|Full FreeBSD Package Upgrade (${GREEN}pkg upgrade${NC})|"
        "4|Audit Installed Packages for Vulnerabilities (${GREEN}pkg audit -F${NC})|"
        "5|Clear User Caches & /tmp (${GREEN}rm -rf ~/.cache/* /tmp/*${NC})|"
        "6|${BOLD}${YELLOW}Run Complete FreeBSD Maintenance Suite${NC}|"
        "7|Monitor System Processes and Bash Commands with System Info ${GREEN}(MP_Monitor_Bash.sh, new Terminal tab)${NC}|"
        "0|Return to Main Menu|(or Esc / q)"
    )
        run_interactive_submenu "FreeBSD SYSTEM MAINTENANCE & CLEANUP" "$m_hdr" m_opts 0
        m_choice="$REPLY"
case "$m_choice" in 1) local drive_sh="$SCRIPT_DIR/scripts/Get_All_Drive_Space.sh"; [ ! -f "$drive_sh" ] && drive_sh="$SCRIPT_DIR/scripts/Get_All_Drive_Space.sh"; if [ -f "$drive_sh" ]; then echo ""; bash "$drive_sh"; else echo -e "\n${RED}Drive space script not found: $drive_sh${NC}"; fi; echo ""; press_enter; ;; 2) echo -e "\n${BOLD}${YELLOW}Cleaning pkg caches...${NC}\n"; sudo pkg clean -a -y && sudo pkg autoremove -y || pkg clean -a -y
press_enter ;; 3) echo -e "\n${BOLD}${YELLOW}Upgrading FreeBSD packages...${NC}\n"; sudo pkg upgrade || pkg upgrade; press_enter; ;; 4) echo -e "\n${BOLD}${YELLOW}Auditing FreeBSD packages...${NC}\n"; pkg audit -F; press_enter ;; 5) echo -e "\n${BOLD}${YELLOW}Clearing user cache and /tmp...${NC}\n"; rm -rf ~/.cache/* 2>/dev/null || true; echo -e "${GREEN}✓ User caches cleared.${NC}"; press_enter ;; 6) mp_confirm_destructive "This runs pkg clean -a, pkg autoremove and wipes ~/.cache." || { press_enter; continue; }; echo -e "\n${BOLD}${GREEN}=== RUNNING COMPLETE FreeBSD CLEANUP SUITE ===${NC}\n"; sudo pkg clean -a -y 2>/dev/null || true; sudo pkg autoremove -y 2>/dev/null || true; pkg audit -F 2>/dev/null || true; rm -rf ~/.cache/* 2>/dev/null || true; echo -e "${GREEN}✓ FreeBSD maintenance suite finished!${NC}"; press_enter; ;; 7|m|monitor|mp-monitor) manage_process_and_bash_monitor ;; 8|0|[qQ]|[eE][xX][iI][tT]|ESC) return 0; ;; *) echo -e "\n${RED}Invalid choice!${NC}"; sleep 1.2; ;; esac
    else
        local journal_usage
        journal_usage=$(journalctl --disk-usage 2>/dev/null | grep -o '[0-9.]*[KMGT]B*' || echo "N/A")
        m_hdr="  System Journal Log Usage:   ${CYAN}${journal_usage}${NC}\n"
        if command -v free &>/dev/null; then local ram_info; ram_info=$(free -h 2>/dev/null | awk '/^Mem:/ {print $3 "/" $2 " used, " $6 " cached, " $7 " avail"}'); [ -n "$ram_info" ] && m_hdr+="  System Memory (RAM):        ${CYAN}${ram_info}${NC}\n"; fi
        local distro_desc=""
        if [ -f /etc/os-release ]; then distro_desc=$(grep -E '^PRETTY_NAME=' /etc/os-release 2>/dev/null | cut -d= -f2 | tr -d '"'); fi
        [ -z "$distro_desc" ] && distro_desc="Linux ($(uname -r))"
        if command -v rpm-ostree &>/dev/null; then local ostree_status; ostree_status=$(rpm-ostree status 2>/dev/null | grep -E '^\*? State:' | head -n 1 | awk '{print $2}' || echo "idle"); [ -z "$ostree_status" ] && ostree_status="idle"; m_hdr+="  Operating System:           ${GREEN}${distro_desc}${NC} (rpm-ostree: ${ostree_status})\n"; else m_hdr+="  Operating System:           ${GREEN}${distro_desc}${NC}\n"; fi
        local clean_label="Clean System (Package Caches, Unused Runtimes)"
        local update_label="Full System & Package Update"
        if command -v ujust &>/dev/null; then
            clean_label="Clean System (${GREEN}ujust clean-system${NC}) [Podman, Flatpak, ostree, Brew]"; update_label="Full System & Package Update (${GREEN}ujust update${NC}) [OS, Flatpaks, Brew]"
        elif command -v dnf5 &>/dev/null; then
            clean_label="Clean System (${GREEN}sudo dnf5 clean all && autoremove${NC}) [DNF caches, Flatpaks]"; update_label="Full System & Package Update (${GREEN}sudo dnf5 upgrade --refresh${NC}) [Fedora packages, Flatpaks]"
        elif command -v dnf &>/dev/null; then
            clean_label="Clean System (${GREEN}sudo dnf clean all && autoremove${NC}) [DNF caches, Flatpaks]"; update_label="Full System & Package Update (${GREEN}sudo dnf upgrade --refresh${NC}) [Fedora / RHEL packages, Flatpaks]"
        elif command -v rpm-ostree &>/dev/null; then
            clean_label="Clean System (${GREEN}rpm-ostree cleanup -m${NC}) [ostree, Flatpaks]"; update_label="Full System & Package Update (${GREEN}rpm-ostree upgrade${NC}) [Atomic OS, Flatpaks]"
        elif command -v apt-get &>/dev/null; then
            clean_label="Clean System (${GREEN}sudo apt autoremove && clean${NC}) [APT caches, Flatpaks]"; update_label="Full System & Package Update (${GREEN}sudo apt update && upgrade${NC}) [Debian/Ubuntu packages, Flatpaks]"
        elif command -v pacman &>/dev/null; then
            clean_label="Clean System (${GREEN}sudo pacman -Sc${NC}) [Pacman caches, Flatpaks]"; update_label="Full System & Package Update (${GREEN}sudo pacman -Syu${NC}) [Arch packages, Flatpaks]"
        elif command -v zypper &>/dev/null; then
            clean_label="Clean System (${GREEN}sudo zypper clean -a${NC}) [Zypper caches, Flatpaks]"; update_label="Full System & Package Update (${GREEN}sudo zypper refresh && update${NC}) [openSUSE packages]"
        fi
    local -a m_opts=(
        "1|Check Drive Space Statistics (${GREEN}Get_All_Drive_Space.sh${NC}) [Mounted & Unmounted]|"
        "2|${clean_label}|"
        "3|${update_label}|"
        "4|Vacuum Journals to 200MB (${GREEN}system + user${NC})|"
        "5|Optimize & Trim SSD Storage (${GREEN}sudo fstrim -av${NC})|"
        "6|Clear RAM Cache & Flush Swap (${GREEN}drop_caches + guarded swapoff${NC})|"
        "7|${BOLD}${YELLOW}Run Complete Cleanup Suite${NC} (measured: caches, runtimes, journals, trim)|"
        "8|Monitor System Processes and Bash Commands with System Info ${GREEN}(MP_Monitor_Bash.sh, new Terminal tab)${NC}|"
        "0|Return to Main Menu|(or Esc / q)"
    )
        run_interactive_submenu "SYSTEM MAINTENANCE & CLEANUP" "$m_hdr" m_opts 0
        m_choice="$REPLY"
case $m_choice in 1) local drive_sh="$SCRIPT_DIR/scripts/Get_All_Drive_Space.sh"; [ ! -f "$drive_sh" ] && drive_sh="$SCRIPT_DIR/scripts/Get_All_Drive_Space.sh"; if [ -f "$drive_sh" ]; then echo ""; bash "$drive_sh"; else
echo -e "\n${RED}Drive space script not found: $drive_sh${NC}"; fi; echo ""; press_enter; ;; 2) mp_confirm_destructive "System cleanup removes package caches, unused Flatpak runtimes and container images." || { press_enter; continue; }; mp_do_system_clean; press_enter; ;; 3) echo -e "\n${BOLD}${YELLOW}=== DOWNLOADING & APPLYING SYSTEM UPDATES ===${NC}\n"; local updated=0; if command -v ujust &>/dev/null; then echo -e "${BOLD}${CYAN}» Running ujust update (Bazzite / Universal Blue)...${NC}"; ujust update && updated=1; elif command -v rpm-ostree &>/dev/null; then echo -e "${BOLD}${CYAN}» Upgrading ostree deployment (rpm-ostree upgrade)...${NC}"; rpm-ostree upgrade && updated=1; elif command -v dnf5 &>/dev/null; then echo -e "${BOLD}${CYAN}» Updating Fedora packages (dnf5 upgrade)...${NC}"
sudo dnf5 upgrade --refresh -y && updated=1; elif command -v dnf &>/dev/null; then echo -e "${BOLD}${CYAN}» Updating Fedora / RHEL packages (dnf upgrade)...${NC}"; sudo dnf upgrade --refresh -y && updated=1; elif command -v apt-get &>/dev/null; then echo -e "${BOLD}${CYAN}» Updating APT packages (apt update && apt upgrade)...${NC}"; sudo apt-get update && sudo apt-get upgrade -y && updated=1; elif command -v pacman &>/dev/null; then echo -e "${BOLD}${CYAN}» Updating Pacman packages (pacman -Syu)...${NC}"; sudo pacman -Syu --noconfirm && updated=1; elif command -v zypper &>/dev/null; then echo -e "${BOLD}${CYAN}» Updating Zypper packages...${NC}"; sudo zypper refresh && sudo zypper update -y && updated=1; elif command -v apk &>/dev/null; then echo -e "${BOLD}${CYAN}» Updating Alpine packages (apk upgrade)...${NC}"; sudo apk update && sudo apk upgrade && updated=1; fi; if command -v flatpak &>/dev/null; then echo -e "\n${BOLD}${CYAN}» Updating Flatpak applications and runtimes...${NC}"; flatpak update -y && updated=1; fi; if command -v snap &>/dev/null; then echo -e "\n${BOLD}${CYAN}» Refreshing Snap packages...${NC}"; sudo snap refresh 2>/dev/null && updated=1; fi; if command -v brew &>/dev/null; then echo -e "\n${BOLD}${CYAN}» Updating Homebrew on Linux...${NC}"; brew update && brew upgrade && updated=1; fi; if [ "$updated" -eq 1 ]; then echo -e "\n${GREEN}[✓] System update completed successfully.${NC}"; else echo -e "\n${RED}No supported package manager found to update.${NC}"; fi; echo ""; press_enter; ;; 4) mp_do_journal_vacuum; press_enter; ;; 5) _mp_cleanup_begin; _mp_clean_fstrim; press_enter; ;; 6) echo -e "\n${BOLD}${YELLOW}=== CLEAR SYSTEM MEMORY (RAM CACHE) & SWAP ===${NC}\n"
if command -v free &>/dev/null; then echo -e "${BOLD}Memory status before cleanup:${NC}"; free -h; echo ""; fi
_mp_drop_caches
_mp_clean_swap
echo ""
if command -v free &>/dev/null; then echo -e "${BOLD}Memory status after cleanup:${NC}"; free -h; fi
echo ""; press_enter; ;; 7) mp_confirm_destructive "The complete suite prunes package caches, unused Flatpak runtimes, container images, journals and SSD trim." || { press_enter; continue; }; mp_do_cleanup_suite; press_enter; ;; 8|m|monitor|mp-monitor) manage_process_and_bash_monitor ;; 9|0|[qQ]|[eE][xX][iI][tT]|ESC) return 0; ;; *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1.5; ;; esac
    fi
done
}
launch_ai_session() {
local target_arg="$1"; local title="$2"; local agy_bin
if command -v agy &>/dev/null; then agy_bin="agy"; elif [ -x "$HOME/.local/bin/agy.bin" ]; then agy_bin="$HOME/.local/bin/agy.bin"; else agy_bin="agy"; fi; local run_cmd="\"$agy_bin\""; if [ -n "$target_arg" ]; then if [[ "$target_arg" =~ ^-- ]]; then run_cmd="\"$agy_bin\" $target_arg"; else run_cmd="\"$agy_bin\" --model \"$target_arg\""; fi; fi; if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then echo -e "\n${BOLD}${YELLOW}No GUI display detected; launching ${title} in current terminal...${NC}\n"; sleep 0.8; trap ':' INT; eval "$run_cmd"; trap 'exit_mix_manager' INT; press_enter; return 0; fi
local opts=("1|New Terminal Tab (Default)|keeps the Manager running in the background" "2|New Standalone Terminal Window|" "3|Current Terminal Window|(Returns to the Manager when the session ends)" "0|Cancel|(or Esc / q)")
run_interactive_submenu "SELECT LAUNCH TARGET FOR ${title}" "" opts 0
case "$REPLY" in
2) echo -e "\n${BOLD}${GREEN}Launching ${title} in a new window...${NC}\n"; local full_cmd="$run_cmd; echo ''; echo 'Session ended. Press [Enter] to close window...'; read -r"; if launch_in_terminal "$title" "$full_cmd" "window"; then echo -e "${GREEN}✓ ${title} launched in a new window.${NC}"; sleep 1.2; else echo -e "${YELLOW}No external terminal emulator found; launching in current window...${NC}"; sleep 0.5; trap ':' INT; eval "$run_cmd"; trap 'exit_mix_manager' INT; press_enter; return 0; fi ;;
3) echo -e "\n${BOLD}${YELLOW}Launching ${title} in current terminal (Type /exit or Ctrl+D twice to return)...${NC}\n"; sleep 0.8; trap ':' INT; eval "$run_cmd"; trap 'exit_mix_manager' INT; press_enter ;;
0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
*) echo -e "\n${BOLD}${GREEN}Launching ${title} in a new terminal tab...${NC}\n"; local full_cmd="$run_cmd; echo ''; echo 'Session ended. Press [Enter] to close tab...'; read -r"; if launch_in_terminal "$title" "$full_cmd" "tab"; then echo -e "${GREEN}✓ ${title} launched in a new terminal tab.${NC}"; sleep 1.2; else echo -e "${YELLOW}No external terminal emulator found; launching in current window...${NC}"; sleep 0.5; trap ':' INT; eval "$run_cmd"; trap 'exit_mix_manager' INT; press_enter; return 0; fi ;;
esac
}
manage_ai_models() {
local ai_opts=(
"SECTION|CLAUDE & GPT MODELS (Shared Partner Quota)|"
"1|Claude Sonnet 4.6 (Thinking)|[claude-sonnet-4-6]"
"2|Claude Opus 4.6 (Thinking)|[claude-opus-4-6-thinking]"
"3|GPT-OSS 120B (Medium)|[gpt-oss-120b-medium]"
"SECTION|GOOGLE GEMINI MODELS (High Volume Quota)|"
"4|Gemini 3.8 Flash (High)|[gemini-3.8-flash-high]"
"5|Gemini 3.1 Pro (High)|[gemini-3.1-pro-high]"
"SECTION|LOCAL OLLAMA & AI WEB INTERFACES|"
"6|Manage Ollama Server & Local Models|[ollama serve / chat / voice / status]"
"SECTION|SESSIONS & UTILITIES|"
"9|Launch Default Session|[agy]"
"10|Resume Most Recent Conversation|[agy --continue]"
"11|View All Available Models & Status|[agy models]"
"SEP|SEP|"
"0|Return to Previous Menu|(or Esc / q)"
)
local hdr="  Account:   ${CYAN}mathewkjohn2026@gmail.com${NC}\n  Workspace: ${GREEN}${PWD}${NC}\n"
while true; do
run_interactive_submenu "AI ASSISTANT & MODEL LAUNCHER (AGY)" "$hdr" ai_opts 0
case "$REPLY" in
1) launch_ai_session "claude-sonnet-4-6" "Claude Sonnet" ;;
2) launch_ai_session "claude-opus-4-6-thinking" "Claude Opus" ;;
3) launch_ai_session "gpt-oss-120b-medium" "GPT-OSS 120B" ;;
4) launch_ai_session "gemini-3.8-flash-high" "Gemini 3.8 Flash" ;;
5) launch_ai_session "gemini-3.1-pro-high" "Gemini 3.1 Pro" ;;
6) manage_ollama ;;
9) launch_ai_session "" "Antigravity AI" ;;
10) echo -e "\n${BOLD}${YELLOW}Resuming most recent conversation...${NC}\n"; launch_ai_session "--continue" "Resume Session" ;;
11) echo -e "\n${BOLD}${BLUE}=== AVAILABLE MODELS IN AGY ===${NC}\n"; if command -v agy &>/dev/null; then agy models; elif [ -x "$HOME/.local/bin/agy.bin" ]; then "$HOME/.local/bin/agy.bin" models; fi; echo ""; press_enter ;;
0|12|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
*) echo -e "\n${RED}Invalid option!${NC}"; sleep 1.2 ;;
esac
done
}
burn_iso_to_usb() {
echo -e "\n${BOLD}${MAGENTA}==================================================${NC}\n${BOLD}${MAGENTA}          BURN ISO IMAGE TO USB DRIVE (DD)        ${NC}\n${BOLD}${MAGENTA}==================================================${NC}\n"; local iso_path=""; read -r -e -p "Enter full path to the ISO file: " iso_path; iso_path=$(echo "$iso_path" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//"); if [ -z "$iso_path" ]; then echo -e "${RED}Error: ISO file path cannot be empty!${NC}"; press_enter; return 1; fi; if [[ "$iso_path" == ~* ]]; then iso_path="${iso_path/#~/$HOME}"; fi; if [ ! -f "$iso_path" ]; then echo -e "${RED}Error: File not found at '$iso_path'!${NC}"; press_enter; return 1; fi; local iso_size; iso_size=$(ls -lh "$iso_path" 2>/dev/null | awk '{print $5}'); echo -e "${GREEN}✓ Found ISO:${NC} $iso_path (${CYAN}${iso_size}${NC})"; if [ "$OS_TYPE" = "macos" ]; then echo -e "\n${BOLD}Available External USB Drives (macOS diskutil):${NC}"; diskutil list external; echo ""; read -r -p "Enter target disk name (e.g. disk2 or /dev/disk2): " target_dev; target_dev=$(echo "$target_dev" | tr -d ' ' | sed 's|^/dev/||'); if [ -z "$target_dev" ]; then echo -e "${RED}Error: Target disk cannot be empty!${NC}"; press_enter; return 1; fi; local full_dev="/dev/$target_dev"; if ! diskutil info "$full_dev" &>/dev/null; then echo -e "${RED}Error: Disk '$full_dev' not found!${NC}"; press_enter; return 1; fi; if diskutil info "$full_dev" | grep -qi "Internal:[[:space:]]*Yes"; then echo -e "${BOLD}${RED}FATAL: $full_dev is reported as an INTERNAL drive! Aborting for safety.${NC}"; press_enter; return 1; fi; echo -e "\n${BOLD}${RED}!!!!!!!!!!!!!!!!!!!!!!!!!! WARNING !!!!!!!!!!!!!!!!!!!!!!!!!!${NC}\n${BOLD}${RED}ALL EXISTING DATA ON $full_dev WILL BE PERMANENTLY ERASED!${NC}\n${BOLD}${RED}Source: $iso_path (${iso_size})${NC}\n${BOLD}${RED}Target: $full_dev${NC}\n${BOLD}${RED}!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!${NC}\n"; read -r -p "Type 'YES' (in capitals) to confirm writing to $full_dev: " confirm_burn; if [ "$confirm_burn" != "YES" ]; then echo -e "\n${YELLOW}Operation canceled. No changes were made.${NC}"; press_enter; return 0; fi; echo -e "\n${CYAN}Unmounting $full_dev...${NC}"; diskutil unmountDisk "$full_dev"; local r_dev="/dev/r${target_dev}"; echo -e "\n${BOLD}${GREEN}Executing dd (writing ISO to $r_dev)...${NC}\n"; sudo dd if="$iso_path" of="$r_dev" bs=4m status=progress; local dd_status=$?; if [ $dd_status -eq 0 ]; then echo -e "\n${BOLD}${GREEN}✓ Successfully wrote ISO to $r_dev!${NC}\n${CYAN}Disk ejected. USB drive is ready to boot.${NC}"; diskutil eject "$full_dev" 2>/dev/null || true; else echo -e "\n${BOLD}${RED}✗ Error occurred during dd write (exit code: $dd_status)!${NC}"; fi; press_enter; return $dd_status; elif [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; then
echo -e "\n${BOLD}Available Disks (Windows PowerShell):${NC}"; powershell.exe -NoProfile -Command "Get-Disk | Select-Object Number, FriendlyName, BusType, @{Name='Size_GB';Expression={[math]::Round(\$_.Size / 1GB, 2)}} | Format-Table -AutoSize" 2>/dev/null; echo -e "\n${YELLOW}Note: Direct block-level raw writing to physical drives on Windows requires elevated privileges.${NC}\n${CYAN}For Windows 10/11, it is highly recommended to use:${NC}\n  • ${BOLD}Rufus${NC} (https://rufus.ie) - Best for bootable USB creation\n  • ${BOLD}BalenaEtcher${NC} (https://etcher.balena.io) - Easy cross-platform image flasher"; echo ""; read -r -p "Press [Enter] to open Rufus download page or 'q' to return: " w_burn_opt; if [ "$w_burn_opt" != "q" ] && [ "$w_burn_opt" != "Q" ]; then open_path "https://rufus.ie"; fi; return 0; fi; echo -e "\n${BOLD}Available USB Removable Devices:${NC}"; lsblk -d -o NAME,MODEL,SIZE,TRAN,VENDOR,TYPE | grep -E "usb|NAME"; echo ""; local target_dev=""; read -r -p "Enter target device name (e.g. sdf or /dev/sdf): " target_dev; target_dev=$(echo "$target_dev" | tr -d ' ' | sed 's|^/dev/||'); if [ -z "$target_dev" ]; then echo -e "${RED}Error: Target device cannot be empty!${NC}"; press_enter; return 1; fi; local full_dev="/dev/$target_dev"; if [ ! -b "$full_dev" ]; then echo -e "${RED}Error: Block device '$full_dev' does not exist!${NC}"; press_enter; return 1; fi; local dev_type; dev_type=$(lsblk -no TYPE "$full_dev" 2>/dev/null | head -n 1); if [ "$dev_type" != "disk" ]; then echo -e "${RED}Error: '$full_dev' is a $dev_type, not a whole disk (e.g. specify 'sdf', not 'sdf1')!${NC}"; press_enter; return 1; fi; local mounts; mounts=$(lsblk -no MOUNTPOINTS "$full_dev" 2>/dev/null | tr '\n' ' '); if echo "$mounts" | grep -qE '(^|[[:space:]])/(sysroot|boot|var|etc|home|var/home)?([[:space:]]|$)'; then echo -e "${BOLD}${RED}FATAL: $full_dev contains active operating system mounts! Aborting.${NC}"; press_enter; return 1; fi; local tran; tran=$(lsblk -no TRAN "$full_dev" 2>/dev/null | head -n 1); if [ "$tran" != "usb" ]; then echo -e "${BOLD}${YELLOW}WARNING: Device $full_dev transport is '$tran' (not USB)!${NC}"; fi; echo -e "\n${BOLD}${BLUE}Target Drive Details:${NC}"; lsblk -o NAME,MODEL,SIZE,LABEL,FSTYPE,MOUNTPOINTS "$full_dev"; echo ""; echo -e "${BOLD}${RED}!!!!!!!!!!!!!!!!!!!!!!!!!! WARNING !!!!!!!!!!!!!!!!!!!!!!!!!!${NC}\n${BOLD}${RED}ALL EXISTING DATA ON $full_dev WILL BE PERMANENTLY ERASED!${NC}\n${BOLD}${RED}Source: $iso_path (${iso_size})${NC}\n${BOLD}${RED}Target: $full_dev${NC}\n${BOLD}${RED}!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!${NC}\n"; read -r -p "Type 'YES' (in capitals) to confirm writing to $full_dev: " confirm_burn; if [ "$confirm_burn" != "YES" ]; then echo -e "\n${YELLOW}Operation canceled. No changes were made.${NC}"; press_enter; return 0; fi; echo -e "\n${CYAN}Unmounting any active partitions on $full_dev...${NC}"; local part_names; part_names=$(lsblk -lno NAME "$full_dev" 2>/dev/null | tail -n +2); for part in $part_names; do if grep -qs "/dev/$part" /proc/mounts; then echo -e "  Unmounting /dev/$part..."; udisksctl unmount -b "/dev/$part" 2>/dev/null || sudo umount "/dev/$part" 2>/dev/null || true; fi; done; echo -e "\n${BOLD}${GREEN}Executing dd (writing ISO to $full_dev)...${NC}\n"; sudo dd if="$iso_path" of="$full_dev" bs=4M status=progress oflag=sync; local dd_status=$?; if [ $dd_status -eq 0 ]; then sync; echo -e "\n${BOLD}${GREEN}✓ Successfully wrote ISO to $full_dev!${NC}\n${CYAN}Disk synced. The USB drive is now ready to boot.${NC}"; else echo -e "\n${BOLD}${RED}✗ Error occurred during dd write (exit code: $dd_status)!${NC}"; fi; press_enter; return $dd_status
}
is_app_installed() {
local bin_name="$1"; local flatpak_id="$2"; local mac_app_name="$3"; local win_exe_name="$4"; if [ -n "$bin_name" ] && command -v "$bin_name" &>/dev/null; then return 0; fi; if [ "$OS_TYPE" = "macos" ] && [ -n "$mac_app_name" ]; then if [ -d "/Applications/${mac_app_name}.app" ] || [ -d "$HOME/Applications/${mac_app_name}.app" ] || osascript -e "id of application \"$mac_app_name\"" &>/dev/null; then return 0; fi; fi; if { [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; } && [ -n "$win_exe_name" ]; then if [ -f "/c/Program Files/${win_exe_name}" ] || [ -f "/c/Program Files (x86)/${win_exe_name}" ] || [ -f "$LOCALAPPDATA/${win_exe_name}" ]; then return 0; fi; if command -v cmd.exe &>/dev/null; then if [ -n "$bin_name" ] && cmd.exe /c "where $bin_name" &>/dev/null; then return 0; fi; fi; fi; if [ -n "$flatpak_id" ] && command -v flatpak &>/dev/null; then if flatpak info "$flatpak_id" &>/dev/null; then return 0; fi; fi; return 1
}
launch_gui_app() {
local app_name="$1"; local bin_name="$2"; local flatpak_id="$3"; local mac_app_name="$4"; local brew_cask="$5"; local win_exe_name="$6"; local winget_id="$7"; echo -e "\n${BOLD}${YELLOW}Launching ${app_name}...${NC}\n"; if [ -n "$bin_name" ] && command -v "$bin_name" &>/dev/null; then nohup "$bin_name" &>/dev/null &
echo -e "${GREEN}✓ ${app_name} launched successfully.${NC}"; sleep 1.2; return 0; fi; if [ "$OS_TYPE" = "macos" ]; then if [ -n "$mac_app_name" ]; then if osascript -e "id of application \"$mac_app_name\"" &>/dev/null || [ -d "/Applications/${mac_app_name}.app" ] || [ -d "$HOME/Applications/${mac_app_name}.app" ]; then open -a "$mac_app_name" &>/dev/null &
echo -e "${GREEN}✓ ${app_name} launched (macOS App).${NC}"; sleep 1.2; return 0; fi; fi; if [ -n "$brew_cask" ] && command -v brew &>/dev/null; then echo -e "${YELLOW}${app_name} is not installed.${NC}"; read -r -p "Install ${app_name} via Homebrew now? [y/N]: " mac_inst; if [[ "$mac_inst" =~ ^[Yy]$ ]]; then echo -e "${CYAN}Running: brew install --cask ${brew_cask}...${NC}"; if brew install --cask "$brew_cask"; then open -a "$mac_app_name" &>/dev/null &
echo -e "${GREEN}✓ ${app_name} installed and launched!${NC}"; sleep 1.2; return 0; else echo -e "${RED}Error: Homebrew installation failed.${NC}"; press_enter; return 1; fi; fi; fi; echo -e "${RED}Error: ${app_name} is not installed!${NC}"; press_enter; return 1; fi; if [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; then if [ -n "$win_exe_name" ]; then local win_paths=("/c/Program Files/${win_exe_name}" "/c/Program Files (x86)/${win_exe_name}" "$LOCALAPPDATA/${win_exe_name}"); for p in "${win_paths[@]}"; do if [ -f "$p" ]; then if command -v cygpath &>/dev/null; then cmd.exe /c start "" "$(cygpath -w "$p")" &>/dev/null &
else cmd.exe /c start "" "$p" &>/dev/null &
fi; echo -e "${GREEN}✓ ${app_name} launched (Windows).${NC}"; sleep 1.2; return 0; fi; done; fi; if [ -n "$bin_name" ] && command -v cmd.exe &>/dev/null; then if cmd.exe /c "where $bin_name" &>/dev/null; then cmd.exe /c start "" "$bin_name" &>/dev/null &
echo -e "${GREEN}✓ ${app_name} launched (Windows).${NC}"; sleep 1.2; return 0; fi; fi; if [ -n "$winget_id" ] && command -v winget.exe &>/dev/null; then echo -e "${YELLOW}${app_name} is not installed.${NC}"; read -r -p "Install ${app_name} via winget now? [y/N]: " win_inst; if [[ "$win_inst" =~ ^[Yy]$ ]]; then echo -e "${CYAN}Running: winget install ${winget_id}...${NC}"; winget.exe install --id "$winget_id" -e --accept-source-agreements --accept-package-agreements; echo -e "${GREEN}✓ Installation finished. Please re-run to launch.${NC}"; press_enter; return 0; fi; fi; echo -e "${RED}Error: ${app_name} is not installed!${NC}"; press_enter; return 1; fi; if [ -n "$flatpak_id" ] && command -v flatpak &>/dev/null; then if flatpak info "$flatpak_id" &>/dev/null; then nohup flatpak run "$flatpak_id" &>/dev/null &
echo -e "${GREEN}✓ ${app_name} launched (Flatpak).${NC}"; sleep 1.2; return 0; fi; echo -e "${YELLOW}${app_name} is not installed on this system.${NC}"; read -r -p "Would you like to install ${app_name} via Flatpak now? [y/N]: " do_install; if [[ "$do_install" =~ ^[Yy]$ ]]; then echo -e "${CYAN}Installing ${flatpak_id} from Flathub...${NC}"; if flatpak install -y --user flathub "$flatpak_id"; then nohup flatpak run "$flatpak_id" &>/dev/null &
echo -e "${GREEN}✓ ${app_name} installed and launched!${NC}"; sleep 1.2; return 0; fi; fi; fi; echo -e "${RED}Error: ${app_name} is not installed!${NC}"; press_enter; return 1
}
launch_audacity() {
launch_gui_app "Audacity" "audacity" "org.audacityteam.Audacity" "Audacity" "audacity" "Audacity/Audacity.exe" "Audacity.Audacity"
}
launch_or_install_picard() {
launch_gui_app "MusicBrainz Picard" "picard" "org.musicbrainz.Picard" "MusicBrainz Picard" "musicbrainz-picard" "MusicBrainz Picard/picard.exe" "MusicBrainz.Picard"
}
launch_vlc() {
launch_gui_app "VLC Media Player" "vlc" "org.videolan.VLC" "VLC" "vlc" "VideoLAN/VLC/vlc.exe" "VideoLAN.VLC"
}
launch_haruna() {
launch_gui_app "Haruna Media Player" "haruna" "org.kde.haruna" "IINA" "iina" "mpv/mpv.exe" ""
}
launch_kodi() {
launch_gui_app "Kodi" "kodi" "tv.kodi.Kodi" "Kodi" "kodi" "Kodi/kodi.exe" "XBMCFoundation.Kodi"
}
launch_audacious() {
launch_gui_app "Audacious Audio Player" "audacious" "org.atheme.audacious" "Audacious" "audacious" "Audacious/bin/audacious.exe" "Audacious.Audacious"
}
launch_strawberry() {
launch_gui_app "Strawberry Music Player" "strawberry" "org.strawberrymusicplayer.strawberry" "Strawberry" "strawberry" "Strawberry Music Player/strawberry.exe" "JonasKvinge.Strawberry"
}
launch_gimp() {
launch_gui_app "GIMP Image Editor" "gimp" "org.gimp.GIMP" "GIMP" "gimp" "GIMP 2/bin/gimp-2.10.exe" "GIMP.GIMP"
}
launch_electricsheep() {
if [ -x "$HOME/.local/share/electricsheep/electricsheep.AppImage" ]; then nohup "$HOME/.local/share/electricsheep/electricsheep.AppImage" &>/dev/null &
echo -e "${GREEN}✓ Electric Sheep launched (AppImage).${NC}"; sleep 1.2; return 0; fi; launch_gui_app "Electric Sheep" "electricsheep" "" "Electric Sheep" "" "ElectricSheep/electricsheep.exe" ""
}
launch_gpu_screen_recorder() {
if mp_tty_skip_desktop "GPU Screen Recorder"; then return 0; fi
echo -e "\n${BOLD}${YELLOW}Launching GPU Screen Recorder in a new window...${NC}\n"; if [ "$OS_TYPE" != "linux" ]; then echo -e "${RED}GPU Screen Recorder is available on Linux only.${NC}"; return 1; fi; if command -v gpu-screen-recorder-gtk &>/dev/null; then nohup gpu-screen-recorder-gtk &>/dev/null &
disown 2>/dev/null || true; echo -e "${GREEN}✓ GPU Screen Recorder launched in a new window.${NC}"; return 0; fi; if command -v flatpak &>/dev/null && flatpak info com.dec05eba.gpu_screen_recorder &>/dev/null; then nohup flatpak run --command=gpu-screen-recorder-gtk com.dec05eba.gpu_screen_recorder &>/dev/null &
disown 2>/dev/null || true; echo -e "${GREEN}✓ GPU Screen Recorder launched in a new window.${NC}"; return 0; fi; if command -v gtk-launch &>/dev/null && gtk-launch com.dec05eba.gpu_screen_recorder &>/dev/null; then echo -e "${GREEN}✓ GPU Screen Recorder launched in a new window.${NC}"; return 0; fi; echo -e "${RED}Error: GPU Screen Recorder is not installed.${NC}\n${YELLOW}Install it on Linux with: flatpak install flathub com.dec05eba.gpu_screen_recorder${NC}"; return 1
}
launch_or_install_flatpak_app() {
local app_id="$1"; local bin_name="$2"; local app_name="$3"; local mac_app_name="${4:-$app_name}"; local brew_cask="${5:-$bin_name}"; local win_exe="${6:-$bin_name.exe}"; local winget_id="${7:-}"; launch_gui_app "$app_name" "$bin_name" "$app_id" "$mac_app_name" "$brew_cask" "$win_exe" "$winget_id"
}
launch_logic_pro() {
local file="${1:-}"; if [ "$OS_TYPE" != "macos" ]; then echo -e "\n${BOLD}${RED}⚠️  Apple Logic Pro is exclusively available on macOS.${NC}\n${YELLOW}To work with audio projects on Linux/Windows, REAPER or Audacity is recommended.${NC}"; press_enter; return 1; fi; echo -e "\n${BOLD}${YELLOW}Launching Apple Logic Pro...${NC}\n"; if [ -n "$file" ] && [ -f "$file" ]; then if open -a "Logic Pro" "$file" 2>/dev/null || open -a "Logic Pro X" "$file" 2>/dev/null; then echo -e "${GREEN}✓ Opened '$(basename "$file")' in Apple Logic Pro.${NC}"; sleep 1.2; return 0; fi; else if open -a "Logic Pro" 2>/dev/null || open -a "Logic Pro X" 2>/dev/null; then echo -e "${GREEN}✓ Apple Logic Pro launched.${NC}"; sleep 1.2; return 0; fi; fi; echo -e "${RED}Error: Apple Logic Pro was not found in /Applications.${NC}"; press_enter; return 1
}
launch_garageband() {
local file="${1:-}"; if [ "$OS_TYPE" != "macos" ]; then echo -e "\n${BOLD}${RED}⚠️  Apple GarageBand is exclusively available on macOS.${NC}"; press_enter; return 1; fi; echo -e "\n${BOLD}${YELLOW}Launching Apple GarageBand...${NC}\n"; if [ -n "$file" ] && [ -f "$file" ]; then if open -a "GarageBand" "$file" 2>/dev/null; then echo -e "${GREEN}✓ Opened '$(basename "$file")' in Apple GarageBand.${NC}"; sleep 1.2; return 0; fi; else if open -a "GarageBand" 2>/dev/null; then echo -e "${GREEN}✓ Apple GarageBand launched.${NC}"; sleep 1.2; return 0; fi; fi; echo -e "${RED}Error: Apple GarageBand was not found in /Applications.${NC}"; press_enter; return 1
}
launch_dj() {
if [ "$OS_TYPE" = "macos" ]; then echo -e "\n${BOLD}${YELLOW}Launching Native Instruments DJ Pro on macOS...${NC}\n"; if [ -d "/Applications/Native Instruments/DJ Pro 3/DJ.app" ] && open "/Applications/Native Instruments/DJ Pro 3/DJ.app" 2>/dev/null; then echo -e "${GREEN}✓ DJ Pro launched successfully.${NC}"; sleep 1.2; return 0; elif [ -d "/Applications/Native Instruments/DJ Pro 4/DJ.app" ] && open "/Applications/Native Instruments/DJ Pro 4/DJ.app" 2>/dev/null; then echo -e "${GREEN}✓ DJ Pro launched successfully.${NC}"; sleep 1.2; return 0; elif open -b "com.native-instruments.DJ" 2>/dev/null; then echo -e "${GREEN}✓ DJ Pro launched successfully.${NC}"; sleep 1.2; return 0; elif open -a "DJ Pro 4" 2>/dev/null || open -a "DJ Pro 3" 2>/dev/null || open -a "DJ" 2>/dev/null; then echo -e "${GREEN}✓ DJ Pro launched successfully.${NC}"; sleep 1.2; return 0; else echo -e "${RED}DJ Pro was not found in /Applications.${NC}"; press_enter; return 1; fi; elif [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; then echo -e "\n${BOLD}${YELLOW}Launching Native Instruments DJ Pro on Windows...${NC}\n"; local dj_paths=("/c/Program Files/Native Instruments/DJ Pro 4/DJ.exe" "/c/Program Files/Native Instruments/DJ Pro 3/DJ.exe" "/c/Program Files/Native Instruments/DJ 2/DJ.exe" "/c/Program Files (x86)/Native Instruments/DJ Pro 3/DJ.exe"); for p in "${dj_paths[@]}"; do if [ -f "$p" ]; then local win_p; win_p="$(cygpath -w "$p" 2>/dev/null || wslpath -w "$p" 2>/dev/null || echo "$p")"; cmd.exe /c start "" "$win_p" &>/dev/null &
echo -e "${GREEN}✓ DJ Pro launched successfully.${NC}"; sleep 1.2; return 0; fi; done; if command -v cmd.exe &>/dev/null && cmd.exe /c "where DJ.exe" &>/dev/null; then cmd.exe /c start "" "DJ.exe" &>/dev/null &
echo -e "${GREEN}✓ DJ Pro launched successfully.${NC}"; sleep 1.2; return 0; fi; echo -e "${RED}DJ Pro was not found in standard Program Files directories.${NC}"; press_enter; return 1; else echo -e "\n${BOLD}${RED}═══════════════════════════════════════════════════════════════════════════════${NC}\n${BOLD}${RED}            ⚠️  PLATFORM NOT SUPPORTED FOR DJ PRO ⚠️                      ${NC}\n${BOLD}${RED}═══════════════════════════════════════════════════════════════════════════════${NC}\n  • ${BOLD}Platform:${NC}           $(uname -s)\n  • ${BOLD}Status:${NC}             ${RED}Unsupported by Native Instruments${NC}\n  • ${BOLD}Compatibility:${NC}      Native Instruments DJ Pro is officially supported\n                          on ${BOLD}${GREEN}macOS${NC} and ${BOLD}${CYAN}Windows${NC} only.\n  • ${BOLD}Recommended Alternative:${NC}\n                          For Linux & FreeBSD DJing, ${BOLD}${GREEN}Mixxx${NC} is the industry standard\n                          open-source DJ platform (Flatpak: org.mixxx.Mixxx, pkg: mixxx).\n${BOLD}${RED}═══════════════════════════════════════════════════════════════════════════════${NC}\n"; press_enter; return 1; fi
}
get_dj_version_mac() {
if [ "$OS_TYPE" != "macos" ]; then echo ""; return 1; fi; local ver=""; if [ -x "/usr/libexec/PlistBuddy" ] && [ -f "/Applications/Native Instruments/DJ Pro 3/DJ.app/Contents/Info.plist" ]; then ver="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "/Applications/Native Instruments/DJ Pro 3/DJ.app/Contents/Info.plist" 2>/dev/null | awk '{print $1}')"; elif [ -x "/usr/libexec/PlistBuddy" ] && [ -f "/Applications/DJ Pro 3.app/Contents/Info.plist" ]; then ver="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "/Applications/DJ Pro 3.app/Contents/Info.plist" 2>/dev/null | awk '{print $1}')"; elif [ -x "/usr/libexec/PlistBuddy" ] && [ -f "/Applications/DJ.app/Contents/Info.plist" ]; then ver="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "/Applications/DJ.app/Contents/Info.plist" 2>/dev/null | awk '{print $1}')"; fi; if [ -z "$ver" ] && [ -d "$HOME/Documents/Native Instruments" ]; then ver="$(find "$HOME/Documents/Native Instruments" -maxdepth 1 -type d -name "DJ 3*" 2>/dev/null | sort -V | tail -n 1 | sed 's/.*DJ //')"; fi; echo "${ver:-3}"
}
resolve_dj_playlist_generator() {
    local gen_py="$SCRIPT_DIR/scripts/generate_dj_playlist_from_history.py"
    local gen_sh="$SCRIPT_DIR/scripts/generate_dj_playlist_from_history.sh"
    if [ -x "$gen_sh" ]; then
        printf '%s' "$gen_sh"
    elif [ -f "$gen_py" ]; then
        printf '%s' "$gen_py"
    elif [ -f "$SCRIPT_DIR/generate_dj_playlist_from_history.py" ]; then
        printf '%s' "$SCRIPT_DIR/generate_dj_playlist_from_history.py"
    else
        return 1
    fi
}
generate_dj_playlist_from_history() {
    local tool
    tool="$(resolve_dj_playlist_generator)" || {
        echo -e "\n${RED}Error: generate_dj_playlist_from_history.py was not found in scripts/!${NC}\n"
        press_enter
        return 1
    }
    if [[ "$tool" == *.sh ]]; then
        "$tool" "$@"
    else
        python3 "$tool" "$@"
    fi
}
launch_fl_studio() {
local file="${1:-}"; echo -e "\n${BOLD}${YELLOW}Launching Image-Line FL Studio (Fruity Loops)...${NC}\n"; if [ "$OS_TYPE" = "macos" ]; then local fl_mac_apps=("FL Studio 2024" "FL Studio 21" "FL Studio 20" "FL Studio"); for app in "${fl_mac_apps[@]}"; do if [ -d "/Applications/${app}.app" ] || [ -d "$HOME/Applications/${app}.app" ]; then if [ -n "$file" ] && [ -f "$file" ]; then open -a "$app" "$file" &>/dev/null &
echo -e "${GREEN}✓ Opened '$(basename "$file")' in ${app}.${NC}"; else open -a "$app" &>/dev/null &
echo -e "${GREEN}✓ ${app} launched on macOS.${NC}"; fi; sleep 1.2; return 0; fi; done; if [ -n "$file" ]; then open -a "FL Studio" "$file" 2>/dev/null && return 0; else open -a "FL Studio" 2>/dev/null && return 0; fi; echo -e "${RED}FL Studio was not found in /Applications.${NC}"; press_enter; return 1; elif [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; then local fl_win_paths=("/c/Program Files/Image-Line/FL Studio 2024/FL64.exe" "/c/Program Files/Image-Line/FL Studio 21/FL64.exe" "/c/Program Files/Image-Line/FL Studio 20/FL64.exe" "/c/Program Files (x86)/Image-Line/FL Studio 20/FL.exe"); local win_file=""; [ -n "$file" ] && [ -f "$file" ] && win_file="$(cygpath -w "$file" 2>/dev/null || wslpath -w "$file" 2>/dev/null || echo "$file")"; for p in "${fl_win_paths[@]}"; do if [ -f "$p" ]; then local win_p; win_p="$(cygpath -w "$p" 2>/dev/null || wslpath -w "$p" 2>/dev/null || echo "$p")"; if [ -n "$win_file" ]; then cmd.exe /c start "" "$win_p" "$win_file" &>/dev/null &
else cmd.exe /c start "" "$win_p" &>/dev/null &
fi; echo -e "${GREEN}✓ FL Studio launched on Windows.${NC}"; sleep 1.2; return 0; fi; done; if command -v cmd.exe &>/dev/null && cmd.exe /c "where FL64.exe" &>/dev/null; then if [ -n "$win_file" ]; then cmd.exe /c start "" "FL64.exe" "$win_file" &>/dev/null &
else cmd.exe /c start "" "FL64.exe" &>/dev/null &
fi; echo -e "${GREEN}✓ FL Studio launched on Windows.${NC}"; sleep 1.2; return 0; fi; echo -e "${RED}FL Studio was not found in Program Files or PATH on Windows.${NC}"; press_enter; return 1; else if command -v flstudio &>/dev/null; then nohup flstudio ${file:+"$file"} &>/dev/null &
echo -e "${GREEN}✓ FL Studio launched (native wrapper).${NC}"; sleep 1.2; return 0; elif command -v fl-studio &>/dev/null; then nohup fl-studio ${file:+"$file"} &>/dev/null &
echo -e "${GREEN}✓ FL Studio launched (native wrapper).${NC}"; sleep 1.2; return 0; fi; if command -v bottles-cli &>/dev/null; then if bottles-cli list bottles 2>/dev/null | grep -qi "fl.*studio"; then local b_name; b_name=$(bottles-cli list bottles 2>/dev/null | grep -i "fl.*studio" | head -n 1 | awk -F: '{print $1}' | tr -d ' '); nohup bottles-cli run -b "$b_name" -p "FL Studio" &>/dev/null &
echo -e "${GREEN}✓ FL Studio launched via Bottles bottle: $b_name.${NC}"; sleep 1.2; return 0; fi; elif command -v flatpak &>/dev/null && flatpak info com.usebottles.bottles &>/dev/null; then if flatpak run --command=bottles-cli com.usebottles.bottles list bottles 2>/dev/null | grep -qi "fl.*studio"; then flatpak run --command=bottles-cli com.usebottles.bottles run -b "FL Studio" -p "FL Studio" &>/dev/null &
echo -e "${GREEN}✓ FL Studio launched via Bottles Flatpak.${NC}"; sleep 1.2; return 0; fi; fi; local wine_fl_paths=("$HOME/.wine/drive_c/Program Files/Image-Line/FL Studio 2024/FL64.exe" "$HOME/.wine/drive_c/Program Files/Image-Line/FL Studio 21/FL64.exe" "$HOME/.wine/drive_c/Program Files/Image-Line/FL Studio 20/FL64.exe" "$HOME/.local/share/bottles/bottles/FL-Studio/drive_c/Program Files/Image-Line/FL Studio 21/FL64.exe" "$HOME/.var/app/com.usebottles.bottles/data/bottles/bottles/FL-Studio/drive_c/Program Files/Image-Line/FL Studio 21/FL64.exe"); for wp in "${wine_fl_paths[@]}"; do if [ -f "$wp" ] && command -v wine &>/dev/null; then nohup wine "$wp" ${file:+"$file"} &>/dev/null &
echo -e "${GREEN}✓ FL Studio launched via Wine.${NC}"; sleep 1.2; return 0; fi; done; echo -e "${YELLOW}FL Studio is not currently installed or detected on this system.${NC}\nFL Studio is supported on Linux through ${BOLD}Bottles${NC} or ${BOLD}Wine${NC}.\nOptions:\n  1. Install ${CYAN}Bottles${NC} (flatpak install flathub com.usebottles.bottles) and run FL Studio installer.\n  2. Or run: ${CYAN}wine \"FL_Studio_Installer.exe\"${NC}"; press_enter; return 1; fi
}
launch_winamp() {
local file="${1:-}"; if [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; then echo -e "\n${BOLD}${YELLOW}Launching Winamp on Windows...${NC}\n"; local win_file=""; [ -n "$file" ] && [ -f "$file" ] && win_file="$(cygpath -w "$file" 2>/dev/null || wslpath -w "$file" 2>/dev/null || echo "$file")"; local winamp_paths=("/c/Program Files (x86)/Winamp/winamp.exe" "/c/Program Files/Winamp/winamp.exe" "$LOCALAPPDATA/Programs/Winamp/winamp.exe"); for p in "${winamp_paths[@]}"; do if [ -f "$p" ]; then local win_p; win_p="$(cygpath -w "$p" 2>/dev/null || wslpath -w "$p" 2>/dev/null || echo "$p")"; if [ -n "$win_file" ]; then cmd.exe /c start "" "$win_p" "$win_file" &>/dev/null &
else cmd.exe /c start "" "$win_p" &>/dev/null &
fi; echo -e "${GREEN}✓ Winamp launched on Windows.${NC}"; sleep 1.2; return 0; fi; done; if command -v cmd.exe &>/dev/null && cmd.exe /c "where winamp.exe" &>/dev/null; then if [ -n "$win_file" ]; then cmd.exe /c start "" "winamp.exe" "$win_file" &>/dev/null &
else cmd.exe /c start "" "winamp.exe" &>/dev/null &
fi; echo -e "${GREEN}✓ Winamp launched on Windows.${NC}"; sleep 1.2; return 0; fi; echo -e "${RED}Winamp was not found on Windows.${NC}"; press_enter; return 1; else echo -e "\n${BOLD}${RED}⚠️  Winamp is a native Windows application.${NC}\n${YELLOW}On Linux & FreeBSD, retro Winamp skin support is available via cliamp retro terminal player or Audacious (audacious -k).${NC}"; press_enter; return 1; fi
}
launch_foobar2000() {
local file="${1:-}"; if [ "$OS_TYPE" = "macos" ]; then echo -e "\n${BOLD}${YELLOW}Launching foobar2000 on macOS...${NC}\n"; if [ -n "$file" ] && [ -f "$file" ]; then if open -a "foobar2000" "$file" 2>/dev/null; then echo -e "${GREEN}✓ Opened '$(basename "$file")' in foobar2000.${NC}"; sleep 1.2; return 0; fi; else if open -a "foobar2000" 2>/dev/null; then echo -e "${GREEN}✓ foobar2000 launched on macOS.${NC}"; sleep 1.2; return 0; fi; fi; echo -e "${RED}foobar2000 was not found in /Applications.${NC}\nInstall with Homebrew: ${CYAN}brew install --cask foobar2000${NC}"; press_enter; return 1; elif [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; then echo -e "\n${BOLD}${YELLOW}Launching foobar2000 on Windows...${NC}\n"; local win_file=""; [ -n "$file" ] && [ -f "$file" ] && win_file="$(cygpath -w "$file" 2>/dev/null || wslpath -w "$file" 2>/dev/null || echo "$file")"; local fb_paths=("/c/Program Files/foobar2000/foobar2000.exe" "/c/Program Files (x86)/foobar2000/foobar2000.exe" "$LOCALAPPDATA/Programs/foobar2000/foobar2000.exe"); for p in "${fb_paths[@]}"; do if [ -f "$p" ]; then local win_p; win_p="$(cygpath -w "$p" 2>/dev/null || wslpath -w "$p" 2>/dev/null || echo "$p")"; if [ -n "$win_file" ]; then cmd.exe /c start "" "$win_p" "$win_file" &>/dev/null &
else cmd.exe /c start "" "$win_p" &>/dev/null &
fi; echo -e "${GREEN}✓ foobar2000 launched on Windows.${NC}"; sleep 1.2; return 0; fi; done; if command -v cmd.exe &>/dev/null && cmd.exe /c "where foobar2000.exe" &>/dev/null; then if [ -n "$win_file" ]; then cmd.exe /c start "" "foobar2000.exe" "$win_file" &>/dev/null &
else cmd.exe /c start "" "foobar2000.exe" &>/dev/null &
fi; echo -e "${GREEN}✓ foobar2000 launched on Windows.${NC}"; sleep 1.2; return 0; fi; echo -e "${RED}foobar2000 was not found on Windows.${NC}\nInstall with winget: ${CYAN}winget install foobar2000.foobar2000${NC}"; press_enter; return 1; else echo -e "\n${YELLOW}foobar2000 is officially supported on macOS and Windows.${NC}\nOn Linux/FreeBSD, Strawberry Music Player, VLC, or cliamp is recommended."; press_enter; return 1; fi
}
launch_apple_music() {
local file="${1:-}"; if [ "$OS_TYPE" != "macos" ]; then echo -e "\n${BOLD}${RED}⚠️  Apple Music is exclusively available on macOS.${NC}"; press_enter; return 1; fi; echo -e "\n${BOLD}${YELLOW}Launching Apple Music...${NC}\n"; if [ -n "$file" ] && [ -f "$file" ]; then open -a "Music" "$file" &>/dev/null &
echo -e "${GREEN}✓ Opened '$(basename "$file")' in Apple Music.${NC}"; else open -a "Music" &>/dev/null &
echo -e "${GREEN}✓ Apple Music launched.${NC}"; fi; sleep 1.2; return 0
}
launch_apple_podcasts() {
if [ "$OS_TYPE" != "macos" ]; then echo -e "\n${BOLD}${RED}⚠️  Apple Podcasts is exclusively available on macOS.${NC}"; press_enter; return 1; fi; echo -e "\n${BOLD}${YELLOW}Launching Apple Podcasts...${NC}\n"; open -a "Podcasts" &>/dev/null &
echo -e "${GREEN}✓ Apple Podcasts launched.${NC}"; sleep 1.2; return 0
}
open_mix_in_daw() {
shopt -s nullglob nocaseglob
local wav_candidates=("${ARCHIVE_DIR}"/*.wav "${MIX_ARCHIVE_DIR:-$SCRIPT_DIR/MIX_ARCHIVE}/CONVERTED_WAV_FILES"/*.wav "${MIX_ARCHIVE_DIR:-$SCRIPT_DIR/MIX_ARCHIVE}"/*.wav "${OUTPUT_DIR}"/*.flac "$PWD"/*.flac)
shopt -u nullglob nocaseglob
local selected_file=""
local opts=("1|Search mix by keyword or episode number|(e.g. 033, 041, Who am I)" "2|Select from mixes currently in archive|(${#wav_candidates[@]} available)" "3|Enter custom audio file path manually|" "0|Cancel and return|(or Esc / q)")
run_interactive_submenu "OPEN MIX AUDIO FILE (WAV/FLAC) IN DAW" "  ${BOLD}${CYAN}Supported:${NC} REAPER, Apple Logic Pro, GarageBand, FL Studio, Audacity, Ardour, Bitwig Studio\n" opts 0
case "$REPLY" in
1) read -r -p "Enter search query: " query
    [ -z "$query" ] && return 0
    local matches=()
    for f in "${wav_candidates[@]}"; do if echo "$(basename "$f")" | grep -qi "$query"; then matches+=("$f"); fi; done
    if [ ${#matches[@]} -eq 0 ]; then echo -e "\n${RED}No mixes found matching '${query}'.${NC}"; press_enter; return 1; fi
    local m_opts=() i
    for i in "${!matches[@]}"; do m_opts+=("$((i + 1))|$(basename "${matches[$i]}")|"); done
    m_opts+=("0|Cancel|(or Esc / q)")
    run_interactive_submenu "MATCHING MIXES" "" m_opts 0
    local pick="$REPLY"
    if [[ "$pick" =~ ^[0-9]+$ ]] && [ "$pick" -ge 1 ] && [ "$pick" -le "${#matches[@]}" ]; then selected_file="${matches[$((pick - 1))]}"; else echo -e "${RED}Invalid selection.${NC}"; sleep 1; return 1; fi ;;
2) if [ ${#wav_candidates[@]} -eq 0 ]; then echo -e "\n${YELLOW}No audio files found in archive directories.${NC}"; press_enter; return 1; fi
    local w_opts=() i max_show=30
    for i in "${!wav_candidates[@]}"; do [ "$i" -ge "$max_show" ] && break; w_opts+=("$((i + 1))|$(basename "${wav_candidates[$i]}")|"); done
    w_opts+=("0|Cancel|(or Esc / q)")
    run_interactive_submenu "AVAILABLE MIXES IN ARCHIVE" "" w_opts 0
    local pick="$REPLY"
    if [[ "$pick" =~ ^[0-9]+$ ]] && [ "$pick" -ge 1 ] && [ "$pick" -le "${#wav_candidates[@]}" ]; then selected_file="${wav_candidates[$((pick - 1))]}"; else echo -e "${RED}Invalid selection.${NC}"; sleep 1; return 1; fi ;;
3) read -r -p "Enter absolute path to WAV or FLAC file: " selected_file
    if [ ! -f "$selected_file" ]; then echo -e "${RED}Error: File does not exist!${NC}"; press_enter; return 1; fi ;;
0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
*) echo -e "${RED}Invalid choice!${NC}"; sleep 1; return 1 ;;
esac
[ -z "$selected_file" ] && return 0
local daw_opts=(
    "1|Cockos REAPER DAW|(Cross-Platform: Linux, macOS, Windows, FreeBSD)"
    "2|Apple Logic Pro|(macOS Exclusive)"
    "3|Apple GarageBand|(macOS Exclusive)"
    "4|Image-Line FL Studio (Fruity Loops)|(macOS, Windows, Linux via Wine)"
    "5|Audacity Audio Editor|(Cross-Platform: Linux, macOS, Windows, FreeBSD)"
    "6|Ardour Digital Audio Workstation|"
    "7|Bitwig Studio|"
    "0|Cancel|(or Esc / q)"
)
run_interactive_submenu "SELECT TARGET DAW / AUDIO EDITOR" "  ${BOLD}Selected Mix:${NC} ${GREEN}$(basename "$selected_file")${NC}\n  ${BOLD}Full Path:${NC}    ${CYAN}${selected_file}${NC}\n" daw_opts 0
case "$REPLY" in
1) echo -e "\n${BOLD}${YELLOW}Opening mix in Cockos REAPER...${NC}\n"
    if [ "$OS_TYPE" = "macos" ]; then open -a "REAPER" "$selected_file" &>/dev/null &
    elif [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; then local win_p; win_p="$(cygpath -w "$selected_file" 2>/dev/null || wslpath -w "$selected_file" 2>/dev/null || echo "$selected_file")"; cmd.exe /c start "" "reaper.exe" "$win_p" &>/dev/null &
    elif command -v reaper &>/dev/null; then nohup reaper "$selected_file" &>/dev/null &
    elif _has_flatpak "fm.reaper.Reaper"; then nohup flatpak run fm.reaper.Reaper "$selected_file" &>/dev/null &
    else echo -e "${RED}REAPER is not installed.${NC}"; press_enter; return 1; fi
    echo -e "${GREEN}✓ Mix dispatched to REAPER.${NC}"; sleep 1.2 ;;
2) launch_logic_pro "$selected_file" ;;
3) launch_garageband "$selected_file" ;;
4) launch_fl_studio "$selected_file" ;;
5) echo -e "\n${BOLD}${YELLOW}Opening mix in Audacity...${NC}\n"; play_audio_file "audacity" "$selected_file"; echo -e "${GREEN}✓ Mix dispatched to Audacity.${NC}"; sleep 1.2 ;;
6) if [ "$OS_TYPE" = "macos" ]; then open -a "Ardour" "$selected_file" 2>/dev/null &
    elif command -v ardour &>/dev/null; then nohup ardour "$selected_file" &>/dev/null &
    elif _has_flatpak "org.ardour.Ardour"; then nohup flatpak run org.ardour.Ardour "$selected_file" &>/dev/null &
    fi
    echo -e "${GREEN}✓ Mix dispatched to Ardour.${NC}"; sleep 1.2 ;;
7) if [ "$OS_TYPE" = "macos" ]; then open -a "Bitwig Studio" "$selected_file" 2>/dev/null &
    elif command -v bitwig-studio &>/dev/null; then nohup bitwig-studio "$selected_file" &>/dev/null &
    elif _has_flatpak "com.bitwig.BitwigStudio"; then nohup flatpak run com.bitwig.BitwigStudio "$selected_file" &>/dev/null &
    fi
    echo -e "${GREEN}✓ Mix dispatched to Bitwig Studio.${NC}"; sleep 1.2 ;;
0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
*) echo -e "${RED}Invalid choice!${NC}"; sleep 1 ;;
esac
}
generate_spek_single_file() {
echo -e "\n${BOLD}${MAGENTA}${S70}${NC}\n${BOLD}${MAGENTA}   GENERATE SPECTROGRAM USING SPEK FOR WAV/MP3/FLAC (SINGLE FILE)     ${NC}\n${BOLD}${MAGENTA}${S70}${NC}\n\n${CYAN}Please enter the full path to the .FLAC, MP3 or WAV audio mix file:${NC}"; read -e -r -p "Audio Mix Path: " raw_path; local audio_path; audio_path="$(echo "$raw_path" | sed -e "s/^['\"]//" -e "s/['\"]$//" | xargs 2>/dev/null || echo "$raw_path")"; if [ -z "$audio_path" ]; then echo -e "${YELLOW}Operation cancelled.${NC}"; press_enter; return 0; fi; if [[ "$audio_path" == "~"* ]]; then audio_path="${HOME}${audio_path:1}"; fi; if [ "$OS_TYPE" = "wsl" ] && command -v wslpath &>/dev/null; then if [[ "$audio_path" =~ ^[A-Za-z]: ]]; then audio_path="$(wslpath -u "$audio_path" 2>/dev/null || echo "$audio_path")"; fi; elif [ "$OS_TYPE" = "windows" ] && command -v cygpath &>/dev/null; then audio_path="$(cygpath -u "$audio_path" 2>/dev/null || echo "$audio_path")"; fi; if [ ! -f "$audio_path" ]; then echo -e "\n${RED}Error: Audio mix file not found at '$audio_path'!${NC}"; press_enter; return 1; fi; local script="$SCRIPT_DIR/scripts/generate_spek.sh"; [ ! -f "$script" ] && script="./scripts/generate_spek.sh"; [ ! -f "$script" ] && script="$SCRIPT_DIR/scripts/generate_spek.sh"; if [ -f "$script" ]; then bash "$script" --single-file "$audio_path"; else local dir_path; dir_path="$(cd "$(dirname "$audio_path")" 2>/dev/null && pwd || dirname "$audio_path")"; local base_name; base_name="$(basename "$audio_path")"; local stem="${base_name%.*}"; local out_spek="${dir_path}/${stem}.spek"; local out_spek_png="${dir_path}/${stem}.spek.png"; echo -e "\n${BOLD}${CYAN}Generating Spek spectrogram...${NC}\n  • ${BOLD}Input Audio:${NC}   ${GREEN}${base_name}${NC}\n  • ${BOLD}Location:${NC}      ${dir_path}\n  • ${BOLD}Output File:${NC}   ${stem}.spek"; if ! command -v ffmpeg &>/dev/null; then echo -e "${RED}Error: ffmpeg is required to generate spectrograms.${NC}"; press_enter; return 1; fi; local start_time; start_time=${EPOCHSECONDS:-$(printf "%(%s)T" -1)}; ffmpeg -hide_banner -loglevel error -y -i "$audio_path" -lavfi "showspectrumpic=s=1920x1080:mode=combined:color=intensity:scale=log:legend=1:saturation=1.2" -frames:v 1 "$out_spek_png"; if [ $? -eq 0 ] && [ -f "$out_spek_png" ]; then cp -f "$out_spek_png" "$out_spek"; local sz; sz=$(du -h "$out_spek_png" | cut -f1); local end_time; end_time=${EPOCHSECONDS:-$(printf "%(%s)T" -1)}; local elapsed=$((end_time - start_time)); echo -e "\n${BOLD}${GREEN}${S70}${NC}\n${BOLD}${GREEN}✓ Spek Spectrogram Generated Successfully!${NC}\n  • ${BOLD}Spek File:${NC}      ${GREEN}${out_spek}${NC}\n  • ${BOLD}Image File:${NC}     ${GREEN}${out_spek_png}${NC}\n  • ${BOLD}Saved to:${NC}       ${dir_path}\n  • ${BOLD}Size / Time:${NC}    ${sz} (completed in ${elapsed}s)\n${BOLD}${GREEN}${S70}${NC}\n"; read -r -p "Do you want to view the Spek file after it has been fully generated? [Y/n]: " view_ask; if [[ "$view_ask" =~ ^[Yy]?$ ]] || [ -z "$view_ask" ]; then echo -e "${CYAN}Displaying Spek file in image viewer...${NC}"; open_path "$out_spek_png"; fi; else echo -e "\n${RED}✗ Failed to generate Spek spectrogram for '$base_name'.${NC}"; fi; fi; press_enter
}
generate_spek_multiple_files() {
echo -e "\n${BOLD}${MAGENTA}${S70}${NC}\n${BOLD}${MAGENTA}       GENERATE SPEKS FOR MULTIPLE WAV/MP3/FLAC FILES                 ${NC}\n${BOLD}${MAGENTA}${S70}${NC}\n\n${CYAN}Please enter a path where one or more audio files exist:${NC}"; read -e -r -p "Directory Path: " raw_dir; local dir_path; dir_path="$(echo "$raw_dir" | sed -e "s/^['\"]//" -e "s/['\"]$//" | xargs 2>/dev/null || echo "$raw_dir")"; if [ -z "$dir_path" ]; then echo -e "${YELLOW}Operation cancelled.${NC}"; press_enter; return 0; fi; if [[ "$dir_path" == "~"* ]]; then dir_path="${HOME}${dir_path:1}"; fi; if [ "$OS_TYPE" = "wsl" ] && command -v wslpath &>/dev/null; then if [[ "$dir_path" =~ ^[A-Za-z]: ]]; then dir_path="$(wslpath -u "$dir_path" 2>/dev/null || echo "$dir_path")"; fi; elif [ "$OS_TYPE" = "windows" ] && command -v cygpath &>/dev/null; then dir_path="$(cygpath -u "$dir_path" 2>/dev/null || echo "$dir_path")"; fi; if [ ! -d "$dir_path" ]; then echo -e "\n${RED}Error: Directory not found at '$dir_path'!${NC}"; press_enter; return 1; fi; local script="$SCRIPT_DIR/scripts/generate_spek.sh"; [ ! -f "$script" ] && script="./scripts/generate_spek.sh"; [ ! -f "$script" ] && script="$SCRIPT_DIR/scripts/generate_spek.sh"; if [ -f "$script" ]; then bash "$script" --multiple-dir "$dir_path"; else dir_path="$(cd "$dir_path" 2>/dev/null && pwd || echo "$dir_path")"; shopt -s nullglob nocaseglob; local audio_files=("$dir_path"/*.flac "$dir_path"/*.wav "$dir_path"/*.mp3 "$dir_path"/*.m4a "$dir_path"/*.ogg "$dir_path"/*.aiff "$dir_path"/*.aif); shopt -u nullglob nocaseglob; if [ ${#audio_files[@]} -eq 0 ]; then echo -e "\n${YELLOW}No WAV, MP3, or FLAC audio files found in '$dir_path'.${NC}"; press_enter; return 0; fi; echo -e "\n${BOLD}${CYAN}Found ${#audio_files[@]} audio file(s) in '$dir_path'. Starting Spek generation...${NC}\n"; local count=0; local success_count=0; local total=${#audio_files[@]}; for f in "${audio_files[@]}"; do count=$((count + 1)); local base; base="$(basename "$f")"; local stem="${base%.*}"; local file_dir; file_dir="$(dirname "$f")"; local out_spek="${file_dir}/${stem}.spek"; local out_spek_png="${file_dir}/${stem}.spek.png"; echo -e "  ${BOLD}[${count}/${total}]${NC} ${CYAN}Analyzing:${NC} ${base}"; ffmpeg -hide_banner -loglevel error -y -i "$f" -lavfi "showspectrumpic=s=1920x1080:mode=combined:color=intensity:scale=log:legend=1:saturation=1.2" -frames:v 1 "$out_spek_png"; if [ $? -eq 0 ] && [ -f "$out_spek_png" ]; then cp -f "$out_spek_png" "$out_spek"; local sz; sz=$(du -h "$out_spek_png" | cut -f1); echo -e "      ${GREEN}✓ Generated:${NC} ${stem}.spek (${sz})"; success_count=$((success_count + 1)); else echo -e "      ${RED}✗ Failed generating Spek for: ${base}${NC}"; fi; done; echo -e "\n${BOLD}${GREEN}${S70}${NC}\n${BOLD}${GREEN}✓ Batch Spek Generation Complete!${NC}\n  • ${BOLD}Success:${NC}        ${success_count} / ${total} Spek files generated\n  • ${BOLD}Location:${NC}       ${dir_path}\n  • ${BOLD}File Format:${NC}    <filename>.spek & <filename>.spek.png\n${BOLD}${GREEN}${S70}${NC}\n"; fi; press_enter
}
manage_spek_generation() {
local script="$SCRIPT_DIR/scripts/generate_spek.sh"; [ ! -f "$script" ] && script="./scripts/generate_spek.sh"; [ ! -f "$script" ] && script="$SCRIPT_DIR/scripts/generate_spek.sh"; local opts=("1|Generate Spectrogram using Spek for WAV/MP3/FLAC|(Single File)" "2|Generate Speks for Multiple WAV/MP3/FLAC Files|(Scan Directory Path)" "SEP|SEP|" "3|Generate Spek for Single Mix from Archive|(Search or Select & Auto-Open)" "4|Batch Generate Speks for all FLACs in FLAC_CONVERTED_OUTPUTS/|" "5|Batch Generate Speks for all WAVs in CONVERTED_WAV_FILES/|" "6|Batch Generate Speks for all Audio Files in Current Directory|($PWD)" "7|Launch Native Spek GUI Application|(Spek.app / spek.exe / spek)" "8|Browse Generated Spectrograms in SPEK_OUTPUTS/|" "9|Sonic Visualiser, SoX & Spectral Analyzers Menu|" "0|Return to Main Menu|(or Esc / q)"); while true; do run_interactive_submenu "ACOUSTIC SPECTRUM ANALYSER & SPECTROGRAM SUITE (SPEK)" "  Cross-Platform: Linux • macOS • Windows • FreeBSD\n" opts 0; case "$REPLY" in 1) generate_spek_single_file ;; 2) generate_spek_multiple_files ;; 3) echo ""; bash "$script"; press_enter; ;; 4) echo -e "\n${BOLD}${YELLOW}Batch generating spectrograms for FLAC_CONVERTED_OUTPUTS/...${NC}\n"; bash "$script" -d "FLAC_CONVERTED_OUTPUTS" -o "SPEK_OUTPUTS"; press_enter ;; 5) echo -e "\n${BOLD}${YELLOW}Batch generating spectrograms for CONVERTED_WAV_FILES/...${NC}\n"; bash "$script" -d "CONVERTED_WAV_FILES" -o "SPEK_OUTPUTS"; press_enter; ;; 6) echo -e "\n${BOLD}${YELLOW}Batch generating spectrograms for Current Directory ($PWD)...${NC}\n"; bash "$script" -d "$PWD" -o "SPEK_OUTPUTS"; press_enter ;; 7) echo ""; bash "$script" -g; press_enter; ;; 8) echo -e "\n${CYAN}Opening SPEK_OUTPUTS/ directory...${NC}"; open_path "$PWD/SPEK_OUTPUTS"; sleep 1 ;; 9) manage_spectral_analyzers "$script" ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid choice!${NC}"; sleep 1.2 ;; esac; done
}
manage_spectral_analyzers() {
local script="$1"; local opts=("1|Launch Sonic Visualiser|(Open mix in Spectrogram pane)" "2|Generate SoX High-Resolution Spectrogram|(Viridis, Magma, Rainbow, Mono)" "3|Launch Praat / Kwave / Audacity Spectral Analyzer|" "0|Back to Spek Menu|(or Esc / q)"); while true; do run_interactive_submenu "ADVANCED SPECTRAL ANALYZERS & SOX SUITE" "" opts 0; case "$REPLY" in 1) read -e -r -p "Enter path to audio mix (or press Enter): " sfile; bash "$script" -i "$sfile" --gui 2>/dev/null || bash "$script"; press_enter; ;; 2) read -e -r -p "Enter path to audio mix: " sxfile; bash "$script" -i "$sxfile" -c "magma"; press_enter ;; 3) read -e -r -p "Enter path to audio mix: " prfile; bash "$script" -i "$prfile" --gui 2>/dev/null || true; press_enter; ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid choice!${NC}"; sleep 1.2 ;; esac; done
}
manage_daws() {
while true; do
    local current_datetime; current_datetime=$(date "+%A, %B %d, %Y  •  %T %Z")
    local reaper_badge="${RED}[NOT INSTALLED]${NC}" audacity_badge="${RED}[NOT INSTALLED]${NC}"
    local ardour_badge="${YELLOW}[AVAILABLE]${NC}" lmms_badge="${YELLOW}[AVAILABLE]${NC}" bitwig_badge="${YELLOW}[AVAILABLE]${NC}"
    local bespoke_badge="${YELLOW}[AVAILABLE]${NC}" logic_badge="${YELLOW}[macOS Only]${NC}" garage_badge="${YELLOW}[macOS Only]${NC}"
    local fl_badge="${YELLOW}[AVAILABLE]${NC}" dj_badge="${YELLOW}[macOS & Windows Only]${NC}"
    is_app_installed "reaper" "fm.reaper.Reaper" "REAPER" "REAPER (x64)/reaper.exe" && reaper_badge="${GREEN}✓ INSTALLED${NC}"
    is_app_installed "audacity" "org.audacityteam.Audacity" "Audacity" "Audacity/Audacity.exe" && audacity_badge="${GREEN}✓ INSTALLED${NC}"
    is_app_installed "ardour" "org.ardour.Ardour" "Ardour" "Ardour/bin/ardour.exe" && ardour_badge="${GREEN}✓ INSTALLED${NC}"
    is_app_installed "lmms" "io.lmms.LMMS" "LMMS" "LMMS/lmms.exe" && lmms_badge="${GREEN}✓ INSTALLED${NC}"
    is_app_installed "bitwig-studio" "com.bitwig.BitwigStudio" "Bitwig Studio" "Bitwig Studio/bin/BitwigStudio.exe" && bitwig_badge="${GREEN}✓ INSTALLED${NC}"
    is_app_installed "bespokesynth" "com.bespokesynth.BespokeSynth" "BespokeSynth" "BespokeSynth/BespokeSynth.exe" && bespoke_badge="${GREEN}✓ INSTALLED${NC}"
    if [ "$OS_TYPE" = "macos" ]; then
        if [ -d "/Applications/Logic Pro.app" ] || [ -d "/Applications/Logic Pro X.app" ] || osascript -e 'id of application "Logic Pro"' &>/dev/null; then logic_badge="${GREEN}✓ INSTALLED${NC}"; else logic_badge="${RED}[NOT INSTALLED]${NC}"; fi
        if [ -d "/Applications/GarageBand.app" ] || osascript -e 'id of application "GarageBand"' &>/dev/null; then garage_badge="${GREEN}✓ INSTALLED${NC}"; else garage_badge="${RED}[NOT INSTALLED]${NC}"; fi
        if [ -d "/Applications/Native Instruments/DJ Pro 3/DJ.app" ] || [ -d "/Applications/Native Instruments/DJ Pro 4/DJ.app" ] || [ -d "/Applications/DJ Pro 4.app" ] || [ -d "/Applications/DJ Pro 3.app" ] || [ -d "/Applications/DJ.app" ] || osascript -e 'id of application "DJ"' &>/dev/null; then dj_badge="${GREEN}✓ INSTALLED${NC}"; else dj_badge="${RED}[NOT INSTALLED]${NC}"; fi
        if [ -d "/Applications/FL Studio 2024.app" ] || [ -d "/Applications/FL Studio 21.app" ] || [ -d "/Applications/FL Studio.app" ]; then fl_badge="${GREEN}✓ INSTALLED${NC}"; fi
    elif [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; then
        if [ -f "/c/Program Files/Native Instruments/DJ Pro 4/DJ.exe" ] || [ -f "/c/Program Files/Native Instruments/DJ Pro 3/DJ.exe" ]; then dj_badge="${GREEN}✓ INSTALLED${NC}"; else dj_badge="${YELLOW}[AVAILABLE]${NC}"; fi
        if [ -f "/c/Program Files/Image-Line/FL Studio 2024/FL64.exe" ] || [ -f "/c/Program Files/Image-Line/FL Studio 21/FL64.exe" ]; then fl_badge="${GREEN}✓ INSTALLED${NC}"; fi
    fi
    local hdr="       ${BOLD}${CYAN}📅 ${current_datetime}${NC}\n"
    local opts=(
        "1|Launch REAPER DAW|${reaper_badge}"
        "2|Launch Audacity Audio Editor|${audacity_badge}"
        "3|Launch / Install Ardour DAW|${ardour_badge}"
        "4|Launch / Install LMMS Studio|${lmms_badge}"
        "5|Launch / Install Bitwig Studio|${bitwig_badge}"
        "6|Launch / Install Bespoke Synth|${bespoke_badge}"
        "7|Launch Apple Logic Pro|${logic_badge}"
        "8|Launch Apple GarageBand|${garage_badge}"
        "9|Launch Image-Line FL Studio / Fruity Loops|${fl_badge}"
        "10|Launch Native Instruments DJ Pro|${dj_badge}"
        "11|Launch DJ Live Monitor & Audio Recorder|(New Window - CPU, Decks, Recording, Audio I/O)"
    )
    if [ "$OS_TYPE" = "macos" ]; then
        local t_ver; t_ver="$(get_dj_version_mac 2>/dev/null || echo "3")"
        if [ -n "$t_ver" ] && [ "$t_ver" != "3" ]; then
            opts+=("12|Generate Playlist from History Files on DJ 3|(v${t_ver} Key Sorted / Decks Ready)")
        else
            opts+=("12|Generate Playlist from History Files on DJ 3|(Key Sorted / Decks Ready)")
        fi
        opts+=("SEP|SEP|")
        opts+=("13|Open Mix WAV/FLAC Audio File in DAW...|(Reaper, Logic Pro, FL Studio)")
    else
        opts+=("SEP|SEP|")
        opts+=("12|Open Mix WAV/FLAC Audio File in DAW...|(Reaper, Logic Pro, FL Studio)")
    fi
    opts+=("0|Return to Main Menu|(or Esc / q)")
    run_interactive_submenu "DIGITAL AUDIO WORKSTATIONS (DAWs) & EDITORS" "$hdr" opts 0
    case "$REPLY" in
        1) launch_gui_app "REAPER" "reaper" "fm.reaper.Reaper" "REAPER" "reaper" "REAPER (x64)/reaper.exe" "Cockos.REAPER" ;;
        2) launch_audacity ;;
        3) launch_gui_app "Ardour" "ardour" "org.ardour.Ardour" "Ardour" "ardour" "Ardour/bin/ardour.exe" "" ;;
        4) launch_gui_app "LMMS" "lmms" "io.lmms.LMMS" "LMMS" "lmms" "LMMS/lmms.exe" "LMMS.LMMS" ;;
        5) launch_gui_app "Bitwig Studio" "bitwig-studio" "com.bitwig.BitwigStudio" "Bitwig Studio" "bitwig-studio" "Bitwig Studio/bin/BitwigStudio.exe" "Bitwig.BitwigStudio" ;;
        6) launch_gui_app "Bespoke Synth" "bespokesynth" "com.bespokesynth.BespokeSynth" "BespokeSynth" "bespoke-synth" "BespokeSynth/BespokeSynth.exe" "" ;;
        7) launch_logic_pro ;;
        8) launch_garageband ;;
        9) launch_fl_studio ;;
        10) launch_dj ;;
        11) launch_dj_monitor_window ;;
        12) if [ "$OS_TYPE" = "macos" ]; then generate_dj_playlist_from_history; else open_mix_in_daw; fi ;;
        13) if [ "$OS_TYPE" = "macos" ]; then open_mix_in_daw; else echo -e "\n${RED}Invalid choice!${NC}"; sleep 1.2; fi ;;
        0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
        *) echo -e "\n${RED}Invalid choice!${NC}"; sleep 1.2 ;;
    esac
done
}
play_audio_file() {
    local player="${1:-${DEFAULT_AUDIO_PLAYER:-mp_liquid_glass}}"
    local file="$2"
    local seek_pos="${3:-}"
    local mode="${4:-MIX_ARCHIVE}"

    if mp_tty_audio_mode_active; then
        player="mp_audio_player"
    fi
    
    [ -z "$file" ] && return 1
    file="$(realpath "$file" 2>/dev/null || echo "$file")"
    
    case "$player" in
        mp_liquid_glass|liquid_glass|liquid|glass)
            launch_mp_audio_player_liquid_glass "$file" "$seek_pos" "$mode"
            ;;
        mp_audio_player|mp_player|mp-player|mpplayer|mp) 
            local mp_py="$SCRIPT_DIR/scripts/MP_Audio_Player.py"
            [ ! -f "$mp_py" ] && mp_py="$SCRIPT_DIR/scripts/MP_Audio_Player.py"
            if [ -f "$mp_py" ]; then
                local play_args=("--play" "$file")
                [ -n "$seek_pos" ] && [ "$seek_pos" != "0" ] && [ "$seek_pos" != "0.0" ] && play_args+=(--seek-to "$seek_pos")
                [ "$mode" = "MUSIC" ] && play_args+=(--music-mode)
                "${MP_PY_BIN:-python3}" "$mp_py" "${play_args[@]}"
            fi 
            ;;
        audacious) 
            if get_audacious_track_info 2>/dev/null && [ "$AUDACIOUS_STATE" = "playing" ]; then
                if [ "$AUDACIOUS_RESOLVED_PATH" = "$file" ] || [ "$AUDACIOUS_RAW_PATH" = "$file" ]; then
                    align_mix_windows_on_screen --expect-audacious
                    return 0
                fi
            fi
            if command -v audacious &>/dev/null; then
                nohup audacious "$file" &>/dev/null &
                disown 2>/dev/null || true
            elif _has_flatpak "org.atheme.audacious"; then
                nohup flatpak run org.atheme.audacious "$file" &>/dev/null &
                disown 2>/dev/null || true
            elif [ "$OS_TYPE" = "macos" ]; then
                open -a Audacious "$file" &>/dev/null &
            fi
            if [ -n "$seek_pos" ] && [ "$seek_pos" != "0" ] && [ "$seek_pos" != "0.0" ]; then
                (for _i in {1..20}; do sleep 0.2; command -v audtool &>/dev/null && audtool playback-seek "${seek_pos%.*}" &>/dev/null && break; done) &
            fi
            align_mix_windows_on_screen --expect-audacious
            ;;
        cliamp) 
            local cliamp_bin="cliamp"
            command -v cliamp &>/dev/null || cliamp_bin="$SCRIPT_DIR/bin/cliamp"
            [ ! -x "$cliamp_bin" ] && cliamp_bin="$HOME/.local/bin/cliamp"
            if pgrep -x cliamp &>/dev/null; then
                "$cliamp_bin" queue "$file" 2>/dev/null || true
                sleep 0.3
                "$cliamp_bin" play 2>/dev/null || true
            else
                local full_cmd="\"$cliamp_bin\" queue \"$file\" 2>/dev/null; \"$cliamp_bin\" --auto-play play 2>/dev/null || \"$cliamp_bin\" --auto-play"
                launch_in_terminal "cliamp - $(basename "$file")" "$full_cmd" "window"
            fi 
            ;;
        strawberry) 
            if get_strawberry_track_info 2>/dev/null && [ "$STRAWBERRY_STATE" = "playing" ]; then
                if [ "$STRAWBERRY_RESOLVED_PATH" = "$file" ] || [ "$STRAWBERRY_RAW_PATH" = "$file" ]; then
                    align_mix_windows_on_screen --expect-strawberry
                    return 0
                fi
            fi
            if command -v strawberry &>/dev/null; then
                nohup strawberry "$file" &>/dev/null &
                disown 2>/dev/null || true
            elif _has_flatpak "org.strawberrymusicplayer.strawberry"; then
                nohup flatpak run org.strawberrymusicplayer.strawberry "$file" &>/dev/null &
                disown 2>/dev/null || true
            elif [ "$OS_TYPE" = "macos" ]; then
                open -a Strawberry "$file" &>/dev/null &
            fi
            if [ -n "$seek_pos" ] && [ "$seek_pos" != "0" ] && [ "$seek_pos" != "0.0" ]; then
                (for _i in {1..20}; do sleep 0.3; command -v playerctl &>/dev/null && playerctl -p strawberry position "${seek_pos%.*}" &>/dev/null && break; done) &
            fi
            align_mix_windows_on_screen --expect-strawberry
            ;;
        vlc) 
            if command -v vlc &>/dev/null; then
                nohup vlc "$file" &>/dev/null &
            elif _has_flatpak "org.videolan.VLC"; then
                nohup flatpak run org.videolan.VLC "$file" &>/dev/null &
            elif [ "$OS_TYPE" = "macos" ]; then
                open -a VLC "$file" &>/dev/null &
            fi 
            ;;
        haruna) 
            if command -v haruna &>/dev/null; then
                nohup haruna "$file" &>/dev/null &
            elif _has_flatpak "org.kde.haruna"; then
                nohup flatpak run org.kde.haruna "$file" &>/dev/null &
            fi 
            ;;
        kodi) 
            if command -v kodi &>/dev/null; then
                nohup kodi "$file" &>/dev/null &
            elif _has_flatpak "tv.kodi.Kodi"; then
                nohup flatpak run tv.kodi.Kodi "$file" &>/dev/null &
            fi 
            ;;
        audacity) 
            if command -v audacity &>/dev/null; then
                nohup audacity "$file" &>/dev/null &
            elif _has_flatpak "org.audacityteam.Audacity"; then
                nohup flatpak run org.audacityteam.Audacity "$file" &>/dev/null &
            fi 
            ;;
        mpv) 
            if command -v mpv &>/dev/null; then
                nohup mpv "$file" &>/dev/null &
            fi 
            ;;
        winamp) 
            launch_winamp "$file"
            ;;
        foobar2000) 
            launch_foobar2000 "$file" 
            ;;
        music|apple_music) 
            launch_apple_music "$file"
            ;;
        garageband) 
            launch_garageband "$file" 
            ;;
        logic|logic_pro) 
            launch_logic_pro "$file" 
            ;;
        reaper) 
            if [ "$OS_TYPE" = "macos" ]; then
                open -a "REAPER" "$file" &>/dev/null &
            elif [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; then
                local win_p
                win_p="$(cygpath -w "$file" 2>/dev/null || wslpath -w "$file" 2>/dev/null || echo "$file")"
                cmd.exe /c start "" "reaper.exe" "$win_p" &>/dev/null &
            elif command -v reaper &>/dev/null; then
                nohup reaper "$file" &>/dev/null &
            elif _has_flatpak "fm.reaper.Reaper"; then
                nohup flatpak run fm.reaper.Reaper "$file" &>/dev/null &
            fi 
            ;;
        flstudio|fl_studio) 
            launch_fl_studio "$file"
            ;;
        *) 
            if command -v "$player" &>/dev/null; then
                nohup "$player" "$file" &>/dev/null &
            elif [ "$player" != "audacious" ] && (command -v audacious &>/dev/null || _has_flatpak "org.atheme.audacious"); then
                play_audio_file "audacious" "$file" "$seek_pos" "$mode"
            elif [ "$player" != "strawberry" ] && command -v strawberry &>/dev/null; then
                play_audio_file "strawberry" "$file" "$seek_pos" "$mode"
            else
                play_audio_file "cliamp" "$file" "$seek_pos" "$mode"
            fi 
            ;;
    esac
    
    if [ "${AUTO_SHOW_PLAYING_ASSETS:-true}" = "true" ] && [ "${SKIP_PLAYING_ASSETS:-0}" -ne 1 ]; then
        auto_show_playing_mix_assets "$file" "$player"
    fi
}
collect_converted_mix_dirs() {
local -a dirs=(); local seen="|"; local cand resolved rel adir kind
add_converted_dir() {
cand="$1"; [ -n "$cand" ] || return 0; if is_remote_or_cloud_path "$cand" && ! is_internet_connected; then return 0; fi; [ -d "$cand" ] || return 0; resolved="$(cd "$cand" 2>/dev/null && pwd -P)" || return 0; case "$seen" in *"|$resolved|"*) return 0 ;; esac; seen="${seen}${resolved}|"; dirs+=("$resolved")
}
for rel in "${OUTPUT_DIR:-}" "${MP3_OUTPUT_DIR:-}" "${WAV_OUTPUT_DIR:-}"; do [ -z "$rel" ] && continue; add_converted_dir "$rel"; if [ -n "${MIX_ARCHIVE_DIR:-}" ]; then add_converted_dir "${MIX_ARCHIVE_DIR%/}/$rel"; fi; done; if command -v get_all_mix_archive_dirs &>/dev/null; then while IFS= read -r adir; do [ -z "$adir" ] && continue; case "$adir" in
*FLAC_CONVERTED_OUTPUTS|*FLAC_CONVERTED_OUTPUTS/| *MP3_CONVERTED_OUTPUTS|*MP3_CONVERTED_OUTPUTS/| *WAV_CONVERTED_OUTPUTS|*WAV_CONVERTED_OUTPUTS/)
add_converted_dir "$adir" ;; esac; for kind in FLAC_CONVERTED_OUTPUTS MP3_CONVERTED_OUTPUTS WAV_CONVERTED_OUTPUTS; do add_converted_dir "${adir%/}/$kind"; done; done < <(get_all_mix_archive_dirs); fi; [ ${#dirs[@]} -gt 0 ] && printf '%s\n' "${dirs[@]}"
}
select_startup_mix() {
local mode="${AUTO_PLAY_MIX_SELECTION:-latest}"; local list d f found_any=0; list="$(mktemp "${TMPDIR:-/tmp}/sof_startup_XXXXXX")"; while IFS= read -r d; do if is_remote_or_cloud_path "$d" && ! is_internet_connected; then continue; fi; [ -d "$d" ] || continue; for f in "$d"/*.flac "$d"/*.mp3 "$d"/*.wav "$d"/*.FLAC "$d"/*.MP3 "$d"/*.WAV; do [ -f "$f" ] || continue; printf '%s\n' "$f" >> "$list"; found_any=1; done; done < <(collect_converted_mix_dirs); if [ "$found_any" -eq 0 ] || [ ! -s "$list" ]; then rm -f "$list"; return 1; fi
python3 - "$mode" "$list" << 'PY'
import os, random, re, sys
mode = sys.argv[1]
def paths_open_for_write(candidates):
    wanted = set()
    for path in candidates:
        wanted.add(path)
        try:
            wanted.add(os.path.realpath(path))
        except OSError:
            pass
    writing = set()
    if not os.path.isdir("/proc"):
        return writing
    for pid in os.listdir("/proc"):
        if not pid.isdigit():
            continue
        fd_dir = "/proc/" + pid + "/fd"
        try:
            fds = os.listdir(fd_dir)
        except OSError:
            continue
        for fd in fds:
            fd_path = fd_dir + "/" + fd
            try:
                target = os.path.realpath(os.readlink(fd_path))
            except OSError:
                continue
            if target not in wanted:
                continue
            try:
                info = open("/proc/" + pid + "/fdinfo/" + fd, encoding="utf-8", errors="ignore").read()
            except OSError:
                continue
            flags = ""
            for line in info.splitlines():
                if line.startswith("flags:"):
                    parts = line.split()
                    flags = parts[1] if len(parts) > 1 else ""
                    break
            try:
                if int(flags, 8) & 3:
                    writing.add(target)
            except ValueError:
                continue
    return writing
raw_files = []
seen = set()
with open(sys.argv[2], encoding="utf-8", errors="ignore") as fh:
    for line in fh:
        path = line.strip()
        if not path or path in seen or not os.path.isfile(path):
            continue
        seen.add(path)
        raw_files.append(path)
writing = paths_open_for_write(raw_files)
files = []
for path in raw_files:
    try:
        if os.path.getsize(path) <= 0:
            continue
        if os.path.realpath(path) in writing:
            continue
    except OSError:
        continue
    files.append(path)
if not files:
    sys.exit(1)
def stem(path):
    return os.path.splitext(os.path.basename(path))[0].lower()
rank = {".flac": 0, ".wav": 1, ".mp3": 2}
def prefer_sibling(chosen):
    chosen_stem = stem(chosen)
    siblings = [path for path in files if stem(path) == chosen_stem]
    siblings.sort(key=lambda path: (rank.get(os.path.splitext(path)[1].lower(), 9), -os.path.getmtime(path)))
    return siblings[0]
if mode == "random":
    pick = prefer_sibling(random.choice(files))
elif mode == "latest":
    pick = prefer_sibling(max(files, key=lambda path: os.path.getmtime(path)))
else:
    try:
        pattern = re.compile(mode, re.IGNORECASE)
        matched = [path for path in files if pattern.search(os.path.basename(path))]
    except re.error:
        needle = mode.lower()
        matched = [path for path in files if needle in os.path.basename(path).lower()]
    pool = matched or files
    pool.sort(key=lambda path: os.path.getmtime(path), reverse=True)
    pick = prefer_sibling(pool[0])
print(pick)
PY
local py_rc=$?; rm -f "$list"; return "$py_rc"
}
same_mix_file() {
local left="$1" right="$2"; [ -n "$left" ] && [ -n "$right" ] || return 1; [ "$left" = "$right" ] && return 0; local left_real right_real; left_real="$(readlink -f "$left" 2>/dev/null || echo "$left")"; right_real="$(readlink -f "$right" 2>/dev/null || echo "$right")"; [ "$left_real" = "$right_real" ] && return 0; [ "$(basename "$left_real")" = "$(basename "$right_real")" ]
}
audacious_dbus_ready() {
qdbus org.atheme.audacious /org/atheme/audacious org.atheme.audacious.Length &>/dev/null
}
play_audacious_file_now() {
local file="$1"; [ -s "$file" ] || return 1; if ! audacious_dbus_ready; then if command -v audacious &>/dev/null; then nohup audacious &>/dev/null &
disown 2>/dev/null || true; elif _has_flatpak "org.atheme.audacious"; then nohup flatpak run org.atheme.audacious &>/dev/null &
disown 2>/dev/null || true; elif [ "${OS_TYPE:-}" = "macos" ]; then open -a Audacious "$file" &>/dev/null &
return 0; else return 1; fi; local wait_i; for wait_i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40; do audacious_dbus_ready && break; sleep 0.5; done; fi; audacious_dbus_ready || return 1
python3 - "$file" << 'PY'
import os, sys, time, urllib.parse
target = os.path.realpath(sys.argv[1])
target_base = os.path.basename(target)
uri = "file://" + urllib.parse.quote(target)
def normalize(raw):
    text = urllib.parse.unquote(str(raw or ""))
    if text.startswith("file://"):
        text = text[7:]
    elif text.startswith("file:"):
        text = text[5:]
    if text and os.path.exists(text):
        text = os.path.realpath(text)
    return text
def matches(raw):
    path = normalize(raw)
    return path == target or os.path.basename(path) == target_base
try:
    import dbus
except Exception:
    sys.exit(1)
bus = dbus.SessionBus()
obj = bus.get_object("org.atheme.audacious", "/org/atheme/audacious")
player = dbus.Interface(obj, "org.atheme.audacious")
def length():
    return int(player.Length())
def position():
    return int(player.Position())
def song_at(index):
    return player.SongFilename(dbus.UInt32(index))
def current_matches():
    try:
        return matches(song_at(position()))
    except Exception:
        return False
last = None
stable = 0
deadline = time.time() + 4
while time.time() < deadline:
    try:
        current = length()
    except Exception:
        time.sleep(0.2)
        continue
    if current == last:
        stable += 1
        if stable >= 3:
            break
    else:
        stable = 0
        last = current
    time.sleep(0.2)
def find_index():
    total = length()
    for index in range(total):
        try:
            if matches(song_at(index)):
                return index
        except Exception:
            continue
    return None
def ensure_index():
    found = find_index()
    if found is not None:
        return found
    try:
        player.Add(uri)
    except Exception:
        return None
    wait_until = time.time() + 2.5
    while time.time() < wait_until:
        found = find_index()
        if found is not None:
            return found
        time.sleep(0.15)
    return None
try:
    shuffle_on = bool(player.Shuffle())
except Exception:
    shuffle_on = False
for _attempt in range(3):
    found = ensure_index()
    if found is None:
        time.sleep(0.3)
        continue
    try:
        if shuffle_on and bool(player.Shuffle()):
            player.ToggleShuffle()
        player.Stop()
        player.Jump(dbus.UInt32(found))
        player.Play()
        if shuffle_on and not bool(player.Shuffle()):
            player.ToggleShuffle()
    except Exception:
        time.sleep(0.3)
        continue
    held = True
    for _sample in range(4):
        time.sleep(0.2)
        if not current_matches():
            held = False
            break
    if held:
        sys.exit(0)
sys.exit(1)
PY
}
execute_startup_autoplay() {
if [ -f "$HOME/.config/mix-manager/.first_run_sample_prevent_autoplay" ]; then
    rm -f "$HOME/.config/mix-manager/.first_run_sample_prevent_autoplay" 2>/dev/null || true
    STARTUP_AUTOPLAY_NOTICE="Celebration track ready: MPlanetarian - The Orbits of Planets (Press Space or Option 1 to play)"
    return 0
fi
if [ "${AUTO_PLAY_ON_STARTUP:-true}" != "true" ]; then return 0; fi; local player="${DEFAULT_AUDIO_PLAYER:-mp_audio_player}"; local SKIP_PLAYING_ASSETS=1; local current_path=""; local current_state=""; if get_mp_audio_player_track_info 2>/dev/null && [ "$MP_PLAYER_STATE" = "playing" ] && [ -n "${MP_PLAYER_RAW_PATH:-}" ]; then STARTUP_AUTOPLAY_NOTICE="Already playing: $(basename "$MP_PLAYER_RAW_PATH") (MP Audio Player)"; return 0; fi; if get_audacious_track_info 2>/dev/null && [ "$AUDACIOUS_STATE" = "playing" ] && [ -n "${AUDACIOUS_RESOLVED_PATH:-}" ]; then STARTUP_AUTOPLAY_NOTICE="Already playing: $(basename "$AUDACIOUS_RESOLVED_PATH") (Audacious)"; return 0; fi; if get_strawberry_track_info 2>/dev/null && [ "$STRAWBERRY_STATE" = "playing" ] && [ -n "${STRAWBERRY_RESOLVED_PATH:-}" ]; then STARTUP_AUTOPLAY_NOTICE="Already playing: $(basename "$STRAWBERRY_RESOLVED_PATH") (Strawberry)"; return 0; fi; if get_cliamp_track_info 2>/dev/null && [ "$CLIAMP_STATE" = "playing" ] && [ -n "${CLIAMP_RESOLVED_PATH:-}" ]; then STARTUP_AUTOPLAY_NOTICE="Already playing: $(basename "$CLIAMP_RESOLVED_PATH") (cliamp)"; return 0; fi; local detected_now=""; detected_now="$(detect_currently_playing_mix 2>/dev/null || true)"; if [ -n "$detected_now" ] && [ -f "$detected_now" ]; then STARTUP_AUTOPLAY_NOTICE="Already playing: $(basename "$detected_now")"; return 0; fi; local resume_file="$HOME/.config/mix-manager/playback_resume.json"; local state_file="$HOME/.config/mix-manager/mp_player_state.json"; local resume_info=""; if [ -f "$resume_file" ]; then resume_info=$("${MP_PY_BIN:-python3}" - "$resume_file" << 'PY' 2>/dev/null || true
import sys, json, os
try:
    with open(sys.argv[1], "r", encoding="utf-8") as f:
        d = json.load(f)
    p = d.get("path") or ""
    if p and os.path.isfile(p):
        pos = d.get("position_sec", 0.0) or 0.0
        dur = d.get("duration_sec", 0.0) or 0.0
        plr = d.get("player", "") or ""
        mode = d.get("mode", "MIX_ARCHIVE") or "MIX_ARCHIVE"
        print(f"{p}\t{pos}\t{dur}\t{plr}\t{mode}")
except Exception: pass
PY
); fi; if [ -z "$resume_info" ] && [ -f "$state_file" ]; then resume_info=$("${MP_PY_BIN:-python3}" - "$state_file" << 'PY' 2>/dev/null || true
import sys, json, os
try:
    with open(sys.argv[1], "r", encoding="utf-8") as f:
        d = json.load(f)
    p = d.get("path") or ""
    if p and os.path.isfile(p):
        pos = d.get("position_sec", 0.0) or 0.0
        dur = d.get("duration_sec", 0.0) or 0.0
        mode = d.get("mode", "MIX_ARCHIVE") or "MIX_ARCHIVE"
        print(f"{p}\t{pos}\t{dur}\tmp_audio_player\t{mode}")
except Exception: pass
PY
); fi; if [ -z "$resume_info" ]; then return 0; fi; local selected_mix="" resume_pos=0 resume_dur=0 saved_player="" saved_mode="MIX_ARCHIVE"; IFS=$'\t' read -r selected_mix resume_pos resume_dur saved_player saved_mode <<< "$resume_info"; [ -z "$selected_mix" ] || [ ! -f "$selected_mix" ] && return 0; if is_remote_or_cloud_path "$selected_mix" && ! is_internet_connected; then STARTUP_AUTOPLAY_NOTICE="Previous mix is on cloud storage (offline, playback skipped)"; return 0; fi; player="${DEFAULT_AUDIO_PLAYER:-${saved_player:-mp_liquid_glass}}"; if mp_tty_audio_mode_active; then player="mp_audio_player"; fi; local player_display="$player"; case "$player" in mp_liquid_glass|liquid_glass|liquid|glass) player_display="MP Liquid Glass Player" ;; mp_audio_player|mp_player|mp-player|mpplayer|mp) player_display="MP Audio Player" ;; audacious) player_display="Audacious" ;; strawberry) player_display="Strawberry" ;; cliamp) player_display="cliamp" ;; esac; local pos_fmt; if command -v _fmt_sec &>/dev/null; then pos_fmt=$(_fmt_sec "${resume_pos%.*}"); else pos_fmt="${resume_pos%.*}s"; fi; STARTUP_AUTOPLAY_NOTICE="Resumed playback: $(basename "$selected_mix") at ${pos_fmt} (${player_display})"; if [ "$player" = "audacious" ]; then if same_mix_file "${AUDACIOUS_RESOLVED_PATH:-}" "$selected_mix" 2>/dev/null; then qdbus org.atheme.audacious /org/atheme/audacious org.atheme.audacious.Play &>/dev/null || audtool playback-play &>/dev/null || true; if [ -n "$resume_pos" ] && [ "$resume_pos" != "0" ] && [ "$resume_pos" != "0.0" ]; then audtool playback-seek "${resume_pos%.*}" &>/dev/null || true; fi; else play_audio_file "$player" "$selected_mix" "$resume_pos" "$saved_mode"; fi; else play_audio_file "$player" "$selected_mix" "$resume_pos" "$saved_mode"; fi; local found_cover=""; if [ "${AUTO_SHOW_COVER_ON_STARTUP:-false}" = "true" ]; then found_cover=$(find_mix_cover "$selected_mix" 2>/dev/null); if [ -n "$found_cover" ] && [ -f "$found_cover" ]; then open_cover_art_window "$found_cover"; fi; fi; local align_args=(); [ "$player" = "audacious" ] && align_args+=(--expect-audacious); [ "$player" = "strawberry" ] && align_args+=(--expect-strawberry); [ -n "$found_cover" ] && align_args+=(--expect-cover); align_mix_windows_on_screen "${align_args[@]}"; if [ "${AUTO_PLAY_YOUTUBE_ON_STARTUP:-false}" = "true" ] && [ -n "${STARTUP_YOUTUBE_URL:-}" ]; then (sleep 0.6; open_video_url "$STARTUP_YOUTUBE_URL" &>/dev/null || true) &
fi; return 0
}
configure_audio_player_and_startup() {
while true; do
    local audacious_st="Not Installed" cliamp_st="Not Installed" straw_st="Not Installed" vlc_st="Not Installed"
    local haruna_st="Not Installed" kodi_st="Not Installed" audacity_st="Not Installed" mpv_st="Not Installed"
    local foobar_st="Not Installed" winamp_st="Not Installed" music_st="Not Installed"
    (command -v audacious &>/dev/null || _has_flatpak "org.atheme.audacious") && audacious_st="${GREEN}Installed${NC}"
    (command -v cliamp &>/dev/null || [ -x "$SCRIPT_DIR/bin/cliamp" ] || [ -x "$HOME/.local/bin/cliamp" ]) && cliamp_st="${GREEN}Installed${NC}"
    (command -v strawberry &>/dev/null || _has_flatpak "org.strawberrymusicplayer.strawberry") && straw_st="${GREEN}Installed${NC}"
    (command -v vlc &>/dev/null || _has_flatpak "org.videolan.VLC") && vlc_st="${GREEN}Installed${NC}"
    (command -v haruna &>/dev/null || _has_flatpak "org.kde.haruna") && haruna_st="${GREEN}Installed${NC}"
    (command -v kodi &>/dev/null || _has_flatpak "tv.kodi.Kodi") && kodi_st="${GREEN}Installed${NC}"
    (command -v audacity &>/dev/null || _has_flatpak "org.audacityteam.Audacity") && audacity_st="${GREEN}Installed${NC}"
    command -v mpv &>/dev/null && mpv_st="${GREEN}Installed${NC}"
    (command -v foobar2000 &>/dev/null || [ -d "/Applications/foobar2000.app" ] || [ -f "/c/Program Files/foobar2000/foobar2000.exe" ]) && foobar_st="${GREEN}Installed${NC}"
    ([ -f "/c/Program Files (x86)/Winamp/winamp.exe" ] || [ -f "/c/Program Files/Winamp/winamp.exe" ] || command -v winamp &>/dev/null) && winamp_st="${GREEN}Installed${NC}"
    ([ "$OS_TYPE" = "macos" ] && osascript -e 'id of application "Music"' &>/dev/null) && music_st="${GREEN}Installed${NC}"
    local ap_badge="${RED}DISABLED${NC}" cov_badge="${RED}DISABLED${NC}" yt_badge="${RED}DISABLED${NC}" w_badge="${RED}DISABLED${NC}"
    [ "${AUTO_PLAY_ON_STARTUP:-true}" = "true" ] && ap_badge="${GREEN}ENABLED${NC}"
    [ "${AUTO_SHOW_COVER_ON_STARTUP:-false}" = "true" ] && cov_badge="${GREEN}ENABLED${NC}"
    [ "${AUTO_PLAY_YOUTUBE_ON_STARTUP:-false}" = "true" ] && yt_badge="${GREEN}ENABLED${NC}"
    [ "${WEATHER_ENABLED:-true}" = "true" ] && w_badge="${GREEN}ENABLED${NC}"
    local lg_backend_display="${LIQUID_GLASS_BACKEND:-opengl}"
    lg_backend_display="$(echo "$lg_backend_display" | tr '[:lower:]' '[:upper:]')"
    local lg_info="[OpenGL Default • AMD Radeon / Intel / NVIDIA / Older Cards]"
    [ "$lg_backend_display" = "VULKAN" ] && lg_info="[NVIDIA Vulkan Hardware Pipeline]"
    local hdr
    hdr="  ${BOLD}Current Settings:${NC}\n"
    hdr+="  • Default Audio Player:          ${BOLD}${GREEN}${DEFAULT_AUDIO_PLAYER:-mp_liquid_glass}${NC}\n"
    hdr+="  • Auto-Play Mix on Startup:      ${ap_badge}\n"
    hdr+="  • Auto-Show Cover Art on Boot:   ${cov_badge}\n"
    hdr+="  • Tracklist Window Viewer:       ${BOLD}${CYAN}${TRACKLIST_VIEWER:-console}${NC} (Dedicated Window)\n"
    hdr+="  • Startup Mix Selection Mode:    ${BOLD}${CYAN}${AUTO_PLAY_MIX_SELECTION:-latest}${NC} (Newest converted mix, or Random)\n"
    hdr+="  • Default Video Player:          ${BOLD}${GREEN}${DEFAULT_VIDEO_PLAYER:-vlc}${NC}\n"
    hdr+="  • Startup YouTube Autoplay:      ${yt_badge} ${DIM}(Plays only when mix audio is playing)${NC}\n"
    [ -n "${STARTUP_YOUTUBE_URL:-}" ] && hdr+="  • Startup YouTube URL:           ${CYAN}${STARTUP_YOUTUBE_URL}${NC}\n"
    hdr+="  • Live Weather Banner:           ${w_badge} ${DIM}(${WEATHER_LOCATION:-Swansea, UK})${NC}\n"
    hdr+="  • Liquid Glass Mode Backend:     ${BOLD}${CYAN}${lg_backend_display}${NC} ${DIM}${lg_info}${NC}\n"
    hdr+="  • Config File Location:          ${DIM}${SCRIPT_DIR}/config.env${NC}\n"
    local opts=(
        "1|Set Default Player to: MP Liquid Glass Audio Player|(Liquid Transparent Glass Mode) [${GREEN}Installed • Default${NC}]"
        "2|Set Default Player to: MP Audio Player|(Built-in Console Player, Animated EQ) [${GREEN}Installed${NC}]"
        "3|Set Default Player to: Audacious|(Audio Player) [${audacious_st}]"
        "4|Set Default Player to: cliamp|(Retro Terminal Player) [${cliamp_st}]"
        "5|Set Default Player to: Strawberry|(Music Player) [${straw_st}]"
        "6|Set Default Player to: VLC Media Player|[${vlc_st}]"
        "7|Set Default Player to: Haruna Media Player|[${haruna_st}]"
        "8|Set Default Player to: Kodi Entertainment Center|[${kodi_st}]"
        "9|Set Default Player to: foobar2000|(macOS & Windows) [${foobar_st}]"
        "10|Set Default Player to: Winamp|(Windows) [${winamp_st}]"
        "11|Set Default Player to: Apple Music|(macOS) [${music_st}]"
        "12|Set Default Player to: Audacity Audio Editor|[${audacity_st}]"
        "13|Set Default Player to: mpv Video/Audio Player|[${mpv_st}]"
        "14|Set Custom Audio Player Command / Binary|"
        "SEP|SEP|"
        "15|Toggle Auto-Play Mix on Startup|currently ${AUTO_PLAY_ON_STARTUP:-true}"
        "16|Toggle Auto-Show Cover Art on Startup|currently ${AUTO_SHOW_COVER_ON_STARTUP:-false}"
        "17|Toggle Startup Mix Selection (Latest vs Random)|currently ${AUTO_PLAY_MIX_SELECTION:-latest}"
        "18|Test-Play Latest Mix Right Now in Default Player|(${DEFAULT_AUDIO_PLAYER})"
        "19|Configure Tracklist Window Viewer|currently ${TRACKLIST_VIEWER:-console}"
        "20|Configure Default Video Player|currently ${DEFAULT_VIDEO_PLAYER:-vlc}"
        "21|Configure Startup YouTube URL & Autoplay|currently ${AUTO_PLAY_YOUTUBE_ON_STARTUP:-false}"
        "22|Configure Live Weather Banner & Location|currently ${WEATHER_LOCATION:-Swansea, UK}"
        "23|Configure Liquid Glass Backend|currently ${lg_backend_display} • OpenGL [Default] / Vulkan"
        "0|Return to Main Menu|(or Esc / q)"
    )
    run_interactive_submenu "DEFAULT AUDIO PLAYER & STARTUP AUTOPLAY CONFIGURATION" "$hdr" opts 0
    case "$REPLY" in
        1|liquid|glass|mp_liquid_glass|liquid_glass) DEFAULT_AUDIO_PLAYER="mp_liquid_glass"
            save_config_setting "DEFAULT_AUDIO_PLAYER" "mp_liquid_glass"
            echo -e "\n${GREEN}✓ Default audio player set to 'mp_liquid_glass' (MP Liquid Glass Audio Player) and saved to config.env!${NC}"
            sleep 1 ;;
        2|mp|mp_player|mpplayer|p|P) DEFAULT_AUDIO_PLAYER="mp_audio_player"
            save_config_setting "DEFAULT_AUDIO_PLAYER" "mp_audio_player"
            echo -e "\n${GREEN}✓ Default audio player set to 'mp_audio_player' (MP Audio Player) and saved to config.env!${NC}"
            sleep 1 ;;
        3|audacious) DEFAULT_AUDIO_PLAYER="audacious"
            save_config_setting "DEFAULT_AUDIO_PLAYER" "audacious"
            echo -e "\n${GREEN}✓ Default audio player set to 'audacious' and saved to config.env!${NC}"
            sleep 1 ;;
        4|cliamp) DEFAULT_AUDIO_PLAYER="cliamp"
            save_config_setting "DEFAULT_AUDIO_PLAYER" "cliamp"
            echo -e "\n${GREEN}✓ Default audio player set to 'cliamp' and saved to config.env!${NC}"
            sleep 1 ;;
        5|strawberry) DEFAULT_AUDIO_PLAYER="strawberry"
            save_config_setting "DEFAULT_AUDIO_PLAYER" "strawberry"
            echo -e "\n${GREEN}✓ Default audio player set to 'strawberry' and saved to config.env!${NC}"
            sleep 1 ;;
        6|vlc) DEFAULT_AUDIO_PLAYER="vlc"
            save_config_setting "DEFAULT_AUDIO_PLAYER" "vlc"
            echo -e "\n${GREEN}✓ Default audio player set to 'vlc' and saved to config.env!${NC}"
            sleep 1 ;;
        7|haruna) DEFAULT_AUDIO_PLAYER="haruna"
            save_config_setting "DEFAULT_AUDIO_PLAYER" "haruna"
            echo -e "\n${GREEN}✓ Default audio player set to 'haruna' and saved to config.env!${NC}"
            sleep 1 ;;
        8|kodi) DEFAULT_AUDIO_PLAYER="kodi"
            save_config_setting "DEFAULT_AUDIO_PLAYER" "kodi"
            echo -e "\n${GREEN}✓ Default audio player set to 'kodi' and saved to config.env!${NC}"
            sleep 1 ;;
        9|foobar|foobar2000) DEFAULT_AUDIO_PLAYER="foobar2000"
            save_config_setting "DEFAULT_AUDIO_PLAYER" "foobar2000"
            echo -e "\n${GREEN}✓ Default audio player set to 'foobar2000' and saved to config.env!${NC}"
            sleep 1 ;;
        10|winamp) DEFAULT_AUDIO_PLAYER="winamp"
            save_config_setting "DEFAULT_AUDIO_PLAYER" "winamp"
            echo -e "\n${GREEN}✓ Default audio player set to 'winamp' and saved to config.env!${NC}"
            sleep 1 ;;
        11|music|"apple music")
            DEFAULT_AUDIO_PLAYER="music"
            save_config_setting "DEFAULT_AUDIO_PLAYER" "music"
            echo -e "\n${GREEN}✓ Default audio player set to 'music' (Apple Music) and saved to config.env!${NC}"
            sleep 1
            ;;
        12|audacity) DEFAULT_AUDIO_PLAYER="audacity"
            save_config_setting "DEFAULT_AUDIO_PLAYER" "audacity"
            echo -e "\n${GREEN}✓ Default audio player set to 'audacity' and saved to config.env!${NC}"
            sleep 1
            ;;
        13|mpv) DEFAULT_AUDIO_PLAYER="mpv"
            save_config_setting "DEFAULT_AUDIO_PLAYER" "mpv"
            echo -e "\n${GREEN}✓ Default audio player set to 'mpv' and saved to config.env!${NC}"
            sleep 1
            ;;
        14) read -r -p "Enter custom audio player executable command: " cust_p
            if [ -n "$cust_p" ]; then
                DEFAULT_AUDIO_PLAYER="$cust_p"
                save_config_setting "DEFAULT_AUDIO_PLAYER" "$cust_p"
                echo -e "\n${GREEN}✓ Default audio player set to '${cust_p}' and saved to config.env!${NC}"
                sleep 1.2
            fi ;;
        15) if [ "${AUTO_PLAY_ON_STARTUP:-true}" = "true" ]; then AUTO_PLAY_ON_STARTUP="false"; else AUTO_PLAY_ON_STARTUP="true"; fi
            save_config_setting "AUTO_PLAY_ON_STARTUP" "$AUTO_PLAY_ON_STARTUP"
            echo -e "\n${GREEN}✓ Startup autoplay toggled to: ${AUTO_PLAY_ON_STARTUP}!${NC}"
            sleep 1 ;;
        16) if [ "${AUTO_SHOW_COVER_ON_STARTUP:-false}" = "true" ]; then AUTO_SHOW_COVER_ON_STARTUP="false"; else AUTO_SHOW_COVER_ON_STARTUP="true"; fi
            save_config_setting "AUTO_SHOW_COVER_ON_STARTUP" "$AUTO_SHOW_COVER_ON_STARTUP"
            echo -e "\n${GREEN}✓ Auto-show cover art toggled to: ${AUTO_SHOW_COVER_ON_STARTUP}!${NC}"
            sleep 1 ;;
        17) if [ "${AUTO_PLAY_MIX_SELECTION:-latest}" = "latest" ]; then AUTO_PLAY_MIX_SELECTION="random"; else AUTO_PLAY_MIX_SELECTION="latest"; fi
            save_config_setting "AUTO_PLAY_MIX_SELECTION" "$AUTO_PLAY_MIX_SELECTION"
            echo -e "\n${GREEN}✓ Startup mix selection toggled to: ${AUTO_PLAY_MIX_SELECTION}!${NC}"
            sleep 1 ;;
        18) echo -e "\n${BOLD}${YELLOW}Testing startup playback right now with player: ${DEFAULT_AUDIO_PLAYER}...${NC}\n"
            execute_startup_autoplay
            press_enter
            ;;
        19) configure_tracklist_viewer ;;
        20) configure_default_video_player ;;
        21) configure_startup_youtube ;;
        22) manage_weather_menu ;;
        23|liquid-backend|glass-backend) configure_liquid_glass_backend ;;
        0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
        *) echo -e "\n${RED}Invalid choice!${NC}"; sleep 1.2 ;;
    esac
done
}
configure_tracklist_viewer() {
local opts=("1|console|(Default OS Console • Entirely Borderless Window on Bazzite Linux)" "2|auto|(External GUI Editor: KWrite/Kate on KDE, TextEdit on macOS, Notepad on Windows)" "3|kwrite|(KDE Lightweight Dedicated Editor Window)" "4|kate|(KDE Advanced Text Editor - New Window)" "5|gedit|(GNOME Text Editor - New Window)" "6|mousepad|(XFCE Lightweight Text Editor)" "7|konsole|(Standard Konsole Window with less viewer)" "8|xdg-open|(Desktop Environment Default MIME Handler)" "9|Custom Text Viewer / Editor Executable Command|" "0|Cancel|(or Esc / q)")
run_interactive_submenu "CONFIGURE DEDICATED TRACKLIST WINDOW VIEWER" "  Current Viewer: ${BOLD}${GREEN}${TRACKLIST_VIEWER:-console}${NC}\n" opts 0
case "$REPLY" in 1) TRACKLIST_VIEWER="console" ;; 2) TRACKLIST_VIEWER="auto" ;; 3) TRACKLIST_VIEWER="kwrite" ;; 4) TRACKLIST_VIEWER="kate" ;; 5) TRACKLIST_VIEWER="gedit" ;; 6) TRACKLIST_VIEWER="mousepad" ;; 7) TRACKLIST_VIEWER="konsole" ;; 8) TRACKLIST_VIEWER="xdg-open" ;; 9) read -r -p "Enter custom text viewer command: " cust_tv; [ -n "$cust_tv" ] && TRACKLIST_VIEWER="$cust_tv" ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) return 0 ;; esac
save_config_setting "TRACKLIST_VIEWER" "$TRACKLIST_VIEWER"
echo -e "\n${GREEN}✓ Tracklist window viewer set to '${TRACKLIST_VIEWER}' and saved to config.env!${NC}"
sleep 1.2
}
configure_default_video_player() {
local opts=("1|vlc|(VLC Media Player • Recommended)" "2|mpv|(High-performance minimalist player)" "3|haruna|(KDE Qt/QML Video Player)" "4|kodi|(Kodi Media Center)" "5|Custom video player command / executable|" "0|Cancel|(or Esc / q)")
run_interactive_submenu "CONFIGURE DEFAULT VIDEO PLAYER" "  Current Video Player: ${BOLD}${GREEN}${DEFAULT_VIDEO_PLAYER:-vlc}${NC}\n" opts 0
case "$REPLY" in 1) DEFAULT_VIDEO_PLAYER="vlc" ;; 2) DEFAULT_VIDEO_PLAYER="mpv" ;; 3) DEFAULT_VIDEO_PLAYER="haruna" ;; 4) DEFAULT_VIDEO_PLAYER="kodi" ;; 5) read -r -p "Enter custom video player command: " cust_vp; [ -n "$cust_vp" ] && DEFAULT_VIDEO_PLAYER="$cust_vp" ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) return 0 ;; esac
save_config_setting "DEFAULT_VIDEO_PLAYER" "$DEFAULT_VIDEO_PLAYER"
echo -e "\n${GREEN}✓ Default video player set to '${DEFAULT_VIDEO_PLAYER}' and saved to config.env!${NC}"
sleep 1.2
}
configure_startup_youtube() {
while true; do
    local cur_yt="${RED}DISABLED${NC}"
    [ "${AUTO_PLAY_YOUTUBE_ON_STARTUP:-false}" = "true" ] && cur_yt="${GREEN}ENABLED${NC}"
    local hdr="  • Startup YouTube Autoplay: ${cur_yt}\n  • Note: Autoplays ONLY if a mix is playing already in a music player!\n\n  Current YouTube URL: ${CYAN}${STARTUP_YOUTUBE_URL:-None}${NC}\n"
    local opts=("1|Toggle Autoplay On / Off|currently ${AUTO_PLAY_YOUTUBE_ON_STARTUP:-false}" "2|Set / Change Custom YouTube Video URL|" "3|Clear YouTube URL & Disable Autoplay|" "0|Cancel|(or Esc / q)")
    run_interactive_submenu "CONFIGURE STARTUP CUSTOM YOUTUBE VIDEO AUTOPLAY" "$hdr" opts 0
    case "$REPLY" in
        1) if [ "${AUTO_PLAY_YOUTUBE_ON_STARTUP:-false}" = "true" ]; then AUTO_PLAY_YOUTUBE_ON_STARTUP="false"; else AUTO_PLAY_YOUTUBE_ON_STARTUP="true"; fi
            save_config_setting "AUTO_PLAY_YOUTUBE_ON_STARTUP" "$AUTO_PLAY_YOUTUBE_ON_STARTUP"
            echo -e "\n${GREEN}✓ Startup YouTube autoplay set to: ${AUTO_PLAY_YOUTUBE_ON_STARTUP}!${NC}"
            sleep 1
            ;;
        2) echo ""
            read -r -p "Enter YouTube video URL (e.g. https://www.youtube.com/watch?v=...): " new_yt
            if [ -n "$new_yt" ]; then
                STARTUP_YOUTUBE_URL="$new_yt"
                AUTO_PLAY_YOUTUBE_ON_STARTUP="true"
                save_config_setting "STARTUP_YOUTUBE_URL" "$STARTUP_YOUTUBE_URL"
                save_config_setting "AUTO_PLAY_YOUTUBE_ON_STARTUP" "true"
                echo -e "\n${GREEN}✓ Startup YouTube URL updated and enabled!${NC}"
                sleep 1.2
            fi
            ;;
        3) STARTUP_YOUTUBE_URL=""
            AUTO_PLAY_YOUTUBE_ON_STARTUP="false"
            save_config_setting "STARTUP_YOUTUBE_URL" ""
            save_config_setting "AUTO_PLAY_YOUTUBE_ON_STARTUP" "false"
            echo -e "\n${YELLOW}✓ Startup YouTube URL cleared and disabled.${NC}"
            sleep 1.2
            ;;
        0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
        *) return 0 ;;
    esac
done
}
manage_bluetooth_audio() {
local bt_py="$SCRIPT_DIR/scripts/monitor_bluetooth_audio.py"; [ ! -f "$bt_py" ] && bt_py="$SCRIPT_DIR/monitor_bluetooth_audio.py"; if [ ! -f "$bt_py" ]; then echo -e "${RED}Error: monitor_bluetooth_audio.py not found!${NC}"; press_enter; return 1; fi; local status_hdr; status_hdr="$(python3 "$bt_py" --status 2>/dev/null || true)"; local opts=("1|Intelligently Route / Switch to Bluetooth Audio Now|" "2|Revert Audio to Primary Fallback Output|(HDMI / Speakers)" "3|Run Live Bluetooth Audio Monitor in Terminal|" "0|Return to Previous Menu|(or Esc / q)"); while true; do run_interactive_submenu "BLUETOOTH AUDIO & INTELLIGENT STREAM ROUTER" "${status_hdr:+${status_hdr}\n}" opts 0; case "$REPLY" in 1) python3 "$bt_py" --route; status_hdr="$(python3 "$bt_py" --status 2>/dev/null || true)"; press_enter; ;; 2) python3 "$bt_py" --revert; status_hdr="$(python3 "$bt_py" --status 2>/dev/null || true)"; press_enter; ;; 3) python3 "$bt_py" --monitor ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) return 0 ;; esac; done
}
manage_audio_players() {
while true; do
    local current_datetime; current_datetime=$(date "+%A, %B %d, %Y  •  %T %Z")
    local hdr="       ${BOLD}${CYAN}📅 ${current_datetime}${NC}\n\n"
    if get_mp_audio_player_track_info 2>/dev/null; then
        local st_badge; case "$MP_PLAYER_STATE" in playing) st_badge="${BOLD}${GREEN}▶ PLAYING${NC}" ;; paused)  st_badge="${BOLD}${YELLOW}⏸ PAUSED${NC}" ;; stopped) st_badge="${BOLD}${RED}⏹ STOPPED${NC}" ;; *)       st_badge="${BOLD}${CYAN}${MP_PLAYER_STATE^^}${NC}" ;; esac
        local m_badge=""; [ "$MP_PLAYER_MODE" = "MUSIC" ] && m_badge=" ${BOLD}${GREEN}[MUSIC MODE - DJ TRACKS]${NC}"
        local rec_badge=""; [ "${MP_PLAYER_RECORDING:-false}" = "true" ] && rec_badge=" ${BOLD}${RED}● REC${NC}"
        hdr+="  MP Audio Player:   ${st_badge}${m_badge}${rec_badge} [${MP_PLAYER_POS_FMT} / ${MP_PLAYER_DUR_FMT}] (${MP_PLAYER_PROGRESS_PCT}%) ${CYAN}${MP_PLAYER_MINI_EQ}${NC}\n"
        hdr+="  Current Track:     ${BOLD}${YELLOW}${MP_PLAYER_TITLE}${NC}\n"
        [ -n "$MP_PLAYER_RESOLVED_PATH" ] && hdr+="  Active File Path:  ${BOLD}${CYAN}${MP_PLAYER_RESOLVED_PATH}${NC}\n"
        hdr+="  --------------------------------------------------\n"
    elif get_audacious_track_info 2>/dev/null; then
        local st_badge; case "$AUDACIOUS_STATE" in playing) st_badge="${BOLD}${GREEN}▶ PLAYING${NC}" ;; paused)  st_badge="${BOLD}${YELLOW}⏸ PAUSED${NC}" ;; stopped) st_badge="${BOLD}${RED}⏹ STOPPED${NC}" ;; *)       st_badge="${BOLD}${CYAN}${AUDACIOUS_STATE^^}${NC}" ;; esac
        hdr+="  Audacious Player:  ${st_badge} [${AUDACIOUS_POS_FMT} / ${AUDACIOUS_DUR_FMT}] (${AUDACIOUS_PROGRESS_PCT}%)\n"
        hdr+="  Current Track:     ${BOLD}${YELLOW}${AUDACIOUS_TITLE}${NC}${AUDACIOUS_ARTIST:+ - $AUDACIOUS_ARTIST}\n"
        [ -n "$AUDACIOUS_RESOLVED_PATH" ] && hdr+="  Active File Path:  ${BOLD}${CYAN}${AUDACIOUS_RESOLVED_PATH}${NC}\n"
        hdr+="  --------------------------------------------------\n"
    elif get_cliamp_track_info 2>/dev/null; then
        local st_badge; case "$CLIAMP_STATE" in playing) st_badge="${BOLD}${GREEN}▶ PLAYING${NC}" ;; paused)  st_badge="${BOLD}${YELLOW}⏸ PAUSED${NC}" ;; stopped) st_badge="${BOLD}${RED}⏹ STOPPED${NC}" ;; *)       st_badge="${BOLD}${CYAN}${CLIAMP_STATE}${NC}" ;; esac
        hdr+="  cliamp Player:     ${st_badge} [${CLIAMP_POS_FMT} / ${CLIAMP_DUR_FMT}] (${CLIAMP_PROGRESS_PCT}%)\n"
        hdr+="  Current Track:     ${BOLD}${YELLOW}${CLIAMP_TITLE}${NC} - ${CLIAMP_ARTIST}\n"
        hdr+="  Active File Path:  ${BOLD}${CYAN}${CLIAMP_RESOLVED_PATH}${NC}\n"
        hdr+="  --------------------------------------------------\n"
    fi
    local fb_badge="${YELLOW}[macOS & Windows]${NC}" wa_badge="${YELLOW}[Windows Only]${NC}" am_badge="${YELLOW}[macOS Only]${NC}" ap_badge="${YELLOW}[macOS Only]${NC}"
    if [ "$OS_TYPE" = "macos" ]; then
        [ -d "/Applications/foobar2000.app" ] && fb_badge="${GREEN}✓ INSTALLED${NC}"
        am_badge="${GREEN}✓ macOS APP${NC}"; ap_badge="${GREEN}✓ macOS APP${NC}"
    elif [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; then
        ([ -f "/c/Program Files/foobar2000/foobar2000.exe" ] || command -v foobar2000.exe &>/dev/null) && fb_badge="${GREEN}✓ INSTALLED${NC}"
        ([ -f "/c/Program Files (x86)/Winamp/winamp.exe" ] || [ -f "/c/Program Files/Winamp/winamp.exe" ] || command -v winamp.exe &>/dev/null) && wa_badge="${GREEN}✓ INSTALLED${NC}"
    fi
    local opts=(
        "1|Play Mix/Audio File (MP Audio Player)|(Built-in Audio Player, Animated EQ)"
        "2|Launch Audacious Audio Player (New Window)|(audacious / org.atheme.audacious)"
        "3|Cliamp Music Player & Current Track Info|(Now Playing Path, Controls & Launch)"
        "4|Launch VLC Media Player|(vlc / org.videolan.VLC)"
        "5|Launch Haruna Media Player|(org.kde.haruna)"
        "6|Launch Kodi Entertainment Center|(tv.kodi.Kodi)"
        "7|Launch Strawberry Music Player (Legacy)|(strawberry)"
        "8|Launch foobar2000 Player|${fb_badge}"
        "9|Launch Winamp Player|${wa_badge}"
        "10|Launch Apple Music Player|${am_badge}"
        "11|Launch Apple Podcasts App|${ap_badge}"
        "12|Launch Audacity Audio Editor|(audacity)"
        "13|Show Connected USB MIDI Devices|(list-midi-devices)"
        "14|Configure Default Audio Player & Startup Autoplay|(Current: ${DEFAULT_AUDIO_PLAYER:-mp_audio_player})"
        "15|View Playing Mix Audio Specifications & Stream Metadata|(Bit Depth, Sample Rate, Codec, Title)"
        "16|Manage Bluetooth Audio & Auto Stream Routing|(Intelligent BT Monitor, Auto-Switch)"
        "17|Configure Standalone Liquid Glass Player Backend|(Current: ${LIQUID_GLASS_BACKEND:-opengl^^})"
        "18|Open a Playlist in the MP Audio Player|(.m3u / .m3u8 / .xspf / .pls / .json — replaces the open list)"
        "19|Export the MP Audio Player Playlist|(M3U / M3U8 / XSPF / PLS / JSON — honours a search filter)"
        "0|Return to Main Menu|(or Esc / q)"
    )
    run_interactive_submenu "AUDIO PLAYERS & PLAYBACK SUITE" "$hdr" opts 0
    case "$REPLY" in
        1|mp|mp_player|mpplayer|p|P) manage_mp_audio_player --mix-archive-mode ;;
        2|audacious) launch_audacious ;;
        3|cliamp) manage_cliamp ;;
        4|vlc) launch_vlc ;;
        5|haruna) launch_haruna ;;
        6|kodi) launch_kodi ;;
        7|strawberry) launch_strawberry ;;
        8|foobar|foobar2000) launch_foobar2000 ;;
        9|winamp) launch_winamp ;;
        10|music|"apple music") launch_apple_music ;;
        11|podcasts|"apple podcasts") launch_apple_podcasts ;;
        12|audacity) launch_audacity ;;
        13|midi) list_usb_midi_devices ;;
        14|config|setup) configure_audio_player_and_startup ;;
        15|meta|metadata) inspect_playing_audio_file ;;
        16|bt|bluetooth|"bluetooth audio") manage_bluetooth_audio ;;
        17|liquid|glass|backend) configure_liquid_glass_backend ;;
        18|open-playlist|open) open_playlist_in_mp_player_cli ;;
        19|export-playlist|export) export_playlist_from_mp_player_cli ;;
        0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
        *) echo -e "\n${RED}Invalid choice!${NC}"; sleep 1.5 ;;
    esac
done
}
manage_visualizer_screensaver() {
    local saver_py="$SCRIPT_DIR/scripts/mp_visualizer_idle_saver.py"
    local vis_py="$SCRIPT_DIR/scripts/MP_Liquid_Visualizer.py"
    if [ ! -f "$saver_py" ]; then
        echo -e "\n${RED}Error: scripts/mp_visualizer_idle_saver.py was not found in ${SCRIPT_DIR}!${NC}\n"
        press_enter
        return 1
    fi
    local py="${MP_PY_BIN:-python3}"
    local pyw="$py"
    case "$py" in
        *python.exe)
            [ -f "${py%python.exe}pythonw.exe" ] && pyw="${py%python.exe}pythonw.exe"
            ;;
    esac
    case "${OS_TYPE:-}" in
        linux|macos|windows|freebsd) ;;
        *)
            echo -e "\n${YELLOW}The MP Visualizer screen saver is available on Linux, macOS and Windows 10/11.${NC}"
            echo -e "${DIM}Current platform: ${OS_TYPE:-unknown}${NC}\n"
            press_enter
            return 1
            ;;
    esac
    local opts=()
    while true; do
        local idle_seconds="" dwell_seconds="" state_line="" running_line="" saver_hdr=""
        idle_seconds="${MP_SAVER_IDLE:-300}"
        dwell_seconds="${MP_SAVER_DWELL:-45}"
        if [ -f "$HOME/.config/mix-manager/visualizer_idle_saver.json" ]; then
            state_line="$(grep -o '"idle_threshold": [0-9.]*' "$HOME/.config/mix-manager/visualizer_idle_saver.json" 2>/dev/null | head -1 | grep -o '[0-9.]*$' || true)"
            [ -n "$state_line" ] && idle_seconds="$state_line"
            dwell_seconds="$(grep -o '"dwell": [0-9.]*' "$HOME/.config/mix-manager/visualizer_idle_saver.json" 2>/dev/null | head -1 | grep -o '[0-9.]*$' || echo "$dwell_seconds")"
        fi
        if "$py" "$saver_py" --status 2>/dev/null | grep -q RUNNING; then
            running_line="${GREEN}● RUNNING${NC}"
        else
            running_line="${RED}○ STOPPED${NC}"
        fi
        saver_hdr="  ${BOLD}${CYAN}Mode:${NC}              Fullscreen MP Visualizer, exits on any key or mouse movement\n"
        saver_hdr+="  ${BOLD}${CYAN}Presets:${NC}           Cycles through every installed preset automatically\n"
        saver_hdr+="  ${BOLD}${CYAN}Idle Threshold:${NC}    ${idle_seconds}s of inactivity before it starts\n"
        saver_hdr+="  ${BOLD}${CYAN}Preset Dwell:${NC}      ${dwell_seconds}s held on each preset\n"
        saver_hdr+="  ${BOLD}${CYAN}Daemon Status:${NC}     ${running_line}\n"
        opts=(
            "1|Preview Screen Saver Now|(fullscreen, press any key to exit)"
            "2|Start Idle Auto-Launch Daemon|(uses the thresholds above)"
            "3|Stop Idle Auto-Launch Daemon|"
            "4|Show Daemon Status|"
            "5|Change Idle Threshold|currently ${idle_seconds}s"
            "6|Change Preset Dwell|currently ${dwell_seconds}s"
            "7|Install Autostart at Login|(daemon launches automatically)"
            "8|Remove Autostart at Login|"
            "0|Return to Previous Menu|(or Esc / q)"
        )
        run_interactive_submenu "MP VISUALIZER — DESKTOP SCREEN SAVER (IDLE AUTO-LAUNCH)" "$saver_hdr" opts 0
        case "$REPLY" in
            1)
                echo -e "\n${BOLD}${CYAN}Starting screen saver preview — press any key or move the mouse to exit...${NC}\n"
                [ -f "$vis_py" ] && "$py" "$vis_py" --screensaver --saver-dwell "$dwell_seconds"
                press_enter
                ;;
            2)
                mkdir -p "$HOME/.config/mix-manager"
                nohup "$pyw" "$saver_py" --idle "$idle_seconds" --dwell "$dwell_seconds" \
                    >> "$HOME/.config/mix-manager/visualizer_idle_saver.log" 2>&1 &
                disown
                sleep 1
                echo -e "\n${GREEN}✔ Idle auto-launch daemon started (${idle_seconds}s threshold).${NC}"
                sleep 1
                ;;
            3)
                "$py" "$saver_py" --stop
                press_enter
                ;;
            4)
                "$py" "$saver_py" --status
                press_enter
                ;;
            5)
                local new_idle
                read -r -p "Idle seconds before the saver starts [default 300]: " new_idle
                new_idle="${new_idle:-300}"
                if [[ "$new_idle" =~ ^[0-9]+$ ]]; then
                    echo "$new_idle" > "$HOME/.config/mix-manager/visualizer_idle_threshold" 2>/dev/null || true
                    echo -e "\n${GREEN}✔ Idle threshold set to ${new_idle}s. Restart the daemon to apply.${NC}"
                else
                    echo -e "\n${RED}Please enter a whole number of seconds.${NC}"
                fi
                sleep 1
                ;;
            6)
                local new_dwell
                read -r -p "Seconds to hold each preset [default 45]: " new_dwell
                new_dwell="${new_dwell:-45}"
                if [[ "$new_dwell" =~ ^[0-9]+$ ]]; then
                    echo "$new_dwell" > "$HOME/.config/mix-manager/visualizer_dwell" 2>/dev/null || true
                    echo -e "\n${GREEN}✔ Preset dwell set to ${new_dwell}s. Restart the daemon to apply.${NC}"
                else
                    echo -e "\n${RED}Please enter a whole number of seconds.${NC}"
                fi
                sleep 1
                ;;
            7)
                if [ "${OS_TYPE:-}" = "windows" ]; then
                    powershell.exe -NoProfile -ExecutionPolicy Bypass \
                        -File "$SCRIPT_DIR/scripts/windows_screensaver_autostart.ps1" \
                        -Action Install -Python "$pyw" -Script "$saver_py" \
                        -Idle "$idle_seconds" -Dwell "$dwell_seconds" || true
                    echo -e "\n${GREEN}✔ Windows Startup shortcut installed for the screen saver daemon.${NC}"
                elif [ "${OS_TYPE:-}" = "macos" ]; then
                    local plist="$HOME/Library/LaunchAgents/com.mplanetarian.mp-visualizer-screensaver.plist"
                    mkdir -p "${plist%/*}"
                    cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.mplanetarian.mp-visualizer-screensaver</string>
  <key>ProgramArguments</key><array>
    <string>$pyw</string><string>$saver_py</string>
    <string>--idle</string><string>$idle_seconds</string>
    <string>--dwell</string><string>$dwell_seconds</string>
  </array>
  <key>RunAtLoad</key><true/>
</dict></plist>
PLIST
                    echo -e "\n${GREEN}✔ macOS login agent installed:${NC} ${plist}"
                else
                    local autostart_dir="$HOME/.config/autostart"
                    mkdir -p "$autostart_dir"
                    cat > "$autostart_dir/mp-visualizer-screensaver.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=MP Visualizer Idle Screen Saver
Comment=Launches the MP Visualizer as a screensaver after desktop inactivity
Exec="$pyw" "$saver_py" --idle ${idle_seconds} --dwell ${dwell_seconds} --saver-pools all
Terminal=false
X-GNOME-Autostart-enabled=true
Categories=Graphics;
DESKTOP
                    echo -e "\n${GREEN}✔ Autostart entry installed:${NC} ${autostart_dir}/mp-visualizer-screensaver.desktop"
                fi
                sleep 1
                ;;
            8)
                if [ "${OS_TYPE:-}" = "windows" ]; then
                    powershell.exe -NoProfile -ExecutionPolicy Bypass \
                        -File "$SCRIPT_DIR/scripts/windows_screensaver_autostart.ps1" \
                        -Action Remove >/dev/null 2>&1 || true
                elif [ "${OS_TYPE:-}" = "macos" ]; then
                    rm -f "$HOME/Library/LaunchAgents/com.mplanetarian.mp-visualizer-screensaver.plist"
                else
                    rm -f "$HOME/.config/autostart/mp-visualizer-screensaver.desktop"
                fi
                echo -e "\n${GREEN}✔ Autostart entry removed.${NC}"
                sleep 1
                ;;
            0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
            *) echo -e "\n${RED}Invalid selection.${NC}"; sleep 1 ;;
        esac
    done
}

manage_visual_media_launchers() {
local opts=("1|Launch MP_Liquid_Visualizer — 3D Vulkan Audio-Reactive Visualizer|1094x734 on macOS, the Liquid Player size on Linux, 700x700 elsewhere Borderless • Cosmic Dreamworlds / Orbital Void Reflux" "2|Select MP_Liquid_Visualizer Preset|(Cosmic Dreamworlds / Orbital Void Reflux)" "3|Launch Video Playlists|(NFT Videos in VLC)" "4|Launch Specific Video in Default Video Player|(${DEFAULT_VIDEO_PLAYER:-vlc})" "5|Launch GIMP Image Editor|(gimp / org.gimp.GIMP)" "6|Launch Electric Sheep Generative Screensaver|(electricsheep / infinidream)" "7|Launch GeeXLab Demo Launcher|(FurMark_linux64/demo_launcher.sh)" "8|MP Visualizer Screen Saver|(Idle Auto-Launch • Fullscreen • Preset Cycle)" "0|Return to Main Menu|(or Esc / q)"); while true; do run_interactive_submenu "VISUAL, VIDEO & ART LAUNCHERS SUITE" "" opts 0; case "$REPLY" in 1|z|Z|visualizer|liquid-visualizer) launch_mp_liquid_visualizer ;; 2|preset|presets) manage_mp_liquid_visualizer_presets ;; 3) launch_video_playlists ;; 4) manage_video_dispatcher ;; 5) launch_gimp ;; 6) launch_electricsheep ;; 7) launch_geexlab_demos ;; 8|screensaver|saver|idle-saver) manage_visualizer_screensaver ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid choice!${NC}"; sleep 1; ;; esac; done
}
manage_live_monitors() {
local opts=("1|Launch Live Tracklist Monitor|(SOF_Live_Tracker.sh)" "2|Launch DJ Live Monitor & Audio Recorder|(New Window - CPU, Tracks, Audio I/O)" "3|Launch Live File Transfer Monitor|(transfer-monitor)" "4|Launch Chrome Upload Monitor|(Podcast Connect / Web Uploads)" "5|View Running Background Tasks|(Track and inspect background jobs)" "6|Live Audio & Video Output Conversion Monitor|(MP_Mix_Manager_Audio_File_Output_Monitor.py)" "0|Return to Main Menu|(or Esc / q)"); while true; do run_interactive_submenu "LIVE SESSION & STREAM MONITORS SUITE" "" opts 0; case "$REPLY" in 1) echo -e "\n${BOLD}${YELLOW}Launching Live Tracklist Monitor (Press Ctrl+C to return)...${NC}\n"; sleep 0.8; trap ':' INT; run_sub_script "SOF_Live_Tracker.sh"; trap 'exit_mix_manager' INT; press_enter; ;; 2) launch_dj_monitor_window ;; 3) echo -e "\n${BOLD}${YELLOW}Launching Live File Transfer Monitor (Press Ctrl+C to return)...${NC}\n"; sleep 0.8; trap ':' INT; if command -v transfer-monitor &>/dev/null; then transfer-monitor; elif [ -x "$HOME/.local/bin/transfer-monitor" ]; then "$HOME/.local/bin/transfer-monitor"; else echo -e "${RED}Error: transfer-monitor command not found in PATH or ~/.local/bin!${NC}"; fi; trap 'exit_mix_manager' INT; press_enter ;; 4) echo -e "\n${BOLD}${YELLOW}Launching Chrome Upload Monitor (Press Ctrl+C to return)...${NC}\n"; sleep 0.8; trap ':' INT; if command -v chrome-upload-monitor &>/dev/null; then chrome-upload-monitor; elif [ -x "$HOME/.local/bin/chrome-upload-monitor" ]; then "$HOME/.local/bin/chrome-upload-monitor"; elif [ -x "./scripts/chrome_upload_monitor.py" ]; then python3 ./scripts/chrome_upload_monitor.py; elif [ -x "$SCRIPT_DIR/scripts/chrome_upload_monitor.py" ]; then python3 "$SCRIPT_DIR/scripts/chrome_upload_monitor.py"; elif [ -x "./scripts/Monitor_Chrome_Uploads.sh" ]; then ./scripts/Monitor_Chrome_Uploads.sh; elif [ -x "$SCRIPT_DIR/scripts/Monitor_Chrome_Uploads.sh" ]; then "$SCRIPT_DIR/scripts/Monitor_Chrome_Uploads.sh"; else echo -e "${RED}Error: chrome-upload-monitor command not found in PATH or ~/.local/bin!${NC}"; fi; trap 'exit_mix_manager' INT; press_enter ;; 5) view_tasks; press_enter ;; 6) local mon_py="$SCRIPT_DIR/scripts/MP_Mix_Manager_Audio_File_Output_Monitor.py"; [ ! -f "$mon_py" ] && mon_py="$SCRIPT_DIR/scripts/MP_Mix_Manager_Audio_File_Output_Monitor.py"; if [ -f "$mon_py" ]; then python3 "$mon_py"; else echo -e "${RED}Error: MP_Mix_Manager_Audio_File_Output_Monitor.py not found!${NC}"; press_enter; fi ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid choice!${NC}"; sleep 1; ;; esac; done
}
manage_system_process_monitors() {
local opts=("1|Launch Resource Monitor|btop • CPU, RAM, Disks, Network" "2|Launch GPU Process Monitor|nvtop • NVIDIA / AMD / Intel GPU VRAM & Cores" "3|Launch System Process Monitor|top • Standard UNIX Process Table" "0|Return to Main Menu|(or Esc / q)"); while true; do run_interactive_submenu "SYSTEM & HARDWARE PROCESS MONITORS" "" opts 0; case "$REPLY" in 1) echo -e "\n${BOLD}${YELLOW}Launching btop Resource Monitor (Press 'q' to exit)...${NC}\n"; sleep 0.5; trap ':' INT; if command -v btop &>/dev/null; then _sync_btop_theme "$CURRENT_THEME"; btop; else echo -e "${RED}Error: btop command not found in PATH!${NC}"; press_enter; fi; trap 'exit_mix_manager' INT ;; 2) echo -e "\n${BOLD}${YELLOW}Launching nvtop GPU Monitor (Press 'q' to exit)...${NC}\n"; sleep 0.5; trap ':' INT; if command -v nvtop &>/dev/null; then nvtop; else echo -e "${RED}Error: nvtop command not found in PATH!${NC}"; press_enter; fi; trap 'exit_mix_manager' INT ;; 3) echo -e "\n${BOLD}${YELLOW}Launching top Process Monitor (Press 'q' to exit)...${NC}\n"; sleep 0.5; trap ':' INT; if command -v top &>/dev/null; then top; else echo -e "${RED}Error: top command not found in PATH!${NC}"; press_enter; fi; trap 'exit_mix_manager' INT ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid choice!${NC}"; sleep 1; ;; esac; done
}
run_bash_cli() {
local user_cmd; while true; do local opts=("1|Open an Interactive Bash Shell Session|(type 'exit' to return to the Manager)" "2|Execute a Single Bash Command and Return|" "0|Return to Main Menu|(or Esc / q)"); run_interactive_submenu "INTERACTIVE BASH CLI RUNNER" "" opts 0; case "$REPLY" in 1) echo -e "\n${BOLD}${GREEN}Spawning interactive Bash subshell. Type 'exit' to return.${NC}\n"; export PS1="\[\033[01;32m\][MixManager-CLI] \[\033[01;34m\]\w\[\033[00m\]\$ "; bash --norc -i 2>/dev/null || bash -i; echo -e "\n${GREEN}Returned from Bash subshell.${NC}"; sleep 1 ;; 2) echo ""; read -r -p "Enter Bash command to execute: " user_cmd; if [ -n "$user_cmd" ]; then echo -e "\n${BOLD}${YELLOW}Executing:${NC} $user_cmd\n"; eval "$user_cmd"; echo ""; press_enter; fi ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid choice!${NC}"; sleep 1.2 ;; esac; done
}
set_sensorium_desktop_wallpaper() {
    local py="" root="${SCRIPT_DIR:-}"
    if declare -F _rainbow_python >/dev/null 2>&1; then
        py="$(_rainbow_python 2>/dev/null || true)"
    fi
    [ -z "$py" ] && py="${MP_PY_BIN:-}"
    if [ -z "$py" ] || [ ! -f "$py" ]; then
        echo -e "${RED}Python was not found, so the wallpaper was not changed.${NC}"
        return 1
    fi
    echo -e "${BOLD}${CYAN}Setting the Sensorium Interface cover as the desktop wallpaper...${NC}"
    echo -e "${DIM}FREE Bonus Art Item — Designed by MPlanetarian (Dreamworlds Productions)${NC}"
    if "$py" "$root/scripts/sensorium_reimagined.py" --wallpaper --root "$root"; then
        echo -e "${GREEN}The Sensorium Interface cover is now the desktop wallpaper. It is fitted, not stretched.${NC}"
        return 0
    fi
    echo -e "${RED}The desktop did not accept the Sensorium Interface wallpaper.${NC}"
    return 1
}
toggle_sensorium_hold() {
    local hold="${HOME}/.config/mix-manager/sensorium_hold" slot="${_SENSORIUM_SLOT:-0}"
    mkdir -p "${HOME}/.config/mix-manager" 2>/dev/null || true
    if [ -f "$hold" ]; then
        rm -f "$hold"
        [[ "$slot" =~ ^[0-7]$ ]] || slot=0
        _SENSORIUM_EPOCH=$(( ${SECONDS:-0} - slot * 48 ))
        echo -e "${GREEN}The colour is moving again, from $(_sensorium_stop_name).${NC}"
        return 0
    fi
    [[ "$slot" =~ ^[0-7]$ ]] || slot=0
    printf '%s\n' "$slot" > "$hold"
    echo -e "${GREEN}Held on $(_sensorium_stop_name). The pane stays on this colour until you release it.${NC}"
}
manage_themes() {
# The active-theme readout is always white. Theme GREEN and YELLOW follow the
# palette, so on a light pane the name and the ★ ACTIVE mark disappear. The
# dark chip keeps that white readable on the light tints and the dark panes.
local _tw=$'\033[1;48;2;20;20;28;38;2;255;255;255m'
while true; do
    local m1="" m2="" m3="" m4="" m5="" m6="" m7="" m8="" m9="" m10="" m11="" m12="" m13="" m14="" m15="" m16="" m17="" m18="" hold_label="Hold the Sensorium Interface colour"
    case "$CURRENT_THEME" in
        dreamworlds)                    m1=" ${_tw}★ ACTIVE${NC}" ;;
        dreamworlds_ultra)              m2=" ${_tw}★ ACTIVE (DEFAULT)${NC}" ;;
        solarized)                      m3=" ${_tw}★ ACTIVE${NC}" ;;
        tokyo)                          m4=" ${_tw}★ ACTIVE${NC}" ;;
        monokai)                        m5=" ${_tw}★ ACTIVE${NC}" ;;
        emerald)                        m6=" ${_tw}★ ACTIVE${NC}" ;;
        classic)                        m7=" ${_tw}★ ACTIVE${NC}" ;;
        cosmic_supernova)               m8=" ${_tw}★ ACTIVE (SPECIAL)${NC}" ;;
        retro_terminal)                 m9=" ${_tw}★ ACTIVE (RETRO)${NC}" ;;
        dynamic_rainbow_liquid_glass)   m10=" ${_tw}★ ACTIVE (DYNAMIC RAINBOW)${NC}" ;;
        stream_of_frequency)            m11=" ${_tw}★ ACTIVE (STREAM OF FREQUENCY)${NC}" ;;
        sensorium)                      m12=" ${_tw}★ ACTIVE (SENSORIUM INTERFACE)${NC}" ;;
        retro_linux_memories)           m13=" ${_tw}★ ACTIVE (RETRO LINUX)${NC}" ;;
        the_whitest_white)              m14=" ${_tw}★ ACTIVE (WHITEST WHITE)${NC}" ;;
        into_darkness_void_out)         m15=" ${_tw}★ ACTIVE (INTO DARKNESS)${NC}" ;;
        ms_windows_95_gui)              m16=" ${_tw}★ ACTIVE (WINDOWS 95)${NC}" ;;
        apple_macos_x_classic)          m17=" ${_tw}★ ACTIVE (MAC OS X)${NC}" ;;
        sensorium_reimagined)           m18=" ${_tw}★ ACTIVE (SENSORIUM INTERFACE REIMAGINED)${NC}" ;;
    esac
    if [ -f "${HOME}/.config/mix-manager/sensorium_hold" ]; then
        hold_label="Release the Sensorium Interface colour"
    fi
    local opts=(
        "1|MPlanetarian Dreamworlds|[Sweet Hot Pink, Electric Cyan, Lavender & Violet]${m1}"
        "2|Dreamworlds Ultra MP Mix Manager|[BTOP HotPurpleTrafficLight: Hot Purple, Indigo & Traffic Light RGB]${m2}"
        "3|Solarized|[Warm Amber, Solar Yellow, Cyan & Terracotta]${m3}"
        "4|Tokyo Night|[Deep Violet, Lavender, Soft Blue & Coral]${m4}"
        "5|Monokai|[Electric Pink, Tangerine, Lime & Vivid Blue]${m5}"
        "6|Emerald Isle|[Deep Ocean, Spring Emerald & Mint Cyan]${m6}"
        "7|Classic ANSI|[Standard 16-Color Terminal Fallback]${m7}"
        "8|Cosmic Supernova [Special Edition]|[Supernova Crimson, Aurora Mint, Solar Gold & Nebula Orchid]${m8}"
        "9|Old Style Unix Terminal Retro Mode (White on Black)|[Monochrome VT100: White Text Only on Black Background]${m9}"
        "10|Dynamic Liquid Glass [Rainbow Colours] [Default] (New)|[Dynamic Rainbow Liquid Glass • ±9% Breathing Transparency • 6-Second Cycle]${m10}"
        "11|Stream of Frequency [Special Edition]|[Electric Cyan, Frequency Mint, Solar Gold & Stream Indigo]${m11}"
        "12|Sensorium Interface|[Bright Tangerine, Acid Chartreuse & Electric Azure • Light Coral Pane]${m12}"
        "13|Retro Linux Memories [GTK / VeraCrypt Dark Slate]|[Classic Retro Linux GTK Dark Slate, VeraCrypt Blue Selection & Beveled Steel]${m13}"
        "14|The Whitest White|[Pure white pane, black ink, black menu numbers]${m14}"
        "15|Into Darkness (Void Out)|[Void-out black pane, white ink • MP Liquid Mixer default]${m15}"
        "16|MS Windows 95 GUI (Nostalgia Theme)|[Win95 Title-Bar Navy, Desktop Teal & Silver Window Face]${m16}"
        "17|Apple MacOS X Classic Liquid Glass (M)|[Golden Gate Window • Aqua Gel Selection • Traffic Lights • Liquid-Glass Pinstripe]${m17}"
        "18|MPlanetarians Sensorium Interface [Dreamworlds Reimagined] (New Theme)|[Pearl paper first, then a slow walk through the cover • Chartreuse selection]${m18}"
        "19|FREE Bonus Art Item — Sensorium Interface Desktop Wallpaper|[Designed by MPlanetarian (Dreamworlds Productions) • Fits the cover on the desktop]"
        "20|${hold_label}|[Freeze or release the slow colour • stays on $(_sensorium_stop_name)]"
        "0|Return to Main Menu|(or Esc / q)"
    )
    run_interactive_submenu "Themes & Color Palette Switcher" "  ${_tw}Current Active Theme: ${CURRENT_THEME}${NC}\n" opts 0
    local tchoice="$REPLY"
    case "$tchoice" in
        1|dreamworlds)
            save_theme "dreamworlds"; echo -e "\n${_tw}✓ Theme switched to MPlanetarian Dreamworlds!${NC}"; sleep 0.8 ;;
        2|ultra|dreamworlds_ultra|hotpurple|trafficlight|"dreamworlds ultra"|"Dreamworlds Ultra MP Mix Manager")
            save_theme "dreamworlds_ultra"; echo -e "\n${_tw}✓ Theme switched to Dreamworlds Ultra MP Mix Manager!${NC}"; sleep 0.8 ;;
        3|solarized)
            save_theme "solarized"; echo -e "\n${_tw}✓ Theme switched to Solarized!${NC}"; sleep 0.8 ;;
        4|tokyo)
            save_theme "tokyo"; echo -e "\n${_tw}✓ Theme switched to Tokyo Night!${NC}"; sleep 0.8 ;;
        5|monokai)
            save_theme "monokai"; echo -e "\n${_tw}✓ Theme switched to Monokai!${NC}"; sleep 0.8 ;;
        6|emerald)
            save_theme "emerald"; echo -e "\n${_tw}✓ Theme switched to Emerald Isle!${NC}"; sleep 0.8 ;;
        7|classic)
            save_theme "classic"; echo -e "\n${_tw}✓ Theme switched to Classic ANSI!${NC}"; sleep 0.8 ;;
        8|cosmic|supernova|cosmic_supernova|"cosmic supernova"|"Cosmic Supernova"|"Cosmic Supernova [Special Edition]"|"Cosmic Supernova MP Mix Manager")
            save_theme "cosmic_supernova"; echo -e "\n${_tw}✓ Theme switched to Cosmic Supernova [Special Edition]!${NC}"; sleep 0.8 ;;
        9|retro|terminal|retro_terminal|unix_terminal|retro_unix|old_style_unix|unix_retro|white_on_black|"Old Style Unix Terminal Retro Mode (White on Black)"|"Old Style Unix Terminal Retro Mode"|"Old Style Unix Terminal")
            save_theme "retro_terminal"; echo -e "\n${_tw}✓ Theme switched to Old Style Unix Terminal Retro Mode (White on Black)!${NC}"; sleep 0.8 ;;
        10|dynamic_rainbow_liquid_glass|dynamic_liquid_glass_rainbow|dynamic_rainbow|rainbow|default|"Dynamic Liquid Glass [Rainbow Colours] (New)"|"Dynamic Liquid Glass [Rainbow Colours]")
            save_theme "dynamic_rainbow_liquid_glass"; echo -e "\n${_tw}✓ Theme switched to Dynamic Liquid Glass [Rainbow Colours] [Default] (New)!${NC}"; sleep 0.8 ;;
        11|stream_of_frequency|stream|frequency|sof|frequency_stream|"stream of frequency"|"Stream of Frequency"|"Stream of Frequency [Special Edition]"|"Stream of Frequency MP Mix Manager")
            save_theme "stream_of_frequency"; echo -e "\n${_tw}✓ Theme switched to Stream of Frequency [Special Edition]!${NC}"; sleep 0.8 ;;
        12|sensorium|sensorium_interface|"Sensorium Interface"|"Sensorium Interface")
            save_theme "sensorium"; echo -e "\n${_tw}✓ Theme switched to Sensorium Interface!${NC}"; sleep 0.8 ;;
        13|retro_linux_memories|retro_linux|linux_memories|retro-linux-memories|retro-linux|linux|veracrypt|retrolinux|charcoal_vault|charcoal|veracrypt_dark|vault|dark_vault|"Retro Linux Memories"|"Retro Linux Memories [GTK / VeraCrypt Dark Slate]"|"Charcoal Vault"|"Charcoal Vault (VeraCrypt Dark)")
            save_theme "retro_linux_memories"; echo -e "\n${_tw}✓ Theme switched to Retro Linux Memories [GTK / VeraCrypt Dark Slate]!${NC}"; sleep 0.8 ;;
        14|the_whitest_white|whitest_white|whitest|"The Whitest White"|"The Whitest White MP Mix Manager")
            save_theme "the_whitest_white"; echo -e "\n${_tw}✓ Theme switched to The Whitest White!${NC}"; sleep 0.8 ;;
        15|into_darkness_void_out|into_darkness|void_out|"Into Darkness (Void Out)"|"Into Darkness"|"Void Out"|"into darkness")
            save_theme "into_darkness_void_out"; echo -e "\n${_tw}✓ Theme switched to Into Darkness (Void Out)!${NC}"; sleep 0.8 ;;
        16|ms_windows_95_gui|ms_windows_95|windows_95|windows95|win95|nostalgia|nostalgia_theme|"ms windows 95 gui"|"MS Windows 95 GUI"|"MS Windows 95 GUI (Nostalgia Theme)"|"Windows 95"|"Win95")
            save_theme "ms_windows_95_gui"; echo -e "\n${_tw}✓ Theme switched to MS Windows 95 GUI (Nostalgia Theme)!${NC}"; sleep 0.8 ;;
        17|apple_macos_x_classic|macos_x_classic|golden_gate|"golden gate"|"apple macos x classic"|"apple macos x classic liquid glass"|"Apple MacOS X Classic Liquid Glass (M)")
            save_theme "apple_macos_x_classic"; echo -e "\n${_tw}✓ Theme switched to Apple MacOS X Classic Liquid Glass (M)!${NC}"; sleep 0.8 ;;
        18|sensorium_reimagined|reimagined|"sensorium reimagined"|"dreamworlds reimagined")
            save_theme "sensorium_reimagined"; echo -e "\n${_tw}✓ Theme switched to MPlanetarians Sensorium Interface [Dreamworlds Reimagined] (New Theme)!${NC}"; echo -e "${DIM}Pearl paper first, so the menu is readable. The colour then moves on its own.${NC}"; sleep 0.8 ;;
        19|wallpaper|bonus|art)
            set_sensorium_desktop_wallpaper; press_enter ;;
        20|hold|release)
            toggle_sensorium_hold; sleep 0.8 ;;
        0|[bB]|[qQ]|ESC) return 0 ;;
        *) echo -e "\n${RED}Invalid choice!${NC}"; sleep 1.2 ;;
    esac
done
}
: "${_LAST_PERF_CHECK:=0}"; : "${_CACHED_PERF_DISPLAY:=}"
get_system_perf_stats() {
local now="${EPOCHSECONDS:-0}"; [ "$now" -eq 0 ] && printf -v now '%(%s)T' -1 2>/dev/null; [ "${now:-0}" -eq 0 ] && now=$(date +%s 2>/dev/null || echo 0); local _perf_dir="${HOME}/.config/mix-manager"; local _perf_file="${_perf_dir}/perf_display.cache"; local _perf_stamp="${_perf_dir}/perf_display.stamp"; local _perf_last=0; if [ -f "$_perf_stamp" ]; then read -r _perf_last < "$_perf_stamp" 2>/dev/null || _perf_last=0; fi; [[ "${_perf_last:-}" =~ ^[0-9]+$ ]] || _perf_last=0
# The line below carries baked colours, so a cache painted under another
# theme is discarded rather than shown. The theme is the second line; a
# cache written before that line existed has no stamp and is accepted.
if [ -f "$_perf_file" ]; then local _perf_l1="" _perf_theme=""; { IFS= read -r _perf_l1; IFS= read -r _perf_theme; } < "$_perf_file" 2>/dev/null || true; _perf_theme="${_perf_theme// /}"; _perf_theme="${_perf_theme//$'\r'/}"; local _perf_live=""; _perf_live="$(_theme_file_name 2>/dev/null)"; if [ -n "$_perf_theme" ] && [ -n "$_perf_live" ] && [ "$_perf_theme" != "$_perf_live" ]; then rm -f "$_perf_file" "$_perf_stamp" 2>/dev/null || true; _perf_last=0; fi; fi
local _perf_fresh=0; if [ -f "$_perf_file" ] && [ $((now - _perf_last)) -lt 30 ]; then _perf_fresh=1; fi; if [ "$_perf_fresh" -eq 1 ] || [ "${_MENU_CURSOR_LOCK:-0}" -eq 1 ]; then if [ -f "$_perf_file" ]; then local _perf_cached=""; IFS= read -r _perf_cached < "$_perf_file" || true; if [ -n "$_perf_cached" ]; then _CACHED_PERF_DISPLAY="$_perf_cached"; printf '%b\n' "$_perf_cached"; return 0; fi; fi; if [ "${_MENU_CURSOR_LOCK:-0}" -eq 1 ]; then return 0; fi; fi; if [ $((now - _LAST_PERF_CHECK)) -lt 5 ] && [ -n "$_CACHED_PERF_DISPLAY" ]; then echo -e "$_CACHED_PERF_DISPLAY"; return 0; fi; _LAST_PERF_CHECK="$now"; local cpu_info="" ram_info="" disk_info=""; if [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; then cpu_info="Active"; elif [ -f /proc/loadavg ]; then local l1 l5 _; read -r l1 l5 _ < /proc/loadavg; cpu_info="${l1} (1m), ${l5} (5m)"; elif [ "$OS_TYPE" = "macos" ] || [ "$OS_TYPE" = "freebsd" ]; then local raw_load l1 l5; raw_load=$(sysctl -n vm.loadavg 2>/dev/null); raw_load="${raw_load#\{ }"; raw_load="${raw_load% \}}"; read -r l1 l5 _ <<< "$raw_load"; [ -n "$l1" ] && cpu_info="${l1} ${l5}" || cpu_info="Active"; else cpu_info="Active"; fi; if [ -f /proc/meminfo ]; then local mem_total="" mem_avail="" mem_used mem_total_g mem_used_g mem_pct key val; while read -r key val _; do case "$key" in MemTotal:*)     mem_total="$val" ;; MemAvailable:*) mem_avail="$val" ;; esac; [ -n "$mem_total" ] && [ -n "$mem_avail" ] && break; done < /proc/meminfo; if [ -n "$mem_total" ] && [ -n "$mem_avail" ] && [ "$mem_total" -gt 0 ]; then mem_used=$((mem_total - mem_avail)); mem_total_g="$((mem_total / 1048576)).$(( (mem_total % 1048576) * 10 / 1048576 ))"; mem_used_g="$((mem_used / 1048576)).$(( (mem_used % 1048576) * 10 / 1048576 ))"; mem_pct=$(( (mem_used * 100) / mem_total )); ram_info="${mem_used_g}G/${mem_total_g}G (${mem_pct}%)"; fi; elif [ "$OS_TYPE" = "freebsd" ]; then local mem_bytes page_size free_pages mem_total_g mem_used_g mem_pct; mem_bytes=$(sysctl -n hw.physmem 2>/dev/null); page_size=$(sysctl -n hw.pagesize 2>/dev/null || echo 4096); free_pages=$(sysctl -n vm.stats.vm.v_free_count 2>/dev/null || echo 0); if [ -n "$mem_bytes" ] && [ "$mem_bytes" -gt 0 ]; then local free_bytes=$(( free_pages * page_size )); local used_bytes=$(( mem_bytes - free_bytes )); mem_total_g="$((mem_bytes / 1073741824)).$(( (mem_bytes % 1073741824) * 10 / 1073741824 ))"; mem_used_g="$((used_bytes / 1073741824)).$(( (used_bytes % 1073741824) * 10 / 1073741824 ))"; mem_pct=$(( (used_bytes * 100) / mem_bytes )); ram_info="${mem_used_g}G/${mem_total_g}G (${mem_pct}%)"; fi; fi; [ -z "$ram_info" ] && ram_info="Available"; local mix_target="${MIX_ARCHIVE_DIR:-$SCRIPT_DIR/MIX_ARCHIVE}"; local d_avail="" d_pct="" a="" p=""; if [[ "${OS_TYPE:-}" == "windows" || "${UNAME_S:-}" =~ (MINGW|MSYS|CYGWIN) ]] && [ -n "${MP_PY_BIN:-}" ]; then IFS=' ' read -r d_avail d_pct < <("$MP_PY_BIN" -c 'import shutil,sys
try:
 u=shutil.disk_usage(sys.argv[1])
 g=u.free/(1024**3)
 av=f"{int(round(g))}G" if g>=10 else (f"{g:.1f}G" if g>=1 else f"{int(round(u.free/(1024**2)))}M")
 pct=f"{int(round((u.used*100)/u.total))}%" if u.total else "0%"
 print(av, pct)
except Exception:
 pass' "$mix_target" 2>/dev/null) || true; fi; if [ -z "$d_avail" ]; then while read -r _ _ _ a p _; do [ -n "$a" ] && [ "$a" != "Avail" ] && d_avail="$a" && d_pct="$p"; done < <(df -h "$mix_target" 2>/dev/null); fi; if [ -n "$d_avail" ]; then disk_info="${d_avail} free (${d_pct} used)"; else disk_info="Mounted"; fi; _CACHED_PERF_DISPLAY="  ${BOLD}${CYAN}⚡ CPU Load:${NC} ${cpu_info}  ${BOLD}${BLUE}│${NC}  ${BOLD}${CYAN}🧠 RAM:${NC} ${ram_info}  ${BOLD}${BLUE}│${NC}  ${BOLD}${CYAN}💾 Mix Drive Free:${NC} ${disk_info}"; mkdir -p "$_perf_dir" 2>/dev/null || true; local _perf_tmp="${_perf_file}.$$"; printf '%s\n%s\n' "$_CACHED_PERF_DISPLAY" "${CURRENT_THEME:-}" > "$_perf_tmp" 2>/dev/null && mv -f "$_perf_tmp" "$_perf_file" 2>/dev/null || rm -f "$_perf_tmp" 2>/dev/null || true; printf '%s\n' "$now" > "$_perf_stamp" 2>/dev/null || true; echo -e "$_CACHED_PERF_DISPLAY"
}
_maybe_refresh_perf_cache() {
local now="${EPOCHSECONDS:-0}"; [ "$now" -eq 0 ] && printf -v now '%(%s)T' -1 2>/dev/null; [ "${now:-0}" -eq 0 ] && now=$(date +%s 2>/dev/null || echo 0); local stamp="${HOME}/.config/mix-manager/perf_display.stamp"; local last=0; [ -f "$stamp" ] && { read -r last < "$stamp" 2>/dev/null || last=0; }; [[ "$last" =~ ^[0-9]+$ ]] || last=0; [ $((now - last)) -lt 30 ] && return 0; if [ -n "${_PERF_REFRESH_PID:-}" ] && kill -0 "$_PERF_REFRESH_PID" 2>/dev/null; then return 0; fi
(
_MENU_CURSOR_LOCK=0; get_system_perf_stats &>/dev/null || true
) &
_PERF_REFRESH_PID=$!
}
: "${_LAST_AUDIO_IFACE_CHECK:=0}"; : "${_CACHED_AUDIO_IFACE_DISPLAY:=}"
# MP Gui turns line wrap off, so Audio Interface | Latency | Engine is clipped
# at the right edge. The menu reloads the header cache every second, and an
# already-running manager can keep saving that one-line row. Split Latency
# onto the following line whenever the row is drawn.
_reflow_audio_iface_display() {
  local disp="${_CACHED_AUDIO_IFACE_DISPLAY:-}"
  [ -n "$disp" ] || return 0
  local first="${disp%%$'\n'*}"
  [[ "$first" == *"Latency:"* ]] || return 0
  local rest=""
  if [[ "$disp" == *$'\n'* ]]; then
    rest="${disp#*$'\n'}"
  fi
  local before="${first%%Latency:*}"
  local after="Latency:${first#*Latency:}"
  local iface="$before"
  if [[ "$iface" == *"│"* ]]; then
    iface="${iface%│*}"
  elif [[ "$iface" == *"|"* ]]; then
    iface="${iface%|*}"
  fi
  local i tail esc=$'\033[' lit='\033[' csi_re='^[0-9;]*m$'
  for i in 1 2 3 4 5 6 7 8; do
    while [[ "$iface" == *" " ]]; do iface="${iface% }"; done
    if [[ "$iface" == *"$esc"* ]]; then
      tail="${iface##*"$esc"}"
      if [[ "$tail" =~ $csi_re ]]; then
        iface="${iface%"$esc$tail"}"
        continue
      fi
    fi
    if [[ "$iface" == *"$lit"* ]]; then
      tail="${iface##*"$lit"}"
      if [[ "$tail" =~ $csi_re ]]; then
        iface="${iface%"$lit$tail"}"
        continue
      fi
    fi
    break
  done
  if [ -n "${NC:-}" ]; then iface+="$NC"; else iface+=$'\033[0m'; fi
  local lat_line="  ${BOLD}${CYAN}⚡ ${after}"
  _CACHED_AUDIO_IFACE_DISPLAY="$iface"$'\n'"$lat_line"
  if [ -n "$rest" ]; then
    _CACHED_AUDIO_IFACE_DISPLAY+=$'\n'"$rest"
  fi
}
# Windows PATH has a python3 Store alias that is not an interpreter.
# Header probes must use the manager's real Python, or the row stays blank.
_mp_header_python() {
    local py="${MP_PY_BIN:-${MP_PYTHON:-}}"
    case "$py" in
        ''|*[Ww]indows[Aa]pps*|python|python3) py="" ;;
    esac
    if [ -z "$py" ] && declare -F mp_python_bin >/dev/null 2>&1; then
        py="$(mp_python_bin 2>/dev/null || true)"
        py="${py//$'\r'/}"
    fi
    case "$py" in
        ''|*[Ww]indows[Aa]pps*|python|python3) py="" ;;
    esac
    if [ -z "$py" ] && [ -f "${SCRIPT_DIR:-}/venv/Scripts/python.exe" ]; then
        py="${SCRIPT_DIR}/venv/Scripts/python.exe"
    elif [ -z "$py" ] && [ -f "${SCRIPT_DIR:-}/venv/bin/python3" ]; then
        py="${SCRIPT_DIR}/venv/bin/python3"
    fi
    [ -n "$py" ] && [ -f "$py" ] || return 1
    printf '%s\n' "$py"
}
get_active_audio_interface_display() {
local now="${EPOCHSECONDS:-0}"; [ "$now" -eq 0 ] && printf -v now '%(%s)T' -1 2>/dev/null; [ "${now:-0}" -eq 0 ] && now=$(date +%s 2>/dev/null || echo 0); if [ $((now - _LAST_AUDIO_IFACE_CHECK)) -lt 30 ] && [ -n "$_CACHED_AUDIO_IFACE_DISPLAY" ]; then _reflow_audio_iface_display; echo -e "$_CACHED_AUDIO_IFACE_DISPLAY"; return 0; fi; _LAST_AUDIO_IFACE_CHECK="$now"; local script_py="$SCRIPT_DIR/scripts/get_audio_interface.py"; [ ! -f "$script_py" ] && script_py="$PWD/scripts/get_audio_interface.py"; if [ -f "$script_py" ]; then local raw py=""; py="$(_mp_header_python 2>/dev/null || true)"; raw=""; [ -n "$py" ] && raw=$("$py" "$script_py" 2>/dev/null || true); if [ -n "$raw" ]; then local iface latency sys_mode; IFS='|' read -r iface latency sys_mode <<< "$raw"; if [ -n "$iface" ]; then _CACHED_AUDIO_IFACE_DISPLAY="  ${BOLD}${CYAN}🎧 Audio Interface:${NC} ${WHITE}${iface}${NC}"$'\n'"  ${BOLD}${CYAN}⚡ Latency:${NC} \033[38;2;255;255;255m${latency:-Active}${NC}  ${BOLD}${BLUE}│${NC}  ${BOLD}${CYAN}🎛️ Engine:${NC} ${sys_mode:-Audio}"; echo -e "$_CACHED_AUDIO_IFACE_DISPLAY"; return 0; fi; fi; fi; return 1
}
: "${_LAST_ALARM_STATUS_CHECK:=0}"; : "${_CACHED_ALARM_CLOCK_STATUS:=}"
get_alarm_clock_status_display() {
local now="${EPOCHSECONDS:-0}"; [ "$now" -eq 0 ] && printf -v now '%(%s)T' -1 2>/dev/null; [ "${now:-0}" -eq 0 ] && now=$(date +%s 2>/dev/null || echo 0); if [ $((now - _LAST_ALARM_STATUS_CHECK)) -lt 30 ] && [ -n "$_CACHED_ALARM_CLOCK_STATUS" ]; then echo -e "$_CACHED_ALARM_CLOCK_STATUS"; return 0; fi; _LAST_ALARM_STATUS_CHECK="$now"; local script_py="$SCRIPT_DIR/scripts/get_alarm_clock_status.py"; [ ! -f "$script_py" ] && script_py="$PWD/scripts/get_alarm_clock_status.py"; local _apy="" _alarm_line=""; _apy="$(_mp_header_python 2>/dev/null || true)"; if [ -f "$script_py" ] && [ -n "$_apy" ]; then _alarm_line="$("$_apy" "$script_py" 2>/dev/null || true)"; [ -n "$_alarm_line" ] && _CACHED_ALARM_CLOCK_STATUS="$_alarm_line"; elif [ -x "$SCRIPT_DIR/scripts/get_alarm_clock_status.sh" ]; then _CACHED_ALARM_CLOCK_STATUS="$("$SCRIPT_DIR/scripts/get_alarm_clock_status.sh" 2>/dev/null)"; fi; [ -n "$_CACHED_ALARM_CLOCK_STATUS" ] && echo -e "$_CACHED_ALARM_CLOCK_STATUS"
}
_LAST_SPEC_TARGET=""; _CACHED_SPEC_SUMMARY=""
get_playing_audio_spec_summary() {
local target_file="$1"; if [ -n "$target_file" ] && [ "$target_file" = "$_LAST_SPEC_TARGET" ] && [ -n "$_CACHED_SPEC_SUMMARY" ]; then echo "$_CACHED_SPEC_SUMMARY"; return 0; fi; local script_py="$SCRIPT_DIR/scripts/inspect_playing_audio.py"; [ ! -f "$script_py" ] && script_py="$PWD/scripts/inspect_playing_audio.py"; if [ -f "$script_py" ]; then if [ -n "$target_file" ] && [ -f "$target_file" ]; then _CACHED_SPEC_SUMMARY="$(python3 "$script_py" "$target_file" --summary 2>/dev/null)"; _LAST_SPEC_TARGET="$target_file"; else _CACHED_SPEC_SUMMARY="$(python3 "$script_py" --summary 2>/dev/null)"; _LAST_SPEC_TARGET=""; fi; [ -n "$_CACHED_SPEC_SUMMARY" ] && echo "$_CACHED_SPEC_SUMMARY"; fi
}
inspect_playing_audio_file() {
local target="$1"; local script_sh="$SCRIPT_DIR/scripts/inspect_playing_audio.sh"; [ ! -f "$script_sh" ] && script_sh="$PWD/scripts/inspect_playing_audio.sh"; if [ -x "$script_sh" ]; then if [ -n "$target" ]; then "$script_sh" "$target"; else "$script_sh"; fi; else local script_py="$SCRIPT_DIR/scripts/inspect_playing_audio.py"; [ ! -f "$script_py" ] && script_py="$PWD/scripts/inspect_playing_audio.py"; if [ -f "$script_py" ]; then if [ -n "$target" ]; then python3 "$script_py" "$target"; else python3 "$script_py"; fi; else echo -e "\n${RED}Error: inspect_playing_audio script not found in scripts/!${NC}"; sleep 1.5; fi; fi
}
launch_dj_monitor_window() {
local mon_sh=""; if [ -x "$SCRIPT_DIR/scripts/dj_monitor.sh" ]; then mon_sh="$SCRIPT_DIR/scripts/dj_monitor.sh"; elif [ -x "$SCRIPT_DIR/scripts/dj_monitor.sh" ]; then mon_sh="$SCRIPT_DIR/scripts/dj_monitor.sh"; elif [ -x "$HOME/.local/bin/dj-monitor" ]; then mon_sh="$HOME/.local/bin/dj-monitor"; elif command -v dj-monitor &>/dev/null; then mon_sh="$(command -v dj-monitor)"; elif [ -f "$SCRIPT_DIR/scripts/dj_monitor.py" ]; then mon_sh="$SCRIPT_DIR/scripts/dj_monitor.py"; elif [ -f "$PWD/scripts/dj_monitor.py" ]; then mon_sh="$PWD/scripts/dj_monitor.py"; fi; if [ -z "$mon_sh" ]; then echo -e "\n${RED}Error: dj_monitor.sh / dj-monitor was not found in scripts/ or PATH!${NC}"; press_enter; return 1; fi
local hdr
hdr="  ${BOLD}Process Metrics:${NC}   DJ CPU %, RSS RAM, Thread Count & Execution State\n"
hdr+="  ${BOLD}Deck Tracking:${NC}     Active open audio files & deck playback detection\n"
hdr+="  ${BOLD}Audio Recorder:${NC}    Live WAV write detection, file-growth tracking & standby\n"
hdr+="  ${BOLD}Hardware & I/O:${NC}    DJ audio device, sample rate, latency & buffer size\n"
hdr+="  ${BOLD}Hotkeys in Live:${NC}   [s] Start Rec  │  [x] Stop Rec  │  [t] Toggle Rec  │  [c] Switch Theme  │  [q] Quit\n"
hdr+="  ${BOLD}Cross-Platform:${NC}    macOS (AppleScript UI), Windows 10 & 11, Linux (Bazzite/Fedora)\n"
local opts=(
    "1|Launch Live Monitor in New Terminal Window|(Recommended)"
    "2|Run Live Monitor in Current Terminal Window|"
    "3|Single Diagnostic Status Snapshot|(--once)"
    "SEP|SEP|"
    "4|Trigger DJ Audio Recording: ${GREEN}START RECORDING${NC}|"
    "5|Trigger DJ Audio Recording: ${RED}STOP RECORDING${NC}|"
    "6|Trigger DJ Audio Recording: ${YELLOW}TOGGLE RECORDING${NC}|"
    "SEP|SEP|"
    "7|DJ Monitor Color Themes|(14 MP Themes & Previews)"
    "0|Return to Main Menu|(or Esc / q)"
)
run_interactive_submenu "DJ PRO LIVE MONITOR & AUDIO RECORDER CONTROL" "$hdr" opts 0
case "$REPLY" in
1) if ! pgrep -i -f "DJ" &>/dev/null; then echo -e "\n${BOLD}${YELLOW}DJ Pro is not running. Opening DJ Pro...${NC}"; launch_dj &>/dev/null || true; sleep 1.5; fi; echo -e "\n${BOLD}${GREEN}Launching DJ Live Monitor in a new terminal window...${NC}\n"; local full_cmd; printf -v full_cmd '%q; echo ""; echo "DJ monitor closed. Press [Enter] to exit..."; read -r' "$mon_sh"; if launch_in_terminal "DJ Live Monitor" "$full_cmd" "window"; then echo -e "${GREEN}✓ DJ Live Monitor launched in standalone window.${NC}"; sleep 1.2; else echo -e "${YELLOW}External terminal emulator not available; running in current window...${NC}\n"; sleep 0.8; trap ':' INT; "$mon_sh"; trap 'exit_mix_manager' INT; press_enter; fi ;;
2) if ! pgrep -i -f "DJ" &>/dev/null; then echo -e "\n${BOLD}${YELLOW}DJ Pro is not running. Opening DJ Pro...${NC}"; launch_dj &>/dev/null || true; sleep 1.5; fi; echo -e "\n${BOLD}${YELLOW}Launching DJ Live Monitor in current window (Press 'q' to quit)...${NC}\n"; sleep 0.8; trap ':' INT; "$mon_sh"; trap 'exit_mix_manager' INT; press_enter ;;
3) echo -e "\n${BOLD}${YELLOW}Querying DJ Diagnostic Snapshot...${NC}\n"; "$mon_sh" --once; echo ""; press_enter ;;
4) echo -e "\n${BOLD}${YELLOW}Sending START RECORDING trigger to DJ...${NC}\n"; "$mon_sh" --start-recording; echo ""; press_enter ;;
5) echo -e "\n${BOLD}${YELLOW}Sending STOP RECORDING trigger to DJ...${NC}\n"; "$mon_sh" --stop-recording; echo ""; press_enter ;;
6) echo -e "\n${BOLD}${YELLOW}Sending TOGGLE RECORDING trigger to DJ...${NC}\n"; "$mon_sh" --toggle-recording; echo ""; press_enter ;;
7) echo -e "\n${BOLD}${CYAN}Loading DJ Monitor Theme Browser...${NC}\n"; "$mon_sh" --list-themes; echo ""; read -r -p "Enter theme name to activate (or press Enter to cancel): " thm_in; thm_in="${thm_in//[\'\"]}"; if [ -n "$thm_in" ]; then "$mon_sh" --set-theme "$thm_in"; fi; echo ""; press_enter ;;
0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
*) echo -e "\n${RED}Invalid choice!${NC}"; sleep 1.2 ;;
esac
}
show_mix_drive_space() {
clear; echo -e "${BOLD}${MAGENTA}${S70}${NC}\n${BOLD}${MAGENTA}       MIX STORAGE DRIVES - DISK SPACE & INVENTORY USAGE REPORT       ${NC}\n${BOLD}${MAGENTA}${S70}${NC}\n"; local all_arch_dirs=(); local adir; while IFS= read -r adir; do [ -n "$adir" ] && all_arch_dirs+=("$adir"); done < <(get_all_mix_archive_dirs); if [ ${#all_arch_dirs[@]} -eq 0 ]; then all_arch_dirs=("${MIX_ARCHIVE_DIR:-$SCRIPT_DIR/MIX_ARCHIVE}"); fi; local folder_audio_bytes=(); local folder_audio_gbs=(); local folder_flacs=(); local folder_wavs=(); local folder_mp3s=(); local total_audio_bytes=0; local total_flacs_all=0; local total_wavs_all=0; local total_mp3s_all=0; local d_path d_bytes d_gb d_flac d_wav d_mp3; while IFS=$'\t' read -r d_path d_bytes d_gb d_flac d_wav d_mp3; do folder_audio_bytes+=("${d_bytes:-0}"); folder_audio_gbs+=("${d_gb:-0.00}"); folder_flacs+=("${d_flac:-0}"); folder_wavs+=("${d_wav:-0}"); folder_mp3s+=("${d_mp3:-0}"); total_audio_bytes=$((total_audio_bytes +${d_bytes:-0})); total_flacs_all=$((total_flacs_all +${d_flac:-0})); total_wavs_all=$((total_wavs_all +${d_wav:-0})); total_mp3s_all=$((total_mp3s_all +${d_mp3:-0}))
done < <(python3 -c "
import os, sys
for d in sys.argv[1:]:
    total = flacs = wavs = mp3s = 0
    if os.path.isdir(d):
        d_norm = os.path.normpath(d)
        is_mp3_dir = os.path.basename(d_norm).lower() == 'mp3_converted_outputs'
        has_mp3_sub = os.path.isdir(os.path.join(d, 'MP3_CONVERTED_OUTPUTS'))
        for root, _, files in os.walk(d):
            rel = '' if root == d else os.path.relpath(root, d)
            depth = 0 if not rel or rel == '.' else rel.count(os.sep) + 1
            in_mp3_sub = 'mp3_converted_outputs' in root.lower()
            if depth > 1 and not in_mp3_sub:
                continue
            for f in files:
                ext = os.path.splitext(f)[1].lower()
                fp = os.path.join(root, f)
                if ext == '.flac' and depth <= 1:
                    flacs += 1
                    try: total += os.path.getsize(fp)
                    except OSError: pass
                elif ext == '.wav' and depth <= 1:
                    wavs += 1
                    try: total += os.path.getsize(fp)
                    except OSError: pass
                elif ext == '.mp3':
                    if (has_mp3_sub and in_mp3_sub and depth == 1) or ((not has_mp3_sub or is_mp3_dir) and depth == 0):
                        mp3s += 1
                        try: total += os.path.getsize(fp)
                        except OSError: pass
    print(f'{d}\t{total}\t{total / (1024 ** 3):.2f}\t{flacs}\t{wavs}\t{mp3s}')
" "${all_arch_dirs[@]}")
local loc_num=1; local total_free_kb=0; declare -A seen_mounts=(); local folder_fs=(); local folder_mounts=(); local folder_totals=(); local folder_used=(); local folder_free=(); local folder_pcts=(); local full_blocks="███████████████████████████████████"; local empty_blocks="░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░"; local idx; for idx in "${!all_arch_dirs[@]}"; do local mix_target="${all_arch_dirs[$idx]}"; echo -e "${BOLD}${CYAN}──────────────────────────────────────────────────────────────────────${NC}"; local label="Primary Archive"; [ "$loc_num" -gt 1 ] && label="Additional Storage Location #${loc_num}"; echo -e "  [${BOLD}${YELLOW}${label}${NC}] ➔ ${BOLD}${WHITE}${mix_target}${NC}\n${BOLD}${CYAN}──────────────────────────────────────────────────────────────────────${NC}"; if [ ! -d "$mix_target" ]; then echo -e "  ${YELLOW}⚠️  Directory is currently unmounted or not accessible.${NC}\n"; folder_fs+=("N/A"); folder_mounts+=("Unmounted"); folder_totals+=("N/A"); folder_used+=("N/A"); folder_free+=("N/A"); folder_pcts+=("N/A"); ((loc_num++)); continue; fi; local _df_line fs total_kb used_kb avail_kb cap_pct mount_pt; { read -r _; read -r _df_line; } < <(df -k -P "$mix_target" 2>/dev/null); read -r fs total_kb used_kb avail_kb cap_pct mount_pt <<< "$_df_line"; if [ -n "$mount_pt" ] && [ -z "${seen_mounts[$mount_pt]+_}" ]; then seen_mounts["$mount_pt"]=1; total_free_kb=$((total_free_kb +${avail_kb:-0})); fi; local _hdr _line fs_dev type total used avail pct mount; if { read -r _hdr && read -r _line; } < <(df -h -T "$mix_target" 2>/dev/null); then read -r fs_dev type total used avail pct mount <<< "$_line"; elif { read -r _hdr && read -r _line; } < <(df -h "$mix_target" 2>/dev/null); then read -r fs_dev total used avail pct mount <<< "$_line"; type="filesystem"; fi; echo -e "  ${BOLD}Device Filesystem:${NC}   ${CYAN}${fs_dev}${NC} (${type})\n  ${BOLD}Mount Point:${NC}${GREEN}${mount}${NC}\n  ${BOLD}Total Capacity:${NC}${total}\n  ${BOLD}Space Used:${NC}          ${YELLOW}${used}${NC} (${pct})\n  ${BOLD}Space Remaining:${NC}     ${BOLD}${GREEN}${avail}${NC} free"; local pct_num="${pct//[!0-9]/}"; if [ -n "$pct_num" ]; then local bar_len=35; local filled=$(( (pct_num * bar_len) / 100 )); [ "$filled" -gt "$bar_len" ] && filled="$bar_len"; local empty=$(( bar_len - filled )); local bar="${full_blocks:0:filled}${empty_blocks:0:empty}"; local bar_color="${GREEN}"; [ "$pct_num" -ge 75 ] && bar_color="${YELLOW}"; [ "$pct_num" -ge 90 ] && bar_color="${RED}"; echo -e "  ${BOLD}Usage Graph:${NC}         [${bar_color}${bar}${NC}]${BOLD}${pct}${NC}"; fi; local flac_count="${folder_flacs[$idx]:-0}"; local wav_count="${folder_wavs[$idx]:-0}"; local mp3_count="${folder_mp3s[$idx]:-0}"; local f_gb="${folder_audio_gbs[$idx]:-0.00}"; folder_fs+=("$fs_dev")
folder_mounts+=("$mount"); folder_totals+=("$total"); folder_used+=("$used"); folder_free+=("$avail"); folder_pcts+=("$pct"); echo -e "  ${BOLD}Audio Consumed:${NC}${CYAN}${f_gb} GB${NC}\n  ${BOLD}Audio Files Hosted:${NC}${GREEN}${flac_count}${NC} FLACs | ${CYAN}${wav_count}${NC} WAVs | ${YELLOW}${mp3_count}${NC} MP3s\n"; ((loc_num++)); done; local total_master_mixes=$((total_flacs_all + total_wavs_all + total_mp3s_all)); local total_folders_configured=${#all_arch_dirs[@]}; local cons_int=$(( total_audio_bytes / 1073741824 )); local cons_frac=$(( (total_audio_bytes % 1073741824) * 100 / 1073741824 )); local total_consumed_gb; printf -v total_consumed_gb "%d.%02d" "$cons_int" "$cons_frac"; local free_int=$(( total_free_kb / 1048576 )); local free_frac=$(( (total_free_kb % 1048576) * 100 / 1048576 )); local total_free_gb; printf -v total_free_gb "%d.%02d" "$free_int" "$free_frac"; echo -e "${BOLD}${MAGENTA}${S70}${NC}\n  Total FLAC Master Mixes Across All Drives: ${BOLD}${GREEN}${total_flacs_all}${NC}\n  Total WAV Master Mixes Across All Drives:  ${BOLD}${CYAN}${total_wavs_all}${NC}\n  Total MP3 Master Mixes Across All Drives:  ${BOLD}${YELLOW}${total_mp3s_all}${NC}\n${BOLD}${MAGENTA}${S70}${NC}\n  Total Mix Archive Master Mixes:              ${BOLD}${WHITE}${total_master_mixes}${NC}\n  Total Mix Archive Storage Folders Configured: ${BOLD}${GREEN}${total_folders_configured}${NC}\n  Total Space Consumed:                        ${BOLD}${CYAN}${total_consumed_gb} GB${NC}\n  Total Space Free:                            ${BOLD}${GREEN}${total_free_gb} GB${NC}\n${BOLD}${MAGENTA}${S70}${NC}\n\n${BOLD}${CYAN}──────────────────────────────────────────────────────────────────────${NC}\n  ${BOLD}${WHITE}Configured Mix Archive Storage Folders Breakdown${NC}\n${BOLD}${CYAN}──────────────────────────────────────────────────────────────────────${NC}"; for ((idx=0; idx<${#all_arch_dirs[@]}; idx++)); do local f_num=$((idx + 1)); local f_path="${all_arch_dirs[$idx]}"; local f_fs="${folder_fs[$idx]}"; local f_mount="${folder_mounts[$idx]}"; local f_total="${folder_totals[$idx]}"; local f_used="${folder_used[$idx]}"; local f_free="${folder_free[$idx]}"; local f_pct="${folder_pcts[$idx]}"; local f_flac="${folder_flacs[$idx]:-0}"; local f_wav="${folder_wavs[$idx]:-0}"; local f_mp3="${folder_mp3s[$idx]:-0}"; local f_audio_gb="${folder_audio_gbs[$idx]:-0.00}"; local f_mix_total=$((f_flac + f_wav + f_mp3)); echo -e "  📁 ${BOLD}${YELLOW}[Folder #${f_num}]${NC} ${BOLD}${WHITE}${f_path}${NC}\n     ${BOLD}Drive Mount:${NC}    ${GREEN}${f_mount}${NC} (${CYAN}${f_fs}${NC})\n     ${BOLD}Space Free:${NC}     ${BOLD}${GREEN}${f_free}${NC} free\n     ${BOLD}Space Used:${NC}${YELLOW}${f_used}${NC} (${f_pct} of${f_total} capacity)\n     ${BOLD}Audio Consumed:${NC}${CYAN}${f_audio_gb} GB${NC}\n     ${BOLD}Mixes Tally:${NC}${GREEN}${f_flac}${NC} FLACs | ${CYAN}${f_wav}${NC} WAVs | ${YELLOW}${f_mp3}${NC} MP3s (Total: ${BOLD}${WHITE}${f_mix_total}${NC} mixes)"; echo ""; done; echo -e "${BOLD}${MAGENTA}${S70}${NC}"; press_enter
}
_norm_path() {
local p="${1#"${1%%[![:space:]]*}"}"; p="${p%"${p##*[![:space:]]}"}"; p="${p#[\"\']}"; p="${p%[\"\']}"; [[ "$p" =~ ^~(/.*)?$ ]] && p="${HOME}${p:1}"; p="${p//\\//}"; [[ ! "$p" =~ ^[a-zA-Z]:/$ && "$p" != "/" ]] && p="${p%/}"; REPLY="$p"
}
_load_extras() {
_EXTRA_LIST=(); local raw="${EXTRA_MIX_ARCHIVE_DIRS:-${MIX_ARCHIVE_DIRS:-}}" line; [ -z "$raw" ] && return; while IFS= read -r line || [ -n "$line" ]; do line="${line%$'\r'}"; [ -n "$line" ] && _EXTRA_LIST+=("$line"); done < <(parse_extra_mix_archive_dirs "$raw")
}
_cnt_flacs() {
local d="$1" depth="${2:-1}" f=(); [ ! -d "$d" ] && { echo 0; return; }; shopt -s nullglob nocaseglob; if [ "$depth" -eq 2 ]; then f=("$d"/*.flac "$d"/*/*.flac); else f=("$d"/*.flac); fi; shopt -u nullglob nocaseglob; echo "${#f[@]}"
}
_set_primary_dir() {
local d="$1" save_subs="${2:-1}"; mkdir -p "$d"/{FLAC_CONVERTED_OUTPUTS,CONVERTED_WAV_FILES,MP3_CONVERTED_OUTPUTS,WAV_CONVERTED_OUTPUTS,MP4_CONVERTED_OUTPUTS} 2>/dev/null || true; MIX_ARCHIVE_DIR="$d" MIX_ARCHIVE_CONFIGURED="true"; OUTPUT_DIR="$d/FLAC_CONVERTED_OUTPUTS" ARCHIVE_DIR="$d/CONVERTED_WAV_FILES"; MP3_OUTPUT_DIR="$d/MP3_CONVERTED_OUTPUTS" WAV_OUTPUT_DIR="$d/WAV_CONVERTED_OUTPUTS" MP4_OUTPUT_DIR="$d/MP4_CONVERTED_OUTPUTS"; export MIX_ARCHIVE_DIR MIX_ARCHIVE_CONFIGURED OUTPUT_DIR ARCHIVE_DIR MP3_OUTPUT_DIR WAV_OUTPUT_DIR MP4_OUTPUT_DIR; save_config_setting "MIX_ARCHIVE_DIR" "$d"; save_config_setting "MIX_ARCHIVE_CONFIGURED" "true"; if [ "$save_subs" -eq 1 ]; then save_config_setting "OUTPUT_DIR" "$OUTPUT_DIR"; save_config_setting "ARCHIVE_DIR" "$ARCHIVE_DIR"; save_config_setting "MP3_OUTPUT_DIR" "$MP3_OUTPUT_DIR"; save_config_setting "WAV_OUTPUT_DIR" "$WAV_OUTPUT_DIR"; save_config_setting "MP4_OUTPUT_DIR" "$MP4_OUTPUT_DIR"; fi; cd "$d" 2>/dev/null || true; play_sound_effect "storage"
}
add_extra_mix_archive_dir() {
_norm_path "$1"; local new_dir="$REPLY"; [ -z "$new_dir" ] && return 1; _load_extras; local e; for e in "${_EXTRA_LIST[@]}"; do [ "$e" = "$new_dir" ] && return 0; done; _EXTRA_LIST+=("$new_dir"); local IFS=';'; EXTRA_MIX_ARCHIVE_DIRS="${_EXTRA_LIST[*]}"; unset IFS; export EXTRA_MIX_ARCHIVE_DIRS; clear_archive_dir_cache; save_config_setting "EXTRA_MIX_ARCHIVE_DIRS" "$EXTRA_MIX_ARCHIVE_DIRS"; save_config_setting "MIX_ARCHIVE_CONFIGURED" "true"
}
remove_extra_mix_archive_dir() {
_norm_path "$1"; local target="$REPLY"; _load_extras; local kept=() e; for e in "${_EXTRA_LIST[@]}"; do [ -n "$e" ] && [ "$e" != "$target" ] && kept+=("$e"); done; local IFS=';'; EXTRA_MIX_ARCHIVE_DIRS="${kept[*]}"; unset IFS; export EXTRA_MIX_ARCHIVE_DIRS; clear_archive_dir_cache; save_config_setting "EXTRA_MIX_ARCHIVE_DIRS" "$EXTRA_MIX_ARCHIVE_DIRS"
}
configure_mix_archive_folder() {
local is_win=0; [[ "$OS_TYPE" =~ ^(windows|wsl)$ || "$UNAME_S" =~ (MINGW|MSYS|CYGWIN) ]] && is_win=1; while true; do local current_path="${MIX_ARCHIVE_DIR:-}" status_str prim_flacs=0; if is_mix_archive_configured && [ -d "$current_path" ]; then status_str="${GREEN}Configured & Accessible${NC}"; elif is_mix_archive_configured; then status_str="${YELLOW}Configured but Unmounted / Not Found${NC}"; else status_str="${RED}Not Configured (Defaulting to: ${SCRIPT_DIR}/MIX_ARCHIVE)${NC}"; fi; if [ -d "$current_path/FLAC_CONVERTED_OUTPUTS" ]; then prim_flacs=$(_cnt_flacs "$current_path/FLAC_CONVERTED_OUTPUTS" 1); elif [ -d "$current_path" ]; then prim_flacs=$(_cnt_flacs "$current_path" 1); fi; _load_extras; local status_hdr="Primary Archive Path     : ${BOLD}${CYAN}${current_path:-$SCRIPT_DIR/MIX_ARCHIVE}${NC} ${DIM}(${prim_flacs} FLACs)${NC}\n  • Primary Status           : ${status_str}\n"; if [ ${#_EXTRA_LIST[@]} -gt 0 ]; then status_hdr+="Additional Storage Paths :\n"; local e_idx=1 ed ed_stat; for ed in "${_EXTRA_LIST[@]}"; do ed_stat="${RED}Not Found${NC}"; [ -d "$ed" ] && ed_stat="${GREEN}Accessible ($(_cnt_flacs "$ed" 2) FLACs)${NC}"; status_hdr+="      ${BOLD}${CYAN}[${e_idx}]${NC} ${WHITE}${ed}${NC} ➔ ${ed_stat}\n"; ((e_idx++)); done; else status_hdr+="Additional Storage Paths : ${DIM}None configured (Single Archive Mode)${NC}\n"; fi; local cfg_opts=("1|Enter New Primary Mix Archive Folder Path|(Custom Directory Path)" "2|Auto-Detect & Select Primary from Connected Drives / Volumes|" "3|Reset Primary to Application Root Folder|(${SCRIPT_DIR}/MIX_ARCHIVE)" "4|Add New Additional Mix Archive Storage Location Folder|" "5|Remove an Additional Mix Archive Storage Location|" "6|Auto-Detect & Add Other Mix Folders from Connected Drives|" "7|View Detailed Space & Mix Inventory Across All Storage Folders|" "8|Clear All Additional Mix Archive Storage Locations|" "0|Return to Main Menu|(or Esc / q)"); run_interactive_submenu "CONFIGURE MIX ARCHIVE STORAGE FOLDERS (PRIMARY & MULTIPLE)" "$status_hdr" cfg_opts 0; local opt="$REPLY"; case "$opt" in 1|4) echo ""; if [ "$opt" = 1 ]; then echo -e "${BOLD}Enter full path to your Primary Mix Archive storage directory:${NC}"; [ "$is_win" -eq 1 ] && echo -e "${DIM}(e.g. Windows: G:\\My Drive\\MIX_ARCHIVE  or  B:\\MIX_ARCHIVE  or  /g/My Drive/MIX_ARCHIVE)${NC}" || echo -e "${DIM}(e.g. Linux: /run/media/${USER:-user}/WD BLACK B/MIX_ARCHIVE  or  macOS: /Volumes/EXTERNAL/MIX_ARCHIVE)${NC}"; read -e -r -p "Path: " raw_in
else echo -e "${BOLD}Enter full path to the Additional Mix Archive folder:${NC}"; [ "$is_win" -eq 1 ] && echo -e "${DIM}(e.g. Windows: G:\\My Drive\\MIX_ARCHIVE  or  D:\\Mixes\\FLAC_CONVERTED_OUTPUTS  or  /g/My Drive/MIX_ARCHIVE)${NC}" || echo -e "${DIM}(e.g. Linux: /run/media/${USER:-user}/DATA/MIX_ARCHIVE2/FLAC_CONVERTED_OUTPUTS/  or  macOS: /Volumes/EXTERNAL/MIX_ARCHIVE)${NC}"; read -e -r -p "Additional Archive Path: " raw_in
fi; _norm_path "$raw_in"; local target_dir="$REPLY"; [ -z "$target_dir" ] && continue; if [ ! -d "$target_dir" ]; then echo -e "\n${YELLOW}Directory does not exist:${NC} ${target_dir}"; read -r -p "Create this directory now? [y/N]: " ans; [[ ! "$ans" =~ ^[yY] ]] && continue; mkdir -p "$target_dir" 2>/dev/null || { echo -e "${RED}Error: Failed to create directory.${NC}"; sleep 2; continue; }; fi; if [ "$opt" = 1 ]; then _set_primary_dir "$target_dir" 1; echo -e "\n${GREEN}✓ Primary Mix Archive Folder successfully configured and saved!${NC}\n  Primary Location: ${BOLD}${WHITE}${target_dir}${NC}"; else add_extra_mix_archive_dir "$target_dir"; play_sound_effect "storage"; echo -e "\n${GREEN}✓ Additional Mix Archive Location successfully added and saved!${NC}\n  Location: ${BOLD}${WHITE}${target_dir}${NC}"; fi; sleep 2 ;; 2|6) echo -e "\n${CYAN}Scanning mounted drives and volumes for candidate mix folders...${NC}"; shopt -s nullglob; local candidates=("/run/media/$USER"/* "/Volumes"/* "/media/$USER"/* "/mnt"/*); if [ "$is_win" -eq 1 ]; then local ltr; for ltr in {a..z}; do [ -d "/$ltr" ] && candidates+=("/$ltr"); done; fi; local found=() d sub; for d in "${candidates[@]}"; do [ ! -d "$d" ] && continue; if [ "$opt" = 6 ]; then for sub in "FLAC_CONVERTED_OUTPUTS" "MIX_ARCHIVE/FLAC_CONVERTED_OUTPUTS" "MIX_ARCHIVE2/FLAC_CONVERTED_OUTPUTS" "My Drive/MIX_ARCHIVE/FLAC_CONVERTED_OUTPUTS"; do [ -d "$d/$sub" ] && found+=("$d/$sub"); done; fi; for sub in "MIX_ARCHIVE" "MIX_ARCHIVE2" "My Drive/MIX_ARCHIVE" "Mixes" "MIXES"; do [ -d "$d/$sub" ] && found+=("$d/$sub"); done; [ "$opt" = 2 ] && found+=("$d"); done; shopt -u nullglob; local unique=() seen=" " prim_real=""; [ "$opt" = 6 ] && prim_real="$(cd "${MIX_ARCHIVE_DIR:-$SCRIPT_DIR/MIX_ARCHIVE}" 2>/dev/null && pwd -P)"; for d in "${found[@]}"; do local rd="$(cd "$d" 2>/dev/null && pwd -P || echo "$d")"; if [ "$opt" = 6 ]; then [ "$rd" = "$prim_real" ] && continue; local skip=0 ex; for ex in "${_EXTRA_LIST[@]}"; do [ "$rd" = "$(cd "$ex" 2>/dev/null && pwd -P || echo "$ex")" ] && { skip=1; break; }; done; [ "$skip" -eq 1 ] && continue; fi; if [[ "$seen" != *" $rd "* ]]; then seen+="$rd "; unique+=("$d"); fi; done; if [ ${#unique[@]} -eq 0 ]; then echo -e "\n${YELLOW}No candidate mix archive folders detected on mounted drives.${NC}"; sleep 1.5; continue; fi; echo -e "\n${BOLD}Available Storage Locations:${NC}"; local idx=1 u note; for u in "${unique[@]}"; do if [ "$opt" = 2 ]; then note=""; [ -d "$u/FLAC_CONVERTED_OUTPUTS" ] && note=" ${GREEN}(Contains FLAC_CONVERTED_OUTPUTS)${NC}"
else note=" ${GREEN}($(_cnt_flacs "$u" 2) FLAC files)${NC}"; fi; echo -e "  ${BOLD}${CYAN}${idx})${NC} ${u}${note}"; ((idx++)); done; echo -e "  ${BOLD}0)${NC} Back"; read -r -p "Select a location [1-${#unique[@]}, 0]: " sel; if [[ "$sel" =~ ^[0-9]+$ ]] && [ "$sel" -ge 1 ] && [ "$sel" -le "${#unique[@]}" ]; then local chosen="${unique[$((sel - 1))]//\\//}"; if [ "$opt" = 2 ]; then _set_primary_dir "$chosen" 1; echo -e "\n${GREEN}✓ Primary Mix Archive Folder successfully set to:${NC} ${BOLD}${WHITE}${chosen}${NC}"; else add_extra_mix_archive_dir "$chosen"; play_sound_effect "storage"; echo -e "\n${GREEN}✓ Added additional mix archive location:${NC} ${chosen}"; fi; sleep 2; fi ;; 3) local root_arch="$SCRIPT_DIR/MIX_ARCHIVE"; _set_primary_dir "$root_arch" 0; echo -e "\n${GREEN}✓ Primary Mix Archive Folder reset to Application Root Folder:${NC} ${BOLD}${WHITE}${root_arch}${NC}"; sleep 2 ;; 5) if [ ${#_EXTRA_LIST[@]} -eq 0 ]; then echo -e "\n${YELLOW}No additional mix archive locations currently configured.${NC}"; sleep 1.5; continue; fi; echo -e "\n${BOLD}Select an Additional Mix Archive Location to Remove:${NC}"; local r_idx=1 ed; for ed in "${_EXTRA_LIST[@]}"; do echo -e "  ${BOLD}${CYAN}${r_idx})${NC} ${ed}"; ((r_idx++)); done; echo -e "  ${BOLD}0)${NC} Cancel"; read -r -p "Enter number to remove [1-${#_EXTRA_LIST[@]}, 0]: " rem; if [[ "$rem" =~ ^[0-9]+$ ]] && [ "$rem" -ge 1 ] && [ "$rem" -le "${#_EXTRA_LIST[@]}" ]; then local target="${_EXTRA_LIST[$((rem - 1))]}"; remove_extra_mix_archive_dir "$target"; echo -e "\n${GREEN}✓ Removed:${NC} ${target}"; sleep 1.5; fi ;; 7) show_mix_drive_space ;; 8) read -r -p $'\n'"${YELLOW}Are you sure you want to clear all additional mix archive locations? [y/N]:${NC} " clr; if [[ "$clr" =~ ^[yY] ]]; then EXTRA_MIX_ARCHIVE_DIRS=""; export EXTRA_MIX_ARCHIVE_DIRS; clear_archive_dir_cache; save_config_setting "EXTRA_MIX_ARCHIVE_DIRS" ""; echo -e "\n${GREEN}✓ All additional storage locations cleared.${NC}"; sleep 1.5; fi ;; 0|[qQ]|ESC) return 0 ;; esac; done
}
# ------------------------------------------------------------------------------
# Audio conversion suite bridge
#
# The 21 output formats, their table and the statistics all live in
# scripts/audio_conversion_suite.py. These helpers ask it, so the menu can never
# drift from the encoder that actually runs.
# ------------------------------------------------------------------------------
_mgr_suite_py() {
local py="$SCRIPT_DIR/scripts/audio_conversion_suite.py"
[ -f "$py" ] || py="$SCRIPT_DIR/audio_conversion_suite.py"
[ -f "$py" ] || py="$PWD/scripts/audio_conversion_suite.py"
[ -f "$py" ] && { printf '%s' "$py"; return 0; }
return 1
}
mgr_suite() {
local py; py="$(_mgr_suite_py)" || return 1
"${MP_PY_BIN:-python3}" "$py" "$@" 2>/dev/null
}
mgr_format_count() {
local n; n="$(mgr_suite count)"
n="${n//[[:space:]]/}"
case "$n" in ''|*[!0-9]*) echo "$_MGR_FORMAT_COUNT" ;; *) echo "$n" ;; esac
}
# The registry size at the time this was written; only used if Python is absent.
_MGR_FORMAT_COUNT=21
mgr_conversion_stats() {
mgr_suite stats
}
mgr_converted_folders_table() {
mgr_suite folders
}
mgr_converted_folder_rows() {
mgr_suite folder-rows "$@"
}
mgr_show_formats_table() {
mgr_suite show-formats
}
# Registry rows, one per format, for the menu body.
mgr_format_rows() {
mgr_suite choices
}
manage_converted_audio_folders() {
local rows=() line idx path count label total nice
mapfile -t rows < <(mgr_converted_folder_rows)
if [ ${#rows[@]} -eq 0 ]; then
clear
echo -e "\n${BOLD}${CYAN}=== CONVERTED AUDIO OUTPUT FOLDERS ===${NC}\n"
mgr_converted_folders_table
press_enter
return 0
fi
local opts=()
while IFS='|' read -r idx path count label total; do
[ -z "$idx" ] && continue
nice="$(printf '%s' "$label" | sed 's/^MPlanetarian - Stream of Frequency - //')"
opts+=("${idx}|${label}|(${count} file(s))")
done <<< "${rows[*]}"
opts+=("0|Return|(Back to the conversion menu)")
local pick=""
run_interactive_submenu "CONVERTED AUDIO FOLDERS" "  ${BOLD}${CYAN}Open a published output folder in the file manager.${NC}\n" opts 0
pick="$REPLY"
case "$pick" in
0|[qQ]|ESC) return 0 ;;
*)
local want_path=""
while IFS='|' read -r idx path count label total; do
[ "$idx" = "$pick" ] && { want_path="$path"; break; }
done <<< "${rows[*]}"
if [ -n "$want_path" ] && [ -d "$want_path" ]; then
open_path "$want_path"
fi ;;
esac
}
manage_mix_conversion() {
local conv_sh="" s
for s in "$SCRIPT_DIR/scripts/Make_SOF_FLAC_CONVERSION.sh" "$SCRIPT_DIR/scripts/Make_SOF_FLAC_CONVERSION.sh" "./scripts/Make_SOF_FLAC_CONVERSION.sh"; do
[ -f "$s" ] && { conv_sh="$s"; break; };
done
[ -z "$conv_sh" ] && { echo -e "\n${RED}Error: Make_SOF_FLAC_CONVERSION.sh script not found!${NC}"; press_enter; return 1; }
local _fmt_total; _fmt_total="$(mgr_format_count)"
local conv_opts=(
"1|Run Mix Conversion Wizard|(Interactive Output Format, Tags & Artwork Selection)"
"2|Convert to FLAC Lossless|(24-bit Lossless Archive Standard)"
"3|Convert to MP3 320 kbps|(High Quality CBR with Embedded Tags & Cover)"
"4|Convert to 24-bit WAV|(Mastering Quality Uncompressed Studio Audio)"
"5|Convert to YouTube Video MP4|(1080p / 4K with Static Cover Art)"
"6|Convert to OGG Vorbis|(320 kbps / Quality 8)"
"7|Convert to EVERY Format|(Batch all ${_fmt_total} output formats)"
"8|Show All Output Formats|(Table generated from the format registry)"
"9|Open Converted Output Folders|(Published *_CONVERTED_OUTPUTS trees)"
"10|Conversion Statistics & History|(Previous runs, sizes and totals)"
"11|Retrieve Unconverted WAVs from Archive|(MOVE_NOT_CONVERTED_WAVS.sh)"
"12|Review Recent Conversion Logs & History|(FLAC_CONVERSION_SOF.log & JSONL)"
)
local conv_hdr="  ${BOLD}Stream of Frequency — Automated Ingestion & Batch Audio Conversion${NC}\n  Audio Output Formats Available: ${BOLD}${GREEN}${_fmt_total}${NC}  ${DIM}│${NC} Converts live DJ mixes into tagged, mastered formats with spectrograms & playlists.\n"
# The format rows come from the shared registry rather than a hand-written list,
# so a new format appears here the moment it is added to the suite.
local _fmt_key _fmt_label _fmt_note
while IFS='|' read -r _fmt_key _fmt_label _fmt_note; do
[ -z "$_fmt_key" ] && continue
conv_opts+=("fmt:${_fmt_key}|Convert to ${_fmt_label}|(${_fmt_note})")
done < <(mgr_suite choices)
if [ ${#conv_opts[@]} -gt 0 ]; then
conv_opts+=("0|Return to Main Menu|(or Esc / q)")
fi
while true; do
run_interactive_submenu "STREAM OF FREQUENCY — RUN MIX CONVERSION SUITE" "$conv_hdr" conv_opts 1
case "$REPLY" in
1)
unset SOF_OUTPUT_FORMAT 2>/dev/null || true
bash "$conv_sh"
press_enter
;;
2)
SOF_OUTPUT_FORMAT="flac" bash "$conv_sh"
press_enter
;;
3)
SOF_OUTPUT_FORMAT="mp3" bash "$conv_sh"
press_enter
;;
4)
SOF_OUTPUT_FORMAT="wav" bash "$conv_sh"
press_enter
;;
5)
SOF_OUTPUT_FORMAT="mp4" bash "$conv_sh"
press_enter
;;
6)
SOF_OUTPUT_FORMAT="ogg" bash "$conv_sh"
press_enter
;;
7)
SOF_OUTPUT_FORMAT="any" bash "$conv_sh"
press_enter
;;
fmt:*)
# Any registry format, selected from the generated rows above.
SOF_OUTPUT_FORMAT="${REPLY#fmt:}" bash "$conv_sh"
press_enter
;;
8)
clear
echo -e "\n${BOLD}${CYAN}=== AUDIO OUTPUT FORMATS ===${NC}\n"
mgr_show_formats_table
press_enter
;;
9)
manage_converted_audio_folders
press_enter
;;
10)
clear
echo -e "\n${BOLD}${CYAN}=== PREVIOUS CONVERSION STATISTICS ===${NC}\n"
mgr_conversion_stats
press_enter
;;
11)
echo -e "\n${BOLD}${YELLOW}Retrieving unconverted WAV files...${NC}\n"
run_sub_script "MOVE_NOT_CONVERTED_WAVS.sh"
press_enter
;;
12)
local log_file="FLAC_CONVERSION_SOF.log"
[ ! -f "$log_file" ] && log_file="$SCRIPT_DIR/FLAC_CONVERSION_SOF.log"
if [ -s "$log_file" ]; then
echo -e "\n${BOLD}${CYAN}=== RECENT CONVERSION LOG: ${log_file} ===${NC}\n"
if command -v bat &>/dev/null; then
bat --paging=always "$log_file"
elif command -v less &>/dev/null; then
less -R "$log_file"
else
tail -n 45 "$log_file"
fi
else
echo -e "\n${YELLOW}No conversion log found yet (${log_file}).${NC}"
fi
press_enter
;;
0|[qQ]|[eE][xX][iI][tT]|ESC)
return 0
;;
*)
echo -e "\n${RED}Invalid option!${NC}"
sleep 1.2
;;
esac
done
}
manage_audio_conversion() {
local script="" s; for s in "$SCRIPT_DIR/scripts/convert_audio_format.sh" "$SCRIPT_DIR/scripts/convert_audio_format.sh" "./scripts/convert_audio_format.sh"; do [ -f "$s" ] && { script="$s"; break; }; done; [ -z "$script" ] && { echo -e "\n${RED}Error: convert_audio_format.sh script not found!${NC}"; press_enter; return 1; }; local conv_opts=("1|Convert Single Audio File|(Interactive Selection & Auto-Split Prompt)" "2|Convert Current Staging WAV / OGG Files|(in ${PWD})" "3|Convert All WAV / OGG in CONVERTED_WAV_FILES/|(Archive batch)" "4|Convert FLAC Outputs to MP3 & OGG Vorbis|(320kbps CBR / Vorbis q8)" "5|WAV-to-WAV Bit Depth Conversion|(16/24/32-bit Float)" "6|Split Audio File into Parts & Generate Spek Spectrograms|(FLAC, MP3, OGG, WAV)" "7|EBU R128 Loudness Scanner & True-Peak Analyzer|(master_audio_loudness.py)" "8|Master & Normalize Loudness|(-14 LUFS Streaming / -16 LUFS Podcast / -23 LUFS)" "9|Standard Red Book CUE Sheet Generator & Audio Splitter|(generate_cue_sheet.py)" "10|Launch Full Interactive Converter CLI|(convert_audio_format.sh)" "11|Verify Audio Mastering Quality, True Peak & Mono Phase|(verify_audio_mastering.py)" "12|Embed Cover Art, Vorbis Tags & ReplayGain into Mixes|(tag_audio_metadata.py)" "0|Return to Main Menu|(or Esc / q)"); local conv_hdr="  Supported Formats: ${BOLD}FLAC, MP3, Ogg Vorbis, Opus, Apple AAC, WAV${NC}\n  WAV Bit Depths:    ${BOLD}32-bit Float, 32-bit Int, 24-bit PCM, 16-bit 44.1kHz PCM${NC}\n"; while true; do run_interactive_submenu "AUDIO FORMAT & BIT DEPTH CONVERTER" "$conv_hdr" conv_opts 0; case "$REPLY" in 1)  bash "$script" -i; press_enter ;; 2)  bash "$script" -c; press_enter ;; 3)  bash "$script" -w; press_enter ;; 4)  bash "$script" -f -o mp3 -b 320k; press_enter ;; 5)  bash "$script" -w -o wav -d 24; press_enter ;; 6)  split_flac_audio; press_enter ;; 7|8) [ -f "$SCRIPT_DIR/scripts/master_audio_loudness.py" ] && python3 "$SCRIPT_DIR/scripts/master_audio_loudness.py" || echo -e "\n${RED}Error: master_audio_loudness.py not found!${NC}"; press_enter ;; 9) [ -f "$SCRIPT_DIR/scripts/generate_cue_sheet.py" ] && python3 "$SCRIPT_DIR/scripts/generate_cue_sheet.py" || echo -e "\n${RED}Error: generate_cue_sheet.py not found!${NC}"; press_enter ;; 10) bash "$script"; press_enter ;; 11) echo -e "\n${BOLD}${BLUE}=== VERIFY AUDIO MASTERING QUALITY & MONO COMPATIBILITY ===${NC}\n"; read -r -p "Enter path to audio file (or drag & drop): " v_t; _norm_path "$v_t"; v_t="$REPLY"; [ -n "$v_t" ] && [ -f "$v_t" ] && python3 "$SCRIPT_DIR/scripts/verify_audio_mastering.py" "$v_t" || echo -e "${RED}Error: File not found.${NC}"; press_enter ;; 12) echo -e "\n${BOLD}${BLUE}=== EMBED COVER ART, METADATA & REPLAYGAIN ===${NC}\n"; read -r -p "Enter path to audio file or directory: " t_t; _norm_path "$t_t"; t_t="$REPLY"; if [ -n "$t_t" ]; then python3 "$SCRIPT_DIR/scripts/tag_audio_metadata.py" "$t_t"; invalidate_archive_stats_cache; else echo -e "${RED}Error: Target path cannot be empty.${NC}"; fi; press_enter ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1.2 ;; esac; done
}
detect_active_music_player() {
DETECTED_PLAYER_NAME="" DETECTED_TRACK_PATH="" DETECTED_TRACK_TITLE="" DETECTED_PLAYER_LABEL=""; local mp_ok=0 a_ok=0 s_ok=0 c_ok=0; get_mp_audio_player_track_info 2>/dev/null && mp_ok=1; get_audacious_track_info 2>/dev/null && a_ok=1; get_strawberry_track_info 2>/dev/null && s_ok=1; get_cliamp_track_info 2>/dev/null && c_ok=1; if [ "$mp_ok" -eq 1 ] && [ "$MP_PLAYER_STATE" = "playing" ]; then DETECTED_PLAYER_NAME="MP Audio Player" DETECTED_TRACK_PATH="$MP_PLAYER_RESOLVED_PATH" DETECTED_TRACK_TITLE="$MP_PLAYER_TITLE"; elif [ "$a_ok" -eq 1 ] && [ "$AUDACIOUS_STATE" = "playing" ]; then DETECTED_PLAYER_NAME="Audacious" DETECTED_TRACK_PATH="$AUDACIOUS_RESOLVED_PATH" DETECTED_TRACK_TITLE="$AUDACIOUS_TITLE"; elif [ "$s_ok" -eq 1 ] && [ "$STRAWBERRY_STATE" = "playing" ]; then DETECTED_PLAYER_NAME="Strawberry" DETECTED_TRACK_PATH="$STRAWBERRY_RESOLVED_PATH" DETECTED_TRACK_TITLE="$STRAWBERRY_TITLE"; elif [ "$c_ok" -eq 1 ] && [ "$CLIAMP_STATE" = "playing" ]; then DETECTED_PLAYER_NAME="cliamp" DETECTED_TRACK_PATH="$CLIAMP_RESOLVED_PATH" DETECTED_TRACK_TITLE="$CLIAMP_TITLE"; elif [ "$mp_ok" -eq 1 ] && [ -n "$MP_PLAYER_TITLE" ]; then DETECTED_PLAYER_NAME="MP Audio Player" DETECTED_TRACK_PATH="$MP_PLAYER_RESOLVED_PATH" DETECTED_TRACK_TITLE="$MP_PLAYER_TITLE"; elif [ "$a_ok" -eq 1 ] && [ -n "$AUDACIOUS_TITLE" ]; then DETECTED_PLAYER_NAME="Audacious" DETECTED_TRACK_PATH="$AUDACIOUS_RESOLVED_PATH" DETECTED_TRACK_TITLE="$AUDACIOUS_TITLE"; elif [ "$s_ok" -eq 1 ] && [ -n "$STRAWBERRY_TITLE" ]; then DETECTED_PLAYER_NAME="Strawberry" DETECTED_TRACK_PATH="$STRAWBERRY_RESOLVED_PATH" DETECTED_TRACK_TITLE="$STRAWBERRY_TITLE"; elif [ "$c_ok" -eq 1 ] && [ -n "$CLIAMP_TITLE" ]; then DETECTED_PLAYER_NAME="cliamp" DETECTED_TRACK_PATH="$CLIAMP_RESOLVED_PATH" DETECTED_TRACK_TITLE="$CLIAMP_TITLE"; else local procs; procs=$(pgrep -x "audacious|strawberry|cliamp|vlc|audacity|haruna|mpv|kodi" 2>/dev/null | xargs -r ps -o comm= -p 2>/dev/null || true); case "${procs,,}" in *audacious*)  DETECTED_PLAYER_NAME="Audacious"; DETECTED_TRACK_PATH="$AUDACIOUS_RESOLVED_PATH"; DETECTED_TRACK_TITLE="$AUDACIOUS_TITLE" ;; *strawberry*) DETECTED_PLAYER_NAME="Strawberry"; DETECTED_TRACK_PATH="$STRAWBERRY_RESOLVED_PATH"; DETECTED_TRACK_TITLE="$STRAWBERRY_TITLE" ;; *cliamp*)     DETECTED_PLAYER_NAME="cliamp"; DETECTED_TRACK_PATH="$CLIAMP_RESOLVED_PATH"; DETECTED_TRACK_TITLE="$CLIAMP_TITLE" ;; *vlc*)        DETECTED_PLAYER_NAME="VLC" ;; *audacity*)   DETECTED_PLAYER_NAME="Audacity" ;; *haruna*)     DETECTED_PLAYER_NAME="Haruna" ;; *mpv*)        DETECTED_PLAYER_NAME="mpv" ;; *kodi*)       DETECTED_PLAYER_NAME="Kodi" ;; *) if command -v playerctl &>/dev/null; then local raw_p; raw_p=$(timeout 1 playerctl -l 2>/dev/null | head -1); raw_p="${raw_p%%.*}"; if [ -n "$raw_p" ]; then case "${raw_p,,}" in audacious*)  DETECTED_PLAYER_NAME="Audacious" ;; strawberry*) DETECTED_PLAYER_NAME="Strawberry" ;; vlc*)        DETECTED_PLAYER_NAME="VLC" ;; haruna*)     DETECTED_PLAYER_NAME="Haruna" ;; mpv*)        DETECTED_PLAYER_NAME="mpv" ;; audacity*)   DETECTED_PLAYER_NAME="Audacity" ;; kodi*)       DETECTED_PLAYER_NAME="Kodi" ;; *)           DETECTED_PLAYER_NAME="$raw_p" ;; esac; fi; fi ;; esac; fi; if [ -n "$DETECTED_PLAYER_NAME" ] && [ -z "$DETECTED_TRACK_PATH" ]; then if command -v playerctl &>/dev/null; then local u; u=$(timeout 1 playerctl metadata xesam:url 2>/dev/null || true); [[ "$u" == file://* ]] && printf -v DETECTED_TRACK_PATH '%b' "${u#file://}" && DETECTED_TRACK_PATH=$(printf '%b' "${DETECTED_TRACK_PATH//%/\\x}"); [ -z "$DETECTED_TRACK_TITLE" ] && DETECTED_TRACK_TITLE=$(timeout 1 playerctl metadata xesam:title 2>/dev/null || true); fi; if [ -z "$DETECTED_TRACK_PATH" ]; then local dp; dp=$(detect_currently_playing_mix 2>/dev/null || true); [ -n "$dp" ] && [ -f "$dp" ] && DETECTED_TRACK_PATH="$dp"; fi; fi; if [ -n "$DETECTED_PLAYER_NAME" ]; then DETECTED_PLAYER_LABEL="${GREEN}${DETECTED_PLAYER_NAME}${NC}"; return 0; fi; DETECTED_PLAYER_LABEL="${RED}No Player Detected${NC}"; return 1
}
_collect_narrator_tracklists() {
local -a s_dirs=("$OUTPUT_DIR" "$PWD" "${MIX_ARCHIVE_DIR:-$SCRIPT_DIR/MIX_ARCHIVE}") f_dir a_dir
if command -v get_all_flac_output_dirs &>/dev/null; then
while IFS= read -r f_dir; do [ -n "$f_dir" ] && s_dirs+=("$f_dir"); done < <(get_all_flac_output_dirs)
fi
if command -v get_all_mix_archive_dirs &>/dev/null; then
while IFS= read -r a_dir; do [ -n "$a_dir" ] && s_dirs+=("$a_dir"); done < <(get_all_mix_archive_dirs)
fi
local -A seen=(); NARRATOR_TRACKLISTS=(); shopt -s nullglob nocaseglob
local sd f bn
for sd in "${s_dirs[@]}"; do
[ -z "$sd" ] || [ ! -d "$sd" ] && continue
for f in "$sd"/*.txt; do
[ -f "$f" ] || continue
bn="${f##*/}"
case "${bn,,}" in requirements.txt|checksums*|*.sha256.txt|*log*.txt|todo*.txt) continue ;; esac
if [ -z "${seen[$f]}" ]; then seen["$f"]=1; NARRATOR_TRACKLISTS+=("$f"); fi
done
done
shopt -u nullglob nocaseglob
return 0
}
narrate_tracklist_with_harmony() {
# Narration is done by the optional MP Harmony Agent. Check for it first: the
# narrator would otherwise try to start Ollama and the agent, ask questions,
# and only then fail. A missing agent is reported once and the tracklist suite
# stays open.
mp_harmony_menu_gate || return 1
local narrator="$SCRIPT_DIR/scripts/mp_tracklist_narrator.py"
[ ! -f "$narrator" ] && narrator="$SCRIPT_DIR/mp_tracklist_narrator.py"
if [ ! -f "$narrator" ]; then
echo -e "\n${RED}Error: mp_tracklist_narrator.py was not found in scripts/!${NC}"
press_enter
return 1
fi
_collect_narrator_tracklists
local -a ALL_TRACKLIST_FILES=("${NARRATOR_TRACKLISTS[@]}")
if [ ${#ALL_TRACKLIST_FILES[@]} -eq 0 ]; then
echo -e "\n${YELLOW}No tracklist .txt files were found in the archive folders.${NC}"
press_enter
return 0
fi
while true; do
local shown=() tf bname idx=1
for tf in "${ALL_TRACKLIST_FILES[@]}"; do
bname="${tf##*/}"
shown+=("${idx}|${bname%.*}|(Tracklist file)")
((idx++))
if [ "$idx" -gt 60 ]; then break; fi
done
shown+=("0|Return to Tracklist Suite|(or Esc / q)")
run_interactive_submenu "READ A TRACKLIST OUT LOUD WITH THE MP HARMONY AGENT" "The selected tracklist is sent to the MP Harmony Agent, which narrates it with its active AI model and speaks it in the chosen MP Harmony voice." shown 0
local sel="$REPLY"
[[ "$sel" =~ ^([qQ]|0)$ ]] && return 0
if ! [[ "$sel" =~ ^[0-9]+$ ]] || [ "$sel" -lt 1 ] || [ "$sel" -gt "${#ALL_TRACKLIST_FILES[@]}" ] || [ "$sel" -gt 60 ]; then
continue
fi
local chosen_tl="${ALL_TRACKLIST_FILES[$((sel - 1))]}"
local -a voice_opts=(
"1|Stephen Hawking (Enters the Matrix)|(Default voice)"
"2|Morpheus (The Matrix - Master)|(MP Harmony voice)"
"3|Morpheus (The Construct - 'What is real?')|(MP Harmony voice)"
"4|Morpheus (Red Pill - 'Rabbit Hole')|(MP Harmony voice)"
"5|Morpheus (Combat Dojo - 'Free your mind')|(MP Harmony voice)"
"6|Morpheus (The System - 'Our enemy')|(MP Harmony voice)"
"7|Agent Smith (The Matrix)|(MP Harmony voice)"
"8|Neo (The Matrix)|(MP Harmony voice)"
"9|Trinity (The Matrix)|(MP Harmony voice)"
"10|The Oracle (The Matrix)|(MP Harmony voice)"
"11|Zion (Councillor Hamann)|(MP Harmony voice)"
"0|Cancel this narration|(or Esc / q)"
)
run_interactive_submenu "CHOOSE THE MP HARMONY VOICE FOR THIS NARRATION" "Voices already installed in the MP Harmony Agent. Enter keeps Stephen Hawking." voice_opts 0
local v_sel="$REPLY"
[[ "$v_sel" =~ ^([qQ]|0)$ ]] && return 0
local chosen_voice="stephen_hawking_matrix"
case "$v_sel" in
2) chosen_voice="morpheus" ;;
3) chosen_voice="morpheus_construct" ;;
4) chosen_voice="morpheus_redpill" ;;
5) chosen_voice="morpheus_dojo" ;;
6) chosen_voice="morpheus_system" ;;
7) chosen_voice="agent_smith" ;;
8) chosen_voice="neo" ;;
9) chosen_voice="trinity" ;;
10) chosen_voice="oracle" ;;
11) chosen_voice="zion" ;;
*) chosen_voice="stephen_hawking_matrix" ;;
esac
local archive_root="${MIX_ARCHIVE_DIR:-$SCRIPT_DIR/MIX_ARCHIVE}"
local voiced_dir="${archive_root%/}/MP_TRACKLISTS_VOICED"
mkdir -p "$voiced_dir" 2>/dev/null || true
local py_bin
py_bin="$(mp_python_bin 2>/dev/null || echo python3)"
[ -z "$py_bin" ] && py_bin="python3"
[ -x "$py_bin" ] || py_bin="python3"
clear
echo -e "${BOLD}${MAGENTA}${S70}${NC}"
echo -e "${BOLD}${MAGENTA}      NARRATING: ${BOLD}${CYAN}${chosen_tl##*/}${NC}"
echo -e "${BOLD}${MAGENTA}${S70}${NC}\n"
local log_file
log_file="$(mktemp "${TMPDIR:-/tmp}/mp_tracklist_narration.XXXXXX" 2>/dev/null || echo "/tmp/mp_tracklist_narration.$$")"
MIX_ARCHIVE_DIR="$archive_root" "$py_bin" "$narrator" --tracklist "$chosen_tl" --voice "$chosen_voice" --out-dir "$voiced_dir" 2>&1 | tee "$log_file"
local nar_rc=${PIPESTATUS[0]}
local audio_path text_path saved_dir
audio_path="$(grep -m1 '^AUDIO_PATH=' "$log_file" 2>/dev/null | cut -d= -f2-)"
text_path="$(grep -m1 '^TEXT_PATH=' "$log_file" 2>/dev/null | cut -d= -f2-)"
saved_dir="$(grep -m1 '^OUT_DIR=' "$log_file" 2>/dev/null | cut -d= -f2-)"
rm -f "$log_file" 2>/dev/null || true
if [ "$nar_rc" -ne 0 ] || [ -z "$audio_path" ] || [ ! -f "$audio_path" ]; then
echo ""
echo -e "${RED}The narration could not be generated.${NC}"
echo -e "${DIM}Make sure the MP Harmony Agent is running (AI Assistant & Local LLM Servers > Manage MP Harmony AI Agent) and that espeak-ng and ffmpeg are installed.${NC}"
press_enter
return 1
fi
echo ""
echo -e "${BOLD}${GREEN}The narrated tracklist has been recorded.${NC}\n"
echo -e "  ${BOLD}Audio Recording:${NC} ${BOLD}${CYAN}${audio_path}${NC}"
if [ -n "$text_path" ] && [ -f "$text_path" ]; then
echo -e "  ${BOLD}Transcript:${NC}      ${CYAN}${text_path}${NC}"
fi
[ -n "$saved_dir" ] || saved_dir="$voiced_dir"
echo -e "  ${BOLD}Saved In:${NC}        ${CYAN}${saved_dir}${NC}\n"
local -a preview_opts=("1|Listen to the recording in the MP Audio Player (Preview)|(Default)" "2|Skip preview and continue|(Keep the saved file)")
run_interactive_submenu "NARRATION SAVED" "Listen to the recorded version now, or keep the file and continue." preview_opts 0
local preview="$REPLY"
if [ "$preview" = "1" ]; then
echo -e "\n${BOLD}${CYAN}Opening the recording in the MP Audio Player (Preview)...${NC}\n"
SKIP_PLAYING_ASSETS=1 play_audio_file "mp_audio_player" "$audio_path" "" "MIX_ARCHIVE" || {
echo -e "${YELLOW}The MP Audio Player could not be launched. Opening with the default system player instead.${NC}"
open_path "$audio_path"
}
fi
echo ""
echo -e "${BOLD}${CYAN}The narrated audio file is saved at:${NC}"
echo -e "  ${BOLD}${CYAN}${audio_path}${NC}\n"
echo -e "  ${DIM}Use this file for audio production, intros, or podcast narration.${NC}"
local browse
read -r -p "Open a file browser window at that location now? [Y/n]: " browse
if [[ ! "$browse" =~ ^[nN] ]]; then
open_path "${saved_dir:-$voiced_dir}"
echo -e "${GREEN}✓ File browser opened at: ${saved_dir:-$voiced_dir}${NC}"
fi
press_enter
return 0
done
}
manage_tracklists() {
local doc_script="" s viewer_sh=""; for s in "$SCRIPT_DIR/scripts/generate_tracklist_docs.py" "$SCRIPT_DIR/scripts/generate_tracklist_docs.py" "./scripts/generate_tracklist_docs.py"; do [ -f "$s" ] && { doc_script="$s"; break; }; done; for s in "$SCRIPT_DIR/scripts/view_tracklist_console.sh" "$SCRIPT_DIR/scripts/view_tracklist_console.sh" "./scripts/view_tracklist_console.sh"; do [ -f "$s" ] && { viewer_sh="$s"; break; }; done
_view_single_tracklist() {
local tf="$1" af="${2:-}"; [ -z "$tf" ] || [ ! -f "$tf" ] && return 1; [ -n "${CURRENT_THEME:-}" ] && export CURRENT_THEME MP_TRACKLIST_THEME="$CURRENT_THEME"; if [ -n "$viewer_sh" ]; then bash "$viewer_sh" "$tf" ${af:+"$af"}; elif command -v bat &>/dev/null; then bat --paging=always "$tf"; elif command -v less &>/dev/null; then less -R "$tf"; else echo -e "\n${BOLD}${CYAN}=== TRACKLIST: ${tf##*/} ===${NC}\n"; cat "$tf"; press_enter; fi
}
_collect_all_archive_tracklists() {
local -a s_dirs=("$OUTPUT_DIR" "$PWD" "${MIX_ARCHIVE_DIR:-}") f_dir a_dir; if command -v get_all_flac_output_dirs &>/dev/null; then while IFS= read -r f_dir; do [ -n "$f_dir" ] && s_dirs+=("$f_dir"); done < <(get_all_flac_output_dirs); fi; if command -v get_all_mix_archive_dirs &>/dev/null; then while IFS= read -r a_dir; do [ -n "$a_dir" ] && s_dirs+=("$a_dir"); done < <(get_all_mix_archive_dirs); fi; local -A seen=(); ALL_TRACKLIST_FILES=(); shopt -s nullglob nocaseglob; local sd f bn; for sd in "${s_dirs[@]}"; do [ -z "$sd" ] || [ ! -d "$sd" ] && continue; for f in "$sd"/*.txt; do [ -f "$f" ] || continue; bn="${f##*/}"; case "${bn,,}" in requirements.txt|checksums*|*.sha256.txt|*log*.txt|todo*.txt) continue ;; esac; if [ -z "${seen[$f]}" ]; then seen["$f"]=1; ALL_TRACKLIST_FILES+=("$f"); fi; done; done; shopt -u nullglob nocaseglob
}
local tl_opts=("1|Browse & View Tracklists|(Select from Archive List)" "2|Search Tracklist by Title, Episode or Keyword|(Quick Search)" "3|View Tracklist of Currently Playing Track|(Live Player Tracklist)" "4|Export Tracklist to Styled HTML Document|(generate_tracklist_docs.py)" "5|Export Tracklist to Printable PDF Document|(generate_tracklist_docs.py)" "6|Batch Export All Archive Tracklists to HTML & PDF|(Full Archive)" "7|Scan & Generate Missing Tracklists|(Check_Find_Tracklists.sh)" "8|Generate Master Tracklist HTML Index|(Generate_Master_Tracklist.sh)" "9|Configure Traktor History Source|(SMB host, share & login - imports history_*.nml)" "10|Sync Traktor History from the Network Now|(Copy new history files into the local cache)" "0|Return to Main Menu|(or Esc / q)"); while true; do detect_active_music_player; local p_label="${DETECTED_PLAYER_NAME:-None Detected}"; [ -n "$DETECTED_PLAYER_NAME" ] && p_label="${GREEN}${DETECTED_PLAYER_NAME}${NC}" || p_label="${RED}None Detected${NC}"; local tl_hdr="  Active Player: ${p_label}  ${BOLD}${BLUE}│${NC}  Archive Root: ${BOLD}${CYAN}${MIX_ARCHIVE_DIR:-$PWD}${NC}\n"; run_interactive_submenu "TRACKLIST & METADATA MANAGEMENT" "$tl_hdr" tl_opts 0; case "$REPLY" in 1) _collect_all_archive_tracklists; if [ ${#ALL_TRACKLIST_FILES[@]} -eq 0 ]; then echo -e "\n${YELLOW}No tracklist .txt files found in archive directories.${NC}"; press_enter; continue; fi; echo -e "\n${BOLD}${CYAN}Available Tracklists (${#ALL_TRACKLIST_FILES[@]} found):${NC}\n"; local idx=1 display_files=() tf bname; for tf in "${ALL_TRACKLIST_FILES[@]}"; do bname="${tf##*/}"; printf "  %2d) %s\n" "$idx" "$bname"; display_files+=("$tf"); ((idx++)); if [ "$idx" -gt 40 ]; then echo -e "  ${DIM}...and $(( ${#ALL_TRACKLIST_FILES[@]} - 40 )) more (use search option 2 for specific mix)${NC}"; break; fi; done; echo ""; read -r -p "Enter number to view [1-${#display_files[@]}, or q to cancel]: " sel_idx; if [[ "$sel_idx" =~ ^[0-9]+$ ]] && [ "$sel_idx" -ge 1 ] && [ "$sel_idx" -le "${#display_files[@]}" ]; then local chosen_file="${display_files[$((sel_idx - 1))]}"; _view_single_tracklist "$chosen_file"; fi ;; 2) read -r -p "Enter search keyword (e.g. 033, Escape, Episode): " query; if [ -n "$query" ]; then _collect_all_archive_tracklists; local matches=() f bn q_lower="${query,,}"; for f in "${ALL_TRACKLIST_FILES[@]}"; do bn="${f##*/}"; if [[ "${bn,,}" == *"$q_lower"* ]]; then matches+=("$f"); fi; done; if [ ${#matches[@]} -eq 0 ]; then echo -e "\n${YELLOW}No tracklists matching '${query}' found.${NC}"; press_enter; else echo -e "\n${BOLD}${GREEN}Matches Found (${#matches[@]} files):${NC}\n"; local m_idx=1 m; for m in "${matches[@]}"; do printf "  %2d) %s  ${DIM}(%s)${NC}\n" "$m_idx" "${m##*/}" "$(dirname "$m")"; ((m_idx++)); if [ "$m_idx" -gt 40 ]; then echo -e "  ${DIM}...and $(( ${#matches[@]} - 40 )) more${NC}"; break; fi; done; echo ""; read -r -p "Select file to view [1-$((m_idx - 1)), or q to cancel]: " chosen; if [[ "$chosen" =~ ^[0-9]+$ ]] && [ "$chosen" -ge 1 ] && [ "$chosen" -lt "$m_idx" ]; then local chosen_file="${matches[$((chosen - 1))]}"; _view_single_tracklist "$chosen_file"; fi; fi; fi ;; 3) detect_active_music_player; local cur_p="${DETECTED_PLAYER_NAME:-}" cur_path="${DETECTED_TRACK_PATH:-}" cur_title="${DETECTED_TRACK_TITLE:-}"; if [ -z "$cur_p" ]; then echo -e "\n${RED}No music player is currently running.${NC}"; press_enter; continue; fi; if [ -z "$cur_path" ] || [ ! -f "$cur_path" ]; then local fb; fb=$(detect_currently_playing_mix 2>/dev/null || true); [ -n "$fb" ] && [ -f "$fb" ] && cur_path="$fb"; fi; if [ -z "$cur_path" ] && [ -z "$cur_title" ]; then echo -e "\n${YELLOW}${cur_p} is running, but no track is loaded or playing.${NC}"; press_enter; continue; fi; local found_tl=""; [ -n "$cur_path" ] && [ -f "$cur_path" ] && found_tl=$(find_mix_tracklist "$cur_path" 2>/dev/null || true); [ -z "$found_tl" ] && [ -n "$cur_title" ] && found_tl=$(find_mix_tracklist "$cur_title" 2>/dev/null || true); if [ -z "$found_tl" ]; then local st="${cur_title:-${cur_path##*/}}" ep=""; st="${st%.*}"; if [[ "$st" =~ [_\ -]([0-9]{2,3})([_\ -]|$) ]] || [[ "$st" =~ ([0-9]{2,3}) ]]; then ep="${BASH_REMATCH[1]}"; fi; _collect_all_archive_tracklists; local tm bn; if [ -n "$ep" ]; then for tm in "${ALL_TRACKLIST_FILES[@]}"; do bn="${tm##*/}"; if [[ "$bn" =~ [_\ -]0*${ep#0}([_\ -]|$) ]]; then found_tl="$tm"; break; fi; done; fi; if [ -z "$found_tl" ]; then for tm in "${ALL_TRACKLIST_FILES[@]}"; do bn="${tm##*/}"; if [[ "${bn,,}" == *"${st,,}"* ]]; then found_tl="$tm"; break; fi; done; fi; fi; if [ -n "$found_tl" ] && [ -f "$found_tl" ]; then _view_single_tracklist "$found_tl" "$cur_path"; else echo -e "\n${YELLOW}No tracklist found for current track '${cur_title:-${cur_path##*/}}' playing in ${cur_p}.${NC}"; press_enter; fi ;; 4|5) local fmt="html"; [ "$REPLY" = "5" ] && fmt="pdf"; if [ -z "$doc_script" ]; then echo -e "\n${RED}Error: generate_tracklist_docs.py not found!${NC}"; press_enter; continue; fi; echo -e "\n${BOLD}${CYAN}=== EXPORT TRACKLIST TO ${fmt^^} ===${NC}\n"; local def_tl=""; if [ -n "$DETECTED_TRACK_PATH" ] && [ -f "$DETECTED_TRACK_PATH" ]; then def_tl=$(find_mix_tracklist "$DETECTED_TRACK_PATH" 2>/dev/null || true); fi; if [ -z "$def_tl" ]; then _collect_all_archive_tracklists; [ ${#ALL_TRACKLIST_FILES[@]} -gt 0 ] && def_tl="${ALL_TRACKLIST_FILES[0]}"; fi; read -r -p "Enter path to tracklist .txt file [Default: ${def_tl:-none}]: " inp_tl; inp_tl="${inp_tl:-$def_tl}"; inp_tl="${inp_tl#[\'\"]}"; inp_tl="${inp_tl%[\'\"]}"; _norm_path "$inp_tl"; inp_tl="$REPLY"; if [ -n "$inp_tl" ] && [ -f "$inp_tl" ]; then echo -e "\n${GREEN}Generating ${fmt^^} document for: ${inp_tl##*/}${NC}\n"; "${MP_PY_BIN:-python3}" "$doc_script" -i "$inp_tl" -f "$fmt"; else echo -e "\n${RED}Error: Tracklist file not found: ${inp_tl}${NC}"; fi; press_enter ;; 6) if [ -n "$doc_script" ]; then local all_dirs=() f_dir; while IFS= read -r f_dir; do [ -n "$f_dir" ] && [ -d "$f_dir" ] && all_dirs+=("$f_dir"); done < <(get_all_flac_output_dirs); [ ${#all_dirs[@]} -eq 0 ] && [ -d "$OUTPUT_DIR" ] && all_dirs+=("$OUTPUT_DIR"); [ ${#all_dirs[@]} -eq 0 ] && all_dirs+=("$PWD"); echo -e "\n${BOLD}${YELLOW}Batch exporting all tracklists across ${#all_dirs[@]} archive(s) to HTML and PDF...${NC}\n"; "${MP_PY_BIN:-python3}" "$doc_script" -d "${all_dirs[@]}" -f both; else echo -e "\n${RED}Error: generate_tracklist_docs.py not found!${NC}"; fi; press_enter ;; 7) if ! traktor_history_source_configured; then echo -e "\n${BOLD}${YELLOW}No Traktor history source is configured yet.${NC}"; echo -e "${DIM}Tracklists are built from Traktor's history files. Set the host now so${NC}"; echo -e "${DIM}the scan can find them (you can also do this later with option 9).${NC}"; press_enter; configure_traktor_history_source || { press_enter; continue; }; fi; run_sub_script "Check_Find_Tracklists.sh"; press_enter ;; 8) [ -f "$SCRIPT_DIR/scripts/Generate_Master_Tracklist.sh" ] && bash "$SCRIPT_DIR/scripts/Generate_Master_Tracklist.sh" || run_sub_script "Generate_Master_Tracklist.sh"; press_enter ;; 9|traktor|traktor-source|smb-history) configure_traktor_history_source ;; 10|sync-history|sync-traktor) echo -e "\n${BOLD}${CYAN}=== SYNC TRAKTOR HISTORY FROM THE NETWORK ===${NC}\n"; traktor_sync_history 0 | sed 's/^/  /'; press_enter ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1.2 ;; esac; done
}
manage_promo_outreach() {
local py_script="" s; for s in "$SCRIPT_DIR/scripts/send_promo_email.py" "$SCRIPT_DIR/scripts/send_promo_email.py" "./scripts/send_promo_email.py"; do [ -f "$s" ] && { py_script="$s"; break; }; done; [ -z "$py_script" ] && { echo -e "\n${RED}Error: send_promo_email.py not found!${NC}"; press_enter; return 1; }; while true; do
    local c_cnt=0 c_file="$SCRIPT_DIR/assets/promo_contacts.json"
    [ ! -f "$c_file" ] && [ -f "./assets/promo_contacts.json" ] && c_file="./assets/promo_contacts.json"
    [ -f "$c_file" ] && c_cnt=$(grep -c '"email":' "$c_file" 2>/dev/null || echo 0)
    local hdr
    hdr="  Sender Name:          ${GREEN}${PROMO_SENDER_NAME:-MPlanetarian}${NC}\n"
    hdr+="  Sender Email:         ${CYAN}${PROMO_SENDER_EMAIL:-Not Set (Direct desktop mailto/preview)}${NC}\n"
    hdr+="  SMTP Outgoing Server: ${YELLOW}${SMTP_HOST:-None Configured (Mail client / Browser preview)}${NC}\n"
    hdr+="  Outreach Contacts:    ${GREEN}${c_cnt} contacts in address book${NC}\n"
    local opts=(
        "1|${GREEN}Interactive Outreach Wizard${NC}|(Step-by-step custom email builder)"
        "SEP|SEP|"
        "2|Pitch Episode to Podcast Publishers & Syndicators|(Apple Podcasts, DI.FM, Proton...)"
        "3|Send Booking / Guest Mix Enquiry to Promoters & Venues|(Clubs, Festivals...)"
        "4|Send New Episode Press & Promo Release Blast|"
        "5|Send Track Support Courtesy Notice to Labels & Producers|"
        "6|Submit Radio Guest Mix & Syndication Proposal|"
        "SEP|SEP|"
        "7|Preview HTML & Plaintext Email in Browser & Terminal|"
        "8|Browse & Search Outreach Contacts Book|"
        "9|Add New Contact|(Promoter, Publisher, Label, Radio, Press)"
        "10|View Sent Email History & Delivery Logs|"
        "11|Configure Sender Profile & SMTP Server Settings|"
        "0|Return to Main Menu|(or Esc / q)"
    )
    run_interactive_submenu "PROMOTIONAL & PUBLISHER OUTREACH SYSTEM" "$hdr" opts 0
    case "$REPLY" in
        1) python3 "$py_script" --interactive; press_enter ;;
        2|3|4|5|6) local hdrs=("" "" "PITCH TO PODCAST PUBLISHERS & SYNDICATORS" "PROMOTER & VENUE BOOKING ENQUIRY" "NEW EPISODE PROMO RELEASE BLAST" "TRACK SUPPORT COURTESY NOTICE TO LABELS" "RADIO GUEST MIX & SYNDICATION PROPOSAL"); local prompts=("" "" "saved publishers" "saved promoters" "press/media contacts" "saved labels" "saved radio stations"); local cats=("" "" "publisher" "promoter" "press" "label" "radio"); local tpls=("" "" "podcast_publisher" "promoter_booking" "episode_promo" "track_support" "radio_guestmix"); echo -e "\n${BOLD}${CYAN}=== ${hdrs[$REPLY]} ===${NC}\n"; read -r -p "Enter episode number or keyword (or ENTER for latest): " ep_q; read -r -p "Enter recipient email (or ENTER to select from ${prompts[$REPLY]}): " to_em; local args=(--template "${tpls[$REPLY]}"); [ -n "$to_em" ] && args+=(--to "$to_em") || args+=(--category "${cats[$REPLY]}"); [ -n "$ep_q" ] && args+=(--episode "$ep_q"); python3 "$py_script" "${args[@]}" --interactive; press_enter ;;
        7) echo -e "\n${BOLD}${CYAN}=== PREVIEW EMAIL IN WEB BROWSER ===${NC}\n"; python3 "$py_script" --list-templates; read -r -p "Enter template name [podcast_publisher]: " t_n; read -r -p "Enter episode number or keyword (or ENTER for latest): " ep_q
local p_args=(--template "${t_n:-podcast_publisher}" --preview); [ -n "$ep_q" ] && p_args+=(--episode "$ep_q"); python3 "$py_script" "${p_args[@]}"; press_enter ;;
        8) python3 "$py_script" --list-contacts; press_enter ;;
        9) python3 "$py_script" --add-contact; press_enter ;;
        10) local l_file="$SCRIPT_DIR/assets/promo_logs/sent_promo_emails.log"; [ ! -f "$l_file" ] && [ -f "./assets/promo_logs/sent_promo_emails.log" ] && l_file="./assets/promo_logs/sent_promo_emails.log"; echo -e "\n${BOLD}${CYAN}=== OUTREACH & DELIVERY LOGS ===${NC}\n"; [ -s "$l_file" ] && tail -n 35 "$l_file" || echo -e "${DIM}No sent emails or drafts logged yet.${NC}"; echo ""; press_enter ;;
        11) echo -e "\n${BOLD}${CYAN}=== CONFIGURE SENDER PROFILE & SMTP SERVER ===${NC}\n"; read -r -p "Sender Full Name [${PROMO_SENDER_NAME:-MPlanetarian}]: " n_name; read -r -p "Sender Email Address [${PROMO_SENDER_EMAIL}]: " n_email; read -r -p "SMTP Host (e.g. smtp.gmail.com) [${SMTP_HOST}]: " n_host; read -r -p "SMTP Port [${SMTP_PORT:-587}]: " n_port; read -r -p "SMTP Username / Login Email [${SMTP_USER}]: " n_user; read -r -s -p "SMTP Password / App Password (leave blank to keep existing): " n_pass; echo ""; local cfg="$SCRIPT_DIR/config.env" sed_args=(); [ ! -f "$cfg" ] && [ -f "./config.env" ] && cfg="./config.env"; [ -n "$n_name" ]  && { PROMO_SENDER_NAME="$n_name";  sed_args+=(-e "s|^PROMO_SENDER_NAME=.*|PROMO_SENDER_NAME=\"$n_name\"|"); }; [ -n "$n_email" ] && { PROMO_SENDER_EMAIL="$n_email"; sed_args+=(-e "s|^PROMO_SENDER_EMAIL=.*|PROMO_SENDER_EMAIL=\"$n_email\"|"); }; [ -n "$n_host" ]  && { SMTP_HOST="$n_host";          sed_args+=(-e "s|^SMTP_HOST=.*|SMTP_HOST=\"$n_host\"|"); }; [ -n "$n_port" ]  && { SMTP_PORT="$n_port";          sed_args+=(-e "s|^SMTP_PORT=.*|SMTP_PORT=\"$n_port\"|"); }; [ -n "$n_user" ]  && { SMTP_USER="$n_user";          sed_args+=(-e "s|^SMTP_USER=.*|SMTP_USER=\"$n_user\"|"); }; [ -n "$n_pass" ]  && { SMTP_PASSWORD="$n_pass";      sed_args+=(-e "s|^SMTP_PASSWORD=.*|SMTP_PASSWORD=\"$n_pass\"|"); }; if [ ${#sed_args[@]} -gt 0 ]; then local cfg_tmp="$cfg.$$.tmp"; if sed "${sed_args[@]}" "$cfg" > "$cfg_tmp" 2>/dev/null; then mv -f "$cfg_tmp" "$cfg" 2>/dev/null || rm -f "$cfg_tmp" 2>/dev/null; else rm -f "$cfg_tmp" 2>/dev/null; fi; fi; echo -e "\n${GREEN}✔ Outreach settings updated in ${cfg}!${NC}"; press_enter ;;
        0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
        *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1.2 ;;
    esac
done
}
_find_scr() {
for s in "$SCRIPT_DIR/$1" "$SCRIPT_DIR/scripts/$1" "./$1"; do [[ -f "$s" ]] && { REPLY="$s"; return 0; }; done; echo -e "\n${RED}Error: $1 not found!${NC}"; press_enter; return 1
}
search_and_play_mix() {
clear; echo -e "${BOLD}${MAGENTA}${S70}\n            SEARCH FOR MIX & AUTO-PLAY WITH LIVE TRACKLIST            \n${S70}${NC}\n"; read -r -p "Enter mix search query (Episode #, Title, Date, Artist): " query; [[ -z "$query" ]] && { echo -e "\n${YELLOW}Search cancelled.${NC}"; sleep 1; return 0; }; echo -e "\n${CYAN}Searching archive for '${query}'...${NC}"; local raw_dirs=("$OUTPUT_DIR" "$PWD" "${OUTPUT_DIR%/*}/CONVERTED_WAV_FILES" "${MIX_ARCHIVE_DIR:-$SCRIPT_DIR/MIX_ARCHIVE}" "${MIX_ARCHIVE_DIR:-$SCRIPT_DIR/MIX_ARCHIVE}/FLAC_CONVERTED_OUTPUTS" "${ICLOUD_PATH:-}" "${DROPBOX_PATH:-}"); local d valid_dirs=() flac_matches=() wav_matches=() other_matches=() matches=(); local -A seen_dirs=() seen_real=(); while IFS= read -r d; do [[ -n "$d" && -d "$d" && -z "${seen_dirs[$d]}" ]] && { valid_dirs+=("$d"); seen_dirs["$d"]=1; }; done < <(printf "%s\n" "${raw_dirs[@]}"; get_all_flac_output_dirs; get_all_wav_archive_dirs; get_all_mix_archive_dirs); if ((${#valid_dirs[@]})); then while IFS= read -r -d '' file; do local rp; rp="$(realpath "$file" 2>/dev/null || echo "$file")"; if [[ -z "${seen_real[$rp]}" ]]; then seen_real["$rp"]=1; case "${file,,}" in *.flac) flac_matches+=("$file") ;; *.wav) wav_matches+=("$file") ;; *) other_matches+=("$file") ;; esac; fi; done < <(find "${valid_dirs[@]}" -maxdepth 3 -type f \( -iname "*$query*.flac" -o -iname "*$query*.wav" -o -iname "*$query*.mp3" \) -print0 2>/dev/null); fi; matches=("${flac_matches[@]}" "${wav_matches[@]}" "${other_matches[@]}"); ((${#matches[@]} == 0)) && { echo -e "\n${YELLOW}No audio mixes matching '${query}' were found.${NC}"; press_enter; return 0; }; local selected_mix="${matches[0]}"; if ((${#matches[@]} == 1)); then local ext="${selected_mix##*.}"; echo -e "\n${GREEN}Found 1 matching mix:${NC} [${ext^^}] ${selected_mix##*/}"; else echo -e "\n${BOLD}${CYAN}Multiple matches found (${#matches[@]} files):${NC}"; for i in "${!matches[@]}"; do local m_ext="${matches[$i]##*.}"; printf "  %2d) %-7s %s\n" "$((i + 1))" "[${m_ext^^}]" "${matches[$i]##*/}"; done; read -r -p $'\n'"Select mix to play [1-${#matches[@]}, or q to cancel]: " sel_idx; if [[ "$sel_idx" =~ ^[0-9]+$ ]] && ((sel_idx >= 1 && sel_idx <= ${#matches[@]})); then selected_mix="${matches[$((sel_idx - 1))]}"; else echo -e "\n${YELLOW}Selection cancelled.${NC}"; sleep 1; return 0; fi; fi; selected_mix="$(realpath "$selected_mix" 2>/dev/null || echo "$selected_mix")"; local bname="${selected_mix##*/}" py_player="$SCRIPT_DIR/scripts/MP_Audio_Player.py"; [ ! -f "$py_player" ] && py_player="$SCRIPT_DIR/scripts/MP_Audio_Player.py"; echo -e "\n${BOLD}${YELLOW}Preparing playback for:${NC} $bname"; echo -e "${CYAN}Launching playback in MP Audio Player...${NC}"; python3 "$py_player" --play "$selected_mix" 2>/dev/null || true; echo -e "${CYAN}Verifying playback status in MP Audio Player...${NC}"; local attempt started=0; for ((attempt=1; attempt<=10; attempt++)); do sleep 0.4; if get_mp_audio_player_track_info 2>/dev/null && { [[ "$MP_PLAYER_STATE" = "playing" ]] || ((MP_PLAYER_RUNNING == 1)); }; then started=1; break; fi; done; if ((started)) || pgrep -f "MP_Audio_Player.*--daemon" &>/dev/null; then echo -e "${BOLD}${GREEN}✓ Playback active in MP Audio Player!${NC}\n${CYAN}Loading tracklist...${NC}\n"; local bname_no_ext="${bname%.*}" found_tl; found_tl=$(find_mix_tracklist "$selected_mix" 2>/dev/null || true); if [[ ! -f "$found_tl" ]]; then shopt -s nullglob nocaseglob; for tc in "$OUTPUT_DIR/$bname_no_ext.txt" "${selected_mix%.*}.txt" "${selected_mix%/*}/$bname_no_ext.txt" "$PWD/$bname_no_ext.txt" "$OUTPUT_DIR/"*"$query"*".txt" "$PWD/"*"$query"*".txt"; do [[ -f "$tc" ]] && { found_tl="$tc"; break; }; done; shopt -u nullglob nocaseglob; fi; if [[ -f "$found_tl" ]]; then echo -e "${BOLD}${MAGENTA}${S70}\n           CURRENTLY PLAYING TRACKLIST: ${found_tl##*/}\n${S70}${NC}\n"; cat "$found_tl"; echo -e "\n${BOLD}${BLUE}──────────────────────────────────────────────────────────────────────${NC}\n${DIM}Playback active in MP Audio Player. Press [Enter] to return...${NC}"; read -r; else echo -e "\n${YELLOW}Track playing in MP Audio Player, no matching .txt found for '${bname_no_ext}'.${NC}"; press_enter; fi; else echo -e "\n${YELLOW}⚠️ MP Audio Player did not start. Skipping tracklist.${NC}"; sleep 1.8; fi
}
extract_tracklist_from_dj_history() {
clear; echo -e "${BOLD}${MAGENTA}${S70}\n      EXTRACT TRACKLIST FROM DJ HISTORY FILES BY RANGE           \n${S70}${NC}\n"; echo -e "${BOLD}${CYAN}Step 1: Select an Existing Mix from Archive${NC}\n"; read -r -p "Enter mix search query (Episode #, Title, Artist, or ENTER to browse): " m_query; local raw_dirs=("$OUTPUT_DIR" "$PWD" "${OUTPUT_DIR%/*}/CONVERTED_WAV_FILES" "${MIX_ARCHIVE_DIR:-$SCRIPT_DIR/MIX_ARCHIVE}" "${MIX_ARCHIVE_DIR:-$SCRIPT_DIR/MIX_ARCHIVE}/FLAC_CONVERTED_OUTPUTS" "${ICLOUD_PATH:-}" "${DROPBOX_PATH:-}"); local d valid_dirs=() flac_m=() wav_m=(); local -A seen_dirs=() seen_real=(); while IFS= read -r d; do [[ -n "$d" && -d "$d" && -z "${seen_dirs[$d]}" ]] && { valid_dirs+=("$d"); seen_dirs["$d"]=1; }; done < <(printf "%s\n" "${raw_dirs[@]}"; get_all_flac_output_dirs; get_all_wav_archive_dirs; get_all_mix_archive_dirs); if ((${#valid_dirs[@]})); then local pattern="*.flac"; [ -n "$m_query" ] && pattern="*$m_query*.flac"; while IFS= read -r -d '' file; do local rp; rp="$(realpath "$file" 2>/dev/null || echo "$file")"; [[ -z "${seen_real[$rp]}" ]] && { flac_m+=("$file"); seen_real["$rp"]=1; }; done < <(find "${valid_dirs[@]}" -maxdepth 3 -type f -iname "$pattern" -print0 2>/dev/null); pattern="*.wav"; [ -n "$m_query" ] && pattern="*$m_query*.wav"; while IFS= read -r -d '' file; do local rp; rp="$(realpath "$file" 2>/dev/null || echo "$file")"; [[ -z "${seen_real[$rp]}" ]] && { wav_m+=("$file"); seen_real["$rp"]=1; }; done < <(find "${valid_dirs[@]}" -maxdepth 3 -type f -iname "$pattern" -print0 2>/dev/null); fi; local candidate_mixes=("${flac_m[@]}" "${wav_m[@]}"); if ((${#candidate_mixes[@]} == 0)); then echo -e "\n${YELLOW}No audio mixes matching '${m_query}' were found.${NC}"; press_enter; return 0; fi; local selected_mix=""; if ((${#candidate_mixes[@]} == 1)); then selected_mix="${candidate_mixes[0]}"; local ext="${selected_mix##*.}"; echo -e "${GREEN}Found 1 matching mix:${NC} [${ext^^}] ${selected_mix##*/}\n"; else echo -e "${BOLD}${CYAN}Available Mixes (${#candidate_mixes[@]} found, showing top 25):${NC}"; local max_show=25; ((${#candidate_mixes[@]} < max_show)) && max_show=${#candidate_mixes[@]}; for ((i=0; i<max_show; i++)); do local m="${candidate_mixes[$i]}" ext="${candidate_mixes[$i]##*.}"; printf "  %2d) %-7s %s\n" "$((i + 1))" "[${ext^^}]" "${m##*/}"; done; read -r -p $'\n'"Select mix [1-$max_show, or q to cancel]: " sel_idx; if [[ "$sel_idx" =~ ^[0-9]+$ ]] && ((sel_idx >= 1 && sel_idx <= max_show)); then selected_mix="${candidate_mixes[$((sel_idx - 1))]}"; else echo -e "\n${YELLOW}Mix selection cancelled.${NC}"; sleep 1; return 0; fi; fi; local target_tl="${selected_mix%.*}.txt" mix_base="${selected_mix##*/}" mix_stem="${mix_base%.*}"; echo -e "${BOLD}Target Mix:${NC}       ${CYAN}${mix_base}${NC}"; if [ -f "$target_tl" ]; then echo -e "${BOLD}Target Tracklist:${NC} ${YELLOW}${target_tl}${NC} ${RED}(Existing tracklist will be permanently overwritten!)${NC}\n"; else echo -e "${BOLD}Target Tracklist:${NC} ${GREEN}${target_tl}${NC} (New tracklist will be created)\n"; fi; echo -e "${BOLD}${CYAN}Step 2: Select DJ History File (.nml)${NC}\n"; local py_extract="$SCRIPT_DIR/scripts/extract_dj_history_range.py"; [ ! -f "$py_extract" ] && py_extract="$SCRIPT_DIR/extract_dj_history_range.py"; if [ ! -f "$py_extract" ]; then echo -e "${RED}Error: extract_dj_history_range.py not found!${NC}"; press_enter; return 1; fi; python3 "$py_extract" --list-history; read -r -p "Select History file [1-30] or enter full history filename (or q to cancel): " h_choice; [[ "$h_choice" =~ ^[qQ]$ || -z "$h_choice" ]] && { echo -e "\n${YELLOW}Operation cancelled.${NC}"; sleep 1; return 0; }; local chosen_history=""; if [[ "$h_choice" =~ ^[0-9]+$ ]]; then local raw_json; raw_json=$(python3 "$py_extract" --list-history --json 2>/dev/null || true); chosen_history=$(python3 -c "import json, sys; data = json.loads(sys.argv[1]); idx = int(sys.argv[2]) - 1; print(data[idx]['path'] if 0 <= idx < len(data) else '')" "$raw_json" "$h_choice" 2>/dev/null || true); if [ -z "$chosen_history" ] || [ ! -f "$chosen_history" ]; then echo -e "\n${RED}Invalid selection number: $h_choice${NC}"; press_enter; return 1; fi; else local hist_input="${h_choice#[\'\"]}"; hist_input="${hist_input%[\'\"]}"; hist_input="${hist_input##*/}"; if [[ ! "$hist_input" =~ ^history_[0-9]{4}y[0-9]{2}m[0-9]{2}d_[0-9]{2}h[0-9]{2}m[0-9]{2}s(\.nml)?$ ]] && [[ ! "$hist_input" =~ \.nml$ ]]; then echo -e "\n${BOLD}${RED}❌ Rejection: You must enter the exact, full history file name!${NC}"; echo -e "${YELLOW}Example: history_2026y07m20d_08h01m28s.nml${NC}\n"; press_enter; return 1; fi; chosen_history="$hist_input"; fi; local total_tracks; total_tracks=$(python3 "$py_extract" --count "$chosen_history" 2>/dev/null || echo "0"); if [ "$total_tracks" -le 0 ] 2>/dev/null; then echo -e "\n${BOLD}${RED}❌ Error: Unable to read history file or history file is empty.${NC}"; press_enter; return 1; fi; echo -e "\n${GREEN}✔ History File:${NC} ${chosen_history##*/}  ${DIM}(Contains ${total_tracks} session tracks)${NC}\n"; echo -e "${BOLD}${CYAN}Step 3: Enter Track Range${NC}"; echo -e "${DIM}Specify the 1-indexed track numbers from session (e.g. '95 to 118' or '95-118')${NC}\n"; read -r -p "Enter track range: " range_input; local start_tr="" end_tr=""; if [[ "$range_input" =~ ^[[:space:]]*([0-9]+)[[:space:]]*(to|-)[[:space:]]*([0-9]+)[[:space:]]*$ ]] || [[ "$range_input" =~ ^[[:space:]]*([0-9]+)[[:space:]]+([0-9]+)[[:space:]]*$ ]]; then start_tr="${BASH_REMATCH[1]}"; end_tr="${BASH_REMATCH[3]:-${BASH_REMATCH[2]}}"; else echo -e "\n${BOLD}${RED}❌ Invalid range format: '${range_input}'!${NC}"; echo -e "${YELLOW}Expected format: e.g. 95 to 118 or 95-118${NC}\n"; press_enter; return 1; fi; echo -e "\n${CYAN}Extracting tracks ${start_tr} to ${end_tr} and saving to:${NC} ${target_tl}..."; if ! python3 "$py_extract" --history "$chosen_history" --start "$start_tr" --end "$end_tr" --output "$target_tl" --mix-file "$selected_mix" --mix-title "$mix_stem"; then echo -e "\n${BOLD}${RED}❌ Extraction failed.${NC}"; press_enter; return 1; fi; echo -e "\n${BOLD}${MAGENTA}${S70}\n               EXTRACTED TRACKLIST PREVIEW                            \n${S70}${NC}\n"; cat "$target_tl"; echo -e "\n${BOLD}${BLUE}──────────────────────────────────────────────────────────────────────${NC}"; local edit_choice=""; read -r -p "Would you like to open and edit the extracted tracklist now? [Y/n]: " edit_choice; edit_choice="${edit_choice:-Y}"; if [[ "$edit_choice" =~ ^[yY] ]]; then local ed="${EDITOR:-}"; [ -z "$ed" ] && command -v nano &>/dev/null && ed="nano"; [ -z "$ed" ] && command -v vi &>/dev/null && ed="vi"; if [ -n "$ed" ]; then "$ed" "$target_tl"; elif [ -f "$SCRIPT_DIR/scripts/view_tracklist_console.sh" ]; then bash "$SCRIPT_DIR/scripts/view_tracklist_console.sh" "$target_tl"; else echo -e "${YELLOW}Tracklist saved at: ${target_tl}${NC}"; press_enter; fi; fi
}
manage_cover_converter() {
local script; _find_scr "convert_cover_art.py" || return 1; script="$REPLY"; local opts=("1|Optimize to 1MB Podcast (JPG)|" "2|Convert to WebP (q90)|" "3|Resize Cover Art|" "4|Custom Byte Target|" "5|Batch Convert COVERS/|" "6|Custom CLI Arguments|" "0|Return to Main Menu|(or Esc / q)"); while true; do run_interactive_submenu "COVER ART CONVERTER & OPTIMIZER" "" opts 0; case "$REPLY" in 1|2|3|4) read -r -p "Cover path [default: ./Cover.png]: " img; img="${img:-./Cover.png}"; if [[ ! -f "$img" ]]; then echo -e "\n${RED}Not found: $img${NC}"; press_enter; continue; fi; case "$REPLY" in 1) python3 "$script" -i "$img" --bytes 1MB -f jpg ;; 2) python3 "$script" -i "$img" -f webp -q 90 ;; 3) read -r -p "Preset: 1) 3000x3000 2) 1400x1400 3) 1080x1080 4) 500x500: " r; local res=("1400x1400" "3000x3000" "1400x1400" "1080x1080" "500x500"); python3 "$script" -i "$img" -r "${res[${r:-2}]:-1400x1400}" ;; 4) read -r -p "Target max size [default: 1MB]: " sz; python3 "$script" -i "$img" --bytes "${sz:-1MB}" ;; esac ;; 5) local d="$PWD/COVERS"; [[ ! -d "$d" ]] && d="${MIX_ARCHIVE_DIR:-$SCRIPT_DIR/MIX_ARCHIVE}/COVERS"; [[ -d "$d" ]] && python3 "$script" -d "$d" --bytes 1MB -f jpg || echo -e "\n${YELLOW}COVERS/ not found.${NC}" ;; 6) python3 "$script" -h; read -r -p $'\n'"Custom args: " args; [[ -n "$args" ]] && python3 "$script" $args ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1; continue ;; esac; press_enter; done
}
find_duplicate_audio_mixes() {
local script; _find_scr "find_duplicate_mixes.py" || return 1; script="$REPLY"; local d scan_dirs=(); while IFS= read -r d; do [[ -n "$d" && -d "$d" ]] && scan_dirs+=("$d"); done < <(get_all_flac_output_dirs; get_all_wav_archive_dirs; printf "%s\n" "$PWD"); local opts=("1|Scan & Report (Safe)|" "2|Quarantine Duplicates|" "3|Delete Duplicates|" "4|Custom Directory Scan|" "0|Return to Main Menu|(or Esc / q)"); local dup_hdr="  Scanning:\n"; local sd; for sd in "${scan_dirs[@]}"; do dup_hdr+="    ${CYAN}${sd}${NC}\n"; done; while true; do run_interactive_submenu "DUPLICATE AUDIO FILE DETECTOR & CLEANER" "$dup_hdr" opts 0; case "$REPLY" in 1) python3 "$script" -d "${scan_dirs[@]}" --action report ;; 2) python3 "$script" -d "${scan_dirs[@]}" --action quarantine ;; 3) read -r -p $'\n'"${BOLD}${RED}⚠️ Permanently delete duplicates? [y/N]: ${NC}" yn; [[ "$yn" =~ ^[yY] ]] && python3 "$script" -d "${scan_dirs[@]}" --action delete || echo -e "\n${GREEN}Cancelled.${NC}" ;; 4) read -r -p "Directory to scan: " cd; [[ -d "$cd" ]] && python3 "$script" -d "$cd" --action report || echo -e "\n${RED}Not found: $cd${NC}" ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1; continue ;; esac; press_enter; done
}
export_mixes_to_path() {
clear; echo -e "${BOLD}${MAGENTA}${S70}\n                 EXPORT & COPY MIXES TO DESTINATION                   \n${S70}${NC}\n  ${BOLD}${CYAN}0)${NC} ${BOLD}${GREEN}Launch MP Mix Archive Cloner (Clone Entire Mix Archive Folders to Full Path)${NC}\n"; read -r -p "Enter destination path (or '0' to launch MP Mix Archive Cloner): " dest_dir; if [[ "$dest_dir" == "0" || "$dest_dir" =~ ^[cC][lL][oO][nN][eE] ]]; then run_sub_script "MP_Mix_Archive_Cloner.sh"; press_enter; return 0; fi; [[ -z "$dest_dir" ]] && { echo -e "\n${YELLOW}Cancelled.${NC}"; sleep 1; return 0; }; dest_dir="${dest_dir/#\~/$HOME}"; dest_dir="${dest_dir//\\//}"; [[ ! "$dest_dir" =~ ^[a-zA-Z]:/$ && "$dest_dir" != "/" ]] && dest_dir="${dest_dir%/}"; if [[ ! -d "$dest_dir" ]]; then read -r -p "Create directory '${dest_dir}'? [Y/n]: " yn; [[ "$yn" =~ ^[nN] ]] && return 0; mkdir -p "$dest_dir" || { echo -e "${RED}Failed!${NC}"; press_enter; return 1; }; fi; local d all_flac_dirs=(); while IFS= read -r d; do [[ -n "$d" && -d "$d" ]] && all_flac_dirs+=("$d"); done < <(get_all_flac_output_dirs); local opts=("1|Complete Package|(Audio, Covers, Tracklists, Spek)" "2|Audio Files Only|" "3|Tracklists/Docs Only|" "4|Covers & Spek Only|" "5|Search Keyword|" "6|Clone Entire Archive Folder|(MP_Mix_Archive_Cloner)" "0|Cancel|(or Esc / q)"); run_interactive_submenu "EXPORT & COPY MIXES TO DESTINATION" "  ${BOLD}${CYAN}Destination:${NC} ${dest_dir}\n" opts 0; local c="$REPLY"; shopt -s nullglob; case "$c" in 1) for d in "${all_flac_dirs[@]}"; do rsync -avh --progress "$d"/*.{flac,txt,html,pdf} "$dest_dir/" 2>/dev/null; done; [[ -d "$PWD/COVERS" ]] && rsync -avh "$PWD/COVERS/" "$dest_dir/COVERS/" 2>/dev/null; [[ -d "$PWD/SPEK_OUTPUTS" ]] && rsync -avh "$PWD/SPEK_OUTPUTS/" "$dest_dir/SPEK_OUTPUTS/" 2>/dev/null ;; 2) for d in "${all_flac_dirs[@]}" "$PWD"; do rsync -avh --progress "$d"/*.{flac,wav,mp3} "$dest_dir/" 2>/dev/null; done ;; 3) for d in "${all_flac_dirs[@]}" "$PWD"; do rsync -avh "$d"/*.{txt,html,pdf} "$dest_dir/" 2>/dev/null; done ;; 4) [[ -d "$PWD/COVERS" ]] && rsync -avh "$PWD/COVERS/" "$dest_dir/COVERS/" 2>/dev/null; [[ -d "$PWD/SPEK_OUTPUTS" ]] && rsync -avh "$PWD/SPEK_OUTPUTS/" "$dest_dir/SPEK_OUTPUTS/" 2>/dev/null; [[ -f "$PWD/Cover.png" ]] && cp -v "$PWD/Cover.png" "$dest_dir/" 2>/dev/null ;; 5) read -r -p "Search term: " kw; [[ -n "$kw" ]] && find "${all_flac_dirs[@]}" "$PWD" -maxdepth 2 -type f -iname "*${kw}*" -exec cp -v -t "$dest_dir/" {} + 2>/dev/null ;; 6) shopt -u nullglob; run_sub_script "MP_Mix_Archive_Cloner.sh" --all --dest "$dest_dir"; press_enter; return 0 ;; *) shopt -u nullglob; return 0 ;; esac; shopt -u nullglob; echo -e "\n${BOLD}${GREEN}✓ Export finished.${NC}"; press_enter
}
manage_audio_checksums() {
local script; _find_scr "manage_checksums.sh" || return 1; script="$REPLY"; local opts=("1|Generate SHA-256 (FLAC_CONVERTED_OUTPUTS)|" "2|Generate SHA-256 (Current Directory)|($PWD)" "3|Verify Archive Checksums|" "4|View Manifest|" "5|View Logs|" "0|Return to Main Menu|(or Esc / q)"); while true; do run_interactive_submenu "AUDIO FILE CHECKSUM CREATION & VERIFICATION" "" opts 0; case "$REPLY" in 1) bash "$script" -g -d "$OUTPUT_DIR" ;; 2) bash "$script" -g -d "$PWD" ;; 3) bash "$script" -v ;; 4) local mf="$PWD/checksums.sha256"; [[ ! -f "$mf" ]] && mf="$OUTPUT_DIR/checksums.sha256"; [[ -f "$mf" ]] && head -n 40 "$mf" || echo -e "\n${YELLOW}No manifest found.${NC}" ;; 5) [[ -d "$PWD/VERIFY_LOGS" ]] && ls -lh "$PWD/VERIFY_LOGS" || echo -e "\n${YELLOW}No logs found.${NC}" ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid!${NC}"; sleep 1; continue ;; esac; press_enter; done
}
manage_mix_search_and_import() {
local opts=("1|Universal Search & Import Wizard|" "2|Dedicated DJ & SOF SMB Share Ingest|" "0|Return to Main Menu|(or Esc / q)"); while true; do run_interactive_submenu "SEARCH & IMPORT MIXES FROM LOCAL STORAGE & NETWORK SMB" "" opts 0; case "$REPLY" in 1) run_sub_script "search_and_import_mixes.sh"; press_enter ;; 2) run_sub_script "import_new_mixes.sh"; press_enter ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) return 0 ;; esac; done
}
manage_installation_and_config() { run_sub_script "manage_installation_config.sh"; }
reboot_system() {
read -r -p $'\n'"${BOLD}${RED}⚠️ Confirm system reboot? [y/N]: ${NC}" yn; [[ ! "$yn" =~ ^[yY] ]] && { echo -e "\n${GREEN}Cancelled.${NC}"; sleep 1; return 0; }; echo -e "\n${BOLD}${RED}Rebooting...${NC}"; case "$OS_TYPE" in macos) osascript -e 'tell app "System Events" to restart' 2>/dev/null || sudo shutdown -r now ;; windows) shutdown.exe /r /t 0 2>/dev/null || shutdown /r /t 0 ;; wsl) cmd.exe /c shutdown /r /t 0 2>/dev/null || wsl.exe --shutdown ;; *) sudo systemctl reboot 2>/dev/null || sudo reboot || sudo shutdown -r now || reboot ;; esac
}
_LAST_VOL_CHECK=0; _CACHED_VOL_STATUS="Active"; _VOL_REFRESH_PID=""
_read_audio_volume_cache() {
    local f line ts rest
    f="${HOME}/.config/mix-manager/audio_volume.cache"
    [ -r "$f" ] || return 1
    IFS= read -r line < "$f" || return 1
    [ -n "$line" ] || return 1
    ts="${line%% *}"
    if [[ "$ts" =~ ^[0-9]+$ ]] && [ "$ts" != "$line" ]; then
        rest="${line#* }"
        [ -n "$rest" ] || return 1
        if [ "$ts" -ge "${_LAST_VOL_CHECK:-0}" ]; then
            _CACHED_VOL_STATUS="$rest"
            _LAST_VOL_CHECK="$ts"
        fi
    elif [ -z "${_CACHED_VOL_STATUS:-}" ] || [ "${_LAST_VOL_CHECK:-0}" -eq 0 ]; then
        _CACHED_VOL_STATUS="$line"
    fi
    return 0
}
_write_audio_volume_cache() {
    local f dir tmp
    f="${HOME}/.config/mix-manager/audio_volume.cache"
    dir="${f%/*}"
    mkdir -p "$dir" 2>/dev/null || true
    tmp="${f}.$$"
    printf '%s %s\n' "${EPOCHSECONDS:-$(date +%s 2>/dev/null || echo 0)}" "$1" > "$tmp" 2>/dev/null && mv -f "$tmp" "$f" 2>/dev/null || rm -f "$tmp" 2>/dev/null || true
}
_vol_refresh_running() {
    [ -n "${_VOL_REFRESH_PID:-}" ] || return 1
    kill -0 "$_VOL_REFRESH_PID" 2>/dev/null
}
_spawn_volume_refresh() {
    _vol_refresh_running && return 0
    if [ "${OS_TYPE:-}" = "macos" ] && command -v python3 >/dev/null 2>&1; then
        MP_VOL_CACHE="${HOME}/.config/mix-manager/audio_volume.cache" python3 -c '
import os, re, subprocess, time, pathlib
try:
    os.setsid()
except OSError:
    pass
cache = pathlib.Path(os.environ["MP_VOL_CACHE"])
cache.parent.mkdir(parents=True, exist_ok=True)
res = "Active"
try:
    out = subprocess.check_output(["osascript", "-e", "get volume settings"], stderr=subprocess.DEVNULL, text=True)
    match = re.search(r"output volume:([0-9]+).*output muted:(true|false)", out)
    if match:
        res = f"Muted ({match.group(1)}%)" if match.group(2) == "true" else f"{match.group(1)}%"
except Exception:
    pass
tmp = cache.with_name(cache.name + ".tmp")
tmp.write_text(f"{int(time.time())} {res}\n")
tmp.replace(cache)
' >/dev/null 2>&1 &
        _VOL_REFRESH_PID=$!
        disown "$_VOL_REFRESH_PID" 2>/dev/null || true
        return 0
    fi
    (
        _MENU_CURSOR_LOCK=0
        get_audio_volume_and_mute --force >/dev/null
    ) &
    _VOL_REFRESH_PID=$!
    disown "$_VOL_REFRESH_PID" 2>/dev/null || true
}
get_audio_volume_and_mute() {
    local now="${EPOCHSECONDS:-0}"
    [ "$now" -eq 0 ] && now=$(date +%s 2>/dev/null || echo 0)
    if [ "${1:-}" != "--force" ]; then
        _read_audio_volume_cache || true
        if (( now - ${_LAST_VOL_CHECK:-0} < 15 )) && [ -n "${_CACHED_VOL_STATUS:-}" ]; then
            echo "$_CACHED_VOL_STATUS"
            return 0
        fi
        if [ "${_MENU_CURSOR_LOCK:-0}" = "1" ]; then
            _LAST_VOL_CHECK="$now"
            _spawn_volume_refresh
            echo "${_CACHED_VOL_STATUS:-Active}"
            return 0
        fi
    fi
    _LAST_VOL_CHECK="$now"
    local out="" vol="" res="Active"
    if command -v wpctl >/dev/null 2>&1 && out=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null) && [[ -n "$out" ]]; then
        vol="${out#*: }"
        vol="${vol%% *}"
        vol="${vol//./}"
        vol=$((10#$vol))
        [[ "$out" == *MUTED* ]] && res="Muted (${vol}%)" || res="${vol}%"
    elif command -v pactl >/dev/null 2>&1 && out=$(pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null) && [[ "$out" =~ ([0-9]+%) ]]; then
        vol="${BASH_REMATCH[1]}"
        [[ $(pactl get-sink-mute @DEFAULT_SINK@ 2>/dev/null) == *yes* ]] && res="Muted ($vol)" || res="$vol"
    elif [[ "${OS_TYPE:-}" = "macos" ]] && command -v osascript >/dev/null 2>&1; then
        out=$(osascript -e 'get volume settings' 2>/dev/null || true)
        if [[ "$out" =~ output\ volume:([0-9]+).*output\ muted:(true|false) ]]; then
            if [[ "${BASH_REMATCH[2]}" = "true" ]]; then
                res="Muted (${BASH_REMATCH[1]}%)"
            else
                res="${BASH_REMATCH[1]}%"
            fi
        fi
    fi
    _CACHED_VOL_STATUS="$res"
    _write_audio_volume_cache "$res"
    echo "$res"
}
toggle_audio_mute() {
echo -e "\n${BOLD}${MAGENTA}=== MASTER AUDIO MUTE / UNMUTE CONTROL ===${NC}\n"; local ok=1; if command -v wpctl &>/dev/null; then wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle 2>/dev/null; elif command -v pactl &>/dev/null; then pactl set-sink-mute @DEFAULT_SINK@ toggle 2>/dev/null; elif command -v amixer &>/dev/null; then amixer -q set Master toggle 2>/dev/null; elif [[ "$OS_TYPE" = "macos" ]]; then osascript -e "set volume output muted not (output muted of (get volume settings))" 2>/dev/null; elif [[ "$OS_TYPE" =~ ^(windows|wsl)$ ]]; then powershell.exe -NoProfile -Command '(New-Object -ComObject WScript.Shell).SendKeys([char]173)' 2>/dev/null; elif [[ "$OS_TYPE" = "freebsd" ]]; then mixer vol.mute=toggle 2>/dev/null || mixer -s vol toggle 2>/dev/null; else ok=0; fi; ((ok)) && echo -e "${GREEN}✓ Toggled.${NC} Status: ${BOLD}${CYAN}$(get_audio_volume_and_mute)${NC}" || echo -e "${YELLOW}Warning: No mixer detected.${NC}"; sleep 1.2
}
_run_tool() {
local target="$1" p rc=0 t_start="${EPOCHSECONDS:-$(date +%s 2>/dev/null || echo 0)}" found=0; shift
track_user_activity "Run Tool: $target" "tool_execution" 0 "pending" "Args: $*"
for p in "$SCRIPT_DIR/scripts" "$SCRIPT_DIR" "$PWD/scripts" "$PWD"; do
    if [ -x "$p/$target" ]; then "$p/$target" "$@"; rc=$?; found=1; break; fi
    if [ -f "$p/$target" ]; then bash "$p/$target" "$@"; rc=$?; found=1; break; fi
    if [ -f "$p/${target%.*}.py" ] && command -v python3 &>/dev/null; then python3 "$p/${target%.*}.py" "$@"; rc=$?; found=1; break; fi
done
if [ "$found" -eq 0 ]; then
    printf '%b\n' "${RED:-}Error: $target not found!${NC:-}"
    read -r -p "Press Enter to continue..."
    rc=1
fi
local t_end="${EPOCHSECONDS:-$(date +%s 2>/dev/null || echo 0)}" dur=$((t_end - t_start))
if [ "$rc" -ne 0 ]; then
    log_mp_error "_run_tool" "Tool '$target' failed with exit code $rc" "Args: $*"
    track_user_activity "Run Tool: $target" "tool_execution" "$dur" "error" "Exit code: $rc"
else
    track_user_activity "Run Tool: $target" "tool_execution" "$dur" "success" "Completed"
fi
return "$rc"
}
manage_mix_scheduler() {
local alarm_bin="" p a_time a_daily a_vol a_mus sn_min c_id th_ch wk_ch wk_url nt_ch nt_txt nt_id
for p in "$SCRIPT_DIR/mplanetarians-alarm-clock/alarm.sh" "$SCRIPT_DIR/scripts/alarm.sh" "./scripts/alarm.sh"; do [ -x "$p" ] && { alarm_bin="$p"; break; }; done
_run_alarm() {
if [ -n "$alarm_bin" ]; then "$alarm_bin" "$@"; else printf '%b\n' "${RED}Error: alarm.sh not found!${NC}"; return 1; fi
}
while true; do
    local alarm_summary; alarm_summary=$(get_alarm_clock_status_display)
    local hdr=""
    [ -n "$alarm_summary" ] && hdr+="${alarm_summary}\n"
    local opts=(
        "SECTION|MPLANETARIANS ALARM CLOCK (WAKE UP EDITION)|"
        "1|Morning Screen & Daily Brief|(Animated Clock, Weather, Steam Games)"
        "2|Alarm Clock Interactive Menu|(Full TUI Alarm Interface)"
        "3|Set New Morning Alarm|(Time, Daily/Once, Volume, Mix Path)"
        "4|List All Saved Alarms & Timers|(systemd user timers & status)"
        "5|Silence / Stop Ringing Alarm|(Move mouse or manual stop)"
        "6|Snooze Ringing Alarm|(Ramp volume, custom snooze minutes)"
        "7|Cancel / Delete Saved Alarms|(Cancel single alarm or all)"
        "8|Toggle Alarm Clock|(Enable / Disable all alarms)"
        "9|Change Alarm Theme|(Midnight Ink, Warm Brass, Forest Hour, Porcelain)"
        "10|Configure Wake-Up Action|(Browser on right screen / Console / URL)"
        "11|Manage Morning Notes & Reminders|(View / Add / Remove wake notes)"
        "12|Test Morning Alarm Now|(Loud Playback Test, Mouse Tracking & Steam Prompt)"
        "SECTION|DJ MIX AUTOMATED PLAYBACK SCHEDULER|"
        "13|Schedule Single Mix / Playlist for Specific Date & Time|(schedule_mix_playback.py)"
        "SEP|SEP|"
        "0|Return to Main Menu|(or Esc / q)"
    )
    run_interactive_submenu "MORNING ALARM CLOCK & DJ MIX PLAYBACK SCHEDULER SUITE" "$hdr" opts 0
    local ac_choice="$REPLY"
    case "$ac_choice" in 1) clear; _run_alarm brief; press_enter ;; 2) _run_alarm menu || press_enter ;; 3) clear; printf '%b\n\n' "${BOLD}${MAGENTA}=== SET NEW MORNING ALARM ===${NC}"; read -r -p "Enter alarm time (e.g. 07:30, 6:45am, 1930): " a_time; if [ -n "$a_time" ]; then read -r -p "Repeat daily? [y/N]: " a_daily; read -r -p "Volume percentage [1-100, default 100]: " a_vol; read -r -p "Specific mix path (leave empty for random archive mix): " a_mus; local set_args=("$a_time"); [[ "$a_daily" =~ ^[Yy] ]] && set_args+=("--daily"); [ -n "$a_vol" ] && set_args+=("--volume" "$a_vol"); [ -n "$a_mus" ] && set_args+=("--music" "$a_mus"); _run_alarm set "${set_args[@]}"; fi; press_enter ;; 4) clear; printf '%b\n\n' "${BOLD}${MAGENTA}=== SAVED ALARMS & TIMERS ===${NC}"; _run_alarm list; press_enter ;; 5) printf '\n%b\n' "${YELLOW}Silencing alarm...${NC}"; _run_alarm stop; press_enter ;; 6) read -r -p "Enter snooze minutes (default 5): " sn_min; _run_alarm snooze "${sn_min:-5}"; press_enter ;; 7) clear; printf '%b\n\n' "${BOLD}${MAGENTA}=== CANCEL SAVED ALARMS ===${NC}"; if _run_alarm list; then echo ""; read -r -p "Enter Alarm ID to cancel (or 'all' to cancel all): " c_id; [ -n "$c_id" ] && _run_alarm cancel "$c_id"
fi; press_enter ;; 8) if [ -n "$alarm_bin" ]; then if [[ "$("$alarm_bin" list 2>/dev/null)" == *[Ee]nabled* ]]; then "$alarm_bin" disable; else "$alarm_bin" enable; fi; fi; sleep 1.2 ;; 9) clear; printf '%b\n' "${BOLD}${MAGENTA}=== CHANGE ALARM CLOCK THEME ===${NC}\n" "  ${BOLD}${CYAN}1)${NC} Midnight Ink (${DIM}navy and silver${NC})" "  ${BOLD}${CYAN}2)${NC} Warm Brass (${DIM}amber lamp-light${NC})" "  ${BOLD}${CYAN}3)${NC} Forest Hour (${DIM}deep green and gold${NC})" "  ${BOLD}${CYAN}4)${NC} Porcelain (${DIM}warm grey and rose${NC})"; read -r -p "Enter choice [1-4]: " th_ch; local themes=("" "midnight-ink" "warm-brass" "forest-hour" "porcelain"); [ -n "${themes[$th_ch]:-}" ] && _run_alarm theme "${themes[$th_ch]}"; sleep 1 ;; 10) clear; printf '%b\n' "${BOLD}${MAGENTA}=== CONFIGURE WAKE-UP ACTION ===${NC}\n\nCurrent action:"; _run_alarm task; printf '\n%b\n' "  ${BOLD}${CYAN}1)${NC} Browser on Display to the Right (Default)" "  ${BOLD}${CYAN}2)${NC} Browser with Custom URL" "  ${BOLD}${CYAN}3)${NC} Dedicated Console Window" "  ${BOLD}${CYAN}4)${NC} Clear / None"; read -r -p "Enter choice [1-4]: " wk_ch; case "$wk_ch" in 1) _run_alarm task browser ;; 2) read -r -p "Enter URL (e.g. https://news.ycombinator.com): " wk_url; _run_alarm task browser "$wk_url" ;; 3) _run_alarm task console ;; 4) _run_alarm task clear ;; esac; sleep 1 ;; 11) clear; printf '%b\n\n' "${BOLD}${MAGENTA}=== MORNING WAKE-UP NOTES ===${NC}"; _run_alarm note list; printf '\n%b\n' "  ${BOLD}${CYAN}1)${NC} Add Note" "  ${BOLD}${CYAN}2)${NC} Remove Note by ID" "  ${BOLD}${CYAN}0)${NC} Done"; read -r -p "Enter choice [0-2]: " nt_ch; case "$nt_ch" in 1) read -r -p "Enter note text: " nt_txt; [ -n "$nt_txt" ] && _run_alarm note add "$nt_txt" ;; 2) read -r -p "Enter note ID to remove: " nt_id; [ -n "$nt_id" ] && _run_alarm note rm "$nt_id" ;; esac; sleep 1 ;; 12) clear; printf '%b\n\n' "${BOLD}${RED}=== TESTING MORNING ALARM (LOUD PLAYBACK & STEAM PROMPT) ===${NC}" "${YELLOW}Starting alarm test. Press Ctrl+C or move mouse to stop.${NC}"; _run_alarm test; press_enter ;; 13) printf '\n%b\n\n' "${BOLD}${BLUE}=== DJ MIX SCHEDULER (PLAYS LOUDLY VIA DEFAULT AUDIO PLAYER) ===${NC}"; _run_tool "schedule_mix_playback.sh" --player "${DEFAULT_AUDIO_PLAYER:-strawberry}"; press_enter ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) printf '\n%b\n' "${RED}Invalid option!${NC}"; sleep 1 ;; esac; done
}
_format_system_uptime_text() {
    if [ -r /proc/uptime ]; then
        local up_val sec text
        read -r up_val _ < /proc/uptime
        sec="${up_val%%.*}"
        text="$(((sec % 86400) / 3600))h $(((sec % 3600) / 60))m"
        (( sec >= 86400 )) && text="$((sec / 86400))d $text"
        printf '%s\n' "$text"
        return 0
    fi
    case "${OS_TYPE:-}" in
        macos|freebsd)
            if [ -z "${_SYSTEM_BOOT_EPOCH:-}" ]; then
                local boot_file="$HOME/.config/mix-manager/boot_epoch.cache" saved=""
                if [ -r "$boot_file" ]; then
                    IFS= read -r saved < "$boot_file" || saved=""
                    [[ "$saved" =~ ^[0-9]+$ ]] && _SYSTEM_BOOT_EPOCH="$saved"
                fi
            fi
            if [ -z "${_SYSTEM_BOOT_EPOCH:-}" ] && [ "${_MENU_CURSOR_LOCK:-0}" = "1" ]; then
                if [ -z "${_BOOT_PROBE_PID:-}" ] || ! kill -0 "$_BOOT_PROBE_PID" 2>/dev/null; then
                    if command -v python3 >/dev/null 2>&1; then
                        MP_BOOT_CACHE="$HOME/.config/mix-manager/boot_epoch.cache" python3 -c '
import os, re, subprocess, pathlib
try:
    os.setsid()
except OSError:
    pass
cache = pathlib.Path(os.environ["MP_BOOT_CACHE"])
cache.parent.mkdir(parents=True, exist_ok=True)
epoch = "0"
try:
    raw = subprocess.check_output(["sysctl", "-n", "kern.boottime"], stderr=subprocess.DEVNULL, text=True)
    match = re.search(r"sec\s*=\s*([0-9]+)", raw)
    if match:
        epoch = match.group(1)
    elif raw.strip().isdigit():
        epoch = raw.strip()
except Exception:
    pass
cache.write_text(epoch + "\n")
' >/dev/null 2>&1 &
                    else
                        (
                            local raw="" epoch=0
                            raw=$(sysctl -n kern.boottime 2>/dev/null || true)
                            if [[ "$raw" =~ sec[[:space:]]*=[[:space:]]*([0-9]+) ]]; then
                                epoch="${BASH_REMATCH[1]}"
                            elif [[ "$raw" =~ ^([0-9]+)$ ]]; then
                                epoch="${BASH_REMATCH[1]}"
                            fi
                            mkdir -p "$HOME/.config/mix-manager" 2>/dev/null || true
                            printf '%s\n' "$epoch" > "$HOME/.config/mix-manager/boot_epoch.cache"
                        ) &
                    fi
                    _BOOT_PROBE_PID=$!
                    disown "$_BOOT_PROBE_PID" 2>/dev/null || true
                fi
                printf '%s\n' "N/A"
                return 0
            fi
            if [ -z "${_SYSTEM_BOOT_EPOCH:-}" ]; then
                local raw=""
                raw=$(sysctl -n kern.boottime 2>/dev/null || true)
                if [[ "$raw" =~ sec[[:space:]]*=[[:space:]]*([0-9]+) ]]; then
                    _SYSTEM_BOOT_EPOCH="${BASH_REMATCH[1]}"
                elif [[ "$raw" =~ ^([0-9]+)$ ]]; then
                    _SYSTEM_BOOT_EPOCH="${BASH_REMATCH[1]}"
                else
                    _SYSTEM_BOOT_EPOCH=0
                fi
            fi
            if [[ "${_SYSTEM_BOOT_EPOCH:-0}" =~ ^[0-9]+$ ]] && [ "${_SYSTEM_BOOT_EPOCH:-0}" -gt 0 ]; then
                local now el text
                now="${EPOCHSECONDS:-0}"
                [ "$now" -eq 0 ] && now=$(date +%s 2>/dev/null || echo 0)
                el=$(( now - _SYSTEM_BOOT_EPOCH ))
                (( el < 0 )) && el=0
                text="$(((el % 86400) / 3600))h $(((el % 3600) / 60))m"
                (( el >= 86400 )) && text="$((el / 86400))d $text"
                printf '%s\n' "$text"
                return 0
            fi
            ;;
    esac
    printf '%s\n' "N/A"
}
_s4_hardware_connected() {
    local now="${EPOCHSECONDS:-0}"
    [ "$now" -eq 0 ] && now=$(date +%s 2>/dev/null || echo 0)
    if [ -n "${_S4_CONN_CACHE:-}" ] && (( now - ${_LAST_S4_PROBE:-0} < 60 )); then
        [ "$_S4_CONN_CACHE" = "1" ]
        return $?
    fi
    local cache="$HOME/.config/mix-manager/s4_conn.cache"
    if [ -r "$cache" ]; then
        local v=""
        IFS= read -r v < "$cache" || v=""
        case "$v" in
            1|0)
                _S4_CONN_CACHE="$v"
                _LAST_S4_PROBE="$now"
                [ "$v" = "1" ]
                return $?
                ;;
        esac
    fi
    if [ "${_MENU_CURSOR_LOCK:-0}" = "1" ]; then
        if [ -z "${_S4_PROBE_PID:-}" ] || ! kill -0 "$_S4_PROBE_PID" 2>/dev/null; then
            (
                local found=0
                if command -v amidi >/dev/null 2>&1 && amidi -l 2>/dev/null | grep -qi "DJ"; then
                    found=1
                elif ls /dev/snd/midiC*D* >/dev/null 2>&1 && grep -qi "DJ" /proc/asound/cards 2>/dev/null; then
                    found=1
                fi
                mkdir -p "$HOME/.config/mix-manager" 2>/dev/null || true
                printf '%s\n' "$found" > "$HOME/.config/mix-manager/s4_conn.cache"
            ) &
            _S4_PROBE_PID=$!
            disown "$_S4_PROBE_PID" 2>/dev/null || true
        fi
        return 1
    fi
    _LAST_S4_PROBE="$now"
    _S4_CONN_CACHE=0
    if command -v amidi >/dev/null 2>&1 && amidi -l 2>/dev/null | grep -qi "DJ"; then
        _S4_CONN_CACHE=1
    elif ls /dev/snd/midiC*D* >/dev/null 2>&1 && grep -qi "DJ" /proc/asound/cards 2>/dev/null; then
        _S4_CONN_CACHE=1
    fi
    [ "$_S4_CONN_CACHE" = "1" ]
}
get_manager_uptime() {
local now="${EPOCHSECONDS:-${EPOCHSECONDS:-$(printf "%(%s)T" -1)}}"; local start="${MANAGER_START_EPOCH:-$now}"; (( start <= 0 )) && start="$now"; local el=$(( now - start )); (( el < 0 )) && el=0; local m_up="$((el % 60))s"; (( el >= 60 )) && m_up="$(((el % 3600) / 60))m $m_up"; if (( el >= 86400 )); then m_up="$((el / 86400))d $(((el % 86400) / 3600))h $m_up"; elif (( el >= 3600 )); then m_up="$((el / 3600))h $m_up"; fi; local sys_up; sys_up="$(_format_system_uptime_text)"; local audio_st="Active"; [ "${OS_TYPE:-}" != "windows" ] && audio_st=$(get_audio_volume_and_mute); printf -v _MANAGER_UPTIME_LINE '%b' "  ${BOLD}${CYAN}⏱ MP Manager Uptime:${NC} ${m_up}  ${BOLD}${BLUE}│${NC}  ${BOLD}${CYAN}🖥 System Uptime:${NC} ${sys_up}  ${BOLD}${BLUE}│${NC}  ${BOLD}${CYAN}🔊 Audio:${NC} ${audio_st}"; printf '%s\n' "$_MANAGER_UPTIME_LINE"
}
detect_currently_playing_mix() {
get_mp_audio_player_track_info 2>/dev/null && [ -f "${MP_PLAYER_RAW_PATH:-}" ] && { printf '%s\n' "$MP_PLAYER_RAW_PATH"; return 0; }; [[ "${OS_TYPE:-}" == "windows" || "${UNAME_S:-}" =~ (MINGW|MSYS|CYGWIN) ]] && return 1; get_audacious_track_info 2>/dev/null && [ -f "${AUDACIOUS_RESOLVED_PATH:-}" ] && { printf '%s\n' "$AUDACIOUS_RESOLVED_PATH"; return 0; }; get_strawberry_track_info 2>/dev/null && [ -f "${STRAWBERRY_RESOLVED_PATH:-}" ] && { printf '%s\n' "$STRAWBERRY_RESOLVED_PATH"; return 0; }; get_cliamp_track_info 2>/dev/null && [ -f "${CLIAMP_RESOLVED_PATH:-}" ] && { printf '%s\n' "$CLIAMP_RESOLVED_PATH"; return 0; }; if command -v playerctl &>/dev/null; then local p_st p_url p_path; p_st=$(playerctl status 2>/dev/null); if [[ "${p_st%%$'\n'*}" =~ ^(Playing|Paused)$ ]]; then p_url=$(playerctl metadata xesam:url 2>/dev/null); p_url="${p_url%%$'\n'*}"; if [[ "$p_url" == file://* ]]; then printf -v p_path '%b' "${p_url#file://}"; printf -v p_path '%b' "${p_path//%/\\x}"; [ -f "$p_path" ] && { printf '%s\n' "$p_path"; return 0; }; fi; fi; fi; local pid fd tgt; for pid in $(pgrep -i -f 'audacious|strawberry|vlc|mpv|kodi|cliamp' 2>/dev/null); do for fd in /proc/"$pid"/fd/*; do if [ -e "$fd" ] && tgt=$(readlink "$fd" 2>/dev/null); then case "$tgt" in *.flac|*.wav|*.wave|*.w64|*.rf64|*.mp3|*.mp2|*.mp1|*.mpga|*.ogg|*.oga|*.opus|*.spx|*.m4a|*.m4b|*.m4p|*.aac|*.alac|*.aiff|*.aif|*.aifc|*.wma|*.ape|*.wv|*.tta|*.tak|*.mpc|*.mpp|*.ac3|*.eac3|*.dts|*.caf|*.au|*.snd|*.amr|*.3ga|*.dsf|*.dff|*.mka|*.voc|*.ofr|*.ofs) [ -f "$tgt" ] && { printf '%s\n' "$tgt"; return 0; } ;; esac; fi; done; done; return 1
}
auto_show_playing_mix_assets() {
local mix_file="$1" player_name="${2:-${DEFAULT_AUDIO_PLAYER:-audacious}}"; [ -f "${mix_file:-}" ] || return 0; local mix_base="${mix_file##*/}"; local found_cover audio_spec audio_out; found_cover=$(find_mix_cover "$mix_file" 2>/dev/null); [ -f "${found_cover:-}" ] && open_cover_art_window "$found_cover" || found_cover=""; [ -n "$found_cover" ] && align_mix_windows_on_screen; if [ "${AUTO_PLAY_YOUTUBE_ON_STARTUP:-false}" = "true" ] && [ -n "${STARTUP_YOUTUBE_URL:-}" ]; then (sleep 0.6; open_video_url "$STARTUP_YOUTUBE_URL" &>/dev/null || true) &
fi; clear; audio_spec=$(get_playing_audio_spec_summary "$mix_file"); audio_out=$(get_active_audio_interface_display); printf '%b\n' "${BOLD}${MAGENTA}===================================================================================${NC}" "${BOLD}${MAGENTA}                 🎶 NOW PLAYING MIX & ASSET DISPLAY 🎶                             ${NC}" "${BOLD}${MAGENTA}===================================================================================${NC}" "\n${BOLD}Now Playing:${NC}       ${BOLD}${GREEN}${mix_base}${NC}" "\n${BOLD}Audio Player:${NC}      ${BOLD}${CYAN}${player_name}${NC}"; [ -n "$audio_spec" ]  && printf '%b\n' "\n${BOLD}Audio Specs:${NC}       ${BOLD}${GREEN}${audio_spec}${NC}"; [ -n "$audio_out" ]   && printf '%b\n' "\n${BOLD}Audio Output:${NC}     ${audio_out#  }"; [ -n "$found_cover" ] && printf '%b\n' "\n${BOLD}Cover Art Opened:${NC}  ${YELLOW}${found_cover##*/}${NC} (Image Viewer Window)"; printf '%b\n' "${BOLD}${MAGENTA}-----------------------------------------------------------------------------------${NC}"; printf '\n%b\n%b\n' "${BOLD}${BLUE}───────────────────────────────────────────────────────────────────────────────────${NC}" "${DIM}Playback assets loaded in separate windows. Press [Enter] to continue to Main Menu...${NC}"; if [ -t 0 ]; then read -r -t 3 < /dev/tty 2>/dev/null || read -r -t 3 || true; fi
}
check_and_show_currently_playing_mix() { return 0; }
open_video_url() {
local url="${1:-}" p="${DEFAULT_VIDEO_PLAYER:-vlc}"; [ -z "$url" ] && return 1; if [[ "$p" =~ ^(vlc|mpv)$ ]] && command -v "$p" &>/dev/null; then "$p" "$url" &>/dev/null & return 0; fi; local fp_list=""; command -v flatpak &>/dev/null && fp_list=$(flatpak list 2>/dev/null); if [ "$p" = "vlc" ] && [[ "$fp_list" == *org.videolan.VLC* ]]; then flatpak run org.videolan.VLC "$url" &>/dev/null & return 0; fi; if [[ "$fp_list" == *com.google.Chrome* ]]; then flatpak run com.google.Chrome "$url" &>/dev/null &
else local b; for b in google-chrome firefox xdg-open open; do command -v "$b" &>/dev/null && { "$b" "$url" &>/dev/null & return 0; }; done; [ "${OS_TYPE:-}" = "windows" ] && cmd.exe /c start "" "$url" &>/dev/null &
fi
}
: "${_LAST_WEATHER_CHECK:=0}"; : "${_CACHED_WEATHER_DISPLAY:=}"
get_current_weather() {
[[ "${WEATHER_ENABLED:-true}" != "true" || -z "${WEATHER_LOCATION:-}" ]] && return 0; local now="${EPOCHSECONDS:-${EPOCHSECONDS:-$(printf "%(%s)T" -1)}}"; if (( now - _LAST_WEATHER_CHECK < 60 )) && [ -n "$_CACHED_WEATHER_DISPLAY" ]; then printf '%b\n' "$_CACHED_WEATHER_DISPLAY"; return 0; fi; _LAST_WEATHER_CHECK="$now"; local w_sh="$SCRIPT_DIR/scripts/get_weather.sh" w_data=""; [ -f "$w_sh" ] || w_sh="$PWD/scripts/get_weather.sh"; if [ -f "$w_sh" ]; then w_data=$(bash "$w_sh" get 2>/dev/null || true); if [ -n "$w_data" ]; then _CACHED_WEATHER_DISPLAY="  ${BOLD}${CYAN}🌤️  Weather:${NC} ${WHITE}${w_data}${NC}  ${DIM}(${WEATHER_LOCATION})${NC}"; elif ! is_internet_connected; then _CACHED_WEATHER_DISPLAY="  ${BOLD}${CYAN}🌤️  Weather:${NC} ${YELLOW}Offline (No Internet Connection)${NC}  ${DIM}(${WEATHER_LOCATION})${NC}"; else return 0; fi; printf '%b\n' "$_CACHED_WEATHER_DISPLAY"; fi
}
: "${_LAST_PLANETS_CHECK:=0}"; : "${_CACHED_PLANETS_DISPLAY:=}"
get_planets_above_horizon() {
[ "${PLANETS_ENABLED:-true}" != "true" ] && return 0; local now="${EPOCHSECONDS:-${EPOCHSECONDS:-$(printf "%(%s)T" -1)}}"; if (( now - _LAST_PLANETS_CHECK < 120 )) && [ -n "$_CACHED_PLANETS_DISPLAY" ]; then printf '%b\n' "$_CACHED_PLANETS_DISPLAY"; return 0; fi; _LAST_PLANETS_CHECK="$now"; local p_py="$SCRIPT_DIR/scripts/get_planets.py" py="" line=""; [ -f "$p_py" ] || p_py="$PWD/scripts/get_planets.py"; py="$(_mp_header_python 2>/dev/null || true)"; if [ -f "$p_py" ] && [ -n "$py" ]; then line="$("$py" "$p_py" --location "${WEATHER_LOCATION:-Swansea, UK}" 2>/dev/null || true)"; [ -n "$line" ] && _CACHED_PLANETS_DISPLAY="$line"; fi; [ -n "${_CACHED_PLANETS_DISPLAY:-}" ] && printf '%b\n' "$_CACHED_PLANETS_DISPLAY"
}
manage_weather_menu() {
local w_sh="$SCRIPT_DIR/scripts/get_weather.sh"; [ ! -f "$w_sh" ] && w_sh="$PWD/scripts/get_weather.sh"; local p_py="$SCRIPT_DIR/scripts/get_planets.py"; [ ! -f "$p_py" ] && p_py="$PWD/scripts/get_planets.py"; while :; do
    local w_st="DISABLED" p_st="DISABLED" w_badge p_badge hdr cw cp
    [ "${WEATHER_ENABLED:-true}" = "true" ] && w_st="ENABLED"
    [ "${PLANETS_ENABLED:-true}" = "true" ] && p_st="ENABLED"
    w_badge="${GREEN}${w_st}${NC}"; [ "$w_st" = "DISABLED" ] && w_badge="${RED}DISABLED${NC}"
    p_badge="${GREEN}${p_st}${NC}"; [ "$p_st" = "DISABLED" ] && p_badge="${RED}DISABLED${NC}"
    hdr="  ${BOLD}Weather Banner Display:${NC}   ${w_badge}\n"
    hdr+="  ${BOLD}Planets Banner Display:${NC}   ${p_badge}\n"
    hdr+="  ${BOLD}Configured Location:${NC}      ${CYAN}${WEATHER_LOCATION:-Not Set}${NC}\n"
    if [ -x "$w_sh" ]; then cw=$("$w_sh" get 2>/dev/null); [ -n "$cw" ] && hdr+="  ${BOLD}Current Conditions:${NC}       ${WHITE}${cw}${NC}\n"; fi
    local _ppy=""; _ppy="$(_mp_header_python 2>/dev/null || true)"; if [ -f "$p_py" ] && [ -n "$_ppy" ]; then cp=$("$_ppy" "$p_py" --location "${WEATHER_LOCATION:-Swansea, UK}" 2>/dev/null || true); [ -n "$cp" ] && hdr+="  ${BOLD}Planets Above Horizon:${NC}    ${cp#*Planets: }\n"; fi
    hdr+="  ${BOLD}Config File:${NC}              ${DIM}${SCRIPT_DIR}/config.env${NC}\n"
    local opts=("1|Toggle Weather Banner Display|currently ${w_st}" "2|Toggle Planets Above Horizon Display|currently ${p_st}" "3|Change / Update Observer Location|currently ${WEATHER_LOCATION:-Swansea, UK}" "4|Force Refresh Weather Now|(Fetch live meteorological data)" "5|View Full Planetary Ephemeris|(All 7 Planets Altitude & Compass Heading)" "6|Remove / Clear Location|(Disables weather display)" "0|Return to Previous Menu|(or Esc / q)")
    run_interactive_submenu "METEOROLOGICAL & PLANETARY EPHEMERIS SETTINGS" "$hdr" opts 0
    case "$REPLY" in
        1) [ "${WEATHER_ENABLED:-true}" = "true" ] && WEATHER_ENABLED="false" || WEATHER_ENABLED="true"; save_config_setting "WEATHER_ENABLED" "$WEATHER_ENABLED"; echo -e "\n${GREEN}✓ Weather display set to '$WEATHER_ENABLED'!${NC}"; sleep 1 ;;
        2) [ "${PLANETS_ENABLED:-true}" = "true" ] && PLANETS_ENABLED="false" || PLANETS_ENABLED="true"; save_config_setting "PLANETS_ENABLED" "$PLANETS_ENABLED"; echo -e "\n${GREEN}✓ Planets display set to '$PLANETS_ENABLED'!${NC}"; sleep 1 ;;
        3) echo -e "\nCurrent Location: ${CYAN}${WEATHER_LOCATION:-Swansea, UK}${NC}"; read -r -p "Enter new location: " nl; if [ -n "$nl" ]; then WEATHER_LOCATION="$nl"; WEATHER_ENABLED="true"; save_config_setting "WEATHER_LOCATION" "$nl"; save_config_setting "WEATHER_ENABLED" "true"; [ -x "$w_sh" ] && "$w_sh" clear &>/dev/null; echo -e "\n${GREEN}✓ Observer location updated to '$nl'!${NC}"; sleep 1; fi ;;
        4) echo ""; [ -x "$w_sh" ] && "$w_sh" refresh; sleep 1.2 ;;
        5) echo ""; local _ppy=""; _ppy="$(_mp_header_python 2>/dev/null || true)"; [ -n "$_ppy" ] && [ -f "$p_py" ] && "$_ppy" "$p_py" --all --location "${WEATHER_LOCATION:-Swansea, UK}"; read -r -p $'\nPress Enter to return to settings...' ;;
        6) WEATHER_LOCATION=""; WEATHER_ENABLED="false"; save_config_setting "WEATHER_LOCATION" ""; save_config_setting "WEATHER_ENABLED" "false"; [ -x "$w_sh" ] && "$w_sh" clear &>/dev/null; echo -e "\n${YELLOW}✓ Observer location cleared.${NC}"; sleep 1.2 ;;
        0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
        *) echo -e "\n${RED}Invalid choice!${NC}"; sleep 1 ;;
    esac
done
}
manage_video_dispatcher()          { _run_tool "launch_specific_video.sh" || launch_vlc; }
manage_publishing_schedule()      { _run_tool "publish_calendar_scheduler.sh"; }
manage_playlists_menu()            { _run_tool "manage_playlists.sh"; }
# ------------------------------------------------------------------------------
# MP Audio Player CLI: open a playlist file, or export the open one
#
# Both helpers drive the same MP_Audio_Player.py flags the player itself uses,
# so a playlist opened here behaves exactly like one opened with Shift+O, and
# an export writes the same five containers the [w] exporter offers.
# ------------------------------------------------------------------------------
_mp_playlist_py() {
    local mp_py="$SCRIPT_DIR/scripts/MP_Audio_Player.py"
    [ ! -f "$mp_py" ] && mp_py="$SCRIPT_DIR/scripts/MP_Audio_Player.py"
    [ -f "$mp_py" ] && printf '%s\n' "$mp_py"
}
_mp_playlist_ext_list() { printf '%s\n' "m3u m3u8 xspf pls json"; }
# Ask for a playlist path. A desktop dialog is offered first (it can reach any
# mounted drive or share); the typed prompt is always available and accepts a
# full path, a ~ path or a bare relative one.
_mp_ask_playlist_path() {
    local start="${1:-$HOME}" path="" globs
    [ -d "$start" ] || start="$HOME"
    globs="*.m3u *.m3u8 *.xspf *.pls *.json"
    # A desktop dialog can reach any mounted drive or share. It is only a
    # shortcut: the typed prompt below always works, so this never depends on
    # a display, and it does not load the player module just to open a picker.
    if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then
        if command -v kdialog >/dev/null 2>&1; then
            path="$(kdialog --title "Open Playlist in MP Audio Player" \
                --getopenfilename "$start" "$globs | Playlist Files" 2>/dev/null || true)"
        elif command -v zenity >/dev/null 2>&1; then
            path="$(zenity --file-selection --title="Open Playlist in MP Audio Player" \
                --filename="${start%/}/" --file-filter="Playlist Files | $globs" 2>/dev/null || true)"
        fi
        [ -n "$path" ] && { printf '%s\n' "$path"; return 0; }
    fi
    read -r -e -p "Playlist file to open (any .m3u/.m3u8/.xspf/.pls/.json): " path
    path="${path#\"}"; path="${path%\"}"; path="${path#\'}"; path="${path%\'}"
    path="${path/#\~/$HOME}"
    [ -n "$path" ] && printf '%s\n' "$path"
    return 0
}
open_playlist_in_mp_player_cli() {
    local path py; py="$(_mp_playlist_py)"
    if [ -z "$py" ]; then echo -e "\n${RED}Error: MP_Audio_Player.py was not found.${NC}"; press_enter; return 1; fi
    clear; echo -e "${BOLD}${MAGENTA}${S70}\n           OPEN A PLAYLIST IN THE MP AUDIO PLAYER\n${S70}${NC}\n"
    echo -e "  Supported types: ${BOLD}${CYAN}.m3u  .m3u8  .xspf  .pls  .json${NC}"
    echo -e "  ${DIM}The opened playlist replaces the one already in the player and starts its first track.${NC}\n"
    path="$(_mp_ask_playlist_path "${MP_LAST_PLAYLIST_DIR:-$HOME}")"
    if [ -z "$path" ]; then echo -e "\n${YELLOW}No playlist selected.${NC}"; press_enter; return 0; fi
    local ext="${path##*.}"; ext="${ext,,}"
    case " $(_mp_playlist_ext_list) " in
        *" $ext "*) ;;
        *) echo -e "\n${RED}Not a supported playlist type: .${ext}${NC}"; press_enter; return 1 ;;
    esac
    if [ ! -f "$path" ]; then echo -e "\n${RED}Playlist not found: ${path}${NC}"; press_enter; return 1; fi
    export MP_LAST_PLAYLIST_DIR="$(cd "$(dirname "$path")" 2>/dev/null && pwd || dirname "$path")"
    echo -e "\n${GREEN}✓ Opening $(basename "$path") in the MP Audio Player...${NC}"
    manage_mp_audio_player --open-playlist "$path"
    return 0
}
# Export the playlist the player has open. The scope is either the whole open
# playlist or the rows a search filter left on screen, and the user picks the
# container type by number before typing (or accepting) a destination.
export_playlist_from_mp_player_cli() {
    local py; py="$(_mp_playlist_py)"
    if [ -z "$py" ]; then echo -e "\n${RED}Error: MP_Audio_Player.py was not found.${NC}"; press_enter; return 1; fi
    clear; echo -e "${BOLD}${MAGENTA}${S70}\n        EXPORT THE OPEN PLAYLIST FROM THE MP AUDIO PLAYER\n${S70}${NC}\n"
    local fmt_choice fmt
    echo -e "  ${BOLD}${CYAN}1)${NC} M3U            ${DIM}(universal, most players)${NC}"
    echo -e "  ${BOLD}${CYAN}2)${NC} M3U8 (UTF-8)   ${DIM}(universal, non-ASCII titles)${NC}"
    echo -e "  ${BOLD}${CYAN}3)${NC} XSPF           ${DIM}(XML Shareable Playlist)${NC}"
    echo -e "  ${BOLD}${CYAN}4)${NC} PLS            ${DIM}(numbered entries)${NC}"
    echo -e "  ${BOLD}${CYAN}5)${NC} JSON           ${DIM}(MP Mix Manager, keeps metadata)${NC}"
    echo ""
    read -r -p "Playlist type [1-5, default 2]: " fmt_choice
    case "${fmt_choice:-2}" in
        1) fmt="m3u" ;; 2) fmt="m3u8" ;; 3) fmt="xspf" ;; 4) fmt="pls" ;; 5) fmt="json" ;;
        *) fmt="m3u8" ;;
    esac
    local scope="all" scope_label="the whole open playlist" filter=""
    echo ""
    echo -e "  ${BOLD}${CYAN}1)${NC} Everything currently in the player's playlist"
    echo -e "  ${BOLD}${CYAN}2)${NC} Only the rows a filter leaves on screen (a search made before exporting)"
    read -r -p "What to export [1-2, default 1]: " scope
    if [ "${scope:-1}" = "2" ]; then
        read -r -e -p "Filter text (only rows matching it are exported): " filter
        if [ -n "$filter" ]; then
            scope="filtered"; scope_label="filtered search '${filter}'"
        else
            scope="all"; scope_label="the whole open playlist"
        fi
    fi
    local def_dir="$HOME/Desktop"; [ -d "$def_dir" ] || def_dir="$HOME"
    local dest
    read -r -e -p "Destination (file or folder) [${def_dir}/MP_Archive_Playlist.${fmt}]: " dest
    dest="${dest#\"}"; dest="${dest%\"}"; dest="${dest#\'}"; dest="${dest%\'}"
    dest="${dest/#\~/$HOME}"
    [ -z "$dest" ] && dest="${def_dir}/MP_Archive_Playlist.${fmt}"
    # A directory (or a path with no suffix) gets the default file name.
    if [ -d "$dest" ]; then dest="${dest%/}/MP_Archive_Playlist.${fmt}"; fi
    case "$dest" in *.*) ;; *) dest="${dest}.${fmt}" ;; esac
    export MP_LAST_PLAYLIST_DIR="$(cd "$(dirname "$dest")" 2>/dev/null && pwd || dirname "$dest")"
    echo -e "\n${GREEN}✓ Exporting ${scope_label} as ${fmt^^} → ${dest}${NC}\n"
    # The running player writes the file itself: it owns the open list, so the
    # export uses the same rows its own [w] exporter would, and a filter narrows
    # it exactly the way the on-screen search does.
    local args=(--export-playlist "$dest" --export-format "$fmt")
    [ -n "$filter" ] && args+=(--filter "$filter")
    if "${MP_PY_BIN:-python3}" "$py" "${args[@]}"; then
        echo -e "\n${GREEN}✓ Export finished: ${dest}${NC}"
    else
        echo -e "\n${RED}✖ Export failed.${NC}"
    fi
    press_enter
    return 0
}

inspect_audio_studio_menu()        { _run_tool "inspect_audio_studio.sh"; }
generate_ppm_cover_menu()          { _run_tool "generate_ppm_cover.sh"; }
manage_sync_video_companion_menu() { _run_tool "sync_video_companion.sh"; }
manage_system_motd_menu()          { _run_tool "update_system_motd.sh"; }
manage_cloud_backup_suite()        { _run_tool "backup_mix_archive.sh"; }
shop_for_new_music_menu() {
for s in "$SCRIPT_DIR/scripts/shop_music.sh" "$PWD/scripts/shop_music.sh"; do [ -x "$s" ] && { "$s"; return; }; [ -f "$s" ] && { bash "$s"; return; }; done; local urls=("https://www.beatport.com" "https://music.apple.com" "https://bandcamp.com"); if command -v flatpak &>/dev/null && flatpak info com.google.Chrome &>/dev/null; then flatpak run com.google.Chrome "${urls[@]}" &>/dev/null &
else for u in "${urls[@]}"; do xdg-open "$u" &>/dev/null & sleep 0.2; done; fi
}
manage_mix_reports_menu() {
    run_sub_script "manage_mp_reporter.sh" "$@"
}
configure_daily_reports_settings() {
while true; do
    local d_badge="${RED}DISABLED${NC}" m_badge="${RED}DISABLED${NC}" y_badge="${RED}DISABLED${NC}" hdr
    [ "${DAILY_REPORTS_ENABLED:-true}" = "true" ] && d_badge="${GREEN}ENABLED${NC}"
    [ "${MONTHLY_REPORTS_ENABLED:-true}" = "true" ] && m_badge="${GREEN}ENABLED${NC}"
    [ "${YEARLY_REPORTS_ENABLED:-true}" = "true" ] && y_badge="${GREEN}ENABLED${NC}"
    hdr="  Daily Reports Status:           ${d_badge}\n"
    hdr+="  Daily Scheduled Update Time:    ${BOLD}${CYAN}${DAILY_REPORTS_TIME:-10:00}${NC} (24-hour format)\n"
    hdr+="  Monthly Reports Status:         ${m_badge}\n"
    hdr+="  Yearly Reports Status:          ${y_badge}\n"
    hdr+="  Catch-Up Mode:                  ${GREEN}ACTIVE${NC} (Runs on manager start if missed)\n"
    hdr+="  Configuration File:             ${DIM}${SCRIPT_DIR}/config.env${NC}\n"
    local opts=("1|Toggle Daily Reports ON / OFF|currently ${DAILY_REPORTS_ENABLED:-true}" "2|Change Scheduled Daily Update Time|Current: ${DAILY_REPORTS_TIME:-10:00}" "3|Toggle Monthly Reports ON / OFF|currently ${MONTHLY_REPORTS_ENABLED:-true}" "4|Toggle Yearly Reports ON / OFF|currently ${YEARLY_REPORTS_ENABLED:-true}" "5|View Automated Reporting Engine Status & Diagnostics|" "0|Return to Previous Menu|(or Esc / q)")
    run_interactive_submenu "CONFIGURE DAILY MIX REPORTS & AUTOMATED SCHEDULES" "$hdr" opts 0
    case "$REPLY" in
        1)
            if [ "${DAILY_REPORTS_ENABLED:-true}" = "true" ]; then
                DAILY_REPORTS_ENABLED="false"
            else
                DAILY_REPORTS_ENABLED="true"
            fi
            save_config_setting "DAILY_REPORTS_ENABLED" "$DAILY_REPORTS_ENABLED"
            echo -e "\n${GREEN}✓ Daily Reports set to '${DAILY_REPORTS_ENABLED}' and saved to config.env!${NC}"
            sleep 1
            ;;
        2)
            echo ""
            read -r -p "Enter scheduled update time in 24h HH:MM format [${DAILY_REPORTS_TIME:-10:00}]: " new_time
            if [[ "$new_time" =~ ^([01][0-9]|2[0-3]):[0-5][0-9]$ ]]; then
                DAILY_REPORTS_TIME="$new_time"
                save_config_setting "DAILY_REPORTS_TIME" "$new_time"
                echo -e "\n${GREEN}✓ Daily update time set to '${new_time}'!${NC}"
            elif [ -n "$new_time" ]; then
                echo -e "\n${RED}Invalid format. Please enter HH:MM (e.g. 10:00 or 19:30).${NC}"
            fi
            sleep 1.2
            ;;
        3)
            if [ "${MONTHLY_REPORTS_ENABLED:-true}" = "true" ]; then
                MONTHLY_REPORTS_ENABLED="false"
            else
                MONTHLY_REPORTS_ENABLED="true"
            fi
            save_config_setting "MONTHLY_REPORTS_ENABLED" "$MONTHLY_REPORTS_ENABLED"
            echo -e "\n${GREEN}✓ Monthly Reports set to '${MONTHLY_REPORTS_ENABLED}'!${NC}"
            sleep 1
            ;;
        4)
            if [ "${YEARLY_REPORTS_ENABLED:-true}" = "true" ]; then
                YEARLY_REPORTS_ENABLED="false"
            else
                YEARLY_REPORTS_ENABLED="true"
            fi
            save_config_setting "YEARLY_REPORTS_ENABLED" "$YEARLY_REPORTS_ENABLED"
            echo -e "\n${GREEN}✓ Yearly Reports set to '${YEARLY_REPORTS_ENABLED}'!${NC}"
            sleep 1
            ;;
        5)
            echo ""
            bash "$SCRIPT_DIR/scripts/mp_scheduled_reporter.sh" --status
            echo ""
            press_enter
            ;;
        0|[qQ]|[eE][xX][iI][tT]|ESC)
            return 0
            ;;
        *)
            echo -e "\n${RED}Invalid option!${NC}"
            sleep 1
            ;;
    esac
done
}
: "${_CACHED_OS_BADGE:=}"
get_os_badge() {
[ -n "$_CACHED_OS_BADGE" ] && { echo -e "$_CACHED_OS_BADGE"; return 0; }; local m="$UNAME_M" r=""; case "$OS_TYPE" in macos) r="$(uname -r)"; _CACHED_OS_BADGE="${BOLD}${CYAN}🍏 macOS:${NC} $(sw_vers -productVersion 2>/dev/null || echo "$r") ($m)" ;; freebsd) r="$(uname -r)"; _CACHED_OS_BADGE="${BOLD}${RED}😈 FreeBSD:${NC} $r ($m)" ;; windows|wsl) local wv="" s="$UNAME_S"; [[ "$s" =~ NT-([0-9.]+) ]] && wv="${BASH_REMATCH[1]}"; [ -z "$wv" ] && wv="$(uname -r)"; [ "$OS_TYPE" = "wsl" ] && _CACHED_OS_BADGE="${BOLD}${CYAN}🪟 Windows (WSL2):${NC} $wv" || _CACHED_OS_BADGE="${BOLD}${CYAN}🪟 Windows:${NC} $wv" ;; *) r="$(uname -r)"; local d="" v=""; if [ -f /etc/os-release ]; then while IFS='=' read -r k val; do val="${val%\"}"; val="${val#\"}"; [ "$k" = "NAME" ] && d="$val"; [ "$k" = "VERSION" ] && v="$val"; done < /etc/os-release; fi; if [ -n "$d" ]; then [[ "${d,,}" =~ linux ]] && _CACHED_OS_BADGE="${BOLD}${CYAN}🐧 OS:${NC} $d $v (${BOLD}$r${NC})" || _CACHED_OS_BADGE="${BOLD}${CYAN}🐧 OS:${NC} $d Linux $v (${BOLD}$r${NC})"; else _CACHED_OS_BADGE="${BOLD}${CYAN}🐧 Kernel:${NC} $r"; fi ;; esac; echo -e "$_CACHED_OS_BADGE"
}
# load_header_cache runs earlier in this file. Keep a status it already restored.
: "${_LAST_OS_UPDATE_CHECK:=0}"
: "${_CACHED_OS_UPDATE_STATUS:=}"
# A sourced test must not start a Windows Update scan. The launched manager does.
_mp_windows_update_scan_allowed() {
    [ "${MP_OS_UPDATE_CHECK:-}" = "0" ] && return 1
    [ "${MP_OS_UPDATE_CHECK:-}" = "1" ] && return 0
    [ "${_MP_LAUNCHED:-0}" = "1" ]
}
_mp_windows_reboot_pending() {
    command -v reg.exe >/dev/null 2>&1 || return 1
    reg.exe query "HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\WindowsUpdate\\Auto Update\\RebootRequired" >/dev/null 2>&1 && return 0
    reg.exe query "HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Component Based Servicing\\RebootPending" >/dev/null 2>&1
}
_mp_windows_update_result_file() {
    printf '%s\n' "$HOME/.config/mix-manager/windows_update_status"
}
_mp_windows_update_search_running() {
    local pidfile="$HOME/.config/mix-manager/windows_update_search.pid" pid=""
    [ -f "$pidfile" ] || return 1
    pid="$(tr -d ' \t\r\n' < "$pidfile" 2>/dev/null || true)"
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
        return 0
    fi
    rm -f "$pidfile" 2>/dev/null || true
    return 1
}
# One token on stdout: reboot, pending:N, current, or error.
_mp_run_windows_update_search() {
    local ps1="${SCRIPT_DIR}/scripts/windows_update_status.ps1" ps="${MP_WINDOWS_UPDATE_PS:-}"
    if [ -z "$ps" ]; then
        ps="$(command -v powershell.exe 2>/dev/null || command -v pwsh.exe 2>/dev/null || true)"
    fi
    [ -n "$ps" ] && [ -f "$ps1" ] || { printf '%s\n' error; return 1; }
    "$ps" -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "$ps1"
}
_mp_start_windows_update_search() {
    _mp_windows_update_scan_allowed || return 1
    _mp_windows_update_search_running && return 0
    # One `local` marks every name local before any value is expanded, so
    # pidfile="$dir/..." would be rooted at / if it shared dir's statement.
    local dir="$HOME/.config/mix-manager"
    local pidfile="$dir/windows_update_search.pid"
    local result="$dir/windows_update_status"
    mkdir -p "$dir" 2>/dev/null || return 1
    (
        # The header worker is itself a subshell. Ignore HUP so Search()
        # still finishes after that worker returns.
        trap '' HUP
        local token="" tmp=""
        tmp="$result.$$.tmp"
        token="$(_mp_run_windows_update_search 2>/dev/null | tr -d '\r' | tail -n 1)"
        case "$token" in
            reboot|current|error|pending:[0-9]*) ;;
            *) token="error" ;;
        esac
        printf '%s\n' "$token" > "$tmp" 2>/dev/null && mv -f "$tmp" "$result" 2>/dev/null
        rm -f "$tmp" "$pidfile" 2>/dev/null || true
    ) >/dev/null 2>&1 &
    printf '%s\n' "$!" > "$pidfile" 2>/dev/null || true
    disown "$!" 2>/dev/null || true
}
# Read a finished search. Prints nothing when the token is not one we know.
_mp_windows_update_status_from_token() {
    local token="$1" n=""
    case "$token" in
        reboot) printf '%s' "${YELLOW}Restart pending${NC}" ;;
        current) printf '%s' "${GREEN}Up to date${NC}" ;;
        error) printf '%s' "${YELLOW}Check failed${NC}" ;;
        pending:*)
            n="${token#pending:}"
            if [[ "$n" =~ ^[0-9]+$ ]] && [ "$n" -gt 0 ]; then
                printf '%s' "${YELLOW}${n} pending${NC}"
            else
                printf '%s' "${GREEN}Up to date${NC}"
            fi
            ;;
        *) return 1 ;;
    esac
}
# Windows and WSL. "Checking" is set only while the Windows Update search is alive.
_windows_fill_update_status() {
    local now="$1" result="" token="" mtime=0 age=999999 refresh_after=1800 parsed=""
    status=""
    if _mp_windows_reboot_pending; then
        status="${YELLOW}Restart pending${NC}"
        return 0
    fi
    result="$(_mp_windows_update_result_file)"
    if [ -f "$result" ]; then
        token="$(tr -d '\r' < "$result" 2>/dev/null | tail -n 1)"
        mtime="$(stat -c %Y "$result" 2>/dev/null || stat -f %m "$result" 2>/dev/null || echo 0)"
        [[ "$mtime" =~ ^[0-9]+$ ]] || mtime=0
        [ "$mtime" -gt 0 ] && age=$(( now - mtime ))
        parsed="$(_mp_windows_update_status_from_token "$token" 2>/dev/null || true)"
        [ -n "$parsed" ] && status="$parsed"
        [ "$token" = "error" ] && refresh_after=300
    fi
    if [ "$age" -ge "$refresh_after" ] && ! _mp_windows_update_search_running; then
        _mp_start_windows_update_search || true
        # A search that finished before we looked again already has a token.
        if [ -f "$result" ]; then
            token="$(tr -d '\r' < "$result" 2>/dev/null | tail -n 1)"
            parsed="$(_mp_windows_update_status_from_token "$token" 2>/dev/null || true)"
            [ -n "$parsed" ] && status="$parsed"
        fi
    fi
    if [ -z "$status" ] && _mp_windows_update_search_running; then
        status="${DIM}Checking${NC}"
    fi
}
get_os_update_status() {
local now status=""
printf -v now '%(%s)T' -1 2>/dev/null || now=$(date +%s 2>/dev/null || echo 0)
case "${_CACHED_OS_UPDATE_STATUS:-}" in
    *Checking*|*checking*) ;;
    *)
        if [ "${OS_TYPE:-}" != "windows" ] && [ "${OS_TYPE:-}" != "wsl" ]; then
            if [ $((now - ${_LAST_OS_UPDATE_CHECK:-0})) -lt 60 ] && [ -n "${_CACHED_OS_UPDATE_STATUS:-}" ]; then
                echo -e "$_CACHED_OS_UPDATE_STATUS"
                return 0
            fi
        fi
        ;;
esac
case "$OS_TYPE" in
    macos)
        local count=0 plist="/Library/Preferences/com.apple.SoftwareUpdate.plist"
        if [ -f "$plist" ]; then
            count=$(defaults read "$plist" RecommendedUpdates 2>/dev/null | grep -c "Identifier =" 2>/dev/null || echo 0)
            [ "$count" -eq 0 ] && count=$(defaults read "$plist" LastUpdatesAvailable 2>/dev/null || echo 0)
        fi
        [[ "$count" =~ ^[1-9] ]] && status="${YELLOW}${count} pending${NC}" || status="${GREEN}Up to date${NC}"
        ;;
    windows|wsl)
        _windows_fill_update_status "$now"
        ;;
    freebsd)
        status="${GREEN}Up to date${NC}"
        ;;
    *)
        if command -v rpm-ostree &>/dev/null && rpm-ostree status 2>/dev/null | grep -E -qi "(staged|upgrade available|staged: yes)"; then
            status="${YELLOW}1 staged (reboot)${NC}"
        elif [ -f /var/run/reboot-required ]; then
            status="${YELLOW}Reboot required${NC}"
        elif [ -f /var/lib/update-notifier/updates-available ]; then
            local uc
            uc=$(awk '/updates can be applied/{print $1}' /var/lib/update-notifier/updates-available 2>/dev/null)
            [ -n "$uc" ] && [ "$uc" -gt 0 ] && status="${YELLOW}${uc} pending${NC}" || status="${GREEN}Up to date${NC}"
        else
            is_internet_connected && status="${GREEN}Up to date${NC}" || status="${GREEN}Up to date${NC} ${DIM}(Offline)${NC}"
        fi
        ;;
esac
_LAST_OS_UPDATE_CHECK="$now"; _CACHED_OS_UPDATE_STATUS="$status"; echo -e "$status"
}
: "${_LAST_CLOUD_CHECK:=0}"; : "${_CACHED_CLOUD_STATUS:=}"
get_cloud_backup_badge() {
local now; printf -v now '%(%s)T' -1 2>/dev/null || now=$(date +%s 2>/dev/null || echo 0); [ $((now - _LAST_CLOUD_CHECK)) -lt 30 ] && [ -n "$_CACHED_CLOUD_STATUS" ] && { echo -e "$_CACHED_CLOUD_STATUS"; return 0; }; if ! is_internet_connected; then _CACHED_CLOUD_STATUS="${BOLD}${CYAN}☁️  Cloud Backup:${NC} ${BOLD}${YELLOW}Offline (No Internet Connection)${NC}  ${BOLD}${BLUE}│${NC}  ${DIM}Cloud sync paused (Option 9 when online)${NC}"; _LAST_CLOUD_CHECK="$now"; echo -e "$_CACHED_CLOUD_STATUS"; return 0; fi; local sf="$HOME/.config/mix-manager/cloud_backup_state.json" btime=0 bdate="" bprov=""; if [ -f "$sf" ]; then btime=$(grep -o '"timestamp": [0-9]*' "$sf" 2>/dev/null | head -1 | cut -d' ' -f2); bdate=$(grep -o '"date": "[^"]*"' "$sf" 2>/dev/null | head -1 | cut -d'"' -f4); bprov=$(grep -o '"provider": "[^"]*"' "$sf" 2>/dev/null | head -1 | cut -d'"' -f4); fi; if [ -z "$bdate" ]; then local llog; llog=$(ls -t {"$SCRIPT_DIR","${MIX_ARCHIVE_DIR:-}"}/BACKUP_LOGS/backup_*.log 2>/dev/null | head -1); if [ -n "$llog" ] && [ -f "$llog" ]; then btime=$(stat -c %Y "$llog" 2>/dev/null || stat -f %m "$llog" 2>/dev/null || echo 0); printf -v bdate '%(%Y-%m-%d %H:%M)T' "$btime" 2>/dev/null || bdate="Recently"; [[ "$llog" =~ backup_([a-z0-9]+)_ ]] && bprov="${BASH_REMATCH[1]^^}"; fi; fi; [ -z "$bprov" ] && bprov="Google Drive"; if [ -z "$bdate" ] || [ "${btime:-0}" -eq 0 ]; then _CACHED_CLOUD_STATUS="${BOLD}${CYAN}☁️  Cloud Backup:${NC} ${BOLD}${YELLOW}No backup recorded${NC} ${DIM}(Option 9 to sync)${NC}"; _LAST_CLOUD_CHECK="$now"; echo -e "$_CACHED_CLOUD_STATUS"; return 0; fi; local fdirs=(); while IFS= read -r fd; do [ -d "$fd" ] || continue; case "${fd,,}" in *googledrive*|*google-drive*|*rclone*) continue ;; esac; fdirs+=("$fd"); done < <(get_all_flac_output_dirs 2>/dev/null); local pending=0; if [ ${#fdirs[@]} -gt 0 ]; then
pending=$(python3 - "$btime" "$(printf "%s\n" "${fdirs[@]}")" << 'PY' 2>/dev/null || echo 0
import os, sys
try:
    bt, dirs = float(sys.argv[1]), [d for d in sys.argv[2].splitlines() if os.path.isdir(d)]
    print(sum(1 for d in dirs for e in os.scandir(d) if e.name.lower().endswith('.flac') and e.is_file() and e.stat().st_mtime > bt))
except Exception: print(0)
PY
)
fi; [ "$pending" -eq 0 ] && _CACHED_CLOUD_STATUS="${BOLD}${CYAN}☁️  Cloud Backup (${bprov}):${NC} ${BOLD}${GREEN}Up-to-date${NC} ${DIM}(Last: ${bdate})${NC}  ${BOLD}${BLUE}│${NC}  ${BOLD}${GREEN}0 pending${NC}" || _CACHED_CLOUD_STATUS="${BOLD}${CYAN}☁️  Cloud Backup (${bprov}):${NC} ${BOLD}${YELLOW}${pending} mix(es) pending sync${NC}  ${BOLD}${BLUE}│${NC}  ${DIM}Last: ${bdate}${NC}"; _LAST_CLOUD_CHECK="$now"; echo -e "$_CACHED_CLOUD_STATUS"
}
case "$1" in update|--update)            shift; run_sub_script "update_manager.sh" "$@"; exit $? ;; version|--version|-v)       shift; run_sub_script "update_manager.sh" --version "$@"; exit $? ;; --wan2gp-start-4.5|--wan2gp-p45) pgrep -f "python.*wgp\.py" >/dev/null && { echo -e "\n${YELLOW}WAN2GP already running.${NC}"; exit 0; }; launch_wan2gp_terminal "4.5"; exit 0 ;; --wan2gp-start|--wan2gp) pgrep -f "python.*wgp\.py" >/dev/null && { echo -e "\n${YELLOW}WAN2GP already running.${NC}"; exit 0; }; launch_wan2gp_terminal "${2:-4.5}"; exit 0 ;; --wan2gp-stop)              run_sub_script "wan2gp.sh" stop; exit 0 ;; --tts|--wan2gp-tts)         shift; [ "${1:-}" = "25" ] && shift; run_wan2gp_tts_batch "$@"; exit 0 ;; --wan2gp-monitor|--monitor-wan2gp|--output-monitor) shift; run_wan2gp_output_monitor "$@"; exit 0 ;; --audio-monitor|--conversion-monitor|--media-monitor) shift; _mon_py="$SCRIPT_DIR/scripts/MP_Mix_Manager_Audio_File_Output_Monitor.py"; [ ! -f "$_mon_py" ] && _mon_py="$SCRIPT_DIR/scripts/MP_Mix_Manager_Audio_File_Output_Monitor.py"; exec python3 "$_mon_py" "$@" ;; --split-flac|--flac-split)  shift; split_flac_audio "$@"; exit 0 ;; --split-video|--split-mp4|--video-split) shift; split_video_clip "$@"; exit 0 ;; --cut-video)                shift; cut_video_clip "$@"; exit 0 ;; --beszel|--beszel-menu)     shift; manage_beszel "$@"; exit 0 ;; --beszel-start|--beszel-start-both) run_sub_script "beszel.sh" start; exit 0 ;; --beszel-hub|--beszel-start-hub)    run_sub_script "beszel.sh" start-hub; exit 0 ;; --beszel-agent|--beszel-start-agent) run_sub_script "beszel.sh" start-agent; exit 0 ;; --beszel-dashboard|--beszel-web)    run_sub_script "beszel.sh" dashboard; exit 0 ;; --beszel-stop)              run_sub_script "beszel.sh" stop; exit 0 ;; --beszel-status)            run_sub_script "beszel.sh" status; exit 0 ;; 57) [ -z "$2" ] && manage_beszel || run_sub_script "beszel.sh" "${2/1/start}"; exit 0 ;; --ollama|--ollama-menu)     shift; manage_ollama "$@"; exit 0 ;; --ollama-serve|--ollama-start|--ollama-bg) run_sub_script "manage_ollama.sh" start; exit 0 ;; --ollama-window|--ollama-term)             run_sub_script "manage_ollama.sh" start-window; exit 0 ;;
--ollama-stop)              run_sub_script "manage_ollama.sh" stop; exit 0 ;; --ollama-restart)           run_sub_script "manage_ollama.sh" restart; exit 0 ;; --ollama-chat)              shift; run_sub_script "manage_ollama.sh" chat "$@"; exit 0 ;; --ollama-voice|--ollama-voice-chat) shift; run_sub_script "manage_ollama.sh" voice "$@"; exit 0 ;; --ollama-audio|--ollama-recordings) run_sub_script "manage_ollama.sh" audio; exit 0 ;; --ollama-logs)              run_sub_script "manage_ollama.sh" logs; exit 0 ;; --ollama-status)            run_sub_script "manage_ollama.sh" status; exit 0 ;; 58) [ -z "$2" ] && manage_ollama || run_sub_script "manage_ollama.sh" "${2/1/start}"; exit 0 ;; --open-webui|--webui|webui|open-webui|--openwebui) shift; run_sub_script "manage_open_webui.sh" "$@"; exit 0 ;; --harmony|--mp-harmony|harmony|mp-harmony|--harmony-agent) shift; run_sub_script "manage_harmony_agent.sh" "$@"; exit 0 ;; --harmony-voice|--voice-talk|voice-talk|--harmony-voice-chat) run_sub_script "manage_harmony_agent.sh" voice; exit 0 ;; --harmony-audio|--harmony-recordings) run_sub_script "manage_harmony_agent.sh" audio; exit 0 ;; --harmony-archive) shift; "${MP_PY_BIN:-python3}" "$SCRIPT_DIR/scripts/mp_harmony_archive.py" "${@:-sync}"; exit $? ;; --daily-report|--report-daily) shift; "${MP_PY_BIN:-python3}" "$SCRIPT_DIR/scripts/mp_report_generator.py" --kind daily "$@"; exit $? ;; --monthly-report|--report-monthly) shift; "${MP_PY_BIN:-python3}" "$SCRIPT_DIR/scripts/mp_report_generator.py" --kind monthly "$@"; exit $? ;; --yearly-report|--report-yearly) shift; "${MP_PY_BIN:-python3}" "$SCRIPT_DIR/scripts/mp_report_generator.py" --kind yearly "$@"; exit $? ;; --report-status|--reporter-status) shift; bash "$SCRIPT_DIR/scripts/mp_scheduled_reporter.sh" --status "$@"; exit $? ;; --daily-email|--email-report|--email-briefing) shift; bash "$SCRIPT_DIR/scripts/mp_email_manager.sh" "$@"; exit $? ;; --opencode-progress|--agent-progress|--progress-report) shift; bash "$SCRIPT_DIR/scripts/mp_opencode_progress_reporter.sh" "${@:-status}"; exit $? ;; --error-log|--view-errors|--mp-error) shift; bash "$SCRIPT_DIR/scripts/mp_logging.sh" --tail "$@"; exit $? ;; 26|--reports|--mix-reports|--mp-reporter|--reporter) shift || true; manage_mix_reports_menu "$@"; exit 0 ;; --backup|--cloud-backup|9)  shift || true; run_sub_script "backup_mix_archive.sh" "$@"; exit 0 ;; --alarm*|alarm*|18)         shift || true; _run_tool "alarm.sh" "$@" ;; --congen*|congen*|*kdeconnect*) shift || true; _run_tool "Congen" "$@" ;; 56) case "$2" in 2) launch_wan2gp_terminal "4.5"; exit 0 ;; 3) run_sub_script "wan2gp.sh" stop; exit 0 ;; 25) shift 2; run_wan2gp_tts_batch "$@"; exit 0 ;; esac ;; esac
manage_integrity_and_verification() {
while :; do local opts=("1|Manage Audio Integrity Checksums|(SHA-256 Manifest & Verification)" "2|Verify FLAC Files for Integrity & Corruption|(Verify_FLAC_Files.sh)" "3|Lossless Legitimacy & Spectral Cutoff Inspector|(Detect Fake FLACs / MP3 Transcodes)" "4|Run Non-Destructive Bit-Rot Scrub on All Mix Archives|(scrub_mix_archive.sh)" "5|Automated Background Bit-Rot Scrub Timer|(Systemd User Timer)" "6|View Bit-Rot Scrub History & Logs|(VERIFY_LOGS)" "0|Return to Main Menu|(or Esc / q)"); run_interactive_submenu "AUDIO INTEGRITY, BIT-ROT SCRUB & FLAC VERIFICATION" "" opts 0; case "$REPLY" in 1) manage_audio_checksums ;; 2) echo -e "\n${BOLD}${YELLOW}Starting FLAC Integrity Scan...${NC}\n"; run_sub_script "Verify_FLAC_Files.sh"; press_enter ;; 3) [ -f "$SCRIPT_DIR/scripts/verify_lossless_spectral.py" ] && python3 "$SCRIPT_DIR/scripts/verify_lossless_spectral.py" || echo -e "\n${RED}Error: verify_lossless_spectral.py not found!${NC}"; press_enter ;; 4) echo -e "\n${BOLD}${YELLOW}Starting Non-Destructive Bit-Rot Scrub...${NC}\n"; run_sub_script "scrub_mix_archive.sh"; press_enter ;; 5) echo -e "\n${BOLD}${MAGENTA}--- Automated Background Bit-Rot Scrub Timer (Systemd) ---${NC}"; run_sub_script "scrub_mix_archive.sh" --timer-status; local t_opts=("1|Install & Enable Weekly Scrub Timer|(Sundays 03:00 AM)" "2|Disable & Uninstall Scrub Timer|" "0|Back|(or Esc)"); run_interactive_submenu "Automated Bit-Rot Scrub Timer" "" t_opts 0; [ "$REPLY" = "1" ] && run_sub_script "scrub_mix_archive.sh" --install-timer; [ "$REPLY" = "2" ] && run_sub_script "scrub_mix_archive.sh" --uninstall-timer; press_enter ;; 6) run_sub_script "scrub_mix_archive.sh" --logs; press_enter ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1 ;; esac; done
}
manage_storage_and_archive_config() {
while true; do local a_disp="${RED}Not Configured${NC} ${DIM}(Root: ${SCRIPT_DIR}/MIX_ARCHIVE)${NC}"; is_mix_archive_configured && a_disp="${GREEN}${MIX_ARCHIVE_DIR}${NC}"; local x_disp="${EXTRA_MIX_ARCHIVE_DIRS:+\n  Extra Archives  : ${CYAN}${EXTRA_MIX_ARCHIVE_DIRS}${NC}}"; local opts=("1|Show Mix Storage Drive Space Remaining|(All Configured Mix Drives)" "2|Show All Attached Drives Space Remaining|(Get_All_Drive_Space.sh)" "3|Refresh Archive Status & File Counts|(Rescan WAVs, FLACs & Tracklists)" "4|Rescan Mix Archive Folders|(Refresh configured archive folders and mix inventory)" "5|Configure Mix Archive Storage Locations|(Primary & Multiple Folders)" "6|Clone Entire Mix Archive Folders to New Destination|(MP_Mix_Archive_Cloner)" "0|Return to Main Menu|(or Esc / q)"); run_interactive_submenu "STORAGE MANAGEMENT & ARCHIVE CONFIGURATION" "  Primary Archive : ${a_disp}${x_disp}\n" opts 0; case "$REPLY" in 1) show_mix_drive_space ;; 2) echo -e "\n${BOLD}${YELLOW}Scanning Drive Space Across Attached Storage...${NC}\n"; run_sub_script "Get_All_Drive_Space.sh"; press_enter ;; 3) echo -e "\n${BOLD}${YELLOW}Rescanning Mix Archive Status & File Counts across all drives...${NC}\n"; clear_archive_dir_cache; invalidate_archive_stats_cache; show_stats --force; save_header_cache 2>/dev/null || true; echo -e "\n${GREEN}✓ Archive status, file counts, and cache successfully refreshed.${NC}\n"; press_enter "Press [Enter] to return to Storage Management Menu..." ;; 4) if ! is_mix_archive_configured; then echo -e "\n${YELLOW}Configure a primary Mix Archive folder before rescanning archives.${NC}\n"; configure_mix_archive_folder; continue; fi; echo -e "\n${BOLD}${YELLOW}Rescanning all configured Mix Archive folders...${NC}\n"; clear_archive_dir_cache; invalidate_archive_stats_cache; local rescan_dirs=(); while IFS= read -r rescan_dir; do [ -n "$rescan_dir" ] && rescan_dirs+=("$rescan_dir"); done < <(get_all_mix_archive_dirs --refresh); if ((${#rescan_dirs[@]} == 0)); then echo -e "${YELLOW}No configured Mix Archive folders are currently available to scan.${NC}\n"; else printf 'Scanning %d configured archive folder(s):\n' "${#rescan_dirs[@]}"; printf '  • %s\n' "${rescan_dirs[@]}"; show_stats --force; save_header_cache 2>/dev/null || true; echo -e "\n${GREEN}✓ Configured Mix Archive folders and inventory successfully rescanned.${NC}\n"; fi; press_enter "Press [Enter] to return to Storage Management Menu..." ;; 5|13) configure_mix_archive_folder ;; 6|clone|cloner) run_sub_script "MP_Mix_Archive_Cloner.sh"; press_enter ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1 ;; esac; done
}
_mp_rescan_archive_run() {
# Headless form of Storage Management > Option 4, "Rescan Mix Archive
# Folders". The tray calls it with --rescan-archive; keeping the scan here
# means the console and the tray cannot disagree about what a rescan covers.
# Output is one RESCAN_* key per line so the caller can report the result
# without parsing the themed console text.
local rescan_detail="" rescan_status="ok"
if ! is_mix_archive_configured; then
    rescan_status="error"
    rescan_detail="No Mix Archive folder is configured."
else
    clear_archive_dir_cache
    invalidate_archive_stats_cache
    # Play DJ Mixes reads archive_scan_cache.json. A rescan has to drop that
    # list too, or the player keeps the playlist from before this scan.
    rm -f "$HOME/.config/mix-manager/archive_scan_cache.json" \
          "$HOME/.config/mix-manager/archive_scan_cache.tmp" 2>/dev/null || true
    local -a rescan_dirs=()
    while IFS= read -r rescan_dir; do
        [ -n "$rescan_dir" ] && rescan_dirs+=("$rescan_dir")
    done < <(get_all_mix_archive_dirs --refresh)
    if [ "${#rescan_dirs[@]}" -eq 0 ]; then
        rescan_status="error"
        rescan_detail="No configured Mix Archive folders are currently available to scan."
    fi
fi
if [ "$rescan_status" = "ok" ]; then
    show_stats --force >/dev/null 2>&1 || true
    save_header_cache 2>/dev/null || true
    # show_stats fills the cached block. Parse the counts back out of it so
    # the tray notice reports the same numbers the console header shows. The
    # block is colourised, and an ANSI sequence contains digits of its own
    # (\033[1m starts with 1), so strip the colour first or every count would
    # read as the first digit of a style code.
    local core="${_CACHED_STATS_CORE:-}" folders=0 flacs=0 wavs=0 pending=0 missing=0
    core="$(printf '%s' "$core" | LC_ALL=C sed -E $'s/\033\\[[0-9;?]*[ -/]*[@-~]//g')"
    folders="${#rescan_dirs[@]}"
    local num_re='([0-9][0-9,]*)'
    if [[ "$core" =~ "Total FLAC Files Generated:"[^0-9]*$num_re ]]; then flacs="${BASH_REMATCH[1]//,/}"; fi
    if [[ "$core" =~ "Archive Directory WAVs (Converted):"[^0-9]*$num_re ]]; then wavs="${BASH_REMATCH[1]//,/}"; fi
    if [[ "$core" =~ "Root Directory WAVs (Pending Conversion):"[^0-9]*$num_re ]]; then pending="${BASH_REMATCH[1]//,/}"; fi
    if [[ "$core" =~ "FLAC Files Missing Tracklists:"[^0-9]*$num_re ]]; then missing="${BASH_REMATCH[1]//,/}"; fi
    printf 'RESCAN_STATUS=%s\n' "$rescan_status"
    printf 'RESCAN_FOLDERS=%s\n' "$folders"
    printf 'RESCAN_FLACS=%s\n' "$flacs"
    printf 'RESCAN_WAVS=%s\n' "$wavs"
    printf 'RESCAN_PENDING_WAVS=%s\n' "$pending"
    printf 'RESCAN_MISSING_TRACKLISTS=%s\n' "$missing"
    printf 'RESCAN_DIRS=%s\n' "$(IFS=';'; printf '%s' "${rescan_dirs[*]}")"
    return 0
fi
printf 'RESCAN_STATUS=%s\n' "$rescan_status"
printf 'RESCAN_DETAIL=%s\n' "$rescan_detail"
return 1
}
case "${1:-}" in
--rescan-archive|rescan-archive)
    _mp_rescan_archive_run
    exit $?
    ;;
esac
_dj_json_field() {
    JSON_TEXT="$1" python3 -c 'import json, os, sys
raw = os.environ.get("JSON_TEXT", "")
try:
    data = json.loads(raw)
except Exception:
    print("")
    raise SystemExit(0)
val = data.get(sys.argv[1], "")
if isinstance(val, bool):
    print("true" if val else "false")
elif val is None:
    print("")
else:
    print(val)
' "$2"
}
_dj_show_path() {
    local value="$1"
    printf '%s' "${value//$'\x1f'/' / '}"
}
_dj_menu_label() {
    local value="$1"
    value="${value//|/ /}"
    value="${value//$'\x1f'/' / '}"
    printf '%s' "$value"
}
_dj_load_tree() {
    local err rc=0 tsv line kind path name parent count_a count_b
    _TP_KIND=()
    _TP_PATH=()
    _TP_NAME=()
    _TP_PARENT=()
    _TP_A=()
    _TP_B=()
    err="$(mktemp "${TMPDIR:-/tmp}/mp-dj-tree.XXXXXX" 2>/dev/null)" || err=""
    if [ -n "$err" ]; then
        tsv="$(generate_dj_playlist_from_history --list-playlist-tree --tsv 2>"$err")" || rc=$?
    else
        tsv="$(generate_dj_playlist_from_history --list-playlist-tree --tsv 2>/dev/null)" || rc=$?
    fi
    if [ "$rc" -ne 0 ]; then
        echo -e "\n${RED}$(cat "$err" 2>/dev/null || printf '%s' "$tsv")${NC}"
        [ -n "$err" ] && rm -f "$err"
        return 1
    fi
    [ -n "$err" ] && rm -f "$err"
    while IFS=$'\t' read -r kind path name parent count_a count_b || [ -n "$kind" ]; do
        [ -n "$kind" ] || continue
        _TP_KIND+=("$kind")
        _TP_PATH+=("$path")
        _TP_NAME+=("$name")
        _TP_PARENT+=("$parent")
        _TP_A+=("$count_a")
        _TP_B+=("$count_b")
    done <<< "$tsv"
    return 0
}
_dj_commit_artist_playlist() {
    local artist="$1" playlist="$2" allow_suggest="${3:-1}"
    local result rc=0 reason message err sug_line sug_artist sug_count
    local -a sug_opts=() sug_names=()
    local sug_n=0
    err="$(mktemp "${TMPDIR:-/tmp}/mp-dj-artist.XXXXXX" 2>/dev/null)" || err=""
    result="$(generate_dj_playlist_from_history --artist "$artist" --playlist-name "$playlist" --json 2>"${err:-/dev/null}")" || rc=$?
    reason="$(_dj_json_field "$result" reason)"
    message="$(_dj_json_field "$result" message)"
    if [ "$reason" = "running" ]; then
        echo -e "\n${YELLOW}${message}${NC}"
        local close_answer=""
        read -r -p "Close DJ now and write the playlist? [y/N]: " close_answer
        if [[ ! "$close_answer" =~ ^[Yy]$ ]]; then
            [ -n "$err" ] && rm -f "$err"
            echo -e "${BLUE}Playlist was not written.${NC}"
            press_enter
            return 0
        fi
        result="$(generate_dj_playlist_from_history --artist "$artist" --playlist-name "$playlist" --close-dj --json 2>"${err:-/dev/null}")" || rc=$?
        reason="$(_dj_json_field "$result" reason)"
        message="$(_dj_json_field "$result" message)"
    fi
    if [ "$reason" = "no_match" ] && [ "$allow_suggest" = "1" ]; then
        while IFS=$'\t' read -r sug_artist sug_count || [ -n "${sug_artist:-}" ]; do
            [ -n "$sug_artist" ] || continue
            sug_n=$((sug_n + 1))
            sug_opts+=("${sug_n}|$(_dj_menu_label "$sug_artist")|(${sug_count} tracks)")
            sug_names+=("$sug_artist")
        done < <(generate_dj_playlist_from_history --suggest-artists "$artist" --tsv 2>/dev/null)
        echo -e "\n${YELLOW}${message:-No tracks use that exact artist name.}${NC}"
        if [ "$sug_n" -gt 0 ]; then
            sug_opts+=("0|Return|(or Esc / q)")
            run_interactive_submenu "ARTIST NAMES FOUND IN THE DJ COLLECTION" "  ${DIM}No exact match. Choose an artist for playlist '${playlist}'.${NC}\n" sug_opts 0
            case "$REPLY" in
                0|[qQ]|[eE][xX][iI][tT]|ESC) [ -n "$err" ] && rm -f "$err"; return 0 ;;
            esac
            if [[ "$REPLY" =~ ^[0-9]+$ ]] && [ "$REPLY" -ge 1 ] && [ "$REPLY" -le "$sug_n" ]; then
                [ -n "$err" ] && rm -f "$err"
                _dj_commit_artist_playlist "${sug_names[$((REPLY - 1))]}" "$playlist" 0
                return $?
            fi
        fi
        [ -n "$err" ] && rm -f "$err"
        press_enter
        return 0
    fi
    [ -n "$err" ] && rm -f "$err"
    if [ -z "$reason" ] && [ -z "$message" ] && [ -n "$err" ]; then
        message="$(cat "$err" 2>/dev/null || true)"
    fi
    if [ "$reason" = "written" ] || [ "$reason" = "unchanged" ]; then
        echo -e "\n${GREEN}"
        printf '%s\n' "${message:-Playlist written.}"
        echo -e "${NC}"
    elif [ -n "$message" ]; then
        echo -e "\n${RED}"
        printf '%s\n' "$message"
        echo -e "${NC}"
    elif [ -n "$result" ]; then
        echo -e "\n${RED}"
        printf '%s\n' "$result"
        echo -e "${NC}"
    else
        echo -e "\n${RED}The DJ collection could not be updated.${NC}"
    fi
    press_enter
    return 0
}
_dj_create_artist_playlist() {
    local artist="" playlist=""
    echo ""
    read -r -e -p "Artist name: " artist
    artist="${artist#\"}"; artist="${artist%\"}"
    artist="${artist#\'}"; artist="${artist%\'}"
    if [ -z "$artist" ]; then
        echo -e "${BLUE}Cancelled.${NC}"
        sleep 0.6
        return 0
    fi
    read -r -e -p "Playlist name to create: " playlist
    playlist="${playlist#\"}"; playlist="${playlist%\"}"
    playlist="${playlist#\'}"; playlist="${playlist%\'}"
    if [ -z "$playlist" ]; then
        echo -e "${BLUE}Cancelled. A playlist name is required.${NC}"
        sleep 0.8
        return 0
    fi
    _dj_commit_artist_playlist "$artist" "$playlist" 1
}
_dj_choose_playlist() {
    local title="$1"
    _dj_choose_playlist_level "" "$title"
}
_dj_choose_playlist_level() {
    local parent="$1" title="$2"
    while true; do
        local -a opts=() act_kind=() act_path=() act_name=()
        local n=0 i label hint folder_header=0 playlist_header=0
        _dj_load_tree || { press_enter; return 1; }
        for i in "${!_TP_KIND[@]}"; do
            [ "${_TP_KIND[$i]}" = "FOLDER" ] || continue
            [ "${_TP_PARENT[$i]}" = "$parent" ] || continue
            if [ "$folder_header" -eq 0 ]; then
                opts+=("SECTION|PLAYLIST FOLDERS|")
                folder_header=1
            fi
            n=$((n + 1))
            label="$(_dj_menu_label "${_TP_NAME[$i]}")"
            hint="${_TP_A[$i]} playlists"
            [ "${_TP_B[$i]}" != "0" ] && [ -n "${_TP_B[$i]}" ] && hint="${hint}, ${_TP_B[$i]} folders"
            opts+=("${n}|${label}|(${hint})")
            act_kind+=("FOLDER")
            act_path+=("${_TP_PATH[$i]}")
            act_name+=("${_TP_NAME[$i]}")
        done
        for i in "${!_TP_KIND[@]}"; do
            [ "${_TP_KIND[$i]}" = "PLAYLIST" ] || continue
            [ "${_TP_PARENT[$i]}" = "$parent" ] || continue
            if [ "$playlist_header" -eq 0 ]; then
                opts+=("SECTION|PLAYLISTS IN THIS FOLDER|")
                playlist_header=1
            fi
            n=$((n + 1))
            label="$(_dj_menu_label "${_TP_NAME[$i]}")"
            opts+=("${n}|${label}|(${_TP_A[$i]} tracks)")
            act_kind+=("PLAYLIST")
            act_path+=("${_TP_PATH[$i]}")
            act_name+=("${_TP_NAME[$i]}")
        done
        if [ "$n" -eq 0 ]; then
            echo -e "\n${YELLOW}This folder has no playlists to choose.${NC}"
            press_enter
            return 1
        fi
        opts+=("0|Return|(or Esc / q)")
        run_interactive_submenu "$title" "" opts 0
        case "$REPLY" in
            0|[qQ]|[eE][xX][iI][tT]|ESC) return 1 ;;
        esac
        if [[ "$REPLY" =~ ^[0-9]+$ ]] && [ "$REPLY" -ge 1 ] && [ "$REPLY" -le "$n" ]; then
            local idx=$((REPLY - 1))
            if [ "${act_kind[$idx]}" = "FOLDER" ]; then
                _dj_choose_playlist_level "${act_path[$idx]}" "DJ PLAYLISTS — ${act_name[$idx]}" && return 0
            else
                _TP_CHOSEN_PATH="${act_path[$idx]}"
                _TP_CHOSEN_NAME="${act_name[$idx]}"
                return 0
            fi
        else
            echo -e "\n${RED}Invalid option!${NC}"
            sleep 1
        fi
    done
}
_dj_rename_playlist() {
    local new_name="" confirm="" result reason message
    _dj_choose_playlist "RENAME A DJ PLAYLIST" || return 0
    echo ""
    echo -e "  ${BOLD}Selected:${NC} ${CYAN}${_TP_CHOSEN_NAME}${NC}"
    read -r -e -p "New playlist name: " new_name
    new_name="${new_name#\"}"; new_name="${new_name%\"}"
    if [ -z "$new_name" ]; then
        echo -e "${BLUE}Cancelled.${NC}"
        sleep 0.6
        return 0
    fi
    read -r -p "Rename '${_TP_CHOSEN_NAME}' to '${new_name}'? [y/N]: " confirm
    if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
        echo -e "${BLUE}Cancelled.${NC}"
        sleep 0.6
        return 0
    fi
    result="$(generate_dj_playlist_from_history --rename-playlist "$_TP_CHOSEN_PATH" --playlist-name "$new_name" --json 2>/dev/null)" || true
    reason="$(_dj_json_field "$result" reason)"
    message="$(_dj_json_field "$result" message)"
    if [ "$reason" = "running" ]; then
        echo -e "\n${YELLOW}${message}${NC}"
        read -r -p "Close DJ now and rename the playlist? [y/N]: " confirm
        if [[ "$confirm" =~ ^[Yy]$ ]]; then
            result="$(generate_dj_playlist_from_history --rename-playlist "$_TP_CHOSEN_PATH" --playlist-name "$new_name" --close-dj --json 2>/dev/null)" || true
            reason="$(_dj_json_field "$result" reason)"
            message="$(_dj_json_field "$result" message)"
        else
            echo -e "${BLUE}Playlist was not renamed.${NC}"
            press_enter
            return 0
        fi
    fi
    if [ "$reason" = "renamed" ] || [ "$reason" = "unchanged" ]; then
        echo -e "\n${GREEN}"; printf '%s\n' "${message:-Renamed.}"; echo -e "${NC}"
    else
        echo -e "\n${RED}"; printf '%s\n' "${message:-Could not rename the playlist.}"; echo -e "${NC}"
    fi
    press_enter
}
_dj_remove_playlist() {
    local confirm="" result reason message
    _dj_choose_playlist "REMOVE A DJ PLAYLIST" || return 0
    echo ""
    read -r -p "Remove playlist '${_TP_CHOSEN_NAME}'? Audio files stay in the collection. [y/N]: " confirm
    if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
        echo -e "${BLUE}Cancelled.${NC}"
        sleep 0.6
        return 0
    fi
    result="$(generate_dj_playlist_from_history --remove-playlist "$_TP_CHOSEN_PATH" --json 2>/dev/null)" || true
    reason="$(_dj_json_field "$result" reason)"
    message="$(_dj_json_field "$result" message)"
    if [ "$reason" = "running" ]; then
        echo -e "\n${YELLOW}${message}${NC}"
        read -r -p "Close DJ now and remove the playlist? [y/N]: " confirm
        if [[ "$confirm" =~ ^[Yy]$ ]]; then
            result="$(generate_dj_playlist_from_history --remove-playlist "$_TP_CHOSEN_PATH" --close-dj --json 2>/dev/null)" || true
            reason="$(_dj_json_field "$result" reason)"
            message="$(_dj_json_field "$result" message)"
        else
            echo -e "${BLUE}Playlist was not removed.${NC}"
            press_enter
            return 0
        fi
    fi
    if [ "$reason" = "removed" ]; then
        echo -e "\n${GREEN}"; printf '%s\n' "${message:-Removed.}"; echo -e "${NC}"
    else
        echo -e "\n${RED}"; printf '%s\n' "${message:-Could not remove the playlist.}"; echo -e "${NC}"
    fi
    press_enter
}
_dj_show_playlist() {
    local path="$1" name="$2"
    clear
    echo -e "${BOLD}${MAGENTA}${S70}${NC}"
    echo -e "${BOLD}${MAGENTA}  DJ PLAYLIST — ${name}${NC}"
    echo -e "${BOLD}${MAGENTA}${S70}${NC}\n"
    generate_dj_playlist_from_history --show-playlist "$path" || echo -e "${RED}Could not read that playlist.${NC}"
    echo ""
    press_enter
}
_dj_browse_playlist_level() {
    local parent="$1" title="$2"
    while true; do
        local -a opts=() act_kind=() act_path=() act_name=()
        local n=0 i label hint folder_header=0 playlist_header=0
        _dj_load_tree || { press_enter; return 1; }
        for i in "${!_TP_KIND[@]}"; do
            [ "${_TP_KIND[$i]}" = "FOLDER" ] || continue
            [ "${_TP_PARENT[$i]}" = "$parent" ] || continue
            if [ "$folder_header" -eq 0 ]; then
                opts+=("SECTION|PLAYLIST FOLDERS|")
                folder_header=1
            fi
            n=$((n + 1))
            label="$(_dj_menu_label "${_TP_NAME[$i]}")"
            hint="${_TP_A[$i]} playlists"
            [ "${_TP_B[$i]}" != "0" ] && [ -n "${_TP_B[$i]}" ] && hint="${hint}, ${_TP_B[$i]} folders"
            opts+=("${n}|${label}|(${hint})")
            act_kind+=("FOLDER")
            act_path+=("${_TP_PATH[$i]}")
            act_name+=("${_TP_NAME[$i]}")
        done
        for i in "${!_TP_KIND[@]}"; do
            [ "${_TP_KIND[$i]}" = "PLAYLIST" ] || continue
            [ "${_TP_PARENT[$i]}" = "$parent" ] || continue
            if [ "$playlist_header" -eq 0 ]; then
                opts+=("SECTION|PLAYLISTS IN THIS FOLDER|")
                playlist_header=1
            fi
            n=$((n + 1))
            label="$(_dj_menu_label "${_TP_NAME[$i]}")"
            opts+=("${n}|${label}|(${_TP_A[$i]} tracks)")
            act_kind+=("PLAYLIST")
            act_path+=("${_TP_PATH[$i]}")
            act_name+=("${_TP_NAME[$i]}")
        done
        if [ "$n" -eq 0 ]; then
            echo -e "\n${YELLOW}This folder has no playlists and no folders inside it.${NC}"
            press_enter
            return 0
        fi
        opts+=("0|Return|(or Esc / q)")
        run_interactive_submenu "$title" "" opts 0
        case "$REPLY" in
            0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
        esac
        if [[ "$REPLY" =~ ^[0-9]+$ ]] && [ "$REPLY" -ge 1 ] && [ "$REPLY" -le "$n" ]; then
            local idx=$((REPLY - 1))
            if [ "${act_kind[$idx]}" = "FOLDER" ]; then
                _dj_browse_playlist_level "${act_path[$idx]}" "DJ PLAYLISTS — ${act_name[$idx]}"
            else
                _dj_show_playlist "${act_path[$idx]}" "${act_name[$idx]}"
            fi
        else
            echo -e "\n${RED}Invalid option!${NC}"
            sleep 1
        fi
    done
}
generate_dj_artist_playlist_menu() {
    local hdr path running status
    if ! resolve_dj_playlist_generator >/dev/null; then
        echo -e "\n${RED}Error: generate_dj_playlist_from_history.py was not found in scripts/.${NC}"
        press_enter
        return 1
    fi
    while true; do
        status="$(generate_dj_playlist_from_history --collection-status 2>/dev/null || true)"
        path="$(printf '%s\n' "$status" | sed -n 's/^PATH: //p')"
        running="$(printf '%s\n' "$status" | sed -n 's/^RUNNING: //p')"
        if [ -n "$path" ]; then
            hdr="  ${BOLD}Collection:${NC} ${CYAN}${path}${NC}\n"
            if [ "$running" = "yes" ]; then
                hdr+="  ${BOLD}DJ:${NC}    ${YELLOW}Running — close it before a playlist is written${NC}\n"
            else
                hdr+="  ${BOLD}DJ:${NC}    ${GREEN}Not running${NC}\n"
            fi
        else
            hdr="  ${YELLOW}collection.nml was not found. Set DJ_COLLECTION_PATH in config.env.${NC}\n"
        fi
        local opts=(
            "1|Create Playlist from Artist Name|(Name in the artist field or the title. An existing playlist gains the missing tracks)"
            "2|Rename a DJ Playlist|(Open the folder, pick the playlist, type the new name)"
            "3|Remove a DJ Playlist|(Open the folder, then remove that playlist)"
            "4|View Playlist Folders|(Open a folder to see the playlists inside it)"
            "0|Return to Tracklist Menu|(or Esc / q)"
        )
        run_interactive_submenu "Generate DJ Playlist from Music Artist" "$hdr" opts 0
        case "$REPLY" in
            1|create|artist) _dj_create_artist_playlist ;;
            2|rename) _dj_rename_playlist ;;
            3|remove|delete) _dj_remove_playlist ;;
            4|folders|view|browse) _dj_browse_playlist_level "" "DJ PLAYLIST FOLDERS" ;;
            0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
            *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1 ;;
        esac
    done
}
manage_tracklist_suite() {
local f py_exp="$SCRIPT_DIR/scripts/export_chapters.py" py_id="$SCRIPT_DIR/scripts/identify_mix_tracks.py"; while true; do local opts=("1|Tracklist Management Suite|(Browse, Search, View, Export HTML & PDF)" "2|Search for Mix & Auto-Play with Live Tracklist View|(MP Audio Player)" "3|Scan & Generate Missing Tracklists|(Check_Find_Tracklists.sh)" "4|Generate Master Tracklist HTML Index|(Generate_Master_Tracklist.sh)" "5|Launch MusicBrainz Picard Meta Tag Editor|(Auto-install if missing)" "6|Export YouTube & SoundCloud Chapters|(export_chapters.py - Timestamps / CUE / MD)" "7|Auto-Identify Unknown Tracks via Audio Fingerprinting|(identify_mix_tracks.py - AcoustID / Shazam)" "8|Extract Tracklist from DJ History Files by Range|(DJ .nml History)" "9|Read Tracklist Out Loud with MP Harmony Agent|(Stephen Hawking voice • saves audio to MP_TRACKLISTS_VOICED)" "10|Generate DJ Playlist from Music Artist|(Scan the DJ collection for one artist)" "0|Return to Main Menu|(or Esc / q)"); run_interactive_submenu "TRACKLIST MANAGEMENT, SCANNING & METADATA SUITE" "" opts 0; case "$REPLY" in 1) manage_tracklists ;; 2) search_and_play_mix ;; 3) echo -e "\n${BOLD}${YELLOW}Scanning & Generating Missing Tracklists...${NC}\n"; run_sub_script "Check_Find_Tracklists.sh"; press_enter ;; 4) echo -e "\n${BOLD}${YELLOW}Starting Master Tracklist HTML Generation...${NC}\n"; [ -f "$SCRIPT_DIR/scripts/Generate_Master_Tracklist.sh" ] && bash "$SCRIPT_DIR/scripts/Generate_Master_Tracklist.sh" || run_sub_script "Generate_Master_Tracklist.sh"; press_enter ;; 5) launch_or_install_picard ;; 6) echo -e "\n${BOLD}${BLUE}=== EXPORT YOUTUBE & SOUNDCLOUD CHAPTERS ===${NC}\n"; read -r -p "Enter path to tracklist .txt or .cue file: " f; f="${f#[\'\"]}"; f="${f%[\'\"]}"; [ -f "$f" ] && python3 "$py_exp" "$f" --format all --clipboard || echo -e "${RED}Error: File not found.${NC}"; press_enter ;; 7) echo -e "\n${BOLD}${BLUE}=== AUTO-IDENTIFY TRACKS VIA AUDIO FINGERPRINTING ===${NC}\n"; read -r -p "Enter path to mix audio file: " f; f="${f#[\'\"]}"; f="${f%[\'\"]}"; [ -f "$f" ] && python3 "$py_id" "$f" || echo -e "${RED}Error: File not found.${NC}"; press_enter ;; 8) extract_tracklist_from_dj_history ;; 9|narrate|read-aloud|read-aloud-tracklist|tts) narrate_tracklist_with_harmony ;; 10|artist-playlist|dj-artist|generate-dj-artist) generate_dj_artist_playlist_menu ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1 ;; esac; done
}
generate_archive_folder_playlists_menu() {
ensure_playlists_generated_dirs; local p="$SCRIPT_DIR/scripts/generate_archive_folder_playlists.py"; [ -f "$p" ] || p="$SCRIPT_DIR/scripts/generate_archive_folder_playlists.py"; [ -f "$p" ] && python3 "$p" || { echo -e "${RED}Error: generate_archive_folder_playlists.py not found!${NC}"; press_enter; }
}
manage_playlists_and_history() {
local t_ver rb py_rb="$SCRIPT_DIR/scripts/export_rekordbox_playlist.py"; t_ver="$(get_dj_version_mac 2>/dev/null)"; t_ver="${t_ver//$'\r'/}"; t_ver="${t_ver//$'\n'/}"; while true; do local opts=("1|Custom Mix Playlists Suite|(.m3u / .m3u8 / .xspf - Create, Edit & Launch)" "2|Generate Mix Archive Folder Playlists|(.m3u / .m3u8 / .xspf ➔ PLAYLISTS_GENERATED)" "3|Generate Playlist from History Files on DJ ${t_ver:-3}|(Key Sorted / Decks Ready)" "4|Export Favorites DJ Set|(Local folder / SMB + Tracklist + DJ playlist)" "5|Listen to Your Top 5 Tracks Right Now|$(get_top_5_status_badge)" "6|Export Playlists / DJ History to Pioneer Rekordbox XML|(export_rekordbox_playlist.py)" "7|Open a Playlist in the MP Audio Player|(.m3u / .m3u8 / .xspf / .pls / .json — from any folder, replaces the open list)" "8|Export the MP Audio Player Playlist|(M3U / M3U8 / XSPF / PLS / JSON — honours a search filter)" "0|Return to Main Menu|(or Esc / q)"); run_interactive_submenu "CUSTOM PLAYLISTS & DJ HISTORY SUITE" "" opts 0; case "$REPLY" in 1) manage_playlists_menu ;; 2) generate_archive_folder_playlists_menu ;; 3) generate_dj_playlist_from_history ;; 4|fav|favorites|export-favorites|dj-set) export_favorites_dj_set; press_enter ;; 5|top5|top-5|top|special) manage_top_5_tracks ;; 6) echo -e "\n${BOLD}${BLUE}=== EXPORT TO PIONEER REKORDBOX XML ===${NC}\n"; read -r -p "Enter path to DJ .nml, .m3u, or .m3u8 playlist: " rb; rb="${rb#[\'\"]}"; rb="${rb%[\'\"]}"; [ -f "$rb" ] && python3 "$py_rb" "$rb" || echo -e "${RED}Error: Playlist file not found.${NC}"; press_enter ;; 7|open-playlist|open) open_playlist_in_mp_player_cli ;; 8|export-playlist|export) export_playlist_from_mp_player_cli ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1 ;; esac; done
}
export_favorites_dj_set() {
local py="$SCRIPT_DIR/scripts/MP_Fav_Playlist_Track_Exporter.py"; local sh="$SCRIPT_DIR/scripts/MP_Fav_Playlist_Track_Exporter.sh"; [ ! -f "$py" ] && py="$SCRIPT_DIR/MP_Fav_Playlist_Track_Exporter.py"; if [ -f "$sh" ]; then bash "$sh" "$@"; elif [ -f "$py" ]; then "${MP_PY_BIN:-python3}" "$py" "$@"; else echo -e "\n${RED}Error: MP_Fav_Playlist_Track_Exporter was not found in scripts/!${NC}\n"; press_enter; return 1; fi
}
: "${_LAST_TOP_5_CHECK:=0}"; : "${_CACHED_TOP_5_BADGE:=}"
get_top_5_status_badge() {
local now="$EPOCHSECONDS"; [ -z "$now" ] && printf -v now '%(%s)T' -1 2>/dev/null; if (( (now - _LAST_TOP_5_CHECK) < 30 )) && [ -n "$_CACHED_TOP_5_BADGE" ]; then echo -e "$_CACHED_TOP_5_BADGE"; return 0; fi; _LAST_TOP_5_CHECK="$now"; local p="$SCRIPT_DIR/scripts/top_5_tracks_manager.py"; [ -f "$p" ] || p="$SCRIPT_DIR/top_5_tracks_manager.py"; _CACHED_TOP_5_BADGE="$([ -f "$p" ] && python3 "$p" --badge 2>/dev/null || echo -e "${YELLOW}[Unlock Mystery / Ready]${NC}")"; echo -e "$_CACHED_TOP_5_BADGE"
}
manage_top_5_tracks() {
local f; for f in "$SCRIPT_DIR/scripts/top_5_tracks_manager.py" "$SCRIPT_DIR/top_5_tracks_manager.py"; do [ -f "$f" ] && { python3 "$f"; return; }; done; for f in "$SCRIPT_DIR/scripts/manage_top_5_tracks.sh" "$SCRIPT_DIR/scripts/manage_top_5_tracks.sh"; do [ -x "$f" ] && { bash "$f"; return; }; done; echo -e "\n${RED}Error: top_5_tracks_manager.py was not found in scripts/!${NC}\n"; press_enter
}
manage_daws_suite() {
local opts=("1|Digital Audio Workstations (DAWs) Menu|(Reaper, Logic Pro, FL Studio, DJ, Ardour, Bitwig...)" "2|Open Mix WAV/FLAC Audio File in DAW|(Direct Mix Search/Select & Dispatch)" "0|Return to Main Menu|(or Esc / q)"); while true; do run_interactive_submenu "DIGITAL AUDIO WORKSTATIONS (DAWS) SUITE" "" opts 0; case "$REPLY" in 1) manage_daws ;; 2) open_mix_in_daw ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1 ;; esac; done
}
manage_dj_s4_midi_menu() {
save_config_setting "DJ_S4_NOTIFIED" "true"
touch "$HOME/.config/mix-manager/dj_s4_notified.flag" 2>/dev/null || true
local py_s4="$SCRIPT_DIR/scripts/dj_s4_midi.py"
[ ! -f "$py_s4" ] && py_s4="$SCRIPT_DIR/scripts/dj_s4_midi.py"
while true; do
local det_port="" det_raw="" det_details=""
if [ -f "$py_s4" ]; then
local det_line
det_line="$(python3 "$py_s4" --detect-line 2>/dev/null || true)"
IFS='|' read -r det_port det_raw det_details <<< "$det_line"
fi
local det_badge="${RED}Not Detected / Offline${NC}"
local port_badge="${DIM}auto-detect${NC} ${DIM}(searching...)${NC}"
if [ -n "$det_port" ]; then
det_badge="${GREEN}Detected & Connected${NC}"
port_badge="${CYAN}${det_port}${NC} ${DIM}(${det_raw:-rawmidi node missing})${NC}"
fi
local srv_badge="${RED}Disabled / Inactive${NC}" srv_pid=""
local pid_file="$HOME/.config/mix-manager/dj_s4_midi.pid"
if [ -f "$pid_file" ]; then
srv_pid="$(cat "$pid_file" 2>/dev/null || echo "")"
if [ -n "$srv_pid" ] && kill -0 "$srv_pid" 2>/dev/null; then
srv_badge="${GREEN}Enabled & Active (PID: ${srv_pid})${NC}"
else
rm -f "$pid_file" 2>/dev/null || true
fi
fi
local pl_badge="${DIM}Standby / Offline${NC}"
if [ -f "$HOME/.config/mix-manager/mp_audio_player.sock" ] || [ -f "$HOME/.config/mix-manager/mp_audio_player.port" ]; then
pl_badge="${GREEN}Connected to MP Audio Player${NC}"
fi
local s4_hdr="  • Hardware Unit         : ${BOLD}${WHITE}Native Instruments Kontrol S4${NC}\n"
s4_hdr+="  • ALSA Hardware Port    : ${port_badge}\n"
s4_hdr+="  • Hardware Status       : ${det_badge}\n"
s4_hdr+="  • MIDI Service Daemon   : ${srv_badge}\n"
s4_hdr+="  • Audio Player IPC      : ${pl_badge}\n"
s4_hdr+="  • MIDI Mode Shortcut    : Hold ${BOLD}${YELLOW}SHIFT + BROWSE${NC} (MK1) or ${BOLD}${YELLOW}SHIFT + PREVIEW${NC} (MK2)\n"
s4_hdr+="  • Supported in v0.5.4   : ${BOLD}${GREEN}Kontrol S4 Exclusively${NC}\n"
local s4_opts=(
"1|Enable Kontrol S4 MIDI Mapping Support|(Start Background Service & Save Setting)"
"2|Disable Kontrol S4 MIDI Mapping Support|(Stop Background Service & Save Setting)"
"3|Restart MIDI Controller Service / Rescan Port|(Re-detect the S4 card and reopen ALSA Rawmidi)"
"4|Interactive Live MIDI Monitor & Packet Test|(Real-Time Pitch Sliders, Buttons & Encoders)"
"5|View Kontrol S4 Getting Started User Guide|(Full Hardware Mapping Documentation)"
"6|Open Official Native Instruments PDF Manuals|(Controller Editor & S4 MK2 Guides)"
"0|Return to Previous Menu|(or Esc / q)"
)
run_interactive_submenu "DJ KONTROL S4 MIDI HARDWARE CONTROL & MAPPING (v0.5.4)" "$s4_hdr" s4_opts 0
local opt="$REPLY"
case "$opt" in
1)
echo -e "\n${BOLD}${CYAN}Starting Kontrol S4 MIDI Service...${NC}\n"
[ -f "$py_s4" ] && python3 "$py_s4" --start
save_config_setting "MIDI_CONTROL_ENABLED" "true"
save_config_setting "DJ_S4_NOTIFIED" "true"
play_sound_effect "storage" 2>/dev/null || true
sleep 1.5 ;;
2)
echo -e "\n${BOLD}${YELLOW}Stopping Kontrol S4 MIDI Service...${NC}\n"
[ -f "$py_s4" ] && python3 "$py_s4" --stop
save_config_setting "MIDI_CONTROL_ENABLED" "false"
sleep 1.5 ;;
3)
echo -e "\n${BOLD}${CYAN}Restarting Kontrol S4 MIDI Service...${NC}\n"
[ -f "$py_s4" ] && python3 "$py_s4" --restart
sleep 1.5 ;;
4|monitor|test)
echo -e "\n${BOLD}${YELLOW}Launching Interactive Live MIDI Monitor Console...${NC}\n"
local s4_was_running=0
if [ -n "$srv_pid" ] && kill -0 "$srv_pid" 2>/dev/null; then s4_was_running=1; fi
if [ "$s4_was_running" -eq 1 ]; then
echo -e "${DIM}Pausing the background service so the monitor can open the rawmidi port...${NC}\n"
[ -f "$py_s4" ] && python3 "$py_s4" --stop
fi
[ -f "$py_s4" ] && python3 "$py_s4" --monitor
if [ "$s4_was_running" -eq 1 ] && [ -f "$py_s4" ]; then
echo -e "\n${DIM}Resuming the background MIDI service...${NC}"
python3 "$py_s4" --start
fi
press_enter ;;
5|guide|help|manual)
clear
if [ -f "$py_s4" ]; then
python3 "$py_s4" --guide | ${PAGER:-less -R} 2>/dev/null || python3 "$py_s4" --guide
elif [ -f "$SCRIPT_DIR/docs/KONTROL_S4_USER_GUIDE.md" ]; then
cat "$SCRIPT_DIR/docs/KONTROL_S4_USER_GUIDE.md" | ${PAGER:-less -R} 2>/dev/null || cat "$SCRIPT_DIR/docs/KONTROL_S4_USER_GUIDE.md"
fi
press_enter ;;
6|pdf|manuals)
echo -e "\n${BOLD}${BLUE}=== OFFICIAL DJ KONTROL S4 PDF MANUALS ===${NC}\n"
local m1="$SCRIPT_DIR/docs/Controller_Editor_Manual_English.pdf"
local m2="$SCRIPT_DIR/docs/kontrol_s4_mk2_manual_english.pdf"
echo -e "  ${BOLD}1)${NC} Native Instruments Controller Editor Manual (206 pages):\n     ${CYAN}${m1}${NC}"
echo -e "  ${BOLD}2)${NC} Kontrol S4 MK2 Hardware & Setup Manual (233 pages):\n     ${CYAN}${m2}${NC}\n"
read -r -p "Select manual to open [1-2, or 0 to cancel]: " m_sel
if [ "$m_sel" = "1" ] && [ -f "$m1" ]; then
(xdg-open "$m1" &>/dev/null &) || echo "Path: $m1"
elif [ "$m_sel" = "2" ] && [ -f "$m2" ]; then
(xdg-open "$m2" &>/dev/null &) || echo "Path: $m2"
fi
sleep 1 ;;
0|[qQ]|ESC) return 0 ;;
*) echo -e "\n${RED}Invalid option!${NC}"; sleep 1 ;;
esac; done
}
# ------------------------------------------------------------------------------
# MP Mix Manager Audio Settings — pick the audio output device
#
# Lives under Studio Hardware (main option 19) as its own entry, never on the
# main page. The selection is written to config.env as MP_AUDIO_OUTPUT_DEVICE
# and MP Audio Player (and therefore every Liquid Player host, which runs it)
# resolves it in _configured_output_device() before the system default.
# ------------------------------------------------------------------------------
_mp_audio_device_list() {
# Print "<index>\t<name>" for every output-capable device PortAudio exposes.
# sounddevice is the same backend the players use, so the indices line up.
python3 - <<'PY' 2>/dev/null
import sounddevice as sd
try:
    devices = sd.query_devices()
    hostapis = sd.query_hostapis()
except Exception:
    raise SystemExit(1)
for idx, dev in enumerate(devices):
    if int(dev.get("max_output_channels", 0)) < 1:
        continue
    host = ""
    try:
        hi = int(dev.get("hostapi", -1))
        if 0 <= hi < len(hostapis):
            host = str(hostapis[hi].get("name", ""))
    except Exception:
        host = ""
    name = str(dev.get("name", "")).strip()
    print(f"{idx}\t{name}" + (f" [{host}]" if host else ""))
PY
}

_mp_audio_settings_current() {
local cur="${MP_AUDIO_OUTPUT_DEVICE:-}"
if [ -z "$cur" ]; then
    local cfg="${SCRIPT_DIR:-$PWD}/config.env"
    [ -f "$cfg" ] && cur="$(grep -E '^[[:space:]]*MP_AUDIO_OUTPUT_DEVICE=' "$cfg" 2>/dev/null | tail -1 | sed -E 's/^[^=]*=//; s/^"//; s/"$//')"
fi
[ -z "$cur" ] && cur="default"
printf '%s' "$cur"
}

manage_mp_audio_settings() {
while true; do
    local current devices opts=() i=1 line idx name default_idx=""
    current="$(_mp_audio_settings_current)"
    devices="$(_mp_audio_device_list)"
    if [ -z "$devices" ]; then
        echo -e "\n${RED}No audio output devices were reported.${NC}"
        echo -e "${YELLOW}Sounddevice/PortAudio may not be installed, or no sound server is running.${NC}"
        echo -e "Install the player requirements (pip install -r requirements.txt) and try again.\n"
        press_enter; return 1
    fi
    default_idx="$(python3 - <<'PY' 2>/dev/null
import sounddevice as sd
try:
    d = sd.default.device
    print(int(d[1] if isinstance(d, (list, tuple)) else d))
except Exception:
    print("")
PY
)"
    while IFS=$'\t' read -r idx name; do
        [ -z "$idx" ] && continue
        local mark=""
        [ "$idx" = "$default_idx" ] && mark=" • system default"
        case "$current" in
            "$idx"|"$name") mark="$mark • SELECTED" ;;
        esac
        # An exact name match also counts when the index moved after a replug.
        [ "$current" = "$name" ] && mark="$mark • SELECTED"
        opts+=("${i}|${name}${mark}|(device index ${idx})")
        i=$((i + 1))
    done <<< "$devices"
    opts+=("d|Use the System Default Device|(stop forcing a device; PortAudio decides)")
    opts+=("0|Return to the Studio Hardware Menu|(or Esc / q)")
    run_interactive_submenu "MP MIX MANAGER AUDIO SETTINGS — OUTPUT DEVICE" "  Current selection: ${BOLD}${CYAN}${current}${NC}\n  Applies to MP Audio Player and every Liquid Player window.\n" opts 0
    case "$REPLY" in
        0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
        d|D|default) save_config_setting "MP_AUDIO_OUTPUT_DEVICE" "default"
            export MP_AUDIO_OUTPUT_DEVICE="default"
            echo -e "\n${GREEN}✓ Now using the system default output device.${NC}\n"
            sleep 1.4 ;;
        ''|*[!0-9]*) echo -e "\n${RED}Invalid option!${NC}"; sleep 1 ;;
        *)
            line="$(printf '%s\n' "$devices" | sed -n "${REPLY}p")"
            if [ -z "$line" ]; then echo -e "\n${RED}Invalid option!${NC}"; sleep 1; continue; fi
            idx="$(printf '%s' "$line" | cut -f1)"
            name="$(printf '%s' "$line" | cut -f2)"
            save_config_setting "MP_AUDIO_OUTPUT_DEVICE" "$idx"
            export MP_AUDIO_OUTPUT_DEVICE="$idx"
            echo -e "\n${GREEN}✓ Audio output set to ${BOLD}${name}${NC}${GREEN} (index ${idx}).${NC}"
            echo -e "${YELLOW}Reopen MP Audio Player or the Liquid Player for it to take effect.${NC}\n"
            sleep 1.6 ;;
    esac
done
}
manage_studio_hardware_and_volume() {
local opts=("1|Studio Hardware & Software Inspector|(PipeWire, ALSA, DAWs, MIDI Controllers & Surfaces)" "2|Toggle Audio Mute / Unmute & Master Volume Control|(Instant PipeWire/ALSA Mute)" "3|Kontrol S4 MIDI Hardware Control & Mapping|(Enable/Disable, Live Status, Auto-Detected Port, Pitch & Guide)" "4|Game Controllers: Xbox, PlayStation, Nintendo & Steam|(Connected pads & live button test)" "5|MP Mix Manager Audio Settings|(Choose the audio output device for MP Audio Player & the Liquid Player)" "0|Return to Main Menu|(or Esc / q)"); while true; do run_interactive_submenu "STUDIO HARDWARE, INTERFACES & VOLUME CONTROL" "" opts 0; case "$REPLY" in 1) inspect_audio_studio_menu ;; 2) toggle_audio_mute ;; 3|s4|midi|kontrol) manage_dj_s4_midi_menu ;; 4|gamepad|gamepads|controller|controllers|xbox|playstation|nintendo|steam) manage_game_controllers_menu ;; 5|audio-settings|audio_settings|mp-audio-settings|output-device|output_device) manage_mp_audio_settings ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1 ;; esac; done
}
manage_game_controllers_menu() {
local helper="$SCRIPT_DIR/scripts/gamepad_bridge.py"
[ -f "$helper" ] || { echo -e "\n${RED}Error: gamepad_bridge.py not found!${NC}"; press_enter; return 1; }
while true; do
    local on_off="Turn Controllers Off|(stop reading pads in the Manager menus)"
    _gamepad_enabled && on_off="Turn Controllers Off|(stop reading pads in the Manager menus)" || on_off="Turn Controllers On|(read pads in the Manager menus)"
    local opts=(
        "1|Show Connected Controllers|(Xbox, PlayStation, Nintendo & Steam pads on this computer)"
        "2|Live Button Test|(every button and stick as the manager reads it; Ctrl+C to stop)"
        "3|Why Is My Controller Not Listed?|(checks the kernel driver each pad needs)"
        "4|${on_off}"
        "0|Return to Main Menu|(or Esc / q)"
    )
    run_interactive_submenu "GAME CONTROLLERS — XBOX, PLAYSTATION, NINTENDO & STEAM" "" opts 0
    case "$REPLY" in
        1) echo ""; python3 "$helper" --list; press_enter ;;
        2) echo -e "\n${BOLD}${YELLOW}Live button test (press Ctrl+C to return)...${NC}\n"; trap ':' INT; python3 -u "$helper" --monitor; trap 'exit_mix_manager' INT ;;
        3) echo ""; python3 "$helper" --doctor; press_enter ;;
        4) if _gamepad_enabled; then
               save_config_setting "MP_MANAGER_GAMEPAD" "false"
               export MP_MANAGER_GAMEPAD="false"
               _gamepad_stop
               echo -e "\n${GREEN}✓ Controllers are off.${NC} The Manager ignores pads until they are turned back on.\n"
           else
               save_config_setting "MP_MANAGER_GAMEPAD" "true"
               export MP_MANAGER_GAMEPAD="true"
               _GAMEPAD_UP=0
               _gamepad_start
               echo -e "\n${GREEN}✓ Controllers are on.${NC} Plugged-in pads drive the menus again.\n"
           fi
           sleep 1.5 ;;
        0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;
        *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1 ;;
    esac
done
}
manage_desktop_shortcuts() {
local opts=("1|Run Any Desktop Shortcut Manually|(Games, Audio, Files, Tools, AI Servers)" "2|Generate Keyboard Shortcut for a Desktop Shortcut|(e.g. Ctrl+Alt+Enter)" "0|Return to Main Menu|(or Esc / q)"); while true; do run_interactive_submenu "RUN ANY DESKTOP SHORTCUTS — Linux / Windows / macOS" "  Launch and automate Desktop Shortcuts (Linux KDE Plasma, Windows .lnk, macOS .app).\n" opts 0; case "$REPLY" in 1) _run_desktop_shortcut_manual ;; 2) _bind_desktop_shortcut_keyboard ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1 ;; esac; done
}
_dsk_is_windows() {
[[ "${OS_TYPE:-}${OSTYPE:-}" =~ (windows|msys|cygwin|win32) ]]
}
_dsk_have_ps() {
[ -n "$_CACHED_PS" ] || _CACHED_PS="$(command -v powershell.exe || command -v pwsh.exe || command -v pwsh)" 2>/dev/null; [ -n "$_CACHED_PS" ]
}
_dsk_ps() {
_dsk_have_ps || return 127; "$_CACHED_PS" -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "[Console]::OutputEncoding=[System.Text.Encoding]::UTF8; $1" 2>/dev/null
}
_dsk_collect_windows() {
shortcut_names=(); shortcut_files=(); shortcut_comments=(); local line; while IFS=$'\t' read -r _n _p _h _t; do [ -n "$_p" ] && { shortcut_names+=("$_n"); shortcut_files+=("$_p"); shortcut_comments+=("$_t"); }
done < <(_dsk_ps '$dirs=@([Environment]::GetFolderPath("Desktop"),[Environment]::GetFolderPath("CommonDesktopDirectory"),[Environment]::GetFolderPath("Programs"),[Environment]::GetFolderPath("CommonPrograms"))|?{$_ -and (Test-Path $_)}|Select -Unique
$sh=New-Object -ComObject WScript.Shell;$s=@{}
gci -LiteralPath $dirs -Recurse -Depth 2 -File -EA 0|?{$_.Extension -in ".lnk",".url"}|sort Name|%{
if($_.BaseName -notmatch "(?i)uninstall" -and !$s[$_.FullName]){
$s[$_.FullName]=1;$t=""
if($_.Extension -eq ".lnk"){try{$t=$sh.CreateShortcut($_.FullName).TargetPath}catch{}}
Write-Output "$($_.BaseName)`t$($_.FullName)`t`t$t"
}}' | tr -d '\r')
}
_run_desktop_shortcut_manual_windows() {
if ! _dsk_have_ps; then echo -e "\n${RED}PowerShell was not found — it is required to launch Windows shortcuts.${NC}"; press_enter; return 0; fi; echo -e "\n${DIM}Scanning Desktop and Start Menu for Windows shortcuts...${NC}"; _dsk_collect_windows; local total=${#shortcut_names[@]}; [ "$total" -eq 0 ] && { echo -e "\n${RED}No Windows shortcuts (.lnk / .url) found.${NC}"; press_enter; return 0; }; while true; do clear; echo -e "${BOLD}${MAGENTA}${S70}==\n   🖥️  RUN ANY DESKTOP SHORTCUT MANUALLY — Windows\n${S70}==${NC}\n${DIM}Select a number to launch the shortcut. Press 0 to go back.${NC}\n"; local idx; for (( idx=0; idx<total; idx++ )); do printf "  ${BOLD}${CYAN}\%3d)${NC} 📌 ${BOLD}\%s${NC}\n" "$((idx+1))" "${shortcut_names[idx]}"; [ -n "${shortcut_comments[idx]}" ] && echo -e "       ${DIM}${shortcut_comments[idx]}${NC}"; done; echo -e "\n  ${BOLD}${CYAN}  0)${NC} Return to Desktop Shortcuts Menu\n"; local choice; read -r -p "Enter shortcut number to launch [0-$total]: " choice; [[ "$choice" =~ ^(0|[qQ])$ ]] && return 0; if ! [[ "$choice" =~ ^[0-9]+$ ]] || (( choice < 1 || choice > total )); then echo -e "\n${RED}Invalid selection.${NC}"; sleep 1; continue; fi; local sel_idx=$((choice-1)); echo -e "\n${BOLD}${YELLOW}▶  Launching: ${GREEN}${shortcut_names[sel_idx]}${NC}\n${DIM}File: ${shortcut_files[sel_idx]}${NC}"; if DSK_LNK="${shortcut_files[sel_idx]}" _dsk_ps 'Start-Process -FilePath $env:DSK_LNK; exit [int](!$?)' >/dev/null; then echo -e "${GREEN}✔  Shortcut launched successfully!${NC}"; else echo -e "${RED}Error: Failed to launch shortcut.${NC}"; fi; echo ""; press_enter; done
}
_bind_desktop_shortcut_keyboard_windows() {
local -a shortcut_names shortcut_files shortcut_comments shortcut_categories shortcut_existing_keys; if ! _dsk_have_ps; then echo -e "\n${RED}PowerShell was not found — it is required to set Windows shortcut keys.${NC}"; press_enter; return 0; fi; echo -e "\n${DIM}Scanning Desktop and Start Menu for Windows shortcuts...${NC}"; _dsk_collect_windows; local -a _n2=() _f2=() _c2=() _k2=(); local i; for (( i=0; i<${#shortcut_files[@]}; i++ )); do case "${shortcut_files[$i]}" in *.lnk|*.LNK) _n2+=("${shortcut_names[$i]}"); _f2+=("${shortcut_files[$i]}"); _c2+=("${shortcut_comments[$i]}"); _k2+=("${shortcut_existing_keys[$i]}") ;; esac; done; shortcut_names=("${_n2[@]}"); shortcut_files=("${_f2[@]}"); shortcut_comments=("${_c2[@]}"); shortcut_existing_keys=("${_k2[@]}"); if [ ${#shortcut_names[@]} -eq 0 ]; then echo -e "\n${RED}No Windows .lnk shortcuts found on the Desktop or in the Start Menu.${NC}"; press_enter; return 0; fi; while true; do clear; echo -e "${BOLD}${MAGENTA}${S70}==${NC}\n${BOLD}${MAGENTA}   ⌨️  GENERATE KEYBOARD SHORTCUT FOR DESKTOP SHORTCUT (Windows)       ${NC}\n${BOLD}${MAGENTA}${S70}==${NC}\n  ${DIM}Select a shortcut and assign a hotkey (stored in the .lnk file).${NC}"; echo ""; local idx _idx_str _badge; for (( idx=0; idx<${#shortcut_names[@]}; idx++ )); do printf -v _idx_str "%3d" "$(( idx + 1 ))"; _badge=""; [ -n "${shortcut_existing_keys[$idx]}" ] && _badge=" ${CYAN}[${shortcut_existing_keys[$idx]}]${NC}"; echo -e "  ${BOLD}${CYAN}${_idx_str})${NC} 📌 ${BOLD}${shortcut_names[$idx]}${NC}${_badge}"; done; echo ""; echo -e "  ${BOLD}${CYAN}  0)${NC} Return to Desktop Shortcuts Menu"; echo ""; local sc_choice; read -r -p "Enter shortcut number to bind [0-${#shortcut_names[@]}]: " sc_choice; if [[ "$sc_choice" == "0" ]] || [[ "$sc_choice" =~ ^[qQ]$ ]]; then return 0; fi; if ! [[ "$sc_choice" =~ ^[0-9]+$ ]] || [ "$sc_choice" -lt 1 ] || [ "$sc_choice" -gt "${#shortcut_names[@]}" ]; then echo -e "\n${RED}Invalid selection.${NC}"; sleep 1.5; continue; fi; local _sel_idx=$(( sc_choice - 1 )); local _sel_name="${shortcut_names[$_sel_idx]}"; local _sel_file="${shortcut_files[$_sel_idx]}"; echo ""; echo -e "  ${BOLD}Selected shortcut:${NC} ${GREEN}${_sel_name}${NC}\n  ${DIM}File: ${_sel_file}${NC}"; [ -n "${shortcut_existing_keys[$_sel_idx]}" ] && echo -e "  ${YELLOW}⚠️  Currently bound to: ${BOLD}${shortcut_existing_keys[$_sel_idx]}${NC}"; echo -e "  ${DIM}Examples: Ctrl+Alt+G   Ctrl+Shift+F5   Ctrl+Alt+1  (Windows always includes Ctrl+Alt)${NC}\n  ${DIM}Enter 'clear' to remove the existing hotkey. The Windows/Meta key is not supported.${NC}"; local new_shortcut; read -r -p "  Keyboard shortcut (or 0 to cancel): " new_shortcut; if [[ "$new_shortcut" == "0" ]] || [[ -z "$new_shortcut" ]]; then continue; fi; local norm_shortcut=""; if [[ "$(echo "$new_shortcut" | tr 'A-Z' 'a-z')" == "clear" ]]; then norm_shortcut=""; else if echo "$new_shortcut" | grep -qiE '(^|\+)[[:space:]]*(meta|win|super)[[:space:]]*(\+|$)'; then echo -e "\n${RED}The Windows/Meta key cannot be used in Windows shortcut hotkeys.${NC}"; press_enter; continue; fi; norm_shortcut="$(echo "$new_shortcut" | tr -d ' ' | sed -E 's/[Cc][Oo][Nn][Tt][Rr][Oo][Ll]/Ctrl/g' | awk -F+ 'BEGIN{OFS="+"}{for(i=1;i<=NF;i++) $i=toupper($i); print}')"; fi; local confirm_bind; read -r -p "  Apply '${norm_shortcut:-<none>}' to ${_sel_name}? [Y/n]: " confirm_bind; [[ "$confirm_bind" =~ ^[Nn]$ ]] && continue; local _result
_result="$(DSK_LNK="$_sel_file" DSK_HK="$norm_shortcut" _dsk_ps '
try{
  $sh=New-Object -ComObject WScript.Shell
  $l=$sh.CreateShortcut($env:DSK_LNK)
  $l.Hotkey=$env:DSK_HK
  $l.Save()
  $sh.CreateShortcut($env:DSK_LNK).Hotkey
}catch{ Write-Output ("ERROR: "+$_.Exception.Message) }')"
if [[ "$_result" == ERROR:* ]] || { [ -n "$norm_shortcut" ] && [ -z "$_result" ]; }; then echo -e "\n${RED}Failed to write hotkey. ${_result}${NC}\n${DIM}Shortcuts in 'All Users' locations may need an Administrator terminal.${NC}"; else echo -e "\n${GREEN}✔  Hotkey set to: ${BOLD}${_result:-<none>}${NC}\n  ${DIM}Windows only honours hotkeys on shortcuts located on the Desktop or in the Start Menu.${NC}"; shortcut_existing_keys[$_sel_idx]="$_result"; fi; press_enter; done
}
_dsk_is_mac() {
[ "${OS_TYPE:-}" = "macos" ] && return 0; [ "$UNAME_S" = "Darwin" ]
}
_dsk_collect_mac() {
shortcut_names=(); shortcut_files=(); shortcut_comments=(); shortcut_categories=(); shortcut_existing_keys=(); local _dir _f _base _key; for _dir in "$HOME/Desktop" "$HOME/Applications" "/Applications" "/Applications/Utilities" "/System/Applications"; do [ -d "$_dir" ] || continue; while IFS= read -r -d '' _f; do _base="$(basename "$_f")"; _base="${_base%.*}"; shortcut_names+=("$_base"); shortcut_files+=("$_f"); shortcut_comments+=("$_f"); shortcut_categories+=(""); _key="$(/usr/libexec/PlistBuddy -c "Print :NSServicesStatus:'(null) - Launch ${_base} - runWorkflowAsService':key_equivalent" "$HOME/Library/Preferences/pbs.plist" 2>/dev/null)"; shortcut_existing_keys+=("$(_dsk_mac_key_display "$_key")"); done < <(find "$_dir" -maxdepth 1 \( -name '*.app' -o -name '*.command' -o -name '*.webloc' \) -print0 2>/dev/null | sort -z); done
}
_dsk_mac_key_display() {
local _k="$1" _out="" _c; [ -n "$_k" ] || return 0; while [ -n "$_k" ]; do _c="${_k:0:1}"; _k="${_k:1}"; case "$_c" in
'@') _out="${_out}Cmd+" ;;
'~') _out="${_out}Option+" ;;
'^') _out="${_out}Ctrl+" ;;
'$') _out="${_out}Shift+" ;; *)   _out="${_out}$(echo "$_c" | tr 'a-z' 'A-Z')" ;; esac; done; echo "$_out"
}
_run_desktop_shortcut_manual_mac() {
local -a shortcut_names shortcut_files shortcut_comments shortcut_categories shortcut_existing_keys; echo -e "\n${DIM}Scanning Desktop and Applications folders...${NC}"; _dsk_collect_mac; if [ ${#shortcut_names[@]} -eq 0 ]; then echo -e "\n${RED}No macOS applications or shortcuts (.app / .command / .webloc) found.${NC}"; press_enter; return 0; fi; while true; do clear; echo -e "${BOLD}${MAGENTA}${S70}==${NC}\n${BOLD}${MAGENTA}   🖥️  RUN ANY DESKTOP SHORTCUT MANUALLY — macOS                       ${NC}\n${BOLD}${MAGENTA}${S70}==${NC}\n  ${DIM}Select a number to launch. Press 0 to go back.${NC}"; echo ""; local idx _idx_str; for (( idx=0; idx<${#shortcut_names[@]}; idx++ )); do printf -v _idx_str "%3d" "$(( idx + 1 ))"; echo -e "  ${BOLD}${CYAN}${_idx_str})${NC} 📌 ${BOLD}${shortcut_names[$idx]}${NC}\n       ${DIM}${shortcut_comments[$idx]}${NC}"; done; echo ""; echo -e "  ${BOLD}${CYAN}  0)${NC} Return to Desktop Shortcuts Menu"; echo ""; local sc_choice; read -r -p "Enter shortcut number to launch [0-${#shortcut_names[@]}]: " sc_choice; if [[ "$sc_choice" == "0" ]] || [[ "$sc_choice" =~ ^[qQ]$ ]]; then return 0; fi; if ! [[ "$sc_choice" =~ ^[0-9]+$ ]] || [ "$sc_choice" -lt 1 ] || [ "$sc_choice" -gt "${#shortcut_names[@]}" ]; then echo -e "\n${RED}Invalid selection — please enter a number between 1 and ${#shortcut_names[@]}.${NC}"; sleep 1.5; continue; fi; local _sel_name="${shortcut_names[$((sc_choice-1))]}"; local _sel_file="${shortcut_files[$((sc_choice-1))]}"; echo ""; echo -e "${BOLD}${YELLOW}▶  Launching: ${GREEN}${_sel_name}${NC}\n   ${DIM}Command: open \"${_sel_file}\"${NC}"; if open "$_sel_file" &>/dev/null; then echo -e "${GREEN}✔  Shortcut launched successfully!${NC}"; else echo -e "${RED}Error: Failed to launch shortcut.${NC}"; fi; echo ""; press_enter; done
}
_bind_desktop_shortcut_keyboard_mac() {
local -a shortcut_names shortcut_files shortcut_comments shortcut_categories shortcut_existing_keys; echo -e "\n${DIM}Scanning Desktop and Applications folders...${NC}"; _dsk_collect_mac; if [ ${#shortcut_names[@]} -eq 0 ]; then echo -e "\n${RED}No macOS applications or shortcuts (.app / .command / .webloc) found.${NC}"; press_enter; return 0; fi; while true; do clear; echo -e "${BOLD}${MAGENTA}${S70}==${NC}\n${BOLD}${MAGENTA}   ⌨️  GENERATE KEYBOARD SHORTCUT FOR DESKTOP SHORTCUT (macOS)         ${NC}\n${BOLD}${MAGENTA}${S70}==${NC}\n  ${DIM}Creates a Quick Action service with a keyboard shortcut.${NC}"; echo ""; local idx _idx_str _badge; for (( idx=0; idx<${#shortcut_names[@]}; idx++ )); do printf -v _idx_str "%3d" "$(( idx + 1 ))"; _badge=""; [ -n "${shortcut_existing_keys[$idx]}" ] && _badge=" ${CYAN}[${shortcut_existing_keys[$idx]}]${NC}"; echo -e "  ${BOLD}${CYAN}${_idx_str})${NC} 📌 ${BOLD}${shortcut_names[$idx]}${NC}${_badge}"; done; echo ""; echo -e "  ${BOLD}${CYAN}  0)${NC} Return to Desktop Shortcuts Menu"; echo ""; local sc_choice; read -r -p "Enter shortcut number to bind [0-${#shortcut_names[@]}]: " sc_choice; if [[ "$sc_choice" == "0" ]] || [[ "$sc_choice" =~ ^[qQ]$ ]]; then return 0; fi; if ! [[ "$sc_choice" =~ ^[0-9]+$ ]] || [ "$sc_choice" -lt 1 ] || [ "$sc_choice" -gt "${#shortcut_names[@]}" ]; then echo -e "\n${RED}Invalid selection.${NC}"; sleep 1.5; continue; fi; local _sel_idx=$(( sc_choice - 1 )); local _sel_name="${shortcut_names[$_sel_idx]}"; local _sel_file="${shortcut_files[$_sel_idx]}"; echo ""; echo -e "  ${BOLD}Selected:${NC} ${GREEN}${_sel_name}${NC}\n  ${DIM}File: ${_sel_file}${NC}\n  ${DIM}Examples: Ctrl+Option+G   Cmd+Shift+F5   Ctrl+Cmd+1  (Alt = Option, Meta = Cmd)${NC}"; local new_shortcut; read -r -p "  Keyboard shortcut (or 0 to cancel): " new_shortcut; if [[ "$new_shortcut" == "0" ]] || [[ -z "$new_shortcut" ]]; then continue; fi; local _mods="" _keytok="" _tok _lc _bad=0; local _old_ifs="$IFS"; IFS='+'; local -a _toks=( $(echo "$new_shortcut" | tr -d ' ') ); IFS="$_old_ifs"; local _n=${#_toks[@]} _i; for (( _i=0; _i<_n; _i++ )); do _tok="${_toks[$_i]}"; _lc="$(echo "$_tok" | tr 'A-Z' 'a-z')"; if [ "$_i" -eq $(( _n - 1 )) ]; then if [ "${#_tok}" -eq 1 ]; then _keytok="$_lc"; else _bad=1; fi; else case "$_lc" in cmd|command|meta|win|super) _mods="${_mods}@" ;; alt|option|opt)             _mods="${_mods}~" ;; ctrl|control)               _mods="${_mods}^" ;; shift)                      _mods="${_mods}\$" ;; *) _bad=1 ;; esac; fi; done; if [ "$_bad" -eq 1 ] || [ -z "$_mods" ] || [ -z "$_keytok" ]; then echo -e "\n${RED}Invalid shortcut. Use modifiers plus a single letter/digit key, e.g. Ctrl+Option+G.${NC}"; press_enter; continue; fi; local _keyeq="${_mods}${_keytok}"; local _display; _display="$(_dsk_mac_key_display "$_keyeq")"; local confirm_bind; read -r -p "  Apply ${_display} to ${_sel_name}? [Y/n]: " confirm_bind; [[ "$confirm_bind" =~ ^[Nn]$ ]] && continue; local _svc_name="Launch ${_sel_name}"; local _wf="$HOME/Library/Services/${_svc_name}.workflow"; local _esc_path; _esc_path="$(printf '%s' "$_sel_file" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e "s/'/'\\\\''/g")"; local _esc_name; _esc_name="$(printf '%s' "$_svc_name" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g')"; mkdir -p "$_wf/Contents" || { echo -e "${RED}Cannot create ${_wf}${NC}"; press_enter; continue; }
cat > "$_wf/Contents/Info.plist" <<PLISTEOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>NSServices</key>
	<array>
		<dict>
			<key>NSMenuItem</key>
			<dict>
				<key>default</key>
				<string>${_esc_name}</string>
			</dict>
			<key>NSMessage</key>
			<string>runWorkflowAsService</string>
		</dict>
	</array>
</dict>
</plist>
PLISTEOF
cat > "$_wf/Contents/document.wflow" <<WFEOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>AMApplicationBuild</key><string>523</string>
	<key>AMApplicationVersion</key><string>2.10</string>
	<key>AMDocumentVersion</key><string>2</string>
	<key>actions</key>
	<array>
		<dict>
			<key>action</key>
			<dict>
				<key>AMAccepts</key>
				<dict>
					<key>Container</key><string>List</string>
					<key>Optional</key><true/>
					<key>Types</key><array><string>com.apple.cocoa.string</string></array>
				</dict>
				<key>AMActionVersion</key><string>2.0.3</string>
				<key>AMApplication</key><array><string>Automator</string></array>
				<key>AMParameterProperties</key>
				<dict>
					<key>COMMAND_STRING</key><dict/>
					<key>CheckedForUserDefaultShell</key><dict/>
					<key>inputMethod</key><dict/>
					<key>shell</key><dict/>
					<key>source</key><dict/>
				</dict>
				<key>AMProvides</key>
				<dict>
					<key>Container</key><string>List</string>
					<key>Types</key><array><string>com.apple.cocoa.string</string></array>
				</dict>
				<key>ActionBundlePath</key><string>/System/Library/Automator/Run Shell Script.action</string>
				<key>ActionName</key><string>Run Shell Script</string>
				<key>ActionParameters</key>
				<dict>
					<key>COMMAND_STRING</key><string>open '${_esc_path}'</string>
					<key>CheckedForUserDefaultShell</key><true/>
					<key>inputMethod</key><integer>1</integer>
					<key>shell</key><string>/bin/bash</string>
					<key>source</key><string></string>
				</dict>
				<key>BundleIdentifier</key><string>com.apple.RunShellScript</string>
				<key>CFBundleVersion</key><string>2.0.3</string>
				<key>Class Name</key><string>RunShellScriptAction</string>
				<key>InputUUID</key><string>A1B2C3D4-0000-4000-8000-000000000001</string>
				<key>OutputUUID</key><string>A1B2C3D4-0000-4000-8000-000000000002</string>
				<key>UUID</key><string>A1B2C3D4-0000-4000-8000-000000000003</string>
				<key>arguments</key><dict/>
			</dict>
		</dict>
	</array>
	<key>connectors</key><dict/>
	<key>workflowMetaData</key>
	<dict>
		<key>serviceInputTypeIdentifier</key><string>com.apple.Automator.nothing</string>
		<key>serviceOutputTypeIdentifier</key><string>com.apple.Automator.nothing</string>
		<key>serviceProcessesInput</key><integer>0</integer>
		<key>workflowTypeIdentifier</key><string>com.apple.Automator.servicesMenu</string>
	</dict>
</dict>
</plist>
WFEOF
local _pbs_key="(null) - ${_svc_name} - runWorkflowAsService"; if defaults write pbs NSServicesStatus -dict-add "\"${_pbs_key}\"" "{ enabled_context_menu = 0; enabled_services_menu = 1; key_equivalent = \"${_keyeq}\"; presentation_modes = { ContextMenu = 0; ServicesMenu = 1; }; }" 2>/dev/null; then /System/Library/CoreServices/pbs -update &>/dev/null || true; echo -e "\n${GREEN}✔  Quick Action created: ${BOLD}${_wf}${NC}\n${GREEN}✔  Keyboard shortcut set: ${BOLD}${_display}${NC}\n  ${DIM}If it doesn't fire, check System Settings → Keyboard → Keyboard Shortcuts → Services → General,${NC}\n  ${DIM}or log out/in. Service shortcuts only fire inside apps that expose a Services menu.${NC}"; shortcut_existing_keys[$_sel_idx]="$_display"; else echo -e "\n${RED}Failed to register the keyboard shortcut with macOS (defaults write pbs).${NC}"; fi; press_enter; done
}
_run_desktop_shortcut_manual() {
if _dsk_is_windows; then _run_desktop_shortcut_manual_windows; return 0; fi; if _dsk_is_mac; then _run_desktop_shortcut_manual_mac; return 0; fi; local -a desktop_paths=(); local -a search_dirs=("$HOME/Desktop/DESKTOP" "$HOME/Desktop" "$HOME/.local/share/applications"); for _dir in "${search_dirs[@]}"; do if [ -d "$_dir" ]; then while IFS= read -r -d '' _f; do desktop_paths+=("$_f"); done < <(find "$_dir" -maxdepth 1 -name "*.desktop" -print0 2>/dev/null | sort -z); fi; done; if [ ${#desktop_paths[@]} -eq 0 ]; then echo -e "\n${RED}No .desktop shortcuts found in standard locations.${NC}\n${DIM}Searched: ${search_dirs[*]}${NC}"; press_enter; return 0; fi; local -a shortcut_names=(); local -a shortcut_files=(); local -a shortcut_comments=(); local -a shortcut_categories=(); for _f in "${desktop_paths[@]}"; do local _name="" _comment="" _cats="" _type="" _k _v; while IFS='=' read -r _k _v; do case "$_k" in Name) [ -z "$_name" ] && _name="$_v" ;; Comment) [ -z "$_comment" ] && _comment="$_v" ;; Categories) [ -z "$_cats" ] && _cats="$_v" ;; Type) [ -z "$_type" ] && _type="$_v" ;; esac; done < "$_f"; [ -z "$_type" ] || [ "$_type" = "Application" ] || continue; [ -z "$_name" ] && { _name="${_f##*/}"; _name="${_name%.desktop}"; }; shortcut_names+=("$_name"); shortcut_files+=("$_f"); shortcut_comments+=("$_comment"); shortcut_categories+=("$_cats"); done; if [ ${#shortcut_names[@]} -eq 0 ]; then echo -e "\n${RED}No valid Application .desktop shortcuts found.${NC}"; press_enter; return 0; fi
_cat_emoji() {
local cats="$1"; case "$cats" in *Game*)                      echo "🎮" ;; *AudioVideo*|*Audio*|*Music*) echo "🎵" ;; *AI*)                        echo "🤖" ;; *Development*)               echo "🛠️ " ;; *Network*)                   echo "🌐" ;; *System*|*Settings*)         echo "⚙️ " ;; *Graphics*|*Screensaver*)    echo "🎨" ;; *Utility*)                   echo "🔧" ;; *)                           echo "📌" ;; esac
}
while true; do clear; echo -e "${BOLD}${MAGENTA}${S70}==${NC}\n${BOLD}${MAGENTA}   🖥️  RUN ANY DESKTOP SHORTCUT MANUALLY — KDE Plasma (kioclient)     ${NC}\n${BOLD}${MAGENTA}${S70}==${NC}\n  ${DIM}All available Desktop Shortcuts are listed below.${NC}\n  ${DIM}Select a number to launch the shortcut. Press 0 to go back.${NC}"; echo ""; local _i=1; local idx; for (( idx=0; idx<${#shortcut_names[@]}; idx++ )); do local _name="${shortcut_names[$idx]}"; local _comment="${shortcut_comments[$idx]}"; local _cats="${shortcut_categories[$idx]}"; local _emoji; _emoji="$(_cat_emoji "$_cats")"; local _idx_str; printf -v _idx_str "%3d" "$_i"; if [ -n "$_comment" ]; then echo -e "  ${BOLD}${CYAN}${_idx_str})${NC} ${_emoji} ${BOLD}${_name}${NC}\n       ${DIM}${_comment}${NC}"; else echo -e "  ${BOLD}${CYAN}${_idx_str})${NC} ${_emoji} ${BOLD}${_name}${NC}"; fi; _i=$(( _i + 1 )); done; echo ""; echo -e "  ${BOLD}${CYAN}  0)${NC} Return to Desktop Shortcuts Menu"; echo ""; read -r -p "Enter shortcut number to launch [0-$(( ${#shortcut_names[@]} ))]: " sc_choice; if [[ "$sc_choice" == "0" ]] || [[ "$sc_choice" =~ ^[qQ]$ ]]; then return 0; fi; if ! [[ "$sc_choice" =~ ^[0-9]+$ ]] || [ "$sc_choice" -lt 1 ] || [ "$sc_choice" -gt "${#shortcut_names[@]}" ]; then echo -e "\n${RED}Invalid selection — please enter a number between 1 and ${#shortcut_names[@]}.${NC}"; sleep 1.5; continue; fi; local _sel_idx=$(( sc_choice - 1 )); local _sel_name="${shortcut_names[$_sel_idx]}"; local _sel_file="${shortcut_files[$_sel_idx]}"; echo ""; echo -e "${BOLD}${YELLOW}▶  Launching: ${GREEN}${_sel_name}${NC}\n   ${DIM}File: ${_sel_file}${NC}"; local _launcher_type=""; local _launcher_bin=""; if command -v gio &>/dev/null; then _launcher_type="gio"; _launcher_bin="gio"; elif command -v gtk-launch &>/dev/null; then _launcher_type="gtk-launch"; _launcher_bin="gtk-launch"; elif command -v kioclient &>/dev/null; then _launcher_type="kioclient"; _launcher_bin="kioclient"; elif command -v kioclient6 &>/dev/null; then _launcher_type="kioclient"; _launcher_bin="kioclient6"; elif command -v kioclient5 &>/dev/null; then _launcher_type="kioclient"; _launcher_bin="kioclient5"; else _launcher_type="direct"; fi; case "$_launcher_type" in gio) echo -e "   ${DIM}Command: gio launch \"${_sel_file}\"${NC}"; echo ""; gio launch "$_sel_file" &>/dev/null &
disown ;; gtk-launch) local _desktop_base; _desktop_base="$(basename "$_sel_file" .desktop)"; echo -e "   ${DIM}Command: gtk-launch \"${_desktop_base}\"${NC}"; echo ""; gtk-launch "$_desktop_base" &>/dev/null &
disown ;; kioclient) echo -e "   ${DIM}Command: ${_launcher_bin} exec \"${_sel_file}\"${NC}"; echo ""; "$_launcher_bin" exec "$_sel_file" &>/dev/null &
disown ;; direct) local _exec_cmd; _exec_cmd="$(grep -m1 '^Exec=' "$_sel_file" | cut -d= -f2- | sed -E 's/%[uUfFiIck]//g' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"; if [ -n "$_exec_cmd" ]; then echo -e "   ${DIM}Command: ${_exec_cmd}${NC}"; echo ""; nohup bash -c "$_exec_cmd" >/dev/null 2>&1 &
disown; else echo -e "${RED}Error: Neither gio, gtk-launch, nor kioclient is installed, and could not parse Exec line.${NC}\n${DIM}Install a desktop launcher via: sudo dnf install glib2 kioclient  OR  sudo apt install libglib2.0-bin kio${NC}"; press_enter; continue; fi; ;; esac; echo -e "${GREEN}✔  Shortcut launched successfully!${NC}\n${DIM}The application is opening. When you are done, return here to launch another.${NC}"; echo ""; press_enter; done
}
_bind_desktop_shortcut_keyboard() {
_dsk_is_windows && { _bind_desktop_shortcut_keyboard_windows; return 0; }; _dsk_is_mac && { _bind_desktop_shortcut_keyboard_mac; return 0; }; local -a shortcut_names=() shortcut_files=() shortcut_comments=() shortcut_categories=() shortcut_existing_keys=(); local f line k v name comm cats type key; shopt -s nullglob; local files=("$HOME/Desktop/DESKTOP"/*.desktop "$HOME/Desktop"/*.desktop "$HOME/.local/share/applications"/*.desktop); shopt -u nullglob; for f in "${files[@]}"; do [ -f "$f" ] || continue; name="" comm="" cats="" type="" key=""; while IFS='=' read -r k v || [ -n "$k" ]; do case "$k" in Name)                 [ -z "$name" ] && name="$v" ;; Comment)              [ -z "$comm" ] && comm="$v" ;; Categories)           [ -z "$cats" ] && cats="$v" ;; Type)                 [ -z "$type" ] && type="$v" ;; X-KDE-Shortcuts)      [ -z "$key" ]  && key="$v" ;; esac; done < "$f"; [ -n "$type" ] && [ "$type" != "Application" ] && continue; [ -z "$name" ] && name="${f##*/}" && name="${name%.desktop}"; shortcut_names+=("$name"); shortcut_files+=("$f"); shortcut_comments+=("$comm"); shortcut_categories+=("$cats"); shortcut_existing_keys+=("$key"); done; local total=${#shortcut_names[@]}; if [ "$total" -eq 0 ]; then echo -e "\n${RED}No valid Application .desktop shortcuts found.${NC}"; press_enter; return 0; fi
_cat_emoji_bind() {
case "$1" in *Game*)                       echo "🎮" ;; *AudioVideo*|*Audio*|*Music*) echo "🎵" ;; *AI*)                         echo "🤖" ;; *Development*)                echo "🛠️ " ;; *Network*)                    echo "🌐" ;; *System*|*Settings*)          echo "⚙️ " ;; *Graphics*|*Screensaver*)     echo "🎨" ;; *Utility*)                    echo "🔧" ;; *)                            echo "📌" ;; esac
}
while true; do clear; echo -e "${BOLD}${MAGENTA}${S70}==\n   ⌨️  GENERATE KEYBOARD SHORTCUT FOR DESKTOP SHORTCUT (KDE Plasma)    \n${S70}==${NC}\n  ${DIM}Select a Desktop Shortcut and assign a global keyboard shortcut.\n  The shortcut will be registered in KDE Plasma and fire instantly.${NC}\n"; local i; for (( i=0; i<total; i++ )); do local badge=""; [ -n "${shortcut_existing_keys[i]}" ] && badge=" ${CYAN}[${shortcut_existing_keys[i]}]${NC}"; printf "  ${BOLD}${CYAN}%3d)${NC} %s ${BOLD}%s${NC}%b\n" "$((i + 1))" "$(_cat_emoji_bind "${shortcut_categories[i]}")" "${shortcut_names[i]}" "$badge"; [ -n "${shortcut_comments[i]}" ] && echo -e "       ${DIM}${shortcut_comments[i]}${NC}"; done; echo -e "\n  ${BOLD}${CYAN}  0)${NC} Return to Desktop Shortcuts Menu\n"; read -r -p "Enter shortcut number to bind [0-$total]: " sc_choice; [[ "$sc_choice" =~ ^(0|[qQ])$ ]] && return 0; if ! [[ "$sc_choice" =~ ^[0-9]+$ ]] || [ "$sc_choice" -lt 1 ] || [ "$sc_choice" -gt "$total" ]; then echo -e "\n${RED}Invalid selection.${NC}"; sleep 1; continue; fi; local sel=$(( sc_choice - 1 )); local sel_name="${shortcut_names[sel]}"; local sel_file="${shortcut_files[sel]}"; local sel_comm="${shortcut_comments[sel]}"; local cur_key="${shortcut_existing_keys[sel]}"; clear; echo -e "${BOLD}${MAGENTA}${S70}==\n   ⌨️  ASSIGN KEYBOARD SHORTCUT — ${sel_name}\n${S70}==${NC}\n\n  ${BOLD}Selected shortcut:${NC} ${GREEN}${sel_name}${NC}"; [ -n "$sel_comm" ] && echo -e "  ${DIM}${sel_comm}${NC}"; echo -e "  ${DIM}File: ${sel_file}${NC}\n"; [ -n "$cur_key" ] && echo -e "  ${YELLOW}⚠️  Currently bound to: ${BOLD}${cur_key}${NC}\n  ${DIM}  Entering a new shortcut will replace the existing binding.${NC}\n"; echo -e "  ${BOLD}${CYAN}Enter a keyboard shortcut combination:${NC}\n  ${DIM}  Examples: Ctrl+Alt+G, Meta+Shift+A, Ctrl+Alt+Return\n  Modifiers: Ctrl, Alt, Meta, Shift | Keys: A-Z, F1-F12, Return, Space${NC}\n"; local kglobal_cfg="$HOME/.config/kglobalshortcutsrc"; if [ -f "$kglobal_cfg" ]; then echo -e "  ${BOLD}${CYAN}Known taken shortcuts on your system:${NC}"
awk -F'=' '
                /^[A-Za-z].*=(Ctrl\+Alt\+|Meta\+[A-Z])/ && !/^_k_/ {
                    split($2, a, ",");
                    gsub(/_/, " ", $1);
                    printf "  \033[2m    %-35s → %s\033[0m\n", $1, a[1];
                    if (++count == 8) exit;
                }' "$kglobal_cfg" 2>/dev/null
echo ""; fi; local new_shortcut; read -r -p "  Keyboard shortcut (or 0 to cancel): " new_shortcut; [[ -z "$new_shortcut" || "$new_shortcut" == "0" ]] && continue; local norm_shortcut="${new_shortcut// /}"; local s_low="${norm_shortcut,,}"; norm_shortcut=$(sed -E -e 's/ctrl/Ctrl/gi' -e 's/alt/Alt/gi' -e 's/meta/Meta/gi' -e 's/shift/Shift/gi' -e 's/return/Return/gi' -e 's/space/Space/gi' -e 's/tab/Tab/gi' -e 's/insert/Insert/gi' -e 's/delete/Delete/gi' -e 's/escape/Escape/gi' -e 's/home/Home/gi' -e 's/end/End/gi' <<< "$norm_shortcut"); echo -e "\n  ${BOLD}Confirming shortcut:${NC} ${CYAN}${BOLD}${norm_shortcut}${NC}\n  ${BOLD}For application:${NC}   ${GREEN}${sel_name}${NC}\n"; read -r -p "  Apply this keyboard shortcut? [Y/n]: " confirm_bind; [[ "$confirm_bind" =~ ^[Nn]$ ]] && continue; local target_desktop="$HOME/.local/share/applications/${sel_file##*/}"; local dsk_base="${sel_file##*/}"; local action="${dsk_base%.desktop}"; mkdir -p "$HOME/.local/share/applications"; [ "$sel_file" != "$target_desktop" ] && cp -f "$sel_file" "$target_desktop" 2>/dev/null
awk -v s="$norm_shortcut" '
            !/^X-KDE-(GlobalAccel-CommandShortcut|Shortcuts)=/ { print }
            END {
                print "X-KDE-GlobalAccel-CommandShortcut=true";
                print "X-KDE-Shortcuts=" s;
            }' "$target_desktop" > "${target_desktop}.tmp" && mv -f "${target_desktop}.tmp" "$target_desktop"
if [ -f "$kglobal_cfg" ]; then
awk -v act="$action" -v app="$sel_name" -v sc="$norm_shortcut" '
                BEGIN { in_sec = 0; written = 0 }
                $0 ~ ("^\\[services\\]\\[" act "\\.desktop\\]") { in_sec = 1; next }
                in_sec && /^\[/ { in_sec = 0 }
                !in_sec { print }
                END {
                    printf "\n[services][%s.desktop]\n_k_friendly_name=%s\n%s=%s,%s,Launch %s\n", act, app, act, sc, sc, app;
                }' "$kglobal_cfg" > "${kglobal_cfg}.tmp" && mv -f "${kglobal_cfg}.tmp" "$kglobal_cfg"
else printf "[services][%s.desktop]\n_k_friendly_name=%s\n%s=%s,%s,Launch %s\n\n" "$action" "$sel_name" "$action" "$norm_shortcut" "$norm_shortcut" "$sel_name" >> "$kglobal_cfg"; fi; command -v qdbus &>/dev/null && qdbus org.kde.kglobalaccel /kglobalaccel org.kde.KGlobalAccel.reloadConfig &>/dev/null || true; command -v kbuildsycoca6 &>/dev/null && { kbuildsycoca6 --noincremental &>/dev/null & disown; } || command -v kbuildsycoca5 &>/dev/null && { kbuildsycoca5 --noincremental &>/dev/null & disown; }; clear; echo -e "${BOLD}${MAGENTA}${S70}==\n${GREEN}   ✔  Keyboard Shortcut Successfully Bound!\n${MAGENTA}${S70}==${NC}\n\n  ${BOLD}Application:${NC}       ${GREEN}${BOLD}${sel_name}${NC}\n  ${BOLD}Keyboard Shortcut:${NC} ${CYAN}${BOLD}${norm_shortcut}${NC}\n  ${BOLD}Desktop File:${NC}      ${DIM}${target_desktop}${NC}\n"; press_enter; shortcut_existing_keys[sel]="$norm_shortcut"; done
}
manage_visual_media_suite() {
local opts=("1|Visual, Video & Art Launchers Suite|(MP_Liquid_Visualizer 3D Vulkan, NFT Videos, GIMP, Electric Sheep, GeeXLab)" "2|Launch MP_Liquid_Visualizer — 3D Vulkan Visualizer|(1094x734 on macOS, the Liquid Player size on Linux, 700x700 elsewhere Fixed Borderless • Cosmic Dreamworlds / Orbital Void Reflux)" "3|Select MP_Liquid_Visualizer Preset|(Cosmic Dreamworlds / Orbital Void Reflux)" "4|Cut or Split Video File (.mp4 / .mkv)|(Cut_Video.sh / Split_Video_File.sh)" "5|Convert Cover Art & Resize / Byte Target|(1MB Podcast, WebP/JPG/PNG, Sizes)" "6|View Cover Art by Mix Number|(External Viewer)" "7|Procedural Gradient .PPM Cover Art Generator|(Netpbm P6 Binary, Palettes)" "8|Synchronized Mix-Video Companion Player Daemon|(Auto-play Video on Mix Start, Close on Stop)" "9|Play Startup Loader Video (MP_loader.mp4)|(Test or play startup intro video)" "0|Return to Main Menu|(or Esc / q)"); while true; do run_interactive_submenu "VISUAL MEDIA, COVER ART & COMPANION VIDEO SUITE" "" opts 0; case "$REPLY" in 1) manage_visual_media_launchers ;; 2|z|Z|visualizer|liquid-visualizer) launch_mp_liquid_visualizer ;; 3|preset|presets) manage_mp_liquid_visualizer_presets ;; 4) manage_video_cut_and_split ;; 5) manage_cover_converter ;; 6) view_cover; press_enter ;; 7) generate_ppm_cover_menu ;; 8) manage_sync_video_companion_menu ;; 9) display_startup_loader_video 1 ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1 ;; esac; done
}
manage_promo_and_syndication() {
local opts=("1|Promotional & Publisher Outreach Emails|(Promoters, Publishers, Radio, Labels)" "2|Mix Publishing Schedule & Multi-Platform Syndication|(Apple Podcasts, Spotify, YouTube, SoundCloud, RSS, iCal)" "3|Go Shopping for New Music|(Beatport, Apple Music & Bandcamp Tabs)" "0|Return to Main Menu|(or Esc / q)"); while true; do run_interactive_submenu "PROMOTIONAL OUTREACH, SYNDICATION & SHOPPING" "" opts 0; case "$REPLY" in 1) manage_promo_outreach ;; 2) manage_publishing_schedule ;; 3) shop_for_new_music_menu ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1 ;; esac; done
}
manage_congen() {
local b; for b in "$SCRIPT_DIR/Congen/Congen" "$SCRIPT_DIR/congen" "./congen"; do if [ -x "$b" ]; then "$b" "$@"; return 0; fi; done; echo -e "\n${RED}Error: Congen executable not found!${NC}"; press_enter
}
manage_network_and_internet() {
local opts=("1|Manage Network Services|(SSH, Samba, FTP - Start, Stop, Restart All)" "2|Congen - KDE Connect Commands Generator & Remote Control|(Mobile Phone Commands)" "3|Block Internet Access|(LAN Only - block-internet)" "4|Restore / Unblock Internet Access|(unblock-internet)" "5|Start MP Audio Web Player Companion Service|(Studio & DJ Booth phone and tablet server on port 8888)" "0|Return to Main Menu|(or Esc / q)"); while true; do run_interactive_submenu "NETWORK SERVICES, CONGEN & INTERNET ACCESS CONTROL" "" opts 0; case "$REPLY" in 1) manage_network_services ;; 2) manage_congen ;; 3) block_internet ;; 4) unblock_internet ;; 5) echo -e "\n${BOLD}${BLUE}=== RESTARTING MP WEB AUDIO COMPANION ===${NC}\n"; run_sub_script "mix_web_companion.sh" restart; press_enter; ;; 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; *) echo -e "\n${RED}Invalid option!${NC}"; sleep 1 ;; esac; done
}
_m_loop() {
local title="$1" sub="$2"; shift 2; local -a opts=("$@"); while true; do run_interactive_submenu "$title" "$sub" opts 0; case "$REPLY" in 0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;; " ") toggle_mp_audio_player ;; [mM]) _mp_key_m ;; [lL]) launch_mp_audio_player_liquid_glass ;; [gG]) launch_mp_gui_from_menu ;; [zZ]) launch_mp_liquid_visualizer ;; [xX]) launch_mp_liquid_mixer ;; K) mp_stop_audio_players; _CACHED_PLAYER_CHECK_TIME=0; _CACHED_PLAYER_ACTIVE_RES=1; MP_PLAYER_RUNNING=0; MP_PLAYER_STATE="stopped" ;; *) local act="${_MENU_ACT[$REPLY]:-}"; if [[ -n "$act" ]]; then eval "$act"; else printf '\n%bInvalid option!%b\n' "${RED:-}" "${NC:-}"; sleep 1; fi; ;; esac; done
}
manage_desktop_and_display() {
local d1="Switch Desktop to Plasma Wayland" d1_i="(HDR Gaming on Hisense & Steam BPM)"; local d2="Switch Desktop to Plasma X11" d2_i="(Standard Workstation)"; local c1="switch_to_wayland" c2="switch_to_x11"; case "$OS_TYPE" in macos) d1="Open macOS Display Settings"; d1_i="(Displays, Arrangement & HDR)"; d2="Open macOS Audio MIDI Setup"; d2_i="(Sample Rates & Output Devices)"; c1='open /System/Library/PreferencePanes/Displays.prefPane 2>/dev/null || open "x-apple.systempreferences:com.apple.Displays-Settings.extension" 2>/dev/null || true'; c2='open -a "Audio MIDI Setup" 2>/dev/null || true' ;; windows|wsl) d1="Open Windows Display Settings"; d1_i="(ms-settings:display - HDR & Scale)"; d2="Open Windows Sound Settings"; d2_i="(control.exe mmsys.cpl)"; c1='cmd.exe /c start ms-settings:display 2>/dev/null || true'; c2='cmd.exe /c start control.exe mmsys.cpl 2>/dev/null || true' ;; esac; local fs_i="(Currently Windowed - switch to Fullscreen)"; (( ${_IS_FULLSCREEN:-0} == 1 )) && fs_i="(Currently Fullscreen - switch to Windowed)"; local ms_i; ms_i="($(mp_screen_layout_summary))"; local -A _MENU_ACT=([1]="$c1" [2]="$c2" [3]="close_all_desktop_apps" [4]="toggle_manager_fullscreen" [5]="manage_multi_screen_layout"); _m_loop "DESKTOP DISPLAY SETTINGS & APP CONTROL" "" "1|${d1}|${d1_i}" "2|${d2}|${d2_i}" "3|Close All Desktop Applications|(Keep Manager Open)" "4|Toggle Fullscreen / Windowed Mode|${fs_i}" "5|Multi-Screen Console Layout|${ms_i}" "0|Return to Main Menu|(or Esc / q)"
}
# Pick how many displays the console menu spans. One display keeps the classic
# list, two keep SECTION 1 left and merge the rest right, three put one section
# on each display. Every layout needs matching display widths.
manage_multi_screen_layout() {
while true; do
    _MS_LAYOUT_TS=0
    mp_screen_layout_refresh 1
    local have; have="$(mp_screen_query_widths 2>/dev/null | tr '\n' ' ')"
    local cur="${MP_SCREEN_LAYOUT:-auto}"
    local s1="(Default - follow the connected displays)"; local s2="(Classic single column)"; local s3="(SECTION 1 left, remaining sections right)"; local s4="(SECTION 1 left, SECTION 2 middle, SECTION 3 right)"
    [ "$cur" = "single" ] && s2="(Active)"
    [ "$cur" = "dual" ] && s3="(Active)"
    [ "$cur" = "triple" ] && s4="(Active)"
    [ "$cur" = "auto" ] && s1="(Active - follows the connected displays)"
    local det="${#_MS_WIDTHS[@]}"; [ "$det" -eq 0 ] && det=1
    local opts=("1|Automatic (Recommended)|${s1}" "2|Single Screen|${s2}" "3|Dual Screen|${s3}" "4|Triple Screen|${s4}")
    if [ "${MP_SCREEN_ALIGN_TERMINAL:-true}" = "true" ]; then
        opts+=("5|Span Console Across All Displays|(Currently enabled - manages the window for you)")
    else
        opts+=("5|Span Console Across All Displays|(Currently disabled - manage the window yourself)")
    fi
    opts+=("6|Show Detected Displays|(${have:-none})" "0|Return to Display Settings|(or Esc / q)")
    local -A _MENU_ACT=(
        [1]='save_config_setting "MP_SCREEN_LAYOUT" "auto"; MP_SCREEN_LAYOUT="auto"; _MP_MS_NOTE="Automatic"'
        [2]='save_config_setting "MP_SCREEN_LAYOUT" "single"; MP_SCREEN_LAYOUT="single"; _MP_MS_NOTE="Single screen"'
        [3]='save_config_setting "MP_SCREEN_LAYOUT" "dual"; MP_SCREEN_LAYOUT="dual"; _MP_MS_NOTE="Dual screen"'
        [4]='save_config_setting "MP_SCREEN_LAYOUT" "triple"; MP_SCREEN_LAYOUT="triple"; _MP_MS_NOTE="Triple screen"'
        [5]='if [ "${MP_SCREEN_ALIGN_TERMINAL:-true}" = "true" ]; then save_config_setting "MP_SCREEN_ALIGN_TERMINAL" "false"; MP_SCREEN_ALIGN_TERMINAL="false"; _MP_MS_NOTE="Console spanning disabled"; else save_config_setting "MP_SCREEN_ALIGN_TERMINAL" "true"; MP_SCREEN_ALIGN_TERMINAL="true"; _MP_MS_NOTE="Console spanning enabled"; fi; mp_screen_span_console >/dev/null 2>&1 || true'
        [6]='printf "\n${BOLD}${CYAN}Detected display widths:${NC} %s\n${BOLD}${CYAN}Active layout:${NC} %s\n\n" "${have:-none}" "$(mp_screen_layout_summary)"; press_enter'
    )
    local _MP_MS_NOTE=""
    _m_loop "MULTI-SCREEN CONSOLE LAYOUT" "" "${opts[@]}"
    [ -n "${_MP_MS_NOTE:-}" ] && { echo -e "\n${GREEN}✓ ${_MP_MS_NOTE}. This is saved to config.env and applies from the next frame.${NC}"; sleep 1.2; }
    return 0
done
}
manage_ai_and_servers() {
local olm="(ollama serve in distrobox, Chat, Models, Logs :11434)"; local wui="(Open Web UI Web Chat AI Harness, Service, Browser :42004)"; [[ "$OS_TYPE" == "windows" ]] && {
olm="(ollama serve on Windows, Chat, Models, Logs :11434)"; wui="(Open Web UI Web Chat AI Harness on Windows, Browser :8080)"
}
local -A _MENU_ACT=([1]="manage_ai_models" [2]="manage_ollama" [3]="manage_open_webui" [open-webui]="manage_open_webui" [openwebui]="manage_open_webui" [webui]="manage_open_webui" [web-chat]="manage_open_webui" [4]="manage_harmony_agent" [harmony]="manage_harmony_agent" [mp-harmony]="manage_harmony_agent" [harmony-agent]="manage_harmony_agent" [ha]="manage_harmony_agent" [6]="manage_wan2gp" [7]="manage_beszel" [8]="run_wan2gp_infinite_talker" [inftlk]="run_wan2gp_infinite_talker" [infinite-talk]="run_wan2gp_infinite_talker" [infinite-talker]="run_wan2gp_infinite_talker" [stephen-hawking]="run_wan2gp_infinite_talker"); _m_loop "AI ASSISTANT & LOCAL LLM SERVERS SUITE" "" "1|Launch AI Assistant / Models|(Claude Opus, Claude Sonnet, GPT-OSS, Gemini, Ollama, DeepSeek)" "2|Manage Ollama Server|${olm}" "3|Manage Open WebUI Server & Web Chat|${wui}" "4|Manage MP Harmony AI Agent|(Autonomous Engineering Engine & Voice Bridge :11435)"  "6|Manage WAN2GP Server|(Start, Stop, Restart in Profile 2 or 4.5, Update)" "7|Manage Beszel Server & Monitoring Agent|(Start Hub & Agent, Status, Dashboard :8090)" "8|MP Infinite Talker AI Video Suite|(Stephen Hawking Video Generation, Voice Cloning & Batch Suite)" "0|Return to Main Menu|(or Esc / q)"
}
manage_motd_and_tools() {
local -A _MENU_ACT=([1]="manage_system_motd_menu" [2]="burn_iso_to_usb"); _m_loop "MOTD BANNER MANAGER & SYSTEM UTILITIES" "" "1|Dynamic System MOTD Banner Manager|(Last 3 Mixes, Date/Time, Size, Format & Specs)" "2|Burn ISO Image to USB Drive|(dd / diskutil with safety checks)" "0|Return to Main Menu|(or Esc / q)"
}
manage_settings_and_system() {
local rb="systemctl reboot with confirmation"; case "$OS_TYPE" in macos) rb="macOS restart with confirmation" ;; windows|wsl) rb="Windows restart with confirmation" ;; freebsd) rb="FreeBSD restart with confirmation" ;; esac; local -A _MENU_ACT=([1]="manage_themes" [2]="manage_installation_and_config" [3]="configure_daily_reports_settings" [4]="manage_mix_reports_menu" [5]="run_bash_cli" [6]="reboot_system" [7]="configure_liquid_glass_backend" [8]="configure_visualizer_fps_cap" [9]="configure_visualizer_companion" [10]="configure_traktor_history_source"); _m_loop "MANAGER SETTINGS, THEMES & SYSTEM SHELL" "" "1|Manager Themes & Color Palette Switcher|(Dreamworlds, Sensorium Interface Reimagined, Into Darkness...)" "2|Manage Installation & Configuration|(Migrate Path, Backup, Export, Import & Reinstall)" "3|Automated Daily Reports & Continuous Telemetry Settings|(Schedule Time, On/Off, Catch-Up)" "4|Daily Mix Reports, Telemetry & Predictive Analytics Suite|(PDF Reports, Multi-Archive Stats, Math Models)" "5|Run Bash CLI Commands|(Interactive Shell & Direct Runner)" "6|Reboot System|(${rb})" "7|Configure Liquid Glass Player Backend|(OpenGL [Default • AMD Radeon/Intel/Older Cards] or Vulkan)" "8|MP Visualizer Frame-Rate Cap|(30 / 60 / 120 / 144 FPS, or follow the display)" "9|MP Visualizer Background Window|(On/Off for MP Gui & MP Liquid Player - disable for a Slow Graphics Card / System)" "10|Configure Traktor History Source|($(traktor_history_status_line))" "0|Return to Main Menu|(or Esc / q)"
}
# MP Gui paints each header value after a label colon truecolor white.
# The label, through the colon, keeps its own colour. A │ or | ends the
# value so the next label is left alone. Times such as 11:00 stay inside
# the value. Console sessions never call this.
_whiten_header_data_fields() {
  local -n _whiten_dest="$1"
  local _whiten_out _whiten_expanded
  # The header stores colours as the letters \033, and printf '%b' turns
  # them into escapes when the row is drawn. Expand first so the scan sees
  # the same bytes the glass terminal sees.
  printf -v _whiten_expanded '%b' "$_whiten_dest"
  if ! _whiten_out=$(printf '%s\034' "$_whiten_expanded" | LC_ALL=C awk '
BEGIN {
  RS = "\034"
  ORS = ""
  for (i = 0; i < 256; i++) ORD[sprintf("%c", i)] = i
  WHITE = sprintf("%c[38;2;255;255;255m", 27)
  RESET = sprintf("%c[0m", 27)
}
function byte(s, i) { return ORD[substr(s, i, 1)] + 0 }
function is_sep_at(s, i,    b1) {
  b1 = byte(s, i)
  if (b1 == 124) return 1
  if (b1 == 226 && i + 2 <= length(s) && byte(s, i + 1) == 148 && byte(s, i + 2) == 130) return 1
  return 0
}
function skip_csi(s, i,    n, b) {
  n = length(s)
  if (i > n || byte(s, i) != 27) return i
  if (i + 1 > n || byte(s, i + 1) != 91) return i
  i += 2
  while (i <= n) {
    b = byte(s, i)
    i++
    if (b >= 64 && b <= 126) break
  }
  return i
}
function next_visible_is_sep(s, i,    n, b, ni) {
  n = length(s)
  while (i <= n) {
    b = byte(s, i)
    if (b == 27) {
      ni = skip_csi(s, i)
      if (ni == i) return 0
      i = ni
      continue
    }
    if (b == 32 || b == 9) { i++; continue }
    return is_sep_at(s, i)
  }
  return 0
}
{
  n = length($0)
  out = ""
  in_value = 0
  i = 1
  while (i <= n) {
    b = byte($0, i)
    if (b == 27) {
      j = skip_csi($0, i)
      if (j > i) {
        seq = substr($0, i, j - i)
        if (in_value && next_visible_is_sep($0, j)) {
          out = out RESET
          in_value = 0
          out = out seq
        } else if (in_value && byte($0, j - 1) == 109) {
          out = out seq WHITE
        } else {
          out = out seq
        }
        i = j
        continue
      }
    }
    if (b == 10) {
      if (in_value) { out = out RESET; in_value = 0 }
      out = out substr($0, i, 1)
      i++
      continue
    }
    if (!in_value && b == 58) {
      k = i + 1
      while (k <= n && byte($0, k) == 27) {
        nk = skip_csi($0, k)
        if (nk == k) break
        k = nk
      }
      if (k <= n && (byte($0, k) == 32 || byte($0, k) == 9)) {
        while (k <= n && (byte($0, k) == 32 || byte($0, k) == 9)) k++
        out = out substr($0, i, k - i) WHITE
        in_value = 1
        i = k
        continue
      }
    }
    if (in_value && is_sep_at($0, i)) {
      out = out RESET
      in_value = 0
      if (byte($0, i) == 226) {
        out = out substr($0, i, 3)
        i += 3
      } else {
        out = out substr($0, i, 1)
        i++
      }
      continue
    }
    out = out substr($0, i, 1)
    i++
  }
  if (in_value) out = out RESET
  printf "%s\034", out
}
'); then
    return 0
  fi
  _whiten_dest="${_whiten_out%$'\034'}"
}
_mp_console_icons() {
    # Emoji are drawn as squares with question marks by the Windows console
    # fonts (Consolas/Lucida). Replace the header icons with short ASCII tags
    # there; every other terminal keeps the colour emoji.
    # Optional second arg is a variable name for in-place assignment (avoids subshell).
    local text="$1" _dest="${2:-}"
    case "${OS_TYPE:-}" in
        windows|wsl) ;;
        *)
            if [[ ! "${UNAME_S:-}" =~ (MINGW|MSYS|CYGWIN) ]]; then
                if [ -n "$_dest" ]; then printf -v "$_dest" '%s' "$text"; else printf '%s' "$text"; fi
                return 0
            fi
            ;;
    esac
    text="${text//🪟/[PC]}"
    text="${text//☁️/[CLOUD]}"
    text="${text//☁/[CLOUD]}"
    text="${text//⚡/[CPU]}"
    text="${text//🧠/[RAM]}"
    text="${text//💾/[DISK]}"
    text="${text//🔄/[UPD]}"
    text="${text//🌐/[NET]}"
    text="${text//🐚/[SH]}"
    text="${text//⚠️/[!]}"
    text="${text//⚠/[!]}"
    text="${text//🎛️/[MIDI]}"
    text="${text//🏆/[TOP5]}"
    text="${text//⏰/[ALARM]}"
    text="${text//🌍/[GEO]}"
    text="${text//🌦/[WX]}"
    text="${text//☀️/[SUN]}"
    text="${text//🪐/[PLANET]}"
    if [ -n "$_dest" ]; then printf -v "$_dest" '%s' "$text"; else printf '%s' "$text"; fi
}
# Title fill for Apple MacOS X Classic Liquid Glass (M).
# Three traffic lights take six columns of the left pad. The title stays
# graphite. The caller paints the Aqua frame around this fill.
_macos_classic_title_fill() {
    local pad_left="$1" title="$2" sp_right="$3" nc="$4"
    local ink=$'\033[1;38;2;29;29;31m'
    local lr=$'\033[38;2;255;95;87m' ly=$'\033[38;2;254;188;46m' lg=$'\033[38;2;40;202;64m'
    local lights="${lr}●${nc} ${ly}●${nc} ${lg}●${nc} "
    local light_cols=6 sp_left="" sp_rest=""
    if [ "${pad_left:-0}" -ge "$light_cols" ]; then
        local rest=$(( pad_left - light_cols ))
        [ "$rest" -gt 0 ] && printf -v sp_rest '%*s' "$rest" ''
        printf '%s' "${lights}${sp_rest}${ink}${title}${nc}${sp_right}"
    else
        [ "${pad_left:-0}" -gt 0 ] && printf -v sp_left '%*s' "$pad_left" ''
        printf '%s' "${sp_left}${ink}${title}${nc}${sp_right}"
    fi
}
# Name painted after the version's closing parenthesis. Keys are the
# CURRENT_THEME values set_theme_colors stores. Manager aliases such as
# dracula stay on their menu titles; dreamworlds is not Dreamworlds Ultra.
_menu_theme_label() {
    case "${CURRENT_THEME:-}" in
        stream_of_frequency) printf '%s' "Stream of Frequency" ;;
        dreamworlds_ultra) printf '%s' "Dreamworlds Ultra" ;;
        dreamworlds|mplanetarian_dreamworlds|mplanetarian) printf '%s' "MPlanetarian Dreamworlds" ;;
        dynamic_rainbow_liquid_glass) printf '%s' "Dynamic Liquid Glass [Rainbow Colours]" ;;
        cosmic_supernova) printf '%s' "Cosmic Supernova" ;;
        dreamworlds_neon) printf '%s' "Dreamworlds Neon" ;;
        retro_studio) printf '%s' "Retro Studio" ;;
        cyber_neon) printf '%s' "Cyber Neon" ;;
        phosphor) printf '%s' "Phosphor" ;;
        ice_cold) printf '%s' "Ice Cold" ;;
        retro_terminal) printf '%s' "Retro Terminal" ;;
        retro_linux_memories) printf '%s' "Retro Linux Memories" ;;
        into_darkness_void_out) printf '%s' "Into Darkness (Void Out)" ;;
        sensorium) printf '%s' "Sensorium Interface" ;;
        sensorium_reimagined) printf '%s' "MPlanetarians Sensorium Interface [Dreamworlds Reimagined] (New Theme)" ;;
        solarized) printf '%s' "Solarized" ;;
        tokyo) printf '%s' "Tokyo Night" ;;
        monokai) printf '%s' "Monokai" ;;
        emerald) printf '%s' "Emerald" ;;
        the_whitest_white) printf '%s' "The Whitest White" ;;
        ms_windows_95_gui) printf '%s' "MS Windows 95 GUI (Nostalgia Theme)" ;;
        apple_macos_x_classic) printf '%s' "Apple MacOS X Classic Liquid Glass (M)" ;;
        "") printf '%s' "" ;;
        *) printf '%s' "${CURRENT_THEME//_/ }" ;;
    esac
}
render_main_header() {
local cur_box_w="${1:-}" _hdr_cap; _set_menu_box_width _hdr_cap "${_TERM_COLS:-80}"; [[ -z "$cur_box_w" || "$cur_box_w" -gt "$_hdr_cap" ]] && cur_box_w="$_hdr_cap"; (( cur_box_w < 1 )) && cur_box_w=1;
local inner_w=$(( cur_box_w - 2 )) text_w=$(( cur_box_w - 4 ))
local h_border; printf -v h_border '%*s' "$inner_w" ''; h_border="${h_border// /─}";
local title="MP Mix Archive Manager (v${VERSION#v})"
local _theme_name=""
if declare -F _menu_theme_label >/dev/null 2>&1; then
    _theme_name="$(_menu_theme_label)"
fi
# A long name is shortened so the title row still meets the panel. The mode
# label on the right keeps whatever pad remains.
if [ -n "$_theme_name" ]; then
    local _suffix=" - ${_theme_name}"
    local _room=$(( text_w - ${#title} ))
    if (( _room >= ${#_suffix} )); then
        title+="${_suffix}"
    elif (( _room >= 7 )); then
        local _keep=$(( _room - 6 ))
        title+=" - ${_theme_name:0:_keep}..."
    fi
fi
local pad_left=$(( (text_w - ${#title}) / 2 ))
(( pad_left < 0 )) && pad_left=0
local pad_right=$(( text_w - ${#title} - pad_left ))
(( pad_right < 0 )) && pad_right=0
# Desktop Bash shows "CLI Mode". The Linux console shows "TTY CLI Mode".
# TTY Audio Mode shows "TTY CLI Mode" on any terminal it is running in. That
# includes an SSH session, which owns a pts and not a virtual console, so the
# device path alone cannot name the mode. VR Mode shows "VR Mode".
# MP Gui (MP_GUI_SESSION=1) shows none of them. A pipe, such as a test, stays blank.
local _mode_plain="" _mode_paint="" _mode_name="" _mode_in_title=0 _mode_need=0
if [ "${MP_GUI_SESSION:-0}" != "1" ]; then
    case "${MP_HEADER_CLI_MODE:-}" in
        vr|VR) [ "${MP_VR_MODE:-0}" = "1" ] && _mode_plain="VR Mode" ;;
        tty|TTY) _mode_plain="TTY CLI Mode" ;;
        cli|CLI|desktop|bash) _mode_plain="CLI Mode" ;;
        off|none|gui) ;;
        *)
            if [ "${MP_VR_MODE:-0}" = "1" ]; then
                _mode_plain="VR Mode"
            elif [ "${MP_TTY_KIOSK:-0}" = "1" ] \
                || { type mp_tty_audio_mode_active >/dev/null 2>&1 && mp_tty_audio_mode_active; }; then
                _mode_plain="TTY CLI Mode"
            else
                if [[ "${OS_TYPE:-}" == "windows" || "${UNAME_S:-}" =~ (MINGW|MSYS|CYGWIN) ]]; then
                    _mode_name=""
                else
                    [ -z "${_CACHED_TTY_NAME+x}" ] && _CACHED_TTY_NAME="$(tty 2>/dev/null || true)"
                    _mode_name="$_CACHED_TTY_NAME"
                fi
                case "$_mode_name" in
                    /dev/tty[0-9]|/dev/tty[0-9][0-9]|/dev/console)
                        _mode_plain="TTY CLI Mode"
                        ;;
                    *)
                        if [ -t 0 ] || [ -t 1 ]; then
                            _mode_plain="CLI Mode"
                        fi
                        ;;
                esac
            fi
            ;;
    esac
fi
if [ -n "$_mode_plain" ]; then
    _mode_need=$(( ${#_mode_plain} + 1 ))
    if (( pad_right >= _mode_need )); then
        pad_right=$(( pad_right - _mode_need ))
        _mode_in_title=1
    fi
fi
local sp_left="" sp_right=""
(( pad_left > 0 )) && printf -v sp_left '%*s' "$pad_left" ''
(( pad_right > 0 )) && printf -v sp_right '%*s' "$pad_right" ''
[[ -z "${_CACHED_OS_BADGE:-}" ]] && get_os_badge &>/dev/null;
# "Checking" is only the placeholder. Resolve it on the frame that paints the
# header, including the frame after a Windows Update search writes its result.
case "${_CACHED_OS_UPDATE_STATUS:-}" in
  ""|*Checking*|*checking*) declare -F get_os_update_status >/dev/null 2>&1 && get_os_update_status >/dev/null ;;
esac
[[ -z "${_CACHED_PERF_DISPLAY:-}" ]] && get_system_perf_stats >/dev/null;
local net="${GREEN}Online${NC}";
[[ "${_CACHED_INTERNET_STATUS:-online}" == "offline" ]] && net="${YELLOW}Offline (LAN Only)${NC}";
local b_mag="${BOLD}${MAGENTA}" b_blue="${BOLD}${BLUE}" b_cyan="${BOLD}${CYAN}"
if [ "$_mode_plain" = "TTY CLI Mode" ]; then
    _mode_paint="${BOLD}${GREEN}"
elif [ "$_mode_plain" = "VR Mode" ]; then
    _mode_paint="${BOLD}${MAGENTA}"
elif [ -n "$_mode_plain" ]; then
    _mode_paint="${BOLD}${CYAN}"
fi
local _title_fill="${sp_left}${b_mag}${title}${NC}${sp_right}"
# Golden Gate title bar: traffic lights on the left, graphite title, Aqua frame.
if [ "${CURRENT_THEME:-}" = "apple_macos_x_classic" ]; then
    _title_fill="$(_macos_classic_title_fill "$pad_left" "$title" "$sp_right" "$NC")"
fi
[ "$_mode_in_title" -eq 1 ] && _title_fill="${_title_fill} ${_mode_paint}${_mode_plain}${NC}"
local hdr="  ${b_mag}╭${h_border}╮${NC}
  ${b_mag}│${NC} ${_title_fill} ${b_mag}│${NC}
  ${b_mag}╰${h_border}╯${NC}"
if [ -n "$_mode_plain" ] && [ "$_mode_in_title" -eq 0 ]; then
    hdr+=$'\n  '"${_mode_paint}${_mode_plain}${NC}"
fi
hdr+="
  ${_CACHED_OS_BADGE:-}  ${b_blue}│${NC}  ${b_cyan}🔄 OS Updates:${NC} ${_CACHED_OS_UPDATE_STATUS:-${DIM}checking...${NC}}  ${b_blue}│${NC}  ${b_cyan}🌐 Network:${NC} ${net}  ${b_blue}│${NC}  ${b_cyan}🐚 Shell:${NC} Bash ${BASH_VERSION%%(*}"
if type mp_tty_audio_mode_active >/dev/null 2>&1 && mp_tty_audio_mode_active; then hdr+=$'\n  '"${BOLD}${GREEN}MP Mix Manager TTY Audio Mode${NC}  ${DIM}console player • desktop windows stay closed${NC}"; if [ "${MP_TTY_KIOSK:-0}" = "1" ]; then hdr+=$'\n  '"${DIM}This console is the TTY service. Ctrl+Alt+F2 is a login shell.${NC}"; fi; fi
[[ -n "${_CACHED_CLOUD_STATUS:-}" ]]       && hdr+=$'\n  '"${_CACHED_CLOUD_STATUS}"; [[ -n "${_CACHED_PERF_DISPLAY:-}" ]]        && hdr+=$'\n'"${_CACHED_PERF_DISPLAY}"; _reflow_audio_iface_display; [[ -n "${_CACHED_AUDIO_IFACE_DISPLAY:-}" ]] && hdr+=$'\n'"${_CACHED_AUDIO_IFACE_DISPLAY}"; if [[ "${WEATHER_ENABLED:-true}" == "true" && -n "${WEATHER_LOCATION:-}" && -n "${_CACHED_WEATHER_DISPLAY:-}" ]]; then hdr+=$'\n'"${_CACHED_WEATHER_DISPLAY}"; fi; if [[ "${PLANETS_ENABLED:-true}" == "true" && -n "${_CACHED_PLANETS_DISPLAY:-}" ]]; then hdr+=$'\n'"${_CACHED_PLANETS_DISPLAY}"; fi; [[ -n "${_CACHED_ALARM_CLOCK_STATUS:-}" ]] && hdr+=$'\n'"${_CACHED_ALARM_CLOCK_STATUS}"; if (( _TERM_LINES >= 38 )); then [[ -n "${STARTUP_AUTOPLAY_NOTICE:-}" ]] && hdr+=$'\n  '"${BOLD}${GREEN}${STARTUP_AUTOPLAY_NOTICE}${NC}"; [[ -n "${STARTUP_SPEK_NOTICE:-}" ]]     && hdr+=$'\n  '"${BOLD}${GREEN}${STARTUP_SPEK_NOTICE}${NC}"; if ! is_mix_archive_configured; then
hdr+=$'\n\n  '"${BOLD}${RED}⚠️  Please be advised you have not configured your Mix Archive Folder,${NC}"$'\n  '"${BOLD}${RED}Please use Option 16 or 13 to Configure this now.${NC}"$'\n  '"${DIM}${YELLOW}(Currently using application root folder: ${SCRIPT_DIR}/MIX_ARCHIVE)${NC}"
fi; local _mf_cnt=0 _mf_f="$HOME/.config/mix-manager/music_folders.json" _mf_line; if [ -f "$_mf_f" ]; then while IFS= read -r _mf_line; do [[ "$_mf_line" == *'"id":'* ]] && _mf_cnt=$((_mf_cnt + 1)); done < "$_mf_f"; fi; if [ "${_mf_cnt:-0}" -eq 0 ]; then
hdr+=$'\n\n  '"${BOLD}${YELLOW}⚠️  Please be advised you have 0 MUSIC Folders configured.${NC}"$'\n  '"${BOLD}${YELLOW}Please use Option 2 to configure your music library folders now.${NC}"$'\n  '"${DIM}${YELLOW}(Support for local music libraries, external drives & network SMB shares)${NC}"
fi; local _s4_conn=0; _s4_hardware_connected && _s4_conn=1; if [ "$_s4_conn" -eq 1 ] && [ "${DJ_S4_NOTIFIED:-false}" != "true" ] && [ ! -f "$HOME/.config/mix-manager/dj_s4_notified.flag" ]; then
hdr+=$'\n\n  '"${BOLD}${GREEN}🎛️  Kontrol S4 Hardware MIDI Device Detected (auto-detected ALSA port)!${NC}
  ${BOLD}${CYAN}Please navigate to Option 19 (Studio Hardware & MIDI) to enable and configure Kontrol S4 MIDI Device Mapping Controls.${NC}
  ${DIM}${GREEN}(Control player transport, mixer, and pitch sliders directly from your S4 hardware)${NC}"
fi; fi; get_manager_uptime >/dev/null; hdr+=$'\n  '"${_MANAGER_UPTIME_LINE}"; if [ "${MP_GUI_SESSION:-0}" = "1" ] && type _whiten_header_data_fields >/dev/null 2>&1; then _whiten_header_data_fields hdr; fi; hdr="$(_mp_console_icons "$hdr")"; _fit_block_to_panel _RENDERED_MAIN_HEADER "$hdr" "$(( cur_box_w + 2 ))"; printf '%b\n' "$_RENDERED_MAIN_HEADER"
}
# True only when the DJ application itself is running.
# Do not search the full command line: dj_s4_midi.py and dj_monitor
# contain the same word. Do not grep for "true": AppleScript prints "false".
dj_app_is_running() {
    if pgrep -x "DJ" >/dev/null 2>&1 || pgrep -x "DJ.exe" >/dev/null 2>&1; then
        return 0
    fi
    if ! command -v osascript >/dev/null 2>&1; then
        return 1
    fi
    local running=""
    running="$(osascript -e 'tell application "System Events" to (name of every process whose name contains "DJ") is not {}' 2>/dev/null || true)"
    running="${running//$'\r'/}"
    running="${running//$'\n'/}"
    [ "$running" = "true" ]
}
# CLI startup does not open the MP Liquid player on macOS, Linux, or Windows.
# Option 3 and L still open it. Startup autoplay still resumes every other player.
_open_startup_audio_windows() {
    # MP Gui is already the glass host. It must not open the player.
    if [ "${MP_GUI_SESSION:-0}" = "1" ]; then
        return 0
    fi
    local _player="${DEFAULT_AUDIO_PLAYER:-mp_liquid_glass}"
    case "$_player" in
        mp_liquid_glass|liquid_glass|liquid|glass)
            return 0
            ;;
    esac
    if [ "${AUTO_PLAY_ON_STARTUP:-true}" = "true" ]; then
        (execute_startup_autoplay &>/dev/null &)
    fi
}
run_deferred_startup() {
[ "${STARTUP_AUTOPLAY_EXECUTED:-0}" -eq 1 ] && return 0; STARTUP_AUTOPLAY_EXECUTED=1; ensure_manager_windowed; (_open_startup_audio_windows &>/dev/null &); _AUTOPLAY_PID=$!; _LAST_HDR_REFRESH_SPAWN="${EPOCHSECONDS:-$(date +%s 2>/dev/null || echo 0)}"; (refresh_header_cache_worker --force &>/dev/null &); if [ -f "$HOME/.config/mix-manager/scheduled_mixes.json" ] && grep -q '"status": "pending"' "$HOME/.config/mix-manager/scheduled_mixes.json" 2>/dev/null; then if [ -f "$SCRIPT_DIR/scripts/schedule_mix_playback.py" ]; then python3 "$SCRIPT_DIR/scripts/schedule_mix_playback.py" --ensure-daemon &>/dev/null &
elif [ -f "$SCRIPT_DIR/scripts/schedule_mix_playback.sh" ]; then "$SCRIPT_DIR/scripts/schedule_mix_playback.sh" --ensure-daemon &>/dev/null &
fi; fi
if [ -f "$SCRIPT_DIR/scripts/mp_scheduled_reporter.sh" ]; then
(bash "$SCRIPT_DIR/scripts/mp_scheduled_reporter.sh" --check-or-run &>/dev/null &)
(bash "$SCRIPT_DIR/scripts/mp_scheduled_reporter.sh" --daemon &>/dev/null &)
fi
if [ "${MIDI_CONTROL_ENABLED:-true}" = "true" ]; then
local _s4_py="$SCRIPT_DIR/scripts/dj_s4_midi.py"; [ ! -f "$_s4_py" ] && _s4_py="$SCRIPT_DIR/scripts/dj_s4_midi.py"; [ -f "$_s4_py" ] && (python3 "$_s4_py" --start &>/dev/null &)
fi
if [ "${OS_TYPE:-}" = "macos" ] || [ "${UNAME_S:-}" = "Darwin" ] || [[ "${OSTYPE:-}" == darwin* ]]; then
if dj_app_is_running; then
local _t_mon=""; if [ -x "$SCRIPT_DIR/scripts/dj_monitor.sh" ]; then _t_mon="$SCRIPT_DIR/scripts/dj_monitor.sh"; elif [ -x "$SCRIPT_DIR/scripts/dj_monitor.sh" ]; then _t_mon="$SCRIPT_DIR/scripts/dj_monitor.sh"; elif [ -f "$SCRIPT_DIR/scripts/dj_monitor.py" ]; then _t_mon="python3 \"$SCRIPT_DIR/scripts/dj_monitor.py\""; elif [ -f "$PWD/scripts/dj_monitor.py" ]; then _t_mon="python3 \"$PWD/scripts/dj_monitor.py\""; elif command -v dj-monitor &>/dev/null; then _t_mon="$(command -v dj-monitor)"; fi; [ -n "$_t_mon" ] && launch_in_terminal "DJ Live Monitor" "$_t_mon" "tab" &>/dev/null &
fi; fi
}
is_manager_already_open() {
local disp_sh="$SCRIPT_DIR/scripts/display_loader_video.sh"; [ ! -f "$disp_sh" ] && disp_sh="$PWD/scripts/display_loader_video.sh"; if [ -f "$disp_sh" ]; then source "$disp_sh"; is_manager_already_open "${1:-$$}"; return $?; fi; return 1
}
display_startup_loader_video() {
local disp_sh="$SCRIPT_DIR/scripts/display_loader_video.sh"; [ ! -f "$disp_sh" ] && disp_sh="$PWD/scripts/display_loader_video.sh"; if [ -f "$disp_sh" ]; then source "$disp_sh"; display_startup_loader_video "${1:-0}"; return $?; fi; return 0
}
ensure_first_run_equalizer() {
    local flag_file="$HOME/.config/mix-manager/.first_run_eq_initialized"
    [ -f "$flag_file" ] && return 0
    local mp_py="$SCRIPT_DIR/scripts/MP_Audio_Player.py"
    [ ! -f "$mp_py" ] && mp_py="$PWD/MP_Audio_Player.py"
    [ ! -f "$mp_py" ] && mp_py="$SCRIPT_DIR/scripts/MP_Audio_Player.py"
    if [ -f "$mp_py" ]; then
        local py_bin
        py_bin="$(mp_python_bin)"
        "$py_bin" "$mp_py" --reset-eq >/dev/null 2>&1 || true
        mkdir -p "$HOME/.config/mix-manager" 2>/dev/null || true
        touch "$flag_file" 2>/dev/null || true
    fi
}
ensure_first_run_sample_track() {
    local flag_file="$HOME/.config/mix-manager/.first_run_sample_loaded"
    [ -f "$flag_file" ] && return 0
    local rew_py="$SCRIPT_DIR/scripts/liquid_glass_reward.py"
    [ ! -f "$rew_py" ] && rew_py="$PWD/scripts/liquid_glass_reward.py"
    if [ -f "$rew_py" ]; then
        python3 -c "import sys; sys.path.insert(0, '$SCRIPT_DIR'); from scripts.liquid_glass_reward import setup_first_run_sample_track; setup_first_run_sample_track()" 2>/dev/null || true
    fi
}
ensure_liquid_glass_first_run_reward() {
    local rew_py="$SCRIPT_DIR/scripts/liquid_glass_reward.py"
    [ ! -f "$rew_py" ] && rew_py="$PWD/scripts/liquid_glass_reward.py"
    [ -f "$rew_py" ] || return 0
    # The welcome screen has to stay in front on a first run. After that the
    # shortcut check is bookkeeping and must not hold the menu.
    if [ -f "${HOME}/.config/mix-manager/.liquid_glass_welcomed" ]; then
        python3 "$rew_py" >/dev/null 2>&1 </dev/null &
        disown 2>/dev/null || true
        return 0
    fi
    python3 "$rew_py" || true
}
_ensure_mp_system_tray() {
    if mp_tty_audio_mode_active; then
        return 0
    fi
    local tray="$SCRIPT_DIR/scripts/mp_system_tray.sh"
    [ -f "$tray" ] || return 0
    if command -v setsid >/dev/null 2>&1; then
        setsid bash "$tray" --ensure >/dev/null 2>&1 </dev/null &
    else
        nohup bash "$tray" --ensure >/dev/null 2>&1 </dev/null &
    fi
    disown 2>/dev/null || true
}
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
mp_tty_audio_mode_load
MANAGER_MAIN_PID=$BASHPID
_cleanup_mix_manager_exit() {
    [ "${BASHPID:-$$}" -ne "${MANAGER_MAIN_PID:-$$}" ] && return 0
    _nav_mouse_disable
    _gamepad_stop
    exit_mix_manager
}
trap '_cleanup_mix_manager_exit' EXIT INT TERM HUP
_gamepad_start
_ensure_mp_system_tray
# Ask the window manager to stretch the console across the matching displays.
# Do not wait for it. The old confirm-and-retry loop called kscreen-doctor and
# slept before the first frame, which held a blank screen for about five
# seconds whenever the resize was not confirmed. The menu draws at the current
# size immediately. When the window actually changes size, the layout cache
# misses and the next frame uses the columns.
if [ "${MP_SCREEN_ALIGN_TERMINAL:-true}" = "true" ] && ! mp_tty_audio_mode_active && [ "${MP_GUI_SESSION:-0}" != "1" ] && [ "${MP_LIQUID_GLASS:-0}" != "1" ]; then
    (
        # A subshell must not run the manager's EXIT trap when this request
        # finishes, or it would tear the menu down as the window was spanning.
        trap - EXIT INT TERM HUP
        mp_screen_layout_refresh 1
        # Automatic layout follows the window the user already has. Stretching
        # a one-display window across every matching display made the menu
        # swap between dual and triple as the resize landed. Dual and Triple
        # in settings still span, from the left edge of that row.
        case "${MP_SCREEN_LAYOUT:-auto}" in
            dual|two|2|triple|three|3)
                if [ "${_MS_ON:-0}" -ne 1 ]; then
                    mp_screen_span_console >/dev/null 2>&1 || true
                fi
                ;;
        esac
    ) >/dev/null 2>&1 &
    disown 2>/dev/null || true
fi
if mp_tty_audio_mode_active && [ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then :; elif [ "${SHOW_LOADER_VIDEO:-true}" = "false" ] || [ "${MP_GUI_SESSION:-0}" = "1" ]; then :; else display_startup_loader_video 0; fi
ensure_first_run_equalizer
ensure_first_run_sample_track
ensure_liquid_glass_first_run_reward
_prewarm_mix_archive_cache
_STOP_AUDIO_ON_EXIT=1; while true; do update_mp_bridge_menu "Main Console / Workstation Menu" "true"; update_terminal_geometry 0; _set_menu_box_width box_w "${_TERM_COLS:-80}"; main_header=""; maintenance_label="System Maintenance"; if [ "$OS_TYPE" = "windows" ] || [ "$OS_TYPE" = "wsl" ]; then maintenance_label="Windows Cleanup"; fi; main_opts=("SECTION|SECTION 1: Listen, Convert, Import & More|" "AI|MP Harmony AI Assistant|(Shift+A • starts Ollama • gpt-oss-pinned)" "MP|MP GUI Mix Manager|(Press G • Liquid Glass window)" "VR|VR Mode: MP Liquid Player|(Linux & Windows • Steam • centers player)" "0|Desktop Shortcuts|(Games, audio, files, tools • Linux/Windows/macOS)" "1|Play DJ Mixes (Mix Archive)|(Player, animated EQ, FLAC/WAV/MP3)" "2|Play MUSIC Folder Tracks|(Library • local & SMB • add or remove folders)" "3|Liquid Glass Player|(OpenGL default, or Vulkan • light reflections)" "4|Mix Conversion|(FLAC, MP3, WAV, YouTube MP4)" "5|Convert, Master & CUE|(WAV, MP3, AAC, LUFS, splitter)" "6|Recover Unconverted WAVs|(from the archive)" "7|Search & Import Mixes|(Local drives & SMB shares)" "8|Rename Mix & Assets|(FLAC, tracklist, Spek)" "9|Remove Duplicate Mixes|(Exact content & episode match)" "10|Export Mixes|(Audio, covers, tracklists, Spek)" "11|Bit-Rot & FLAC Check|(SHA-256, daemon, fake FLAC)" "12|Cloud Backup|(Drive, iCloud, Dropbox, folder)" "13|Storage & Mix Archives|(Space, rescan, configure)" "SECTION|SECTION 2: Studio, Playback & Video|" "14|Tracklists & Metadata|(Browse, search, Picard, HTML)" "15|Players & Retro Playback|(VLC, Audacity, Winamp & more)" "16|Mix Archive Locations|(Primary & extra archives)" "17|Playlists & DJ History|(.m3u, .m3u8, .xspf, DJ 3)" "18|DAWs & Mix Dispatch|(Reaper, Logic, FL Studio, Ardour)" "19|Hardware, Interfaces & Volume|(PipeWire, ALSA, MIDI, mute)" "20|Spectrograms & Frequency Analysis|(Spek, SoX, Praat)" "21|Alarm Clock & Wake-Up Mixes|(Steam, scheduler)" "22|YouTube Videos|(4K/1080p videos & Shorts)" "23|Covers & Companion Video|(Cut, convert, PPM, launchers)" "24|Record a DJ Mix (Linux GPU)|(New window)" "25|Play Your Top 5 Tracks|${_CACHED_TOP_5_BADGE:-[Ready]}" "SECTION|SECTION 3: System & Settings|" "26|Session, Stream & Transfer Monitors|(Tracklist, DJ, uploads, tasks)" "27|Process Monitors|(btop, nvtop, top)" "28|Reporter & Scheduled Reports|(Daily, weekly, monthly, yearly, email)" "29|Outreach, Syndication & Shops|(Email, RSS, Beatport/Bandcamp)" "30|Network, Congen & Internet|(SSH, Samba, FTP, restart Web Companion)" "31|Display, Audio Routing & Apps|(Wayland/X11/macOS/Windows)" "32|${maintenance_label}|(Drive space, packages, logs)" "33|Processes, Bash & System Info|(New terminal tab)" "34|MOTD Banner & Drive Burner|(Last 3 mixes, ISO/USB burner)" "35|Settings, Themes & Reboot|(Migration, reinstall, Bash CLI)" "36|MP Mix Manager GUI|(Liquid Glass • player UI • themes)" "SEP|SEP|"); if [ "${OS_TYPE:-}" = "linux" ]; then main_opts+=("37|TTY Desktop Switcher|(Text console • TTY audio mode)"); fi; main_opts+=("38|Exit|(or q)"); if [ -n "$CLI_INITIAL_ACTION" ]; then run_deferred_startup; choice="$CLI_INITIAL_ACTION"; CLI_INITIAL_ACTION=""; else run_interactive_submenu "" "$main_header" main_opts 0; choice="$REPLY"; fi; if [ "$choice" = "." ] || [ "$choice" = "again" ]; then choice="${_LAST_MAIN_CHOICE:-}"; elif [ -n "$choice" ] && [ "$choice" != "38" ] && [ "$choice" != "q" ] && [ "$choice" != "Q" ] && [ "$choice" != "exit" ]; then _LAST_MAIN_CHOICE="$choice"; fi; case $choice in AI|ai|"Load MP Mix Manager AI Assistant (MP Harmony) (New)"*) launch_mp_harmony_from_menu ;; MP|"MP GUI Mix Manager (New)"*) launch_mp_gui_from_menu ;; VR|vr|"Enter VR Mode with MP Liquid Player (BigScreen)"*|vr-mode|bigscreen|bigscreen-vr) enter_bigscreen_vr_mode ;; 1|p|P|play|Play|player|mp_player|mp-player|mpplayer|mp|"Play DJ Mixes (MP Audio Player - Mix Archive Mode)"*|"Play Mix/Audio File (MP Audio Player)"*)
manage_mp_audio_player --mix-archive-mode ;; 2|music|MUSIC|"Play Tracks from MUSIC Folders using MP Audio Player"*|"NEW Feature - Play Tracks from MUSIC Folders using MP Audio Player"*)
manage_music_folders_menu ;; 3|liquid|liquid-glass|glass|"MP Audio Player (Liquid Glass Mode)"*) launch_liquid_glass_from_menu ;; liquid-config|glass-config|liquid-backend|glass-backend) configure_liquid_glass_backend ;; 4|convert|mix-conversion|flac-conversion|"Run Mix Conversion"*)
manage_mix_conversion ;; 5) manage_audio_conversion ;; 6) echo -e "\n${BOLD}${YELLOW}Retrieving unconverted WAV files...${NC}\n"; run_sub_script "MOVE_NOT_CONVERTED_WAVS.sh"; press_enter; ;; 7) manage_mix_search_and_import ;; 8) rename_mix; press_enter ;; 9) find_duplicate_audio_mixes; ;; 10) export_mixes_to_path ;; 11) manage_integrity_and_verification; ;; 12|backup|cloud-backup) manage_cloud_backup_suite ;; 13) play_sound_effect "storage"; manage_storage_and_archive_config ;;
14) manage_tracklist_suite; ;; 15|manage-audio-players|players) manage_audio_players ;; 16|config-archive|archive-dir|archive-folder) play_sound_effect "storage"; configure_mix_archive_folder ;; specs|metadata|inspect) inspect_playing_audio_file; ;; 17) manage_playlists_and_history ;; 18) manage_daws_suite; ;; 19|studio|midi|hardware) manage_studio_hardware_and_volume ;; s4|kontrol|kontrol-s4|dj-s4|dj_s4) manage_dj_s4_midi_menu ;; 20) manage_spek_generation; ;; 21) manage_mix_scheduler ;; 22) generate_youtube_video; ;; 23|manage-visual-media|visual-launchers|video-launchers) manage_visual_media_suite ;; 24|gpu-screen-recorder|record-mix) launch_gpu_screen_recorder; press_enter ;; 25|top5|top-5|top_5|mystery|special) manage_top_5_tracks; ;; 26|manage-live-monitors|live-monitors) manage_live_monitors ;; 27|manage-process-monitors|process-monitors) manage_system_process_monitors; ;; 28|reports|daily-reports|report|mp-reporter|reporter) manage_mix_reports_menu ;; 29) manage_promo_and_syndication ;; 30) manage_network_and_internet; ;; 31) manage_desktop_and_display ;; 32) manage_system_maintenance; ;; 33|monitor|mp-monitor|bash-monitor) manage_process_and_bash_monitor ;; infinite-talk*|inftlk*|stephen-hawking*|infinite-talker*) run_wan2gp_infinite_talker ;; open-webui|openwebui|webui|web-chat) manage_open_webui ;; harmony|mp-harmony|mp_harmony|harmony-agent|ha) manage_harmony_agent; ;; 34) manage_motd_and_tools ;; 35) manage_settings_and_system; ;; 36|mp-gui|gui|MP_Gui|g|G|"MP Mix Manager GUI"*) launch_mp_gui_from_menu ;; ESC) [ "${MP_GUI_SESSION:-0}" = "1" ] && exit_mix_manager ;; 37|tty|tty-mode|tty-audio|desktop-cli|"Linux TTY Desktop Switcher (MP Mix Manager TTY Audio Mode)"*) manage_linux_tty_desktop_switch ;; 38|77|[qQ]|[eE][xX][iI][tT]) exit_mix_manager ;; audacious|audacious-launch) launch_audacious; ;; audacity|audacity-launch) launch_audacity ;; strawberry|strawberry-launch) launch_strawberry; ;; vlc|vlc-launch) launch_vlc ;; haruna|haruna-launch) launch_haruna; ;; kodi|kodi-launch) launch_kodi ;; gimp|gimp-launch) launch_gimp; ;; electricsheep|screensaver) launch_electricsheep ;; geexlab|geexlab-launch) launch_geexlab_demos; ;; btop|btop-launch) echo -e "\n${BOLD}${YELLOW}Launching btop Resource Monitor (Press 'q' to exit)...${NC}\n"; sleep 0.5; if command -v btop &>/dev/null; then _sync_btop_theme "$CURRENT_THEME"; btop; else echo -e "${RED}Error: btop command not found!${NC}"; press_enter; fi ;; nvtop|nvtop-launch) echo -e "\n${BOLD}${YELLOW}Launching nvtop GPU Monitor (Press 'q' to exit)...${NC}\n"; sleep 0.5; trap ':' INT; if command -v nvtop &>/dev/null; then nvtop; else echo -e "${RED}Error: nvtop command not found!${NC}"; press_enter; fi; trap 'exit_mix_manager' INT; ;; top|top-launch) echo -e "\n${BOLD}${YELLOW}Launching top Process Monitor (Press 'q' to exit)...${NC}\n"; sleep 0.5; trap ':' INT; if command -v top &>/dev/null; then top; else echo -e "${RED}Error: top command not found!${NC}"; press_enter; fi; trap 'exit_mix_manager' INT ;; split-flac|split_flac) split_flac_audio; press_enter ;; split-video|split_video|split-mp4|split_mp4) split_video_clip; press_enter ;; cut-video|cut_video) cut_video_clip; press_enter ;; beszel|beszel-start|beszel_start|beszel-hub|beszel-agent) manage_beszel; press_enter ;; ollama|ollama-serve|ollama_serve|ollama-start|ollama_start) manage_ollama; press_enter ;;  alarm|alarm-clock|alarm_clock|alarm.sh) manage_mix_scheduler; ;; congen|kdeconnect|congen-launch) manage_congen ;; block-internet|--block-internet|block_internet) block_internet; ;; unblock-internet|--unblock-internet|unblock_internet) unblock_internet ;; 0|[Ss]|shortcuts|desktop-shortcuts|ds|kioclient|run-shortcuts|desktop_shortcuts) manage_desktop_shortcuts; ;; " ") toggle_mp_audio_player ;; [mM]) _mp_key_m ;; [lL]) launch_mp_audio_player_liquid_glass ;; [cC]) cycle_menu_theme ;; [zZ]|visualizer|liquid-visualizer|mp-visualizer|mp_liquid_visualizer) launch_mp_liquid_visualizer ;; visualizer-preset|visualizer-presets) manage_mp_liquid_visualizer_presets ;; [xX]|mixer|liquid-mixer|mp-liquid-mixer|mp_liquid_mixer) launch_mp_liquid_mixer ;; K) mp_stop_audio_players; _CACHED_PLAYER_CHECK_TIME=0; _CACHED_PLAYER_ACTIVE_RES=1; MP_PLAYER_RUNNING=0; MP_PLAYER_STATE="stopped" ;; *) case "$choice" in ""|A|B|"[A"|"[B"|OA|OB|UP|DOWN|UNKNOWN|SECTION|SEP) ;; *) echo -e "\n${RED}Invalid option! Please enter a number between 0 and 38, or q to exit.${NC}"; sleep 2 ;; esac ;; esac; done
fi
