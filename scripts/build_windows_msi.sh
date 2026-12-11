#!/usr/bin/env bash
# ==============================================================================
# scripts/build_windows_msi.sh
# Purpose: Build the Windows 10/11 MSI installers (x64 and x86).
#
# The 0.5.4 packages were built with WiX 5.0.2 on a Windows 11 test VM. This
# script builds the same two MSIs on any Windows host, needing only a .NET SDK
# and the WiX 5 dotnet tool. Nothing is installed to C:; point MP_BUILD_ROOT at
# a roomy drive and the SDK, the WiX tool and all scratch output live there.
#
#   MP_BUILD_ROOT=X:/mp-build ./scripts/build_windows_msi.sh
#   MP_BUILD_ROOT=X:/mp-build ./scripts/build_windows_msi.sh --clean
#
# Output: $MP_BUILD_ROOT/out/MP_Mix_Manager_Windows_x64.msi
#         $MP_BUILD_ROOT/out/MP_Mix_Manager_Windows_x86.msi
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd -P "$SCRIPT_DIR/.." && pwd)"
BUILD_ROOT="${MP_BUILD_ROOT:-/x/mp-build}"
CLEAN=0

while [ $# -gt 0 ]; do
    case "$1" in
        --clean) CLEAN=1 ;;
        -h|--help) sed -n '2,17p' "${BASH_SOURCE[0]}"; exit 0 ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

# Git Bash reports X: as /x, so translate the drive-rooted default.
case "$BUILD_ROOT" in
    [A-Za-z]:[\\/]*) BUILD_ROOT="/$(printf '%s' "${BUILD_ROOT%%:*}" | tr 'A-Z' 'a-z')${BUILD_ROOT#?:}" ;;
esac

DOTNET="$BUILD_ROOT/dotnet/dotnet.exe"
WIX="$BUILD_ROOT/tools/wix.exe"
STAGE="$BUILD_ROOT/stage"
OUT="$BUILD_ROOT/out"
WORK="$BUILD_ROOT/wix"

[ -x "$DOTNET" ] || { echo "Missing .NET SDK at $DOTNET (see MP_Liquid_Mixer/WINDOWS_MSI_BUILD.md)" >&2; exit 1; }
[ -x "$WIX" ]    || { echo "Missing WiX tool at $WIX (see MP_Liquid_Mixer/WINDOWS_MSI_BUILD.md)" >&2; exit 1; }

export DOTNET_CLI_TELEMETRY_OPTOUT=1
export DOTNET_NOLOGO=1

if [ "$CLEAN" -eq 1 ]; then
    echo "cleaning $STAGE $WORK $OUT"
    rm -rf "$STAGE" "$WORK" "$OUT"
fi
mkdir -p "$STAGE" "$WORK" "$OUT"

PY=""
# Git Bash resolves python3 to the Microsoft Store alias, which is not an
# interpreter. Prefer the project venv, then the Windows launcher helper.
for candidate in \
    "$ROOT/venv/Scripts/python.exe" \
    "$ROOT/.venv/Scripts/python.exe" \
    "$(command -v python3 2>/dev/null || true)" \
    "$(command -v python 2>/dev/null || true)"
do
    [ -n "$candidate" ] || continue
    case "$candidate" in *WindowsApps*) continue ;; esac
    [ -x "$candidate" ] || continue
    if "$candidate" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 8) else 1)' 2>/dev/null; then
        PY="$candidate"
        break
    fi
done
[ -n "$PY" ] || { echo "Python 3.8+ not found (set one on PATH or create venv/)" >&2; exit 1; }
echo "python: $PY"

echo "== staging payload =="
"$PY" "$ROOT/scripts/stage_windows_payload.py" "$STAGE"

# Optional Authenticode signing. Without a certificate the build still
# completes, but the MSI and manager.exe remain unsigned and SmartScreen will
# warn. Set MP_SIGN_CERT (a .pfx path) and MP_SIGN_PASSWORD, or MP_SIGN_SUBJECT
# to sign with a certificate already in the CurrentUser\My store.
SIGNTOOL="${MP_SIGNTOOL:-}"
if [ -z "$SIGNTOOL" ]; then
    for candidate in \
        "$BUILD_ROOT/tools/signtool.exe" \
        "/c/Program Files (x86)/Windows Kits/10/bin/x64/signtool.exe" \
        "/c/Program Files (x86)/Windows Kits/10/bin/10.0.22621.0/x64/signtool.exe"
    do
        [ -x "$candidate" ] && { SIGNTOOL="$candidate"; break; }
    done
fi

sign_artifact() {
    local file="$1"
    [ -n "${MP_SIGN_CERT:-}${MP_SIGN_SUBJECT:-}" ] || return 0
    [ -n "$SIGNTOOL" ] && [ -x "$SIGNTOOL" ] || {
        echo "warning: MP_SIGN_CERT/MP_SIGN_SUBJECT set but signtool.exe was not found" >&2
        return 0
    }
    local -a args=(sign /fd SHA256)
    if [ -n "${MP_SIGN_CERT:-}" ]; then
        args+=(/f "$MP_SIGN_CERT")
        [ -n "${MP_SIGN_PASSWORD:-}" ] && args+=(/p "$MP_SIGN_PASSWORD")
    else
        args+=(/n "$MP_SIGN_SUBJECT")
    fi
    if [ -n "${MP_SIGN_TIMESTAMP:-}" ]; then
        args+=(/tr "$MP_SIGN_TIMESTAMP" /td SHA256)
    fi
    "$SIGNTOOL" "${args[@]}" "$file"
}

# Sign the executable before it is packed. It is the same x64 binary for both
# packages, so the x86 package does not ship it at all (see below).
if [ -f "$STAGE/manager.exe" ]; then
    sign_artifact "$STAGE/manager.exe"
fi

for ARCH in x64 x86; do
    echo "== building $ARCH =="
    if [ "$ARCH" = "x86" ]; then
        # manager.exe is a 64-bit PE. It is not referenced by the Start Menu
        # shortcut (which targets manager.bat), so shipping it in the x86 MSI
        # only produced a binary 32-bit Windows cannot run.
        rm -f "$STAGE/manager.exe" "$STAGE/MP_Mix_Manager.exe"
    fi
    echo "== generating WiX payload ($ARCH) =="
    "$PY" "$ROOT/scripts/gen_wix_payload.py" "$STAGE" "$WORK/Payload.wxs"

    OUT_MSI="$OUT/MP_Mix_Manager_Windows_$ARCH.msi"
    "$WIX" build "$ROOT/scripts/wix/Product.wxs" "$WORK/Payload.wxs" \
        -arch "$ARCH" \
        -d "MpRoot=$ROOT" \
        -bindpath "$STAGE" \
        -o "$OUT_MSI"
    sign_artifact "$OUT_MSI"
done

echo "== done =="
ls -l "$OUT"
